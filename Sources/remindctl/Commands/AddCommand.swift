import Commander
import Foundation
import RemindCore

enum AddCommand {
  static var spec: CommandSpec {
    CommandSpec(
      name: "add",
      abstract: "Add a reminder",
      discussion: "Provide a title as an argument or via --title.",
      signature: CommandSignatures.withRuntimeFlags(
        CommandSignature(
          arguments: [
            .make(label: "title", help: "Reminder title", isOptional: true)
          ],
          options: [
            .make(label: "title", names: [.long("title")], help: "Reminder title", parsing: .singleValue),
            .make(label: "list", names: [.short("l"), .long("list")], help: "List name", parsing: .singleValue),
            .make(label: "due", names: [.short("d"), .long("due")], help: "Due date", parsing: .singleValue),
            .make(label: "notes", names: [.short("n"), .long("notes")], help: "Notes", parsing: .singleValue),
            .make(
              label: "priority",
              names: [.short("p"), .long("priority")],
              help: "none|low|medium|high",
              parsing: .singleValue
            ),
            .make(label: "tag", names: [.long("tag")], help: "Add tag (repeatable)", parsing: .singleValue),
            .make(label: "alarm", names: [.long("alarm")], help: "Alarm (15m, 1h, 2d, or date/time)", parsing: .singleValue),
            .make(label: "url", names: [.long("url")], help: "Attach a URL", parsing: .singleValue),
            .make(label: "repeat", names: [.long("repeat")], help: "Repeat: daily, weekly, monthly, yearly", parsing: .singleValue),
          ],
          flags: [
            .make(label: "flagged", names: [.long("flagged")], help: "Flag the reminder"),
          ]
        )
      ),
      usageExamples: [
        "remindctl add \"Buy milk\"",
        "remindctl add --title \"Call mom\" --list Personal --due tomorrow",
        "remindctl add \"Review docs\" --priority high",
      ]
    ) { values, runtime in
      let titleOption = values.option("title")
      let titleArg = values.argument(0)
      if titleOption != nil && titleArg != nil {
        throw RemindCoreError.operationFailed("Provide title either as argument or via --title")
      }

      var title = titleOption ?? titleArg
      if title == nil {
        if runtime.noInput || !Console.isTTY {
          throw RemindCoreError.operationFailed("Missing title. Provide it as an argument or via --title.")
        }
        title = Console.readLine(prompt: "Title:")?.trimmingCharacters(in: .whitespacesAndNewlines)
        if title?.isEmpty == true { title = nil }
      }

      guard let title else {
        throw RemindCoreError.operationFailed("Missing title.")
      }

      let listName = values.option("list")
      let notes = values.option("notes")
      let dueValue = values.option("due")
      let priorityValue = values.option("priority")

      let dueDate = try dueValue.map(CommandHelpers.parseDueDate)
      let priority = try priorityValue.map(CommandHelpers.parsePriority) ?? .none

      let store = RemindersStore()
      try await store.requestAccess()

      let targetList: String?
      if let listName {
        targetList = listName
      } else {
        targetList = await store.defaultListName()
      }
      guard let targetList else {
        throw RemindCoreError.operationFailed("No default list found. Specify --list.")
      }

      let tagArgs = values.optionValues("tag")
      let alarmArgs = values.optionValues("alarm")
      let alarms = try alarmArgs.map { try AlarmParsing.parse($0) }

      if dueDate == nil && alarms.contains(where: { if case .relative = $0 { return true } else { return false } }) {
        Console.printError("Note: relative alarm set without a due date — alarm will activate when a due date is added.")
      }

      let url = values.option("url").flatMap { URL(string: $0) }
      let isFlagged = values.flag("flagged")

      let repeatValue = values.option("repeat")
      let recurrence = try repeatValue.map { try CommandHelpers.parseRecurrence($0) }

      let draft = ReminderDraft(title: title, notes: notes, dueDate: dueDate, priority: priority, tags: tagArgs, alarms: alarms, url: url, isFlagged: isFlagged, recurrence: recurrence)
      let reminder = try await store.createReminder(draft, listName: targetList)
      OutputRenderer.printReminder(reminder, format: runtime.outputFormat)
    }
  }
}
