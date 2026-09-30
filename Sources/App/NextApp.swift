import SwiftUI

/// The main window is managed by AppKit (MainWindowController) for full control
/// over full screen, black background and input handling. SwiftUI supplies the
/// menu bar item and the settings window.
@main
struct NextApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Next", systemImage: "checkmark.circle") {
            MenuBarContent(openMainWindow: appDelegate.showMainWindow)
        }

        Settings {
            SettingsView()
                .environment(appDelegate.model)
        }
    }
}

private struct MenuBarContent: View {
    let openMainWindow: () -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Åpne Next", action: openMainWindow)
        Button("Innstillinger …") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Avslutt Next") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
