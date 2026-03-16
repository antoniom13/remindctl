import Foundation

public enum ReminderPriority: String, Codable, CaseIterable, Sendable {
  case none
  case low
  case medium
  case high

  public init(eventKitValue: Int) {
    switch eventKitValue {
    case 1...4:
      self = .high
    case 5:
      self = .medium
    case 6...9:
      self = .low
    default:
      self = .none
    }
  }

  public var eventKitValue: Int {
    switch self {
    case .none:
      return 0
    case .high:
      return 1
    case .medium:
      return 5
    case .low:
      return 9
    }
  }
}

public enum ReminderRecurrence: String, Codable, Sendable, Equatable, CaseIterable {
  case daily
  case weekly
  case monthly
  case yearly
}

public enum ReminderAlarm: Codable, Sendable, Equatable {
  case relative(TimeInterval)
  case absolute(Date)
}

public struct ReminderList: Identifiable, Codable, Sendable, Equatable {
  public let id: String
  public let title: String

  public init(id: String, title: String) {
    self.id = id
    self.title = title
  }
}

public struct ReminderItem: Identifiable, Codable, Sendable, Equatable {
  public let id: String
  public let title: String
  public let displayTitle: String
  public let tags: [String]
  public let notes: String?
  public let isCompleted: Bool
  public let completionDate: Date?
  public let priority: ReminderPriority
  public let dueDate: Date?
  public let listID: String
  public let listName: String
  public let alarms: [ReminderAlarm]
  public let url: URL?
  public let isFlagged: Bool
  public let recurrence: ReminderRecurrence?

  public init(
    id: String,
    title: String,
    displayTitle: String,
    tags: [String],
    notes: String?,
    isCompleted: Bool,
    completionDate: Date?,
    priority: ReminderPriority,
    dueDate: Date?,
    listID: String,
    listName: String,
    alarms: [ReminderAlarm] = [],
    url: URL? = nil,
    isFlagged: Bool = false,
    recurrence: ReminderRecurrence? = nil
  ) {
    self.id = id
    self.title = title
    self.displayTitle = displayTitle
    self.tags = tags
    self.notes = notes
    self.isCompleted = isCompleted
    self.completionDate = completionDate
    self.priority = priority
    self.dueDate = dueDate
    self.listID = listID
    self.listName = listName
    self.alarms = alarms
    self.url = url
    self.isFlagged = isFlagged
    self.recurrence = recurrence
  }
}

public struct ReminderDraft: Sendable {
  public let title: String
  public let notes: String?
  public let dueDate: Date?
  public let priority: ReminderPriority
  public let tags: [String]

  public let alarms: [ReminderAlarm]
  public let url: URL?
  public let isFlagged: Bool
  public let recurrence: ReminderRecurrence?

  public init(title: String, notes: String?, dueDate: Date?, priority: ReminderPriority, tags: [String] = [], alarms: [ReminderAlarm] = [], url: URL? = nil, isFlagged: Bool = false, recurrence: ReminderRecurrence? = nil) {
    self.title = title
    self.notes = notes
    self.dueDate = dueDate
    self.priority = priority
    self.tags = tags
    self.alarms = alarms
    self.url = url
    self.isFlagged = isFlagged
    self.recurrence = recurrence
  }
}

public struct ReminderUpdate: Sendable {
  public let title: String?
  public let notes: String?
  public let dueDate: Date??
  public let priority: ReminderPriority?
  public let listName: String?
  public let isCompleted: Bool?
  public let tagsToAdd: [String]?
  public let tagsToRemove: [String]?
  public let alarms: [ReminderAlarm]?
  public let url: URL??
  public let isFlagged: Bool?
  public let recurrence: ReminderRecurrence??

  public init(
    title: String? = nil,
    notes: String? = nil,
    dueDate: Date?? = nil,
    priority: ReminderPriority? = nil,
    listName: String? = nil,
    isCompleted: Bool? = nil,
    tagsToAdd: [String]? = nil,
    tagsToRemove: [String]? = nil,
    alarms: [ReminderAlarm]? = nil,
    url: URL?? = nil,
    isFlagged: Bool? = nil,
    recurrence: ReminderRecurrence?? = nil
  ) {
    self.title = title
    self.notes = notes
    self.dueDate = dueDate
    self.priority = priority
    self.listName = listName
    self.isCompleted = isCompleted
    self.tagsToAdd = tagsToAdd
    self.tagsToRemove = tagsToRemove
    self.alarms = alarms
    self.url = url
    self.isFlagged = isFlagged
    self.recurrence = recurrence
  }
}
