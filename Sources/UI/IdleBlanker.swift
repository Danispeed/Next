import AppKit
import Observation

/// Turns the screen black after `timeout` seconds without input, to protect the OLED panel.
@MainActor
@Observable
final class IdleBlanker {
    private(set) var isBlank = false

    /// Seconds. 0 turns blanking off.
    var timeout: TimeInterval {
        didSet { schedule() }
    }

    @ObservationIgnored private var lastActivity = Date()
    @ObservationIgnored private var timer: Timer?

    init(timeout: TimeInterval) {
        self.timeout = timeout
        schedule()
    }

    /// Records input. Returns true if the screen was black, so the caller can
    /// swallow the input that only woke it.
    @discardableResult
    func noteActivity() -> Bool {
        lastActivity = Date()
        if timer == nil { schedule() }
        guard isBlank else { return false }
        isBlank = false
        return true
    }

    // Mouse movement calls noteActivity many times per second, so it only
    // stamps the time. The timer fires at the old deadline and reschedules
    // itself if there was input since.
    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard timeout > 0 else {
            isBlank = false
            return
        }
        let timer = Timer(fire: lastActivity.addingTimeInterval(timeout), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.deadlineReached() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func deadlineReached() {
        timer = nil
        if Date().timeIntervalSince(lastActivity) >= timeout - 0.05 {
            isBlank = true
            NSCursor.setHiddenUntilMouseMoves(true)
        } else {
            schedule()
        }
    }
}
