# Next

A small macOS app that shows one Apple Reminders task at a time. It reads and writes the same data as the Reminders app on iPhone and Mac through EventKit, so completing a task in Next ticks it off everywhere.

I built it for an always-on OLED monitor. The background is pure black, the text is dim grey, and the screen fades to black when nobody is using it. The interface is in Norwegian Bokmål.

## What it does

- Shows the reminder that has been due the longest. The title is large and centred, the due time sits underneath.
- Fullfør marks the reminder completed in Reminders.
- Hopp over moves it to the back of the queue, where it stays until you complete it. The reminder itself is not changed.
- When nothing is due, the window says "Alt er gjort".
- Edits from your phone show up within seconds. Next also re-checks the queue every minute, so a reminder appears the minute its due time passes.
- Lives in the menu bar. Closing the window keeps it running, and the Dock icon only shows while the window is open.
- Supports native full screen. After 30 seconds without input the screen fades to black and the cursor hides. Moving the mouse over the window or pressing a key brings the task back.

| Key | Action |
| --- | --- |
| Space or Return | Fullfør |
| S or → | Hopp over |
| Ctrl-Cmd-F | Full screen |

The key or click that wakes a black screen does nothing else, so a stray Space never completes a task you could not see. Holding a key down does not repeat the action.

Settings let you pick which lists to include, include reminders without a due date, change the blank timeout (0 turns it off) and start Next at login.

## What counts as due

A reminder is in the queue when it is incomplete, belongs to one of the chosen lists, and either its due time has passed or it is an all-day reminder due today or earlier. Reminders without a due date stay out unless you turn them on in settings. They then go last.

The queue is sorted by due date, oldest first, then by creation date. Skipped reminders come after everything else, in the order you skipped them. Next remembers skips across restarts and forgets a skip when the reminder is completed or deleted.

Next does not follow the manual drag order from the Reminders app. EventKit has no API for it, and `EKReminder` has no order property.

## Requirements

- macOS 26 or later
- Xcode 26 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), `brew install xcodegen`

## Build and install

```bash
git clone https://github.com/Danispeed/Next.git
cd Next
scripts/install.sh
```

The script generates the Xcode project from `project.yml`, makes a Release build, signs it, copies it to `/Applications` and launches it. On first launch macOS asks for access to Reminders.

```bash
scripts/install.sh --build-only   # build and sign into build/Next.app, nothing else
scripts/test.sh                   # queue logic tests, never touch Reminders
```

The bundle identifier is `no.dathiaso.Next`. If you fork the project, change it in `project.yml` and `scripts/install.sh`.

## Signing and Reminders access

macOS stores Reminders access per code signature. An ad hoc signature changes with every build, and macOS would ask again after each rebuild. `scripts/install.sh` signs with the same identity every time:

1. Your Apple Development certificate, if the keychain has one. Signing in to Xcode with an Apple ID creates it.
2. Otherwise a self-signed certificate named "Next Local Signing". The script creates it on first run in its own keychain file, `~/Library/Keychains/next-signing.keychain-db`, and leaves your login keychain and trust settings alone. Set `NEXT_SELF_SIGNED=1` to use this path even when you have an Apple Development certificate.

Switching between the two changes the signature, so macOS asks once more.

The app runs without App Sandbox and without Hardened Runtime, so EventKit only needs `NSRemindersFullAccessUsageDescription` in `Info.plist`. `Config/Next.entitlements` still includes `com.apple.security.personal-information.calendars`, which covers reminders too. Turn on the sandbox or Hardened Runtime without that key and macOS drops the access request without ever showing a prompt.

## When Reminders access fails

1. Run the copy in `/Applications`, not the one in `build/`.
2. Check that the usage string made it into the app.
   ```bash
   plutil -p /Applications/Next.app/Contents/Info.plist | grep Reminders
   ```
3. Check the signature. The designated requirement should name a certificate, not a `cdhash`.
   ```bash
   codesign --verify --strict /Applications/Next.app && codesign -d -r- /Applications/Next.app
   ```
4. Open System Settings, Privacy & Security, Reminders. If Next is listed and switched off, switch it on and restart Next. If Next is missing, the prompt never appeared. Reset and launch again.
   ```bash
   tccutil reset Reminders no.dathiaso.Next
   ```
5. Watch the log while Next starts. Next logs the authorization status and the answer to the request. Use the full path, because `log` is a zsh builtin.
   ```bash
   /usr/bin/log stream --predicate 'subsystem == "no.dathiaso.Next"' --info
   ```

## Project layout

| Path | Contents |
| --- | --- |
| `Sources/Core/ReminderService.swift` | Every EventKit call. Exposes `queue`, `complete(_:)` and `skip(_:)`. |
| `Sources/Core/Queue.swift` | Due-now filter, sort order and skip list. Pure Swift, unit tested. |
| `Sources/Core/DueText.swift` | Norwegian due text such as "i dag kl. 09:05". |
| `Sources/App/` | App entry point, menu bar item, settings storage, launch at login. |
| `Sources/UI/` | Main window, idle blanking, settings window. |
| `Config/` | `Info.plist` and entitlements. |
| `project.yml` | XcodeGen spec. `Next.xcodeproj` is generated and not checked in. |

`ReminderService` keeps its interface to those three members so a planned ESP32 device, talking to the Mac over USB serial, can drive the same queue as the window.
