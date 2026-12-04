import AppKit
import ServiceManagement
import UserNotifications

/// The controller. Open Awake is one switch: while it's on, the Mac and its display stay awake and
/// chat apps see you as active. It's turned on by hand (until turned off) or by the schedule.
@MainActor
final class AppState: ObservableObject {
    @Published var config = Config.load() {
        didSet {
            guard config != oldValue else { return }
            config.save()
            configChanged(from: oldValue)
        }
    }

    @Published private(set) var isOn = false
    /// A few words under the switch, or nil when there's nothing to add: "Until 17:30", "Paused until 17:30".
    @Published private(set) var status: String?
    @Published private(set) var canPost = InputPoster.canPost

    private enum Source { case manual, schedule }
    private enum OffReason { case manual, expired, schedule, battery }

    /// Turns off at or below this battery level, on battery.
    static let batteryFloor = 10

    private var source = Source.manual
    /// Only schedule runs end by themselves, when their window does.
    private var endsAt: Date?
    /// Turned off by hand (or by the safety net) during a schedule window: stay off until it ends.
    private var suppressedUntil: Date?

    private let activity = ActivityMonitor()
    private let system = SystemPauses()
    private let power = PowerAssertion()
    private var timer: Timer?
    private var hotKey: HotKey?
    private var lastNudge = Date.distantPast

    init() {
        // The login item can be changed in System Settings; show what's really there.
        config.launchAtLogin = SMAppService.mainApp.status == .enabled
        // Coming back from lock or sleep counts as activity, so the full idle time passes again.
        system.onResume = { [weak self] in self?.activity.markActive() }
        registerHotKey()
        if config.wasOn { turnOn(.manual) }

        tick()
    }

    // MARK: - User actions

    func toggle() { isOn ? turnOff(.manual) : turnOn(.manual) }

    // MARK: - On and off

    private func turnOn(_ from: Source) {
        guard !isOn else { return }
        isOn = true
        source = from
        switch from {
        case .manual:
            endsAt = nil
            config.wasOn = true   // on by hand comes back after a relaunch
        case .schedule:
            endsAt = config.schedule.currentWindowEnd(Date())
        }
        Notifier.requestAuthorization()   // for the battery safety net; asks only the first time
        lastNudge = .distantPast
        tick()
    }

    private func turnOff(_ reason: OffReason) {
        guard isOn else { return }
        isOn = false
        endsAt = nil
        config.wasOn = false
        // Off by hand or for safety inside a schedule window holds the schedule off until it ends.
        if reason != .schedule, config.scheduleEnabled { suppressedUntil = config.schedule.currentWindowEnd(Date()) }
        if reason == .battery {
            Notifier.post("Open Awake turned off", "Your battery is at \(Self.batteryFloor)% or less, so your Mac can sleep again.")
        }
        tick()
    }

    private func configChanged(from old: Config) {
        if config.shortcut != old.shortcut { registerHotKey() }
        if config.launchAtLogin != old.launchAtLogin {
            do {
                try config.launchAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            } catch {
                // Show the real state rather than a switch that didn't take.
                DispatchQueue.main.async { self.config.launchAtLogin = SMAppService.mainApp.status == .enabled }
            }
        }
        if config.scheduleEnabled != old.scheduleEnabled || config.schedule != old.schedule {
            suppressedUntil = nil
            // A schedule run follows its window; if the window moved away, it ends on the next tick.
            if isOn, source == .schedule { endsAt = config.schedule.currentWindowEnd(Date()) }
        }
    }

    private func registerHotKey() {
        hotKey = nil
        hotKey = HotKey(config.shortcut, id: 1) { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.toggle() } }
        }
    }

    // MARK: - Engine

    private func tick() {
        let now = Date()
        activity.refresh()
        update(\.canPost, InputPoster.canPost)

        followSchedule(now)
        if isOn, let endsAt, now >= endsAt {
            turnOff(source == .schedule ? .schedule : .expired)
            return
        }
        if isOn, !PowerInfo.onACPower(), let level = PowerInfo.batteryLevel(), level <= Self.batteryFloor {
            turnOff(.battery)
            return
        }

        power.hold(isOn)
        if isOn { lookActive(now) }
        updateStatus(now)
        scheduleTimer(now)
    }

    /// Ticks every 5 s: schedule windows start on the minute, nudges are a minute apart and the
    /// battery changes slowly, so that's plenty. Ticks every second only while waiting for the
    /// Accessibility switch, so the panel reacts as soon as it's turned on.
    private func scheduleTimer(_ now: Date) {
        let interval: TimeInterval = canPost ? 5 : 1
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = interval / 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func followSchedule(_ now: Date) {
        if let until = suppressedUntil, now >= until { suppressedUntil = nil }
        // On by hand stays on through a window and after it; only an off Mac is turned on.
        guard config.scheduleEnabled, suppressedUntil == nil, !isOn,
              config.schedule.currentWindowEnd(now) != nil else { return }
        turnOn(.schedule)
    }

    /// After `nudgeEvery` without real input, resets the idle timer (invisibly), then again
    /// every `nudgeEvery`. Skipped while locked, asleep or in the screensaver: chat apps show
    /// you away then anyway, and an event would dismiss the screensaver.
    private func lookActive(_ now: Date) {
        guard activity.idleSeconds >= Config.nudgeEvery,
              now.timeIntervalSince(lastNudge) >= Config.nudgeEvery,
              !system.screenLocked, !system.sessionInactive, !system.asleep, !system.screensaver
        else { return }
        lastNudge = now
        InputPoster.nudge()
    }

    private func updateStatus(_ now: Date) {
        if isOn {
            update(\.status, endsAt.map { "Until \(Format.time($0))" })
        } else if let until = suppressedUntil {
            update(\.status, "Paused until \(Format.time(until))")
        } else {
            update(\.status, nil)
        }
    }

    /// Publishes only real changes, so the tick doesn't redraw the panel needlessly.
    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppState, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}


/// Labels for times and days.
enum Format {
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    static func time(_ t: ClockTime) -> String {
        time(Calendar.current.date(bySettingHour: t.hour, minute: t.minute, second: 0, of: Date()) ?? Date())
    }

    /// "Weekdays", "Weekends", "Every day", or short names in week order: "Mon, Wed, Fri".
    static func days(_ days: Set<Int>) -> String {
        switch days {
        case [2, 3, 4, 5, 6]: return "Weekdays"
        case [1, 7]: return "Weekends"
        case Set(1...7): return "Every day"
        case []: return "No days"
        default:
            let cal = Calendar.current
            return (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }
                .filter(days.contains).map { cal.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
        }
    }
}

/// Safety-net notifications (low battery).
enum Notifier {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString,
                                                                     content: content, trigger: nil))
    }
}
