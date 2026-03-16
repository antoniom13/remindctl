# remindctl Extended Features Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add tags, alarms, recurrence, URL attachments, priority filtering, and flagged status to remindctl using public EventKit APIs.

**Architecture:** Each feature follows the same layering: Models.swift (data types) → EventKitStore.swift (EventKit mapping) → Command files (CLI flags) → OutputFormatting.swift (display). Features are independent and committed one at a time. TDD with Swift Testing framework.

**Tech Stack:** Swift 6.2+, EventKit framework, Commander CLI library, Swift Testing

**Spec:** `docs/superpowers/specs/2026-03-15-remindctl-extended-features-design.md`

---

## Commander API Reference

This project uses the `Commander` library (steipete/Commander v0.2.0+), NOT Apple's ArgumentParser. All CLI option/flag definitions must use this pattern:

**Options** (named values):
```swift
// In the options array of CommandSignature:
.make(label: "myopt", names: [.long("my-opt")], help: "Description", parsing: .singleValue)

// Retrieved in handler via:
let value = values.option("myopt")           // -> String?
let allValues = values.optionValues("myopt") // -> [String] (for repeated --myopt a --myopt b)
```

**Flags** (boolean switches):
```swift
// In the flags array of CommandSignature:
.make(label: "myFlag", names: [.long("my-flag")], help: "Description")

// Retrieved in handler via:
let flag = values.flag("myFlag")  // -> Bool
```

## ReminderItem Construction Sites in EventKitStore.swift

There are exactly **5** locations that construct `ReminderItem(...)`:
1. `createReminder` (line 107)
2. `updateReminder` (line 148)
3. `completeReminders` (line 167)
4. `fetchReminders` mapping (line 239)
5. `item(from:)` helper (line 278) — currently unused

**Prerequisite refactoring (Task 1):** Consolidate sites 1-3 to call `item(from:)`, reducing future maintenance from 5 sites to 2 (the helper + the `fetchReminders` `ReminderData` path).

---

## Chunk 1: Setup + Refactoring + Tags

### Task 0: Create Feature Branch

**Files:** None

- [ ] **Step 1: Create and switch to feature branch**

```bash
cd "/Users/aimonkey/Library/Mobile Documents/com~apple~CloudDocs/SEI Tech and AI Role Collateral/marvin-dev/remindctl"
git checkout -b feature/extended-reminders
```

---

### Task 1: Consolidate ReminderItem Construction

**Files:**
- Modify: `Sources/RemindCore/EventKitStore.swift`

The existing code builds `ReminderItem(...)` inline in `createReminder`, `updateReminder`, and `completeReminders` instead of calling the existing `item(from:)` helper. This refactoring reduces future field additions from 5-site changes to 2.

- [ ] **Step 1: Replace inline construction in createReminder (line 107-117)**

Replace:
```swift
    return ReminderItem(
      id: reminder.calendarItemIdentifier,
      title: reminder.title ?? "",
      notes: reminder.notes,
      isCompleted: reminder.isCompleted,
      completionDate: reminder.completionDate,
      priority: ReminderPriority(eventKitValue: Int(reminder.priority)),
      dueDate: date(from: reminder.dueDateComponents),
      listID: reminder.calendar.calendarIdentifier,
      listName: reminder.calendar.title
    )
```

With:
```swift
    return item(from: reminder)
```

- [ ] **Step 2: Replace inline construction in updateReminder (line 148-158)**

Replace the same pattern with `return item(from: reminder)`.

- [ ] **Step 3: Replace inline construction in completeReminders (line 167-179)**

Replace:
```swift
      updated.append(
        ReminderItem(
          id: reminder.calendarItemIdentifier,
          ...
        )
      )
```

With:
```swift
      updated.append(item(from: reminder))
```

- [ ] **Step 4: Verify build and tests**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

Expected: all tests pass — pure refactoring, no behavior change.

- [ ] **Step 5: Commit refactoring**

```bash
git add Sources/RemindCore/EventKitStore.swift
git commit -m "refactor: consolidate ReminderItem construction to item(from:) helper

Reduces future maintenance when adding new fields to ReminderItem"
```

---

### Task 2: Tag Parsing Utility — Tests

**Files:**
- Create: `Tests/RemindCoreTests/TagParsingTests.swift`

- [ ] **Step 1: Write failing tests for tag extraction**

