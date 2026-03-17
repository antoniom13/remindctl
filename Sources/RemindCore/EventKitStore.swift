import EventKit
import Foundation

public actor RemindersStore {
  private let eventStore = EKEventStore()
  private let calendar: Calendar

  public init(calendar: Calendar = .current) {
    self.calendar = calendar
  }

  public func requestAccess() async throws {
    let status = Self.authorizationStatus()
    switch status {
    case .notDetermined:
      let updated = try await requestAuthorization()
      if updated != .fullAccess {
        throw RemindCoreError.accessDenied
      }
    case .denied, .restricted:
      throw RemindCoreError.accessDenied
    case .writeOnly:
      throw RemindCoreError.writeOnlyAccess
    case .fullAccess:
      break
    }
  }

  public static func authorizationStatus() -> RemindersAuthorizationStatus {
    RemindersAuthorizationStatus(eventKitStatus: EKEventStore.authorizationStatus(for: .reminder))
  }

  public func requestAuthorization() async throws -> RemindersAuthorizationStatus {
    let status = Self.authorizationStatus()
    switch status {
    case .notDetermined:
      let granted = try await requestFullAccess()
      return granted ? .fullAccess : .denied
    default:
      return status
    }
  }

  public func lists() async -> [ReminderList] {
    eventStore.calendars(for: .reminder).map { calendar in
      ReminderList(id: calendar.calendarIdentifier, title: calendar.title)
    }
  }

  public func defaultListName() -> String? {
    eventStore.defaultCalendarForNewReminders()?.title
  }

  public func reminders(in listName: String? = nil) async throws -> [ReminderItem] {
    let calendars: [EKCalendar]
    if let listName {
      calendars = eventStore.calendars(for: .reminder).filter { $0.title == listName }
      if calendars.isEmpty {
        throw RemindCoreError.listNotFound(listName)
      }
    } else {
      calendars = eventStore.calendars(for: .reminder)
    }

    return await fetchReminders(in: calendars)
  }

  public func createList(name: String) async throws -> ReminderList {
    let list = EKCalendar(for: .reminder, eventStore: eventStore)
    list.title = name
    guard let source = eventStore.defaultCalendarForNewReminders()?.source else {
      throw RemindCoreError.operationFailed("Unable to determine default reminder source")
    }
    list.source = source
    try eventStore.saveCalendar(list, commit: true)
    return ReminderList(id: list.calendarIdentifier, title: list.title)
  }

  public func renameList(oldName: String, newName: String) async throws {
    let calendar = try calendar(named: oldName)
    guard calendar.allowsContentModifications else {
      throw RemindCoreError.operationFailed("Cannot modify system list")
    }
    calendar.title = newName
    try eventStore.saveCalendar(calendar, commit: true)
  }

  public func deleteList(name: String) async throws {
    let calendar = try calendar(named: name)
    guard calendar.allowsContentModifications else {
      throw RemindCoreError.operationFailed("Cannot delete system list")
    }
    try eventStore.removeCalendar(calendar, commit: true)
  }

  public func createReminder(_ draft: ReminderDraft, listName: String) async throws -> ReminderItem {
    let calendar = try calendar(named: listName)
    let reminder = EKReminder(eventStore: eventStore)
    let fullTitle = TagParsing.applyTags(to: draft.title, tags: draft.tags)
    reminder.title = fullTitle
    reminder.notes = draft.notes
    reminder.calendar = calendar
    reminder.priority = draft.priority.eventKitValue
    if let dueDate = draft.dueDate {
      reminder.dueDateComponents = calendarComponents(from: dueDate)
    }
    if !draft.alarms.isEmpty {
      reminder.alarms = draft.alarms.map { alarm in
        switch alarm {
        case .relative(let seconds): return EKAlarm(relativeOffset: -seconds)
        case .absolute(let date): return EKAlarm(absoluteDate: date)
        }
      }
    }
    reminder.url = draft.url
    if draft.isFlagged {
      writeIsFlagged(true, to: reminder)
    }
    if let recurrence = draft.recurrence {
      let frequency: EKRecurrenceFrequency = switch recurrence {
      case .daily: .daily
      case .weekly: .weekly
      case .monthly: .monthly
      case .yearly: .yearly
      }
      reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil)]
    }
    try eventStore.save(reminder, commit: true)
    return item(from: reminder)
  }

  public func updateReminder(id: String, update: ReminderUpdate) async throws -> ReminderItem {
    let reminder = try reminder(withID: id)

    if let title = update.title {
      reminder.title = title
    }
    if let notes = update.notes {
      reminder.notes = notes
    }
    if let dueDateUpdate = update.dueDate {
      if let dueDate = dueDateUpdate {
        reminder.dueDateComponents = calendarComponents(from: dueDate)
      } else {
        reminder.dueDateComponents = nil
      }
    }
    if let priority = update.priority {
      reminder.priority = priority.eventKitValue
    }
    if let listName = update.listName {
      reminder.calendar = try calendar(named: listName)
    }
    if let isCompleted = update.isCompleted {
      reminder.isCompleted = isCompleted
    }
    if update.tagsToAdd != nil || update.tagsToRemove != nil {
      let currentTitle = reminder.title ?? ""
      reminder.title = TagParsing.modifyTags(
        in: currentTitle,
        adding: update.tagsToAdd ?? [],
        removing: update.tagsToRemove ?? []
      )
    }
    if let newAlarms = update.alarms {
      if newAlarms.isEmpty {
        reminder.alarms = nil
      } else {
        reminder.alarms = newAlarms.map { alarm in
          switch alarm {
          case .relative(let seconds): return EKAlarm(relativeOffset: -seconds)
          case .absolute(let date): return EKAlarm(absoluteDate: date)
          }
        }
      }
    }
    if let urlUpdate = update.url {
      reminder.url = urlUpdate
    }
    if let flagged = update.isFlagged {
      writeIsFlagged(flagged, to: reminder)
    }
    if let recurrenceUpdate = update.recurrence {
      if let newRecurrence = recurrenceUpdate {
        let frequency: EKRecurrenceFrequency = switch newRecurrence {
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        }
        reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
        reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil))
      } else {
        reminder.recurrenceRules?.forEach { reminder.removeRecurrenceRule($0) }
      }
    }
    try eventStore.save(reminder, commit: true)

    return item(from: reminder)
  }

  public func completeReminders(ids: [String]) async throws -> [ReminderItem] {
    var updated: [ReminderItem] = []
    for id in ids {
      let reminder = try reminder(withID: id)
      reminder.isCompleted = true
      try eventStore.save(reminder, commit: true)
      updated.append(item(from: reminder))
    }
    return updated
  }

  public func deleteReminders(ids: [String]) async throws -> Int {
    var deleted = 0
    for id in ids {
      let reminder = try reminder(withID: id)
      try eventStore.remove(reminder, commit: true)
      deleted += 1
    }
    return deleted
  }

  private func requestFullAccess() async throws -> Bool {
    try await withCheckedThrowingContinuation { continuation in
      eventStore.requestFullAccessToReminders { granted, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }
        continuation.resume(returning: granted)
      }
    }
  }

  private func fetchReminders(in calendars: [EKCalendar]) async -> [ReminderItem] {
    struct ReminderData: Sendable {
      let id: String
      let title: String
      let displayTitle: String
      let tags: [String]
      let notes: String?
      let isCompleted: Bool
      let completionDate: Date?
      let priority: Int
      let dueDateComponents: DateComponents?
      let listID: String
      let listName: String
      let alarms: [ReminderAlarm]
      let url: URL?
      let isFlagged: Bool
      let recurrence: ReminderRecurrence?
    }

    let reminderData = await withCheckedContinuation { (continuation: CheckedContinuation<[ReminderData], Never>) in
      let predicate = eventStore.predicateForReminders(in: calendars)
      eventStore.fetchReminders(matching: predicate) { reminders in
        let data = (reminders ?? []).map { reminder in
          let rawTitle = reminder.title ?? ""
          return ReminderData(
            id: reminder.calendarItemIdentifier,
            title: rawTitle,
            displayTitle: TagParsing.stripTags(from: rawTitle),
            tags: TagParsing.extractTags(from: rawTitle),
            notes: reminder.notes,
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            priority: Int(reminder.priority),
            dueDateComponents: reminder.dueDateComponents,
            listID: reminder.calendar.calendarIdentifier,
            listName: reminder.calendar.title,
            alarms: (reminder.alarms ?? []).map { ekAlarm in
              if let absoluteDate = ekAlarm.absoluteDate {
                return .absolute(absoluteDate)
              } else {
                return .relative(abs(ekAlarm.relativeOffset))
              }
            },
            url: reminder.url,
            isFlagged: reminder.responds(to: Selector(("isFlagged"))) ? ((reminder.value(forKey: "isFlagged") as? Bool) ?? false) : false,
            recurrence: reminder.recurrenceRules?.first.flatMap { rule -> ReminderRecurrence? in
              switch rule.frequency {
              case .daily: return .daily
              case .weekly: return .weekly
              case .monthly: return .monthly
              case .yearly: return .yearly
              @unknown default: return nil
              }
            }
          )
        }
        continuation.resume(returning: data)
      }
    }

    return reminderData.map { data in
      ReminderItem(
        id: data.id,
        title: data.title,
        displayTitle: data.displayTitle,
        tags: data.tags,
        notes: data.notes,
        isCompleted: data.isCompleted,
        completionDate: data.completionDate,
        priority: ReminderPriority(eventKitValue: data.priority),
        dueDate: date(from: data.dueDateComponents),
        listID: data.listID,
        listName: data.listName,
        alarms: data.alarms,
        url: data.url,
        isFlagged: data.isFlagged,
        recurrence: data.recurrence
      )
    }
  }

  private func reminder(withID id: String) throws -> EKReminder {
    guard let item = eventStore.calendarItem(withIdentifier: id) as? EKReminder else {
      throw RemindCoreError.reminderNotFound(id)
    }
    return item
  }

  private func calendar(named name: String) throws -> EKCalendar {
    let calendars = eventStore.calendars(for: .reminder).filter { $0.title == name }
    guard let calendar = calendars.first else {
      throw RemindCoreError.listNotFound(name)
    }
    return calendar
  }

  private func calendarComponents(from date: Date) -> DateComponents {
    calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
  }

  private func date(from components: DateComponents?) -> Date? {
    guard let components else { return nil }
    return calendar.date(from: components)
  }

  /// Read isFlagged via KVC — uses getter selector as key since the property
  /// is not declared in Command Line Tools SDK headers.
  private func readIsFlagged(from reminder: EKReminder) -> Bool {
    guard reminder.responds(to: Selector(("isFlagged"))) else { return false }
    return (reminder.value(forKey: "isFlagged") as? Bool) ?? false
  }

  /// Write isFlagged via KVC — guarded by setter availability so the app
  /// doesn't crash on macOS versions where the internal property layout changed.
  private func writeIsFlagged(_ value: Bool, to reminder: EKReminder) {
    if reminder.responds(to: Selector(("setFlagged:"))) {
      reminder.setValue(value, forKey: "flagged")
    } else if reminder.responds(to: Selector(("setIsFlagged:"))) {
      reminder.setValue(value, forKey: "isFlagged")
    }
    // else: silently no-op — flagged not supported on this OS version
  }

  private func item(from reminder: EKReminder) -> ReminderItem {
    let rawTitle = reminder.title ?? ""
    let alarms: [ReminderAlarm] = (reminder.alarms ?? []).map { ekAlarm in
      if let absoluteDate = ekAlarm.absoluteDate {
        return .absolute(absoluteDate)
      } else {
        return .relative(abs(ekAlarm.relativeOffset))
      }
    }
    let recurrence: ReminderRecurrence? = reminder.recurrenceRules?.first.flatMap { rule in
      switch rule.frequency {
      case .daily: return .daily
      case .weekly: return .weekly
      case .monthly: return .monthly
      case .yearly: return .yearly
      @unknown default: return nil
      }
    }
    return ReminderItem(
      id: reminder.calendarItemIdentifier,
      title: rawTitle,
      displayTitle: TagParsing.stripTags(from: rawTitle),
      tags: TagParsing.extractTags(from: rawTitle),
      notes: reminder.notes,
      isCompleted: reminder.isCompleted,
      completionDate: reminder.completionDate,
      priority: ReminderPriority(eventKitValue: Int(reminder.priority)),
      dueDate: date(from: reminder.dueDateComponents),
      listID: reminder.calendar.calendarIdentifier,
      listName: reminder.calendar.title,
      alarms: alarms,
      url: reminder.url,
      isFlagged: readIsFlagged(from: reminder),
      recurrence: recurrence
    )
  }
}
