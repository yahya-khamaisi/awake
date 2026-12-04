import AppKit
import CoreGraphics
import IOKit.ps
import IOKit.pwr_mgt

/// Tracks the last *real* user input from the system's idle timer, which needs no permission.
/// Our own nudges reset that timer too, so input right around them is ignored.
@MainActor
final class ActivityMonitor {
    private(set) var lastUserActivity = Date()
    var idleSeconds: TimeInterval { Date().timeIntervalSince(lastUserActivity) }

    func refresh() {
        let idle = InputPoster.systemIdleSeconds()
        let last = Date().addingTimeInterval(-idle)
        if last > InputPoster.lastPosted.addingTimeInterval(0.5), last > lastUserActivity {
            lastUserActivity = last
        }
    }

    func markActive() { lastUserActivity = Date() }
}

/// System states that pause the activity nudge: lock, fast user switching, sleep, screensaver.
@MainActor
final class SystemPauses {
    private(set) var screenLocked = false
    private(set) var sessionInactive = false
    private(set) var asleep = false
    private(set) var screensaver = false
    var onResume: (() -> Void)?
    private var tokens: [NSObjectProtocol] = []

    init() {
        let dnc = DistributedNotificationCenter.default()
        let ws = NSWorkspace.shared.notificationCenter
        observe(dnc, "com.apple.screenIsLocked") { $0.screenLocked = true }
        observe(dnc, "com.apple.screenIsUnlocked") { $0.screenLocked = false; $0.onResume?() }
        observe(dnc, "com.apple.screensaver.didstart") { $0.screensaver = true }
        observe(dnc, "com.apple.screensaver.didstop") { $0.screensaver = false; $0.onResume?() }
        observe(ws, NSWorkspace.sessionDidResignActiveNotification.rawValue) { $0.sessionInactive = true }
        observe(ws, NSWorkspace.sessionDidBecomeActiveNotification.rawValue) { $0.sessionInactive = false; $0.onResume?() }
        observe(ws, NSWorkspace.willSleepNotification.rawValue) { $0.asleep = true }
        observe(ws, NSWorkspace.didWakeNotification.rawValue) { $0.asleep = false; $0.onResume?() }
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ apply: @escaping (SystemPauses) -> Void) {
        tokens.append(center.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { apply(self) } }
        })
    }
}

/// Keeps the Mac and its display from idle sleep while Open Awake is on.
final class PowerAssertion {
    private var systemID: IOPMAssertionID?
    private var displayID: IOPMAssertionID?

    func hold(_ on: Bool) {
        update(&systemID, on: on, type: kIOPMAssertionTypePreventUserIdleSystemSleep)
        update(&displayID, on: on, type: kIOPMAssertionTypePreventUserIdleDisplaySleep)
    }

    private func update(_ id: inout IOPMAssertionID?, on: Bool, type: String) {
        if on, id == nil {
            var new: IOPMAssertionID = 0
            if IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                           "Open Awake" as CFString, &new) == kIOReturnSuccess {
                id = new
            }
        } else if !on, let current = id {
            IOPMAssertionRelease(current)
            id = nil
        }
    }
}

/// Battery readings for the safety net.
enum PowerInfo {
    static func onACPower() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return true }
        let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        return type != kIOPSBatteryPowerValue
    }

    /// Battery percentage, or nil on Macs without a battery.
    static func batteryLevel() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            if let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
               d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType {
                return d[kIOPSCurrentCapacityKey] as? Int
            }
        }
        return nil
    }
}
