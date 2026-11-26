# Next

One Apple Reminders task at a time, on a small device that only does that.

The goal is a tiny ESP32 device on my desk, connected to my Mac over USB serial. It shows the next task, and I complete or skip it from there. The Mac app is the bridge. It reads and writes reminders through EventKit, so completing a task completes it on my iPhone and in the Reminders app too.

The device isn't built yet. Until then the Mac window does the same job.

## Install

Requires macOS 26, Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/Danispeed/Next.git
cd Next
scripts/install.sh
```

The script generates the Xcode project from `project.yml`, builds a signed Release copy into `/Applications` and launches it. macOS asks for Reminders access on first launch.

If you fork the project, change the bundle identifier `no.dathiaso.Next` in `project.yml` and `scripts/install.sh`.

## Usage

The window shows the reminder that has been due longest, with its due time underneath. When nothing is due it says "All done".

| Key | Action |
| --- | --- |
| Space, Return | Complete |
| S, → | Skip |
| Ctrl-Cmd-F | Full screen |

Skip sends the reminder to the back of the queue without changing it in Reminders. After 30 seconds without input the window goes black and hides the cursor. When the screen is blank, the first key or click only wakes it, so a stray Space can't complete a task you couldn't see. Held keys don't repeat.

Next lives in the menu bar. Closing the window keeps it running, and the Dock icon shows only while the window is open.

Settings has the lists to include, whether to include reminders with no due date, the blank timeout (0 turns blanking off) and launch at login.

## Queue rules

A reminder is due when it's incomplete, in a chosen list, and past its due time. All-day reminders count from the start of their day. Reminders with no due date are left out unless you turn them on, and then they go last.

Order is oldest due date first, then oldest creation date. Skipped reminders go after everything else, in the order you skipped them. Skips survive restarts and are dropped when the reminder is completed or deleted.

Next picks up changes from other devices within seconds and re-checks the queue at the top of every minute.

Next can't follow the drag order you set in the Reminders app. `EKReminder` has no order property and EventKit has no API for it.

## Troubleshooting Reminders access

macOS ties Reminders access to the code signature. An ad hoc signature changes on every build, which would mean a new prompt after each rebuild, so `install.sh` signs with a fixed identity. It uses your Apple Development certificate if the keychain has one (signing in to Xcode creates it). Otherwise it creates a self-signed "Next Local Signing" certificate in its own keychain, `~/Library/Keychains/next-signing.keychain-db`, and doesn't touch your login keychain. Set `NEXT_SELF_SIGNED=1` to force the self-signed path. Switching between the two changes the signature, and macOS asks once more.

The app runs without App Sandbox or Hardened Runtime, so EventKit only needs `NSRemindersFullAccessUsageDescription` in `Info.plist`. If you turn either one on, keep `com.apple.security.personal-information.calendars` in `Config/Next.entitlements`. Without it macOS drops the request and never shows a prompt.

If the prompt never shows or access is denied, work through these in order:

1. Launch the copy in `/Applications`, not `build/Next.app`.
2. Check that the usage string is in the bundle:
   ```bash
   plutil -p /Applications/Next.app/Contents/Info.plist | grep Reminders
   ```
3. Check the signature. The designated requirement should name a certificate, not a `cdhash`:
   ```bash
   codesign --verify --strict /Applications/Next.app && codesign -d -r- /Applications/Next.app
   ```
4. In System Settings › Privacy & Security › Reminders, switch Next on and restart it. If Next isn't listed, reset and launch again:
   ```bash
   tccutil reset Reminders no.dathiaso.Next
   ```
5. Watch the log while Next starts. It logs the authorization status and the answer to the request. Call `log` by full path, since zsh has a builtin with the same name:
   ```bash
   /usr/bin/log stream --predicate 'subsystem == "no.dathiaso.Next"' --info
   ```

## Development

```bash
scripts/install.sh --build-only   # build and sign into build/Next.app
scripts/test.sh                   # queue tests, no Reminders access needed
```

| Path | Contents |
| --- | --- |
| `Sources/Core/ReminderService.swift` | All EventKit calls. Exposes `queue`, `complete(_:)` and `skip(_:)`. |
| `Sources/Core/Queue.swift` | Due filter, sort order and skip list. Pure Swift, unit tested. |
| `Sources/Core/DueText.swift` | Formats due text such as "Today at 09:05". |
| `Sources/App/` | Entry point, menu bar item, settings, launch at login. |
| `Sources/UI/` | Main window, idle blanking, settings window. |
| `Config/` | `Info.plist` and entitlements. |
| `project.yml` | XcodeGen spec. `Next.xcodeproj` is generated and not checked in. |

Keep `ReminderService` to those three members. The USB serial link to the ESP32 will drive the queue through the same calls as the window.
