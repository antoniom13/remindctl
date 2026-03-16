# remindctl Extended Features Design

**Date:** 2026-03-15
**Status:** Draft
**Approach:** Incremental (one feature per commit)

## Overview

Extend remindctl with six new features that leverage underutilized EventKit APIs: tags via hashtags, alarms, recurrence rules, URL attachments, priority filtering, and flagged status.

## Implementation Order

1. Tags via hashtags
2. Alarms
3. Priority filtering
4. URL attachments
5. Flagged status
6. Recurrence rules

## Branch Strategy

- Branch: `feature/extended-reminders`
- Base: `main`
- One commit per feature for clean history and easy bisection

---

## Feature 1: Tags via Hashtags

### Mechanism

Apple Reminders (macOS Ventura+/iOS 16+) recognizes `#hashtags` in the title field as first-class tags, visible in the Reminders app sidebar. No private APIs needed.

### CLI Interface

```bash
# Add with tags
remindctl add "Buy groceries" --tag errands --tag urgent
# Stored as title: "Buy groceries #errands #urgent"

# Filter by tag
remindctl show --tag urgent

# Edit tags
remindctl edit 3 --tag add:weekly --tag remove:urgent

# Display: tags shown separately from title
  1. Buy groceries                    [#errands #urgent]  Today
```

### Model Changes

- `ReminderItem`: add **stored** `tags: [String]` property (populated at construction time during EKReminder → ReminderItem conversion, for correct Codable/JSON serialization)
- `ReminderItem`: add **stored** `displayTitle: String` property (title with hashtags stripped, populated at construction)
- `ReminderDraft`: add `tags: [String]` field
- `ReminderUpdate`: add `tagsToAdd: [String]?` and `tagsToRemove: [String]?`

**Note:** `ReminderItem.init` and all call sites in `EventKitStore.swift` must be updated to pass the new `tags` and `displayTitle` parameters. The `ReminderData` intermediary struct used in `fetchReminders` must also carry these fields.

### Store Logic

- **Create:** Append ` #tag1 #tag2` to title before saving to EventKit
- **Read:** Extract tags via regex `(?:^|\s)#(\w+)` from `EKReminder.title` (space-or-start-of-string boundary prevents matching hashtags inside URLs like `https://example.com#section`)
- **Update:** Parse existing tags from title, apply add/remove operations, rewrite title
- **Filter:** Match reminders whose extracted tags contain the filter value

### Output

- Standard format: show `[#tag1 #tag2]` after title, before due date
- JSON: include `tags` array field alongside `title` (which contains raw title with hashtags)
- Plain: include tags as comma-separated in a dedicated column

---

## Feature 2: Alarms

### Mechanism

EventKit's `EKAlarm` supports both time-relative and absolute-time alerts. Reminders can have multiple alarms.

### CLI Interface

```bash
# Relative to due date
remindctl add "Team standup" --due tomorrow --alarm 15m
remindctl add "Submit report" --due 2026-03-20 --alarm 1h
remindctl add "Dentist" --due 2026-03-18 --alarm 1d

# Absolute time
remindctl add "Call client" --alarm "2026-03-16 09:00"

# Multiple alarms
remindctl add "Flight" --due 2026-03-20 --alarm 1d --alarm 2h

# Edit
remindctl edit 3 --alarm 30m          # replace all alarms
remindctl edit 3 --alarm none         # remove all alarms
```

### Model Changes

- New enum `ReminderAlarm`:
  - `.relative(TimeInterval)` — seconds before due date (stored as negative offset)
  - `.absolute(Date)` — specific date/time
- `ReminderItem`: add **stored** `alarms: [ReminderAlarm]` (populated at construction; `ReminderData` intermediary must also carry this)
- `ReminderDraft`: add `alarms: [ReminderAlarm]`
- `ReminderUpdate`: add `alarms: [ReminderAlarm]??` (nil = no change, .some(nil) = clear, .some([...]) = replace)

### Validation

- Relative alarms without `--due`: allowed. EventKit stores the offset and applies it if/when a due date is later set. No error, but emit a warning: "Note: relative alarm set without a due date — alarm will activate when a due date is added."

### Parsing

- Relative: parse suffixes `m` (minutes), `h` (hours), `d` (days) — e.g., `15m` → 900 seconds
- Absolute: reuse existing `DateParsing` for full date/time strings
- Disambiguation: if the value contains only digits + suffix letter, treat as relative; otherwise try date parsing

### Store Logic

- `ReminderAlarm.relative(interval)` → `EKAlarm(relativeOffset: -interval)`
- `ReminderAlarm.absolute(date)` → `EKAlarm(absoluteDate: date)`
- On read: inspect `EKAlarm.relativeOffset` vs `EKAlarm.absoluteDate` to determine type

### Display

- Standard: show alarm info after priority, e.g., `[!] [15m before]`
- JSON: include `alarms` array with type and value

---

## Feature 3: Priority Filtering

### Mechanism

Extend the existing `show` command's filter pipeline with a `--priority` flag.

### CLI Interface

```bash
remindctl show --priority high
remindctl show --priority medium,high
remindctl show today --priority high   # combine with date filter
```

### Implementation

- Add `--priority` option to `ShowCommand` accepting comma-separated priority names
- Filter applied after existing date/list filters in `ReminderFilter`
- Match against `ReminderItem.priority`

### No model changes required — uses existing `ReminderPriority` enum.

---

## Feature 4: URL Attachments

### Mechanism

`EKReminder` has a `url` property (inherited from `EKCalendarItem`) for attaching links.

### CLI Interface

