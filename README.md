# remindctl

Forget the app, not the task ✅

Fast CLI for Apple Reminders on macOS.

## Install

### Homebrew (Home Pro)
```bash
brew install steipete/tap/remindctl
```

### From source
```bash
pnpm install
pnpm build
# binary at ./bin/remindctl
```

## Development
```bash
make remindctl ARGS="status"   # clean build + run
make check                     # lint + test + coverage gate
```

## Requirements
- macOS 14+ (Sonoma or later)
- Swift 6.2+
- Reminders permission (System Settings → Privacy & Security → Reminders)

## Usage
```bash
remindctl                      # show today (default)
remindctl today                 # show today
remindctl tomorrow              # show tomorrow
remindctl week                  # show this week
remindctl overdue               # overdue
remindctl upcoming              # upcoming
remindctl completed             # completed
remindctl all                   # all reminders
remindctl 2026-01-03            # specific date

remindctl list                  # lists
remindctl list Work             # show list
remindctl list Work --rename Office
remindctl list Work --delete
remindctl list Projects --create

remindctl add "Buy milk"
remindctl add --title "Call mom" --list Personal --due tomorrow
remindctl edit 1 --title "New title" --due 2026-01-04
remindctl complete 1 2 3
remindctl delete 4A83 --force
remindctl status                # permission status
remindctl authorize             # request permissions
```

## Tags
```bash
remindctl add "Buy groceries" --tag errands --tag urgent
remindctl show --tag urgent
remindctl edit 3 --tag add:weekly --tag remove:urgent
```

## Alarms
```bash
remindctl add "Meeting" --due tomorrow --alarm 15m
remindctl add "Call" --alarm "2026-03-16 09:00"
remindctl add "Flight" --due 2026-03-20 --alarm 1d --alarm 2h
remindctl edit 3 --alarm none
```

## Priority filtering
```bash
remindctl show --priority high
remindctl show --priority medium,high
```

## URL attachments
```bash
remindctl add "Review PR" --url "https://github.com/org/repo/pull/42"
remindctl edit 3 --url none
```

## Flagged
```bash
remindctl add "Important" --flagged
remindctl show --flagged
remindctl edit 3 --unflagged
```

## Recurrence
```bash
remindctl add "Water plants" --due today --repeat weekly
remindctl edit 3 --repeat none
```

## Output formats
- `--json` emits JSON arrays/objects.
- `--plain` emits tab-separated lines.
- `--quiet` emits counts only.

## Date formats
Accepted by `--due` and filters:
- `today`, `tomorrow`, `yesterday`
- `YYYY-MM-DD`
- `YYYY-MM-DD HH:mm`
- ISO 8601 (`2026-01-03T12:34:56Z`)

## Permissions
Run `remindctl authorize` to trigger the system prompt. If access is denied, enable
Terminal (or remindctl) in System Settings → Privacy & Security → Reminders.
If running over SSH, grant access on the Mac that runs the command.
