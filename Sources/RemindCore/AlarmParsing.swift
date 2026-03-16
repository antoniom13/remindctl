import Foundation

public enum AlarmParsing: Sendable {
  public static func parseDuration(_ value: String) throws -> TimeInterval {
    let pattern = /^(\d+)([mhd])$/
    guard let match = value.wholeMatch(of: pattern) else {
      throw RemindCoreError.operationFailed("Invalid alarm duration: \(value). Use format like 15m, 1h, 2d")
    }
    let amount = Double(match.output.1)!
    let unit = match.output.2
    switch unit {
    case "m": return amount * 60
    case "h": return amount * 3600
    case "d": return amount * 86400
    default: throw RemindCoreError.operationFailed("Unknown duration unit: \(unit)")
    }
  }

  public static func parse(_ value: String) throws -> ReminderAlarm {
    if value.wholeMatch(of: /^\d+[mhd]$/) != nil {
      let seconds = try parseDuration(value)
      return .relative(seconds)
    }
    if let date = DateParsing.parseUserDate(value) {
      return .absolute(date)
    }
    throw RemindCoreError.operationFailed("Invalid alarm: \(value). Use relative (15m, 1h, 2d) or a date/time string")
  }

  public static func parseAlarmArgs(_ args: [String]) throws -> [ReminderAlarm]? {
    guard !args.isEmpty else { return nil }
    if args.count == 1 && args[0].lowercased() == "none" {
      return []
    }
    return try args.map { try parse($0) }
  }
}