```swift
import Testing
@testable import RemindCore

@Suite("Tag Parsing")
struct TagParsingTests {
  @Test("extracts hashtags from title")
  func extractTags() {
    let tags = TagParsing.extractTags(from: "Buy groceries #errands #urgent")
    #expect(tags == ["errands", "urgent"])
  }

  @Test("returns empty array when no tags")
  func noTags() {
    let tags = TagParsing.extractTags(from: "Buy groceries")
    #expect(tags == [])
  }

  @Test("strips tags from title")
  func stripTags() {
    let title = TagParsing.stripTags(from: "Buy groceries #errands #urgent")
    #expect(title == "Buy groceries")
  }

  @Test("does not match hashtags inside URLs")
  func urlSafety() {
    let tags = TagParsing.extractTags(from: "Check https://example.com#section")
    #expect(tags == [])
  }

  @Test("matches tag at start of string")
  func tagAtStart() {
    let tags = TagParsing.extractTags(from: "#urgent Buy groceries")
    #expect(tags == ["urgent"])
  }

  @Test("appends tags to title")
  func appendTags() {
    let title = TagParsing.applyTags(to: "Buy groceries", tags: ["errands", "urgent"])
    #expect(title == "Buy groceries #errands #urgent")
  }

  @Test("adds and removes tags from existing title")
  func modifyTags() {
    let title = TagParsing.modifyTags(
      in: "Buy groceries #errands #urgent",
      adding: ["weekly"],
      removing: ["urgent"]
    )
    #expect(title == "Buy groceries #errands #weekly")
  }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter TagParsingTests 2>&1 | head -30
```

Expected: compilation error — `TagParsing` does not exist.

---

### Task 3: Tag Parsing Utility — Implementation

**Files:**
- Create: `Sources/RemindCore/TagParsing.swift`

- [ ] **Step 1: Implement TagParsing**

```swift
import Foundation

public enum TagParsing: Sendable {
  /// Regex: match `#word` preceded by start-of-string or whitespace.
  /// Prevents matching URL fragments like `https://example.com#section`.
  private static let tagPattern = /(?:^|\s)#(\w+)/

  /// Extract all hashtag values from a title string.
  public static func extractTags(from title: String) -> [String] {
    title.matches(of: tagPattern).map { String($0.output.1) }
  }

  /// Return the title with all hashtags removed and trailing whitespace trimmed.
  public static func stripTags(from title: String) -> String {
    var result = title
    for match in title.matches(of: tagPattern).reversed() {
      result.removeSubrange(match.range)
    }
    return result.trimmingCharacters(in: .whitespaces)
  }

  /// Append tags to a title string.
  public static func applyTags(to title: String, tags: [String]) -> String {
    guard !tags.isEmpty else { return title }
    let tagSuffix = tags.map { "#\($0)" }.joined(separator: " ")
    return "\(title) \(tagSuffix)"
  }

  /// Modify tags in an existing title: add new ones, remove specified ones.
  public static func modifyTags(
    in title: String,
    adding tagsToAdd: [String],
    removing tagsToRemove: [String]
  ) -> String {
    var existingTags = extractTags(from: title)
    let cleanTitle = stripTags(from: title)

    existingTags.removeAll { tagsToRemove.contains($0) }

    for tag in tagsToAdd where !existingTags.contains(tag) {
      existingTags.append(tag)
    }

    return applyTags(to: cleanTitle, tags: existingTags)
  }
}
```

- [ ] **Step 2: Run tests to verify they pass**

```bash
swift test --filter TagParsingTests 2>&1
```

Expected: all 7 tests pass.

---

### Task 4: Add Tags to Models

**Files:**
- Modify: `Sources/RemindCore/Models.swift`

- [ ] **Step 1: Add tags and displayTitle to ReminderItem**

Add two new stored properties after `title`:

```swift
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
    listName: String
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
  }
}
```

- [ ] **Step 2: Add tags to ReminderDraft**

```swift
public struct ReminderDraft: Sendable {
  public let title: String
  public let notes: String?
  public let dueDate: Date?
  public let priority: ReminderPriority
  public let tags: [String]

  public init(title: String, notes: String?, dueDate: Date?, priority: ReminderPriority, tags: [String] = []) {
    self.title = title
    self.notes = notes
    self.dueDate = dueDate
    self.priority = priority
    self.tags = tags
  }
}
```

- [ ] **Step 3: Add tag operations to ReminderUpdate**

Add `tagsToAdd` and `tagsToRemove` fields:

```swift
public struct ReminderUpdate: Sendable {
  public let title: String?
  public let notes: String?
  public let dueDate: Date??
  public let priority: ReminderPriority?
  public let listName: String?
  public let isCompleted: Bool?
  public let tagsToAdd: [String]?
  public let tagsToRemove: [String]?

  public init(
    title: String? = nil,
    notes: String? = nil,
    dueDate: Date?? = nil,
    priority: ReminderPriority? = nil,
    listName: String? = nil,
    isCompleted: Bool? = nil,
    tagsToAdd: [String]? = nil,
    tagsToRemove: [String]? = nil
  ) {
    self.title = title
    self.notes = notes
    self.dueDate = dueDate
    self.priority = priority
    self.listName = listName
    self.isCompleted = isCompleted
    self.tagsToAdd = tagsToAdd
    self.tagsToRemove = tagsToRemove
  }
}
```

---

### Task 5: Update EventKitStore for Tags

**Files:**
- Modify: `Sources/RemindCore/EventKitStore.swift`

- [ ] **Step 1: Update `item(from:)` helper to extract tags**

Update the private `item(from:)` method at line 278:

```swift
  private func item(from reminder: EKReminder) -> ReminderItem {
    let rawTitle = reminder.title ?? ""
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
      listName: reminder.calendar.title
    )
  }
