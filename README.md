<div align="center">

<img src="logo.png" alt="Tock logo" width="180">

# ⏱ Tock

**A free, local-only menu bar time tracker for freelancers who bill by the hour.**

No accounts. No cloud. No subscription. Your data never leaves your Mac.

</div>

---

Tock lives in your macOS menu bar. Start a task, watch the timer (and your money) tick up, stop when you step away, and **Finish** a task when it's done. Export everything to CSV when it's time to invoice.

## Features

- **Projects → Tasks → sessions.** Projects carry an hourly rate; tasks record time in resumable sessions. Starting one task automatically stops the running one.
- **Stop vs Finish.** *Stop* pauses a task (resumable anytime). *Finish* stamps the completion date and moves the task to a Finished section.
- **Global keybind `⌥⌘S`** — start/stop from anywhere, no window focus needed.
- **Floating overlay HUD** — a tiny always-on-top panel with the task name, elapsed time, and live earnings. Draggable, toggleable from the menu.
- **Live earnings** — the menu bar shows elapsed time and earnings while you work. The dropdown shows per-project totals and the Manage window shows the all-time total, all including the running session.
- **Forgot-to-stop protection** — edit any session's start and end date and time in the Manage window, overnight sessions included.
- **Any currency** — set the symbol (or clear it) in the Manage sidebar.
- **CSV export** — one file with every task, ready for bookkeeping or pasting into an invoice.
- **100% local** — data is plain JSON at `~/Library/Application Support/Tock/store.json`. The timer even survives a relaunch mid-session. If the file can't be read, Tock keeps it as `store.unreadable-<timestamp>.json` and tells you before starting fresh.

## CSV format

| Column | Meaning |
|---|---|
| `Project` | Project name |
| `Task` | Task name |
| `Started` | Earliest session start (`yyyy-MM-dd HH:mm`) |
| `Date Finished` | When you clicked **Finish** (empty if unfinished) |
| `Time Taken` | Total time, `h:mm:ss` |
| `Hours` | Decimal hours (2 dp), the billed quantity |
| `Rate` | Project hourly rate |
| `Amount` | Hours × Rate, so every row multiplies out |

The session that is running when you export is included.

## Build from source

Requires macOS 13+ and Xcode. The Command Line Tools alone lack SwiftUI's macro plugins. `build_app.sh` uses `/Applications/Xcode.app` automatically. For `swift test`, run `sudo xcode-select -s /Applications/Xcode.app` once, or prefix the command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

```bash
git clone https://github.com/<you>/tock.git
cd tock

# run tests
swift test

# build the .app bundle
./scripts/build_app.sh
open build/Tock.app
```

### Install the built app

Drag `build/Tock.app` to `/Applications`. Since the app is not notarized, macOS Gatekeeper may warn on first launch from a downloaded zip:

```bash
xattr -cr /Applications/Tock.app
```

### App icon

The app icon and menu logo are generated from `logo.png`. After changing it, run `./scripts/make_icon.sh`, then `./scripts/build_app.sh`.

## Usage

1. Click **Tock** in the menu bar → **new project** (`⇧⌘N`, set a name + hourly rate)
2. **new task** (`⌘N`) and pick its project → click a task, or press its number, to start tracking
3. `⌥⌘S` anywhere to start/stop; **Finish** (`⇧F`) from the dropdown when done
4. **export csv** (`⌘E`) when it's time to bill

## Roadmap

- [ ] Configurable global hotkey
- [ ] Idle detection ("you've been idle 20 min — keep counting?")
- [ ] Billing rounding rules (15-min increments, round up, …)

## License

[MIT](LICENSE) © 2026 Bashar
