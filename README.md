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
- **Live earnings** — the menu bar shows elapsed time × your project's hourly rate while you work, plus per-project and grand totals.
- **Forgot-to-stop protection** — edit any session's start/end times in the Manage window.
- **CSV export** — one file with every task, ready for bookkeeping or pasting into an invoice.
- **100% local** — data is plain JSON at `~/Library/Application Support/Tock/store.json`. The timer even survives a relaunch mid-session.

## CSV format

| Column | Meaning |
|---|---|
| `Project` | Project name |
| `Task` | Task name |
| `Started` | First session start (`yyyy-MM-dd HH:mm`) |
| `Date Finished` | When you clicked **Finish** (empty if unfinished) |
| `Time Taken` | Total time, `h:mm:ss` |
| `Hours` | Decimal hours (2 dp) |
| `Rate` | Project hourly rate |
| `Amount` | Hours × rate (2 dp) |

## Build from source

Requires macOS 13+ and Xcode command line tools (`xcode-select --install`).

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

No icon ships in the repo yet. Drop your `AppIcon.icns` into `scripts/` and run `./scripts/build_app.sh` — it gets bundled automatically.

## Usage

1. Click the ⏱ in the menu bar → **New Project…** (set a name + hourly rate)
2. **New Task…** → click a task in the menu to start tracking
3. `⌥⌘S` anywhere to start/stop; **Finish** from the menu when done
4. **Export CSV…** when it's time to bill

## Roadmap

- [ ] Configurable global hotkey
- [ ] Idle detection ("you've been idle 20 min — keep counting?")
- [ ] Billing rounding rules (15-min increments, round up, …)
- [ ] Currency symbol setting

## License

[MIT](LICENSE) © 2026 Bashar