```

- [ ] **Step 2: Update createReminder to append tags to title**

In `createReminder`, before setting `reminder.title` (line 99):

```swift
    let fullTitle = TagParsing.applyTags(to: draft.title, tags: draft.tags)
    reminder.title = fullTitle
```

Replace the existing `reminder.title = draft.title` line.

- [ ] **Step 3: Update updateReminder to handle tag modifications**

In `updateReminder`, add after the existing field updates (before `try eventStore.save`):

```swift
    if update.tagsToAdd != nil || update.tagsToRemove != nil {
      let currentTitle = reminder.title ?? ""
      reminder.title = TagParsing.modifyTags(
        in: currentTitle,
        adding: update.tagsToAdd ?? [],
        removing: update.tagsToRemove ?? []
      )
    }
```

- [ ] **Step 4: Update `ReminderData` struct and `fetchReminders` mapping**

In the `ReminderData` struct (line 207), add:
```swift
      let displayTitle: String
      let tags: [String]
```

In the `fetchReminders` closure where `ReminderData` is constructed (line 222), compute tags **inside** the callback (before crossing the Sendable boundary):
```swift
          let rawTitle = reminder.title ?? ""
          ReminderData(
            id: reminder.calendarItemIdentifier,
            title: rawTitle,
            displayTitle: TagParsing.stripTags(from: rawTitle),
            tags: TagParsing.extractTags(from: rawTitle),
            ...
          )
```

In the mapping from `ReminderData` to `ReminderItem` (line 239), pass through:
```swift
        displayTitle: data.displayTitle,
        tags: data.tags,
```

- [ ] **Step 5: Verify compilation**

```bash
swift build 2>&1 | tail -20
```

Expected: compilation errors in test files (fixtures need updating).

---

### Task 6: Fix Existing Test Fixtures

**Files:**
- Modify: `Tests/RemindCoreTests/ReminderFilteringTests.swift`
- Modify: `Tests/RemindCoreTests/IDResolverTests.swift`

- [ ] **Step 1: Update ReminderItem fixtures in all test files**

Every `ReminderItem(...)` call needs `displayTitle:` and `tags:` after `title:`. There are:
- 5 fixtures in `ReminderFilteringTests.swift`
- 2 fixtures in `IDResolverTests.swift`

For each, add after the `title:` parameter:
```swift
      displayTitle: "the same title value",
      tags: [],
```

- [ ] **Step 2: Run all tests**

```bash
swift test 2>&1
```

Expected: all tests pass.

---

### Task 7: Add Tag Support to CLI Commands

**Files:**
- Modify: `Sources/remindctl/Commands/AddCommand.swift`
- Modify: `Sources/remindctl/Commands/EditCommand.swift`
- Modify: `Sources/remindctl/Commands/ShowCommand.swift`
- Modify: `Sources/remindctl/CommandHelpers.swift`

- [ ] **Step 1: Add --tag option to AddCommand**

In `AddCommand.swift`, add to the `options` array:
```swift
            .make(label: "tag", names: [.long("tag")], help: "Add tag (repeatable)", parsing: .singleValue),
```

In the handler, retrieve tags and pass to draft:
```swift
      let tagArgs = values.optionValues("tag")

      let draft = ReminderDraft(title: title, notes: notes, dueDate: dueDate, priority: priority, tags: tagArgs)
```

- [ ] **Step 2: Add parseTagOperations to CommandHelpers**

In `CommandHelpers.swift`, add:
```swift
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
```

- [ ] **Step 3: Add --tag option to EditCommand**

In `EditCommand.swift`, add to the `options` array:
```swift
            .make(label: "tag", names: [.long("tag")], help: "Tag operation (add:x, remove:x, or x)", parsing: .singleValue),
```

In the handler, parse tag operations:
```swift
      let tagArgs = values.optionValues("tag")
      let tagOps = tagArgs.isEmpty ? nil : CommandHelpers.parseTagOperations(tagArgs)
