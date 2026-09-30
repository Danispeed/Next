import AppKit
import SwiftUI

/// Owns the black main window: full screen, keyboard shortcuts, idle input
/// tracking, and the Dock icon that is shown only while the window is open.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private static let fullScreenKey = "mainWindowWasFullScreen"

    private let model: AppModel
    private let window: NSWindow
    private var eventMonitor: Any?
    private var hasShownOnce = false

    init(model: AppModel) {
        self.model = model
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()

        window.title = "Next"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.acceptsMouseMovedEvents = true
        window.minSize = NSSize(width: 420, height: 280)
        window.delegate = self

        let activityView = ActivityView()
        activityView.onActivity = { [weak model] in
            _ = model?.blanker.noteActivity()
        }
        let hostingView = NSHostingView(rootView: MainView().environment(model))
        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        activityView.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: activityView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: activityView.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: activityView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: activityView.bottomAnchor),
        ])
        window.contentView = activityView

        window.center()
        window.setFrameAutosaveName("MainWindow")

        installEventMonitor()
        observeBlanking()
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        model.blanker.noteActivity()

        // Come back in full screen after a restart or login if that is how the window was left.
        if !hasShownOnce {
            hasShownOnce = true
            if UserDefaults.standard.bool(forKey: Self.fullScreenKey) {
                DispatchQueue.main.async { [window] in
                    if !window.styleMask.contains(.fullScreen) {
                        window.toggleFullScreen(nil)
                    }
                }
            }
        }
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.fullScreenKey)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        UserDefaults.standard.set(false, forKey: Self.fullScreenKey)
    }

    // MARK: - Input

    private func installEventMonitor() {
        let mask: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                self?.handle(event) ?? false
            }
            return consumed ? nil : event
        }
    }

    /// Returns true when the event is used up and must not reach the window.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window else { return false }

        switch event.type {
        case .keyDown:
            return handleKey(event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // A click on a black screen only wakes it.
            return model.blanker.noteActivity()
        default:
            model.blanker.noteActivity()
            return false
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        let character = event.charactersIgnoringModifiers?.lowercased()

        if modifiers == [.command, .control], character == "f" {
            model.blanker.noteActivity()
            window.toggleFullScreen(nil)
            return true
        }

        let wasBlank = model.blanker.noteActivity()

        // Leave menu shortcuts such as Cmd-Q and Cmd-W alone.
        guard modifiers.isEmpty else { return false }
        // The key that wakes the screen does nothing else, so Space on a black
        // screen never completes a task you could not see.
        if wasBlank { return true }

        let isComplete = character == " " || event.specialKey == .carriageReturn || event.specialKey == .enter
        let isSkip = character == "s" || event.specialKey == .rightArrow
        guard isComplete || isSkip else { return false }

        // Holding a key down must not run through the queue.
        if event.isARepeat { return true }

        if isComplete {
            model.completeCurrent()
        } else {
            model.skipCurrent()
        }
        return true
    }

    // MARK: - Blanking

    /// Hides the traffic lights together with the content so nothing stays lit.
    private func observeBlanking() {
        let isBlank = withObservationTracking {
            model.blanker.isBlank
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeBlanking() }
        }
        for kind: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.animator().alphaValue = isBlank ? 0 : 1
        }
    }
}

/// Reports mouse movement over the window, even when Next is not the active
/// app, so moving the mouse onto the screen wakes it but moving it on another
/// display does not.
private final class ActivityView: NSView {
    var onActivity: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        onActivity?()
    }

    override func mouseEntered(with event: NSEvent) {
        onActivity?()
    }
}
