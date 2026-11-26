import Foundation
import IOKit

// With `pmset disablesleep 1` macOS ignores the lid, so the built-in display stays lit
// against the keyboard. While enabled, this turns the display off the moment the lid
// closes. It never acts unless SleepDisabled is set, because macOS sleeps on its own then.
final class LidDisplayOffWatcher: ObservableObject {
    static let shared = LidDisplayOffWatcher()

    private static let defaultsKey = "lidDisplayOffEnabled"

    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: Self.defaultsKey)
            isEnabled ? start() : stop()
        }
    }

    private let queue = DispatchQueue(label: "top.tomzz.PowerMonitor.LidDisplayOff", qos: .utility)
    private var timer: DispatchSourceTimer?
    // Only touched on `queue`.
    private var hasFired = false

    private init() {
        isEnabled = UserDefaults.standard.bool(forKey: Self.defaultsKey)
        if isEnabled { start() }
    }

    private func start() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1.0, leeway: .milliseconds(200))
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        queue.async { self.hasFired = false }
    }

    private func check() {
        guard Self.isLidClosed(), SleepDisabledSetting.read() else {
            hasFired = false
            return
        }
        // Fire once per lid close so a display woken on purpose (for example an
        // external monitor in clamshell mode) is not forced off again.
        guard !hasFired else { return }
        hasFired = true
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        try? process.run()
    }

    private static func isLidClosed() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        return value as? Bool ?? false
    }
}
