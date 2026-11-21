import AppKit
import ServiceManagement
import UserNotifications

/// The controller. Lucid is one switch: while it's on, the Mac and its display stay awake and
/// chat apps see you as active. It's turned on by hand (for a duration) or by the schedule.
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
    /// Header subtitle: time left, the schedule's end, or when it next turns on.
    @Published private(set) var status = ""
    /// 0…1 for the header ring: share of a timed run still to go; full otherwise.
    @Published private(set) var progress = 0.0
    /// "1:42" for the menu bar, only while a timed run started by hand is on.
    @Published private(set) var timeLeft: String?
    /// The duration segment to highlight: the running one, or nil when off or on by schedule.
    @Published private(set) var activeDuration: Int?
    @Published private(set) var canPost = InputPoster.canPost

    private enum Source { case manual, schedule }
    private enum OffReason { case manual, expired, schedule, battery }

    /// Turns off at or below this battery level, on battery.
    static let batteryFloor = 10

    private var source = Source.manual
    private var startedAt = Date()
    private var endsAt: Date?
    /// Turned off by hand (or by the safety net) during a schedule window: stay off until it ends.
    private var suppressedUntil: Date?
    private var wasInWindow = false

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

        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    // MARK: - User actions

    func toggle() { isOn ? turnOff(.manual) : turnOn(.manual) }

    /// A tap on a duration: remembers it and turns on (or restarts the countdown) by hand.
    func choose(duration minutes: Int) {
        config.duration = minutes
        turnOn(.manual, restart: true)
    }

    // MARK: - On and off

    private func turnOn(_ from: Source, restart: Bool = false) {
        guard !isOn || restart else { return }
        let now = Date()
        isOn = true
        source = from
        startedAt = now
        switch from {
        case .manual:
            endsAt = config.duration > 0 ? now.addingTimeInterval(TimeInterval(config.duration * 60)) : nil
            config.wasOn = config.duration == 0   // only open-ended runs come back after a relaunch
        case .schedule:
            endsAt = config.schedule.currentWindowEnd(now)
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
            Notifier.post("Lucid turned off", "Your battery is at \(Self.batteryFloor)% or less, so your Mac can sleep again.")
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
    }

    private func followSchedule(_ now: Date) {
        if let until = suppressedUntil, now >= until { suppressedUntil = nil }
        let windowEnd = config.scheduleEnabled ? config.schedule.currentWindowEnd(now) : nil
        let windowStarted = windowEnd != nil && !wasInWindow
        wasInWindow = windowEnd != nil
        guard let windowEnd, suppressedUntil == nil else { return }
        if !isOn {
            turnOn(.schedule)
        } else if windowStarted, source == .manual, let end = endsAt, end < windowEnd {
            // A short run by hand that's on when the window opens hands over to the schedule.
            // (A duration picked inside the window is left alone.)
            source = .schedule
            startedAt = now
            endsAt = windowEnd
        }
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
        guard isOn else {
            update(\.progress, 0)
            update(\.timeLeft, nil)
            update(\.activeDuration, nil)
            update(\.status, offStatus(now))
            return
        }
        update(\.activeDuration, source == .manual ? config.duration : nil)
        guard let endsAt else {
            update(\.progress, 1)
            update(\.timeLeft, nil)
            update(\.status, "Until you turn it off")
            return
        }
        let left = max(0, endsAt.timeIntervalSince(now))
        update(\.progress, left / max(1, endsAt.timeIntervalSince(startedAt)))
        if source == .schedule {
            update(\.timeLeft, nil)
            update(\.status, "On until \(Format.time(endsAt)) · by schedule")
        } else {
            update(\.timeLeft, Format.clock(left))
            update(\.status, "\(Format.left(left)) left · ends \(Format.time(endsAt))")
        }
    }

    private func offStatus(_ now: Date) -> String {
        guard config.scheduleEnabled else { return "Your Mac sleeps as usual" }
        if let until = suppressedUntil { return "Schedule paused until \(Format.time(until))" }
        guard let next = config.schedule.nextStart(after: now) else { return "Your Mac sleeps as usual" }
        let cal = Calendar.current
        let day = cal.isDateInToday(next) ? "today" : cal.isDateInTomorrow(next) ? "tomorrow"
            : cal.weekdaySymbols[cal.component(.weekday, from: next) - 1]
        return "Turns on \(day) at \(Format.time(next))"
    }

    /// Publishes only real changes, so the tick doesn't redraw the panel needlessly.
    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppState, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}


/// Labels for times and durations.
enum Format {
    /// "1:42" for the menu bar.
    static func clock(_ t: TimeInterval) -> String {
        let m = Int((t / 60).rounded(.up))
        return String(format: "%d:%02d", m / 60, m % 60)
    }

    /// "1h 42m", "12m", "40s".
    static func left(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        if s < 60 { return "\(s)s" }
        let m = Int((t / 60).rounded(.up))
        return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// The segmented control's labels: 30m, 1h, 2h, 4h, ∞.
    static func duration(_ minutes: Int) -> String {
        minutes == 0 ? "∞" : minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h"
    }

    static func durationName(_ minutes: Int) -> String {
        minutes == 0 ? "Until turned off" : minutes < 60 ? "\(minutes) minutes"
            : minutes == 60 ? "1 hour" : "\(minutes / 60) hours"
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
