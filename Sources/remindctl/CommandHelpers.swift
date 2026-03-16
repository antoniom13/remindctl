import Foundation
import RemindCore

enum CommandHelpers {
  static func parsePriority(_ value: String) throws -> ReminderPriority {
    switch value.lowercased() {
    case "none":
      return .none
    case "low":
      return .low
    case "medium", "med":
      return .medium
    case "high":
      return .high
    default:
      throw RemindCoreError.operationFailed("Invalid priority: \"\(value)\" (use none|low|medium|high)")
    }
  }

  static func parseDueDate(_ value: String) throws -> Date {
    guard let date = DateParsing.parseUserDate(value) else {
      throw RemindCoreError.invalidDate(value)
    }
    return date
  }

  static func parseRecurrence(_ value: String) throws -> ReminderRecurrence {
    guard let recurrence = ReminderRecurrence(rawValue: value.lowercased()) else {
      throw RemindCoreError.operationFailed("Invalid recurrence: \(value). Use daily, weekly, monthly, or yearly")
    }
    return recurrence
  }

  static func parseTagOperations(_ tagArgs: [String]) -> (add: [String], remove: [String]) {
    var toAdd: [String] = []
    var toRemove: [String] = []
    for arg in tagArgs {
      if arg.hasPrefix("remove:") {
        let tag = String(arg.dropFirst(7))
        if !tag.isEmpty { toRemove.append(tag) }
      } else if arg.hasPrefix("add:") {
        let tag = String(arg.dropFirst(4))
        if !tag.isEmpty { toAdd.append(tag) }
      } else if !arg.isEmpty {
        toAdd.append(arg)
      }
    }
    return (toAdd, toRemove)
  }
}