```

Update the "no changes specified" guard (line 81) to include tags:
```swift
      if title == nil && listName == nil && notes == nil && dueUpdate == nil && priority == nil && isCompleted == nil && tagOps == nil {
```

Pass to ReminderUpdate:
```swift
      let update = ReminderUpdate(
        title: title,
        notes: notes,
        dueDate: dueUpdate,
        priority: priority,
        listName: listName,
        isCompleted: isCompleted,
        tagsToAdd: tagOps?.add,
        tagsToRemove: tagOps?.remove
      )
```

- [ ] **Step 4: Add --tag filter to ShowCommand**

In `ShowCommand.swift`, add to the `options` array:
```swift
            .make(label: "tag", names: [.long("tag")], help: "Filter by tag", parsing: .singleValue),
```

In the handler, add post-filter after line 54:
```swift
      let tagFilter = values.option("tag")
      var filtered = ReminderFiltering.apply(reminders, filter: filter)
      if let tagFilter, !tagFilter.isEmpty {
        filtered = filtered.filter { $0.tags.contains(tagFilter) }
      }
      OutputRenderer.printReminders(filtered, format: runtime.outputFormat)
```

(Replace the existing `let filtered = ...` and `OutputRenderer.printReminders(filtered, ...)` lines.)

---

### Task 8: Update Output Formatting for Tags

**Files:**
- Modify: `Sources/remindctl/OutputFormatting.swift`

- [ ] **Step 1: Update standard output to show tags**

In `printRemindersStandard` (line 97-102), update the format line:
```swift
      let tagStr = reminder.tags.isEmpty ? "" : " [\(reminder.tags.map { "#\($0)" }.joined(separator: " "))]"
      Swift.print("[\(index + 1)] [\(status)] \(reminder.displayTitle)\(tagStr) [\(reminder.listName)] — \(due)\(priority)")
```

- [ ] **Step 2: Update printReminder (single reminder output)**

In `printReminder` (line 50-61), update the standard case:
```swift
      let tagStr = reminder.tags.isEmpty ? "" : " [\(reminder.tags.map { "#\($0)" }.joined(separator: " "))]"
      Swift.print("✓ \(reminder.displayTitle)\(tagStr) [\(reminder.listName)] — \(due)")
```

- [ ] **Step 3: Update plain output to include tags**

In `plainLine` (line 112-122), add tags column:
```swift
      reminder.tags.joined(separator: ","),
```

Add this line to the array after `reminder.title`.

- [ ] **Step 4: Verify build and tests**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 5: Commit tags feature**

```bash
git add -A
git commit -m "feat: add hashtag-based tag support

- Tags via #hashtags in title field (recognized by Apple Reminders app)
- --tag flag on add/edit/show commands
- Tag extraction with URL-safe regex
- Tags displayed separately from title in output"
```

---

## Chunk 2: Alarms

### Task 9: Alarm Model and Parsing — Tests

**Files:**
- Create: `Tests/RemindCoreTests/AlarmParsingTests.swift`

- [ ] **Step 1: Write failing tests for alarm duration parsing**

```swift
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
      // Success — parsed as absolute
    } else {
      Issue.record("Expected absolute alarm")
    }
  }

  @Test("parseAlarmArgs returns nil for empty array")
  func emptyArgs() {
    let result = AlarmParsing.parseAlarmArgs([])
    #expect(result == nil)
  }

  @Test("parseAlarmArgs returns empty array for none")
  func noneArg() {
    let result = AlarmParsing.parseAlarmArgs(["none"])
    #expect(result != nil)
    #expect(result! == [])
  }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
swift test --filter AlarmParsingTests 2>&1 | head -20
```

Expected: compilation error.

---

### Task 10: Alarm Model and Parsing — Implementation

**Files:**
- Modify: `Sources/RemindCore/Models.swift`
- Create: `Sources/RemindCore/AlarmParsing.swift`

- [ ] **Step 1: Add ReminderAlarm enum to Models.swift**

```swift
public enum ReminderAlarm: Codable, Sendable, Equatable {
  case relative(TimeInterval)  // seconds before due date
  case absolute(Date)          // specific date/time
}
```

- [ ] **Step 2: Add alarms to ReminderItem, ReminderDraft, ReminderUpdate**

Add `alarms: [ReminderAlarm]` to `ReminderItem` (stored property + init parameter).

Add `alarms: [ReminderAlarm]` to `ReminderDraft` with default `[]` in init.

Add `alarms: [ReminderAlarm]?` to `ReminderUpdate` with default `nil` in init.
Semantics: `nil` = no change, `[]` = clear all alarms, `[alarm1, ...]` = replace.

- [ ] **Step 3: Create AlarmParsing.swift**

```swift
import Foundation

public enum AlarmParsing: Sendable {
  /// Parse a relative duration string (15m, 1h, 2d) into seconds.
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

  /// Parse an alarm string. Could be relative (15m) or absolute (date string).
  public static func parse(_ value: String) throws -> ReminderAlarm {
    // Try relative first (digits + suffix)
    if value.wholeMatch(of: /^\d+[mhd]$/) != nil {
      let seconds = try parseDuration(value)
      return .relative(seconds)
    }
    // Try absolute date
    if let date = DateParsing.parseUserDate(value) {
      return .absolute(date)
    }
    throw RemindCoreError.operationFailed("Invalid alarm: \(value). Use relative (15m, 1h, 2d) or a date/time string")
  }

  /// Parse an array of alarm CLI arguments.
  /// Returns nil if no alarm args provided (no change).
  /// Returns empty array for ["none"] (clear all).
  /// Returns parsed alarms otherwise.
  public static func parseAlarmArgs(_ args: [String]) -> [ReminderAlarm]? {
    guard !args.isEmpty else { return nil }
    if args.count == 1 && args[0].lowercased() == "none" {
      return []  // clear all alarms
    }
    return args.compactMap { try? parse($0) }
  }
}
```

- [ ] **Step 4: Run alarm tests**

```bash
swift test --filter AlarmParsingTests 2>&1
```

Expected: all tests pass.

---

### Task 11: Wire Alarms into EventKitStore

**Files:**
- Modify: `Sources/RemindCore/EventKitStore.swift`

- [ ] **Step 1: Update `item(from:)` to read alarms from EKReminder**

In the `item(from:)` helper, add alarm extraction:
```swift
    let alarms: [ReminderAlarm] = (reminder.alarms ?? []).map { ekAlarm in
      if let absoluteDate = ekAlarm.absoluteDate {
        return .absolute(absoluteDate)
      } else {
        return .relative(abs(ekAlarm.relativeOffset))
      }
    }
