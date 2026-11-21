import Foundation

/// A time of day, minute precision.
struct ClockTime: Codable, Equatable, Hashable {
    var hour: Int
    var minute: Int
    var minutes: Int { hour * 60 + minute }
}

/// Everything the user can configure. Persisted as JSON in UserDefaults.
struct Config: Codable, Equatable {
    /// How long Lucid stays on when turned on by hand, in minutes; 0 means until turned off.
    var duration = 0

    var scheduleEnabled = false
    var scheduleDays: Set<Int> = [2, 3, 4, 5, 6]   // Calendar weekdays, 1 = Sunday
    var scheduleFrom = ClockTime(hour: 9, minute: 0)
    var scheduleTo = ClockTime(hour: 17, minute: 30)

    var shortcut = Shortcut.lucidDefault
    var launchAtLogin = false
    /// On by hand when Lucid quit; restored at launch.
    var wasOn = false

    /// The durations in the panel's segmented control, in minutes.
    static let durations = [30, 60, 120, 240, 0]
    /// Seconds without real input before a nudge, and between nudges. Chat apps mark you
    /// away after about 5 minutes, so once a minute keeps well clear of that.
    static let nudgeEvery: TimeInterval = 60

    var schedule: Schedule { Schedule(from: scheduleFrom, to: scheduleTo, days: scheduleDays) }

    private static let key = "config.v1"

    /// Decodes whatever is stored over the defaults, so settings added later don't reset the rest.
    /// Keys from older versions are ignored.
    static func load() -> Config {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stored = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let baseData = try? JSONEncoder().encode(Config()),
              var base = (try? JSONSerialization.jsonObject(with: baseData)) as? [String: Any]
        else { return Config() }
        base.merge(stored) { _, new in new }
        guard let merged = try? JSONSerialization.data(withJSONObject: base),
              let config = try? JSONDecoder().decode(Config.self, from: merged)
        else { return Config() }
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