```bash
remindctl add "Review PR" --url "https://github.com/org/repo/pull/42"
remindctl edit 3 --url "https://example.com"
remindctl edit 3 --url none           # remove URL
```

### Model Changes

- `ReminderItem`: add **stored** `url: URL?` (populated at construction; `ReminderData` must carry this)
- `ReminderDraft`: add `url: URL?`
- `ReminderUpdate`: add `url: URL??` (nil = no change, .some(nil) = clear)

**Note:** Use `URL?` consistently across all model types. `URL` is `Codable`, so JSON serialization works correctly.

### Store Logic

- Direct mapping to `EKReminder.url`

### Display

- Standard: show URL on a second line if present, indented
- JSON: include `url` string field
- Plain: include URL in a dedicated column

---

## Feature 5: Flagged Status

### Mechanism

`EKReminder.isFlagged` controls the orange flag visible in Apple Reminders.

### CLI Interface

```bash
remindctl add "Important thing" --flagged
remindctl edit 3 --flagged             # flag it
remindctl edit 3 --unflagged           # unflag it
remindctl show --flagged               # filter to flagged only
```

### Model Changes

- `ReminderItem`: add **stored** `isFlagged: Bool` (populated at construction; `ReminderData` must carry this)
- `ReminderDraft`: add `isFlagged: Bool` (default `false`)
- `ReminderUpdate`: add `isFlagged: Bool?`

### Store Logic

- Direct mapping to `EKReminder.isFlagged`

### Filtering

- `--flagged` on `show` is a post-filter (applied after date/list filters, same pattern as `--priority`)

### Display

- Standard: show flag indicator (e.g., `[F]`) before title
- JSON: include `isFlagged` boolean field

---

## Feature 6: Recurrence Rules

### Mechanism

`EKRecurrenceRule` defines repeat patterns. We support the four basic frequencies with interval 1 and no end date.

### CLI Interface

```bash
remindctl add "Water plants" --due today --repeat weekly
remindctl add "Rent" --due 2026-04-01 --repeat monthly
remindctl add "Standup" --due tomorrow --repeat daily
remindctl add "Annual review" --due 2026-06-01 --repeat yearly

remindctl edit 3 --repeat none        # remove recurrence
```

### Model Changes

- New enum `ReminderRecurrence`: `.daily`, `.weekly`, `.monthly`, `.yearly`
- `ReminderItem`: add **stored** `recurrence: ReminderRecurrence?` (populated at construction; `ReminderData` must carry this)
- `ReminderDraft`: add `recurrence: ReminderRecurrence?`
- `ReminderUpdate`: add `recurrence: ReminderRecurrence??`

### Store Logic

- Map to `EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil)`
- Frequency mapping: `.daily` → `.daily`, `.weekly` → `.weekly`, etc.
- On read: inspect first recurrence rule's `frequency` property

### Scope Limitation

- No custom intervals (e.g., "every 2 weeks") in v1
- No day-of-week selection (e.g., "every Tuesday and Thursday") in v1
- No end date for recurrence in v1
- These can be added later without breaking changes

### Display

- Standard: show `[repeats weekly]` after due date
- JSON: include `recurrence` string field

---

## Files Modified Per Feature

| Feature | Models.swift | EventKitStore.swift | Commands/ | ReminderFilter.swift | OutputFormatting.swift | CommandHelpers.swift |
|---------|:---:|:---:|:---:|:---:|:---:|:---:|
| Tags | x | x | AddCommand, EditCommand, ShowCommand | x | x | x |
| Alarms | x | x | AddCommand, EditCommand | | x | x |
| Priority Filter | | | ShowCommand | x | | |
| URL | x | x | AddCommand, EditCommand | | x | |
| Flagged | x | x | AddCommand, EditCommand, ShowCommand | x | x | |
| Recurrence | x | x | AddCommand, EditCommand | | x | x |

---

## Standard Output Format

Full format string for standard output with all features:

```
[index] [status] [F] displayTitle [#tag1 #tag2] [listName] -- dueDate [repeats weekly] priority [15m before]
                     url (if present, on next line indented)
```

Order: index → status → flag → title → tags → list → due → recurrence → priority → alarms → URL (next line)

## Implementation Notes

**Cross-cutting concerns for every feature that adds fields to `ReminderItem`:**

1. Update `ReminderItem.init` with new parameters
2. Update all `ReminderItem(...)` construction call sites in `EventKitStore.swift` (at least 4 locations)
3. Update `ReminderData` struct in `fetchReminders` to carry the new field across the `Sendable` boundary
4. Update the `EditCommand` "no changes specified" guard to include new editable fields
5. Update `OutputFormatting` for standard, JSON, and plain output modes

**JSON output is not a stable API.** New fields will be added to the JSON shape. This is acceptable for a CLI tool in active development.

## Testing Strategy

- Unit tests for tag parsing regex (including edge cases: hashtags in URLs, mid-word, start-of-string)
- Unit tests for tag add/remove operations on titles
- Unit tests for alarm duration parsing (15m, 1h, 1d, edge cases: 0m, very large values)
- Unit tests for `--alarm none` / `--repeat none` / `--url none` sentinel parsing
- Unit tests for recurrence enum mapping
- Unit tests for priority filter with comma-separated values
- Unit tests for "no changes specified" guard with new fields
- Integration tests require Reminders access (existing test pattern)

## Compatibility

- Minimum macOS 14 (Sonoma) — unchanged from existing requirement
- Tags as hashtags require macOS Ventura+ Reminders app for tag sidebar display, but work as plain text on older versions
- All EventKit APIs used are public and stable
