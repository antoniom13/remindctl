import Commander
import Foundation
import RemindCore

enum ShowCommand {
  static var spec: CommandSpec {
    CommandSpec(
      name: "show",
      abstract: "Show reminders",
      discussion: "Filters: today, tomorrow, week, overdue, upcoming, completed, all, or a date string.",
      signature: CommandSignatures.withRuntimeFlags(
        CommandSignature(
          arguments: [
            .make(
              label: "filter",
              help: "today|tomorrow|week|overdue|upcoming|completed|all|<date>",
              isOptional: true
            )
          ],
          options: [
            .make(
              label: "list",
              names: [.short("l"), .long("list")],
              help: "Limit to a specific list",
              parsing: .singleValue
            ),
            .make(label: "tag", names: [.long("tag")], help: "Filter by tag", parsing: .singleValue),
            .make(label: "priority", names: [.long("priority")], help: "Filter by priority (high,medium,low)", parsing: .singleValue),
          ],
          flags: [
            .make(label: "flagged", names: [.long("flagged")], help: "Show only flagged"),
          ]
        )
      ),
      usageExamples: [
        "remindctl",
        "remindctl today",
        "remindctl show overdue",
        "remindctl show 2026-01-04",
        "remindctl show --list Work",
      ]
    ) { values, runtime in
      let listName = values.option("list")
      let filterToken = values.argument(0)

      let filter: ReminderFilter
      if let token = filterToken {
        guard let parsed = ReminderFiltering.parse(token) else {
          throw RemindCoreError.operationFailed("Unknown filter: \"\(token)\"")
        }
        filter = parsed
      } else {
        filter = .today
      }

      let store = RemindersStore()
      try await store.requestAccess()
      let reminders = try await store.reminders(in: listName)
      let tagFilter = values.option("tag")
      var filtered = ReminderFiltering.apply(reminders, filter: filter)
      if let tagFilter, !tagFilter.isEmpty {
        filtered = filtered.filter { $0.tags.contains(tagFilter) }
      }
      let priorityFilter = values.option("priority")
      if let priorityFilter, !priorityFilter.isEmpty {
        let priorities = priorityFilter.split(separator: ",").compactMap { val in
          try? CommandHelpers.parsePriority(String(val))
        }
        filtered = filtered.filter { priorities.contains($0.priority) }
      }
      if values.flag("flagged") {
        filtered = filtered.filter { $0.isFlagged }
      }
      OutputRenderer.printReminders(filtered, format: runtime.outputFormat)
    }
  }
}