```

Add `alarms: alarms` to the `ReminderItem` init call.

- [ ] **Step 2: Update createReminder to set alarms**

After setting other properties, before `try eventStore.save`:
```swift
    if !draft.alarms.isEmpty {
      reminder.alarms = draft.alarms.map { alarm in
        switch alarm {
        case .relative(let seconds):
          return EKAlarm(relativeOffset: -seconds)
        case .absolute(let date):
          return EKAlarm(absoluteDate: date)
        }
      }
    }
```

- [ ] **Step 3: Update updateReminder to handle alarm changes**

After existing field updates, before `try eventStore.save`:
```swift
    if let newAlarms = update.alarms {
      if newAlarms.isEmpty {
        reminder.alarms = nil  // clear all
      } else {
        reminder.alarms = newAlarms.map { alarm in
          switch alarm {
          case .relative(let seconds):
            return EKAlarm(relativeOffset: -seconds)
          case .absolute(let date):
            return EKAlarm(absoluteDate: date)
          }
        }
      }
    }
```

- [ ] **Step 4: Update ReminderData in fetchReminders**

Add to `ReminderData` struct:
```swift
      let alarms: [ReminderAlarm]
```

In the closure where `ReminderData` is constructed, convert EKAlarms to ReminderAlarms **inside** the callback (they must be converted before crossing the Sendable boundary):
```swift
            alarms: (reminder.alarms ?? []).map { ekAlarm in
              if let absoluteDate = ekAlarm.absoluteDate {
                return .absolute(absoluteDate)
              } else {
                return .relative(abs(ekAlarm.relativeOffset))
              }
            },
```

In the mapping from `ReminderData` to `ReminderItem`:
```swift
        alarms: data.alarms,
```

- [ ] **Step 5: Update test fixtures**

Add `alarms: []` to all `ReminderItem(...)` calls in test files (7 in RemindCoreTests).

- [ ] **Step 6: Build and test**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

---

### Task 12: Wire Alarms into CLI Commands

**Files:**
- Modify: `Sources/remindctl/Commands/AddCommand.swift`
- Modify: `Sources/remindctl/Commands/EditCommand.swift`
- Modify: `Sources/remindctl/OutputFormatting.swift`

- [ ] **Step 1: Add --alarm option to AddCommand**

Add to the `options` array:
```swift
            .make(label: "alarm", names: [.long("alarm")], help: "Alarm (15m, 1h, 2d, or date/time)", parsing: .singleValue),
```

In the handler:
```swift
      let alarmArgs = values.optionValues("alarm")
      let alarms = try alarmArgs.map { try AlarmParsing.parse($0) }

      // Warn if relative alarm without due date
      if alarms.contains(where: { if case .relative = $0 { return true } else { return false } }) && dueDate == nil {
        Console.printStderr("Note: relative alarm set without a due date — alarm will activate when a due date is added.")
      }

      let draft = ReminderDraft(title: title, notes: notes, dueDate: dueDate, priority: priority, tags: tagArgs, alarms: alarms)
```

Note: Check if `Console` has a `printStderr` or `warn` method. If not, use `FileHandle.standardError.write(...)` or just skip the warning.

- [ ] **Step 2: Add --alarm option to EditCommand**

Add to the `options` array:
```swift
            .make(label: "alarm", names: [.long("alarm")], help: "Set alarm (use 'none' to clear)", parsing: .singleValue),
```

In the handler:
```swift
      let alarmArgs = values.optionValues("alarm")
      let alarmsUpdate = AlarmParsing.parseAlarmArgs(alarmArgs)
