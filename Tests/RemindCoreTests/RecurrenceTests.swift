import Testing
@testable import RemindCore

@Suite("Recurrence")
struct RecurrenceTests {
  @Test("parses daily")
  func parseDaily() {
    #expect(ReminderRecurrence(rawValue: "daily") == .daily)
  }

  @Test("parses weekly")
  func parseWeekly() {
    #expect(ReminderRecurrence(rawValue: "weekly") == .weekly)
  }

  @Test("parses monthly")
  func parseMonthly() {
    #expect(ReminderRecurrence(rawValue: "monthly") == .monthly)
  }

  @Test("parses yearly")
  func parseYearly() {
    #expect(ReminderRecurrence(rawValue: "yearly") == .yearly)
  }

  @Test("rejects invalid input")
  func parseInvalid() {
    #expect(ReminderRecurrence(rawValue: "biweekly") == nil)
  }
}
