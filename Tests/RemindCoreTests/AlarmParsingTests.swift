import Testing
@testable import RemindCore

@Suite("Alarm Parsing")
struct AlarmParsingTests {
  @Test("parses minutes")
  func parseMinutes() throws {
    let alarm = try AlarmParsing.parse("15m")
    #expect(alarm == .relative(900))
  }

  @Test("parses hours")
  func parseHours() throws {
    let alarm = try AlarmParsing.parse("1h")
    #expect(alarm == .relative(3600))
  }

  @Test("parses days")
  func parseDays() throws {
    let alarm = try AlarmParsing.parse("1d")
    #expect(alarm == .relative(86400))
  }

  @Test("parses absolute date")
  func parseAbsolute() throws {
    let alarm = try AlarmParsing.parse("2026-03-16 09:00")
    if case .absolute = alarm {
      // Success
    } else {
      Issue.record("Expected absolute alarm")
    }
  }

  @Test("parseAlarmArgs returns nil for empty array")
  func emptyArgs() throws {
    let result = try AlarmParsing.parseAlarmArgs([])
    #expect(result == nil)
  }

  @Test("parseAlarmArgs returns empty array for none")
  func noneArg() throws {
    let result = try AlarmParsing.parseAlarmArgs(["none"])
    #expect(result != nil)
    #expect(result! == [])
  }
}
