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

  static func parseTagOperations(_ tagArgs: [String]) -> (add: [String], remove: [String]) {
    var toAdd: [String] = []
    var toRemove: [String] = []
    for arg in tagArgs {
      if arg.hasPrefix("remove:") {
        toRemove.append(String(arg.dropFirst(7)))
      } else if arg.hasPrefix("add:") {
        toAdd.append(String(arg.dropFirst(4)))
      } else {
        toAdd.append(arg)
      }
    }
    return (toAdd, toRemove)
  }
}