```

Update the "no changes specified" guard to include `alarmsUpdate`:
```swift
      if title == nil && ... && tagOps == nil && alarmsUpdate == nil {
```

Pass to ReminderUpdate:
```swift
        alarms: alarmsUpdate
```

- [ ] **Step 3: Update OutputFormatting for alarms**

Add a helper method to `OutputRenderer`:
```swift
  private static func formatAlarm(_ alarm: ReminderAlarm) -> String {
    switch alarm {
    case .relative(let seconds):
      if seconds >= 86400 { return "\(Int(seconds / 86400))d before" }
      if seconds >= 3600 { return "\(Int(seconds / 3600))h before" }
      return "\(Int(seconds / 60))m before"
    case .absolute(let date):
      return DateParsing.formatDisplay(date)
    }
  }
```

In `printRemindersStandard`, append alarm info after priority:
```swift
      let alarmStr = reminder.alarms.isEmpty ? "" : " [\(reminder.alarms.map { formatAlarm($0) }.joined(separator: ", "))]"
```

Add `\(alarmStr)` at the end of the format string.

In `plainLine`, add alarms column.

- [ ] **Step 4: Build and test**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 5: Commit alarms feature**

```bash
git add -A
git commit -m "feat: add alarm support (time-relative and absolute)

- --alarm flag on add/edit (15m, 1h, 2d, or date/time)
- Multiple alarms via repeated --alarm flags
- --alarm none to clear all alarms
- Warning when relative alarm set without due date"
```

---

## Chunk 3: Priority Filtering + URL + Flagged

### Task 13: Priority Filtering

**Files:**
- Modify: `Sources/remindctl/Commands/ShowCommand.swift`

- [ ] **Step 1: Add --priority option to ShowCommand**

Add to the `options` array:
```swift
            .make(label: "priority", names: [.long("priority")], help: "Filter by priority (high,medium,low)", parsing: .singleValue),
```

- [ ] **Step 2: Add post-filter logic**

In the handler, after `var filtered = ...`:
```swift
      let priorityFilter = values.option("priority")
      if let priorityFilter, !priorityFilter.isEmpty {
        let priorities = priorityFilter.split(separator: ",").compactMap { val in
          try? CommandHelpers.parsePriority(String(val))
        }
        filtered = filtered.filter { priorities.contains($0.priority) }
      }
```

- [ ] **Step 3: Build and test**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat: add --priority filter to show command

Supports comma-separated values: --priority high,medium"
```

---

### Task 14: URL Attachments

**Files:**
- Modify: `Sources/RemindCore/Models.swift`
- Modify: `Sources/RemindCore/EventKitStore.swift`
- Modify: `Sources/remindctl/Commands/AddCommand.swift`
- Modify: `Sources/remindctl/Commands/EditCommand.swift`
- Modify: `Sources/remindctl/OutputFormatting.swift`

- [ ] **Step 1: Add url to all three model structs**

`ReminderItem`: add `public let url: URL?` (stored property + init param)
`ReminderDraft`: add `public let url: URL?` with default `nil` in init
`ReminderUpdate`: add `public let url: URL??` with default `nil` in init

- [ ] **Step 2: Update EventKitStore**

In `item(from:)`, add:
```swift
      url: reminder.url,
```

In `createReminder`, add before save:
```swift
    reminder.url = draft.url
```

In `updateReminder`, add:
```swift
    if let urlUpdate = update.url {
      reminder.url = urlUpdate
    }
```

Update `ReminderData` to include `url: URL?` and thread it through `fetchReminders`.

- [ ] **Step 3: Add --url to AddCommand**

Add to options:
```swift
            .make(label: "url", names: [.long("url")], help: "Attach a URL", parsing: .singleValue),
```

In handler:
```swift
      let urlString = values.option("url")
      let url = urlString.flatMap { URL(string: $0) }

      let draft = ReminderDraft(..., url: url)
```

- [ ] **Step 4: Add --url to EditCommand**

Add to options:
```swift
            .make(label: "url", names: [.long("url")], help: "Set URL (use 'none' to clear)", parsing: .singleValue),
```

In handler:
```swift
      var urlUpdate: URL??
      if let urlString = values.option("url") {
        if urlString.lowercased() == "none" {
          urlUpdate = .some(nil)
        } else {
          urlUpdate = .some(URL(string: urlString))
        }
      }
```

Include `urlUpdate` in "no changes specified" guard and pass to `ReminderUpdate`.

- [ ] **Step 5: Update OutputFormatting**

In `printRemindersStandard`, after the main line, add:
```swift
      if let url = reminder.url {
        Swift.print("     \(url.absoluteString)")
      }
```

In `printReminder` standard case, similarly show URL on second line.

In `plainLine`, add URL column:
```swift
      reminder.url?.absoluteString ?? "",
```

- [ ] **Step 6: Update test fixtures, build, test**

Add `url: nil` to all `ReminderItem(...)` calls in tests.

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat: add URL attachment support

- --url flag on add/edit commands
- --url none to clear
- URLs displayed below reminder in standard output"
```

---

### Task 15: Flagged Status

**Files:**
- Modify: `Sources/RemindCore/Models.swift`
- Modify: `Sources/RemindCore/EventKitStore.swift`
- Modify: `Sources/remindctl/Commands/AddCommand.swift`
- Modify: `Sources/remindctl/Commands/EditCommand.swift`
- Modify: `Sources/remindctl/Commands/ShowCommand.swift`
- Modify: `Sources/remindctl/OutputFormatting.swift`

- [ ] **Step 1: Add isFlagged to all three model structs**

`ReminderItem`: add `public let isFlagged: Bool` (stored property + init param)
`ReminderDraft`: add `public let isFlagged: Bool` with default `false` in init
`ReminderUpdate`: add `public let isFlagged: Bool?` with default `nil` in init

- [ ] **Step 2: Update EventKitStore**

In `item(from:)`, add:
```swift
      isFlagged: reminder.isFlagged,
```

In `createReminder`:
```swift
    reminder.isFlagged = draft.isFlagged
```

In `updateReminder`:
```swift
    if let flagged = update.isFlagged {
      reminder.isFlagged = flagged
    }
```

Update `ReminderData` with `isFlagged: Bool` and thread through `fetchReminders`.

- [ ] **Step 3: Add --flagged to AddCommand**

Add to `flags` array (add a `flags:` array if the command doesn't have one):
```swift
          flags: [
            .make(label: "flagged", names: [.long("flagged")], help: "Flag the reminder"),
          ]
```

In handler:
```swift
      let isFlagged = values.flag("flagged")
      let draft = ReminderDraft(..., isFlagged: isFlagged)
```

- [ ] **Step 4: Add --flagged/--unflagged to EditCommand**

Add to existing `flags` array:
```swift
            .make(label: "flagged", names: [.long("flagged")], help: "Flag the reminder"),
            .make(label: "unflagged", names: [.long("unflagged")], help: "Unflag the reminder"),
```

In handler:
```swift
      let flaggedFlag = values.flag("flagged")
      let unflaggedFlag = values.flag("unflagged")
      if flaggedFlag && unflaggedFlag {
        throw RemindCoreError.operationFailed("Use either --flagged or --unflagged, not both")
      }
      let isFlagged: Bool? = flaggedFlag ? true : (unflaggedFlag ? false : nil)
```

Include in "no changes specified" guard and pass to `ReminderUpdate`.

- [ ] **Step 5: Add --flagged post-filter to ShowCommand**

Add to `flags` array (add one if it doesn't exist):
```swift
          flags: [
            .make(label: "flagged", names: [.long("flagged")], help: "Show only flagged"),
          ]
```

In handler:
```swift
      if values.flag("flagged") {
        filtered = filtered.filter { $0.isFlagged }
      }
```

- [ ] **Step 6: Update OutputFormatting**

In `printRemindersStandard`, add flag indicator before title:
```swift
      let flagStr = reminder.isFlagged ? "[F] " : ""
      Swift.print("[\(index + 1)] [\(status)] \(flagStr)\(reminder.displayTitle)...")
```

- [ ] **Step 7: Update test fixtures, build, test**

Add `isFlagged: false` to all `ReminderItem(...)` calls in tests.

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat: add flagged status support

- --flagged on add to flag new reminders
- --flagged/--unflagged on edit to toggle
- --flagged on show to filter flagged only
- [F] indicator in standard output"
```

---

## Chunk 4: Recurrence + README

### Task 16: Recurrence Rules

**Files:**
- Modify: `Sources/RemindCore/Models.swift`
- Modify: `Sources/RemindCore/EventKitStore.swift`
- Modify: `Sources/remindctl/Commands/AddCommand.swift`
- Modify: `Sources/remindctl/Commands/EditCommand.swift`
- Modify: `Sources/remindctl/CommandHelpers.swift`
- Modify: `Sources/remindctl/OutputFormatting.swift`
- Create: `Tests/remindctlTests/RecurrenceTests.swift`

- [ ] **Step 1: Write recurrence parsing test**

**Important:** `CommandHelpers` is in the `remindctl` target, not `RemindCore`. The test must be in `Tests/remindctlTests/`:

```swift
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
```

Note: Since `ReminderRecurrence` is a `RawRepresentable` enum in `RemindCore`, we can test it directly without going through `CommandHelpers`. This avoids the cross-target import issue.

- [ ] **Step 2: Add ReminderRecurrence enum to Models.swift**

```swift
public enum ReminderRecurrence: String, Codable, Sendable, Equatable, CaseIterable {
  case daily
  case weekly
  case monthly
  case yearly
}
```

- [ ] **Step 3: Add recurrence to ReminderItem, ReminderDraft, ReminderUpdate**

`ReminderItem`: add `public let recurrence: ReminderRecurrence?` (stored + init param)
`ReminderDraft`: add `public let recurrence: ReminderRecurrence?` with default `nil`
`ReminderUpdate`: add `public let recurrence: ReminderRecurrence??` with default `nil`

- [ ] **Step 4: Add parseRecurrence to CommandHelpers**

```swift
  static func parseRecurrence(_ value: String) throws -> ReminderRecurrence {
    guard let recurrence = ReminderRecurrence(rawValue: value.lowercased()) else {
      throw RemindCoreError.operationFailed("Invalid recurrence: \(value). Use daily, weekly, monthly, or yearly")
    }
    return recurrence
  }
```

- [ ] **Step 5: Update EventKitStore**

In `item(from:)`, add recurrence extraction:
```swift
    let recurrence: ReminderRecurrence? = reminder.recurrenceRules?.first.flatMap { rule in
      switch rule.frequency {
      case .daily: return .daily
      case .weekly: return .weekly
      case .monthly: return .monthly
      case .yearly: return .yearly
      @unknown default: return nil
      }
    }
```

Add `recurrence: recurrence` to `ReminderItem` init.

In `createReminder`, add before save:
```swift
    if let recurrence = draft.recurrence {
      let frequency: EKRecurrenceFrequency = switch recurrence {
      case .daily: .daily
      case .weekly: .weekly
      case .monthly: .monthly
      case .yearly: .yearly
      }
      reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil)]
    }
```

In `updateReminder`, add:
```swift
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
```

Update `ReminderData` with `recurrence: ReminderRecurrence?` — extract inside callback:
```swift
            recurrence: reminder.recurrenceRules?.first.flatMap { rule -> ReminderRecurrence? in
              switch rule.frequency {
              case .daily: return .daily
              case .weekly: return .weekly
              case .monthly: return .monthly
              case .yearly: return .yearly
              @unknown default: return nil
              }
            },
```

- [ ] **Step 6: Wire into CLI commands**

AddCommand — add to options:
```swift
            .make(label: "repeat", names: [.long("repeat")], help: "Repeat: daily, weekly, monthly, yearly", parsing: .singleValue),
```

In handler:
```swift
      let repeatValue = values.option("repeat")
      let recurrence = try repeatValue.map { try CommandHelpers.parseRecurrence($0) }

      let draft = ReminderDraft(..., recurrence: recurrence)
```

EditCommand — add to options:
```swift
            .make(label: "repeat", names: [.long("repeat")], help: "Repeat (use 'none' to clear)", parsing: .singleValue),
```

In handler:
```swift
      var recurrenceUpdate: ReminderRecurrence??
      if let repeatValue = values.option("repeat") {
        if repeatValue.lowercased() == "none" {
          recurrenceUpdate = .some(nil)
        } else {
          recurrenceUpdate = .some(try CommandHelpers.parseRecurrence(repeatValue))
        }
      }
```

Include in "no changes specified" guard and pass to `ReminderUpdate`.

- [ ] **Step 7: Update OutputFormatting**

In `printRemindersStandard`, add after due date:
```swift
      let repeatStr = reminder.recurrence.map { " [repeats \($0.rawValue)]" } ?? ""
```

Insert `\(repeatStr)` in the format string after `\(due)`.

In `plainLine`, add:
```swift
      reminder.recurrence?.rawValue ?? "",
```

- [ ] **Step 8: Update test fixtures, build, test**

Add `recurrence: nil` to all `ReminderItem(...)` calls in tests.

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 9: Commit**

```bash
git add -A
git commit -m "feat: add recurrence rule support

- --repeat daily/weekly/monthly/yearly on add/edit
- --repeat none to clear
- [repeats weekly] shown in standard output
- Maps to EKRecurrenceRule with interval 1, no end date"
```

---

### Task 17: Update README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Read existing README**

Read the current README to find the right insertion point.

- [ ] **Step 2: Add new features section**

Add a "## Extended Features" section (or integrate into existing usage) with examples:

**Tags:**
```bash
# Add with tags (recognized by Apple Reminders as native tags)
remindctl add "Buy groceries" --tag errands --tag urgent

# Filter by tag
remindctl show --tag urgent

# Edit tags
remindctl edit 3 --tag add:weekly --tag remove:urgent
```

**Alarms:**
```bash
# Relative alarm (before due date)
remindctl add "Meeting" --due tomorrow --alarm 15m

# Absolute alarm
remindctl add "Call" --alarm "2026-03-16 09:00"

# Multiple alarms
remindctl add "Flight" --due 2026-03-20 --alarm 1d --alarm 2h

# Clear alarms
remindctl edit 3 --alarm none
```

**Priority Filtering:**
```bash
remindctl show --priority high
remindctl show --priority medium,high
```

**URL Attachments:**
```bash
remindctl add "Review PR" --url "https://github.com/org/repo/pull/42"
remindctl edit 3 --url none
```

**Flagged:**
```bash
remindctl add "Important" --flagged
remindctl show --flagged
remindctl edit 3 --unflagged
```

**Recurrence:**
```bash
remindctl add "Water plants" --due today --repeat weekly
remindctl edit 3 --repeat none
```

- [ ] **Step 3: Build final verification**

```bash
swift build 2>&1 | tail -5 && swift test 2>&1 | tail -10
```

- [ ] **Step 4: Commit README**

```bash
git add README.md
git commit -m "docs: update README with new feature documentation

Tags, alarms, priority filtering, URLs, flagged status, recurrence"
```

---

## Execution Notes

- **Build command:** `swift build` from the repo root
- **Test command:** `swift test` or `swift test --filter <TestSuite>`
- **Commander API:** All CLI options use `.make(label:names:help:parsing:)` syntax. Retrieve with `values.option("label")` (single) or `values.optionValues("label")` (repeated). Flags use `values.flag("label")`. See the Commander API Reference section above.
- **Error type:** Use `RemindCoreError.operationFailed(String)` for all parsing/validation errors. Do NOT use `.invalidInput` — that case does not exist.
- **`DateParsing.formatDisplay`** is the correct method name (NOT `formatForDisplay`).
- **EKReminder.isFlagged** is available on macOS 13+ (project targets macOS 14).
- **All model changes cascade** — every time you add a field to `ReminderItem`, update: `item(from:)`, `ReminderData`, the `fetchReminders` mapping, and all test fixtures.
- **Sendable boundary in fetchReminders:** Convert EKAlarm/EKRecurrenceRule to value types **inside** the callback, before crossing the Sendable boundary.
- **Switch to Sonnet for execution** as requested by the user.
