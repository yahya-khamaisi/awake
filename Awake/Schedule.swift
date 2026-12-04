import Foundation

/// A weekly window: on the chosen days from `from` to `to`. Overnight windows (22:00–06:00)
/// belong to the day they start on.
struct Schedule: Equatable {
    let from: ClockTime
    let to: ClockTime
    let days: Set<Int>
    var calendar = Calendar.current

    static func == (a: Schedule, b: Schedule) -> Bool {
        a.from == b.from && a.to == b.to && a.days == b.days
    }

    private var overnight: Bool { from.minutes > to.minutes }

    /// The end of the window `now` is in, or nil when it's outside every window.
    func currentWindowEnd(_ now: Date) -> Date? {
        guard from != to else { return nil }
        let today = calendar.startOfDay(for: now)
        let m = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let weekday = calendar.component(.weekday, from: now)
        if !overnight {
            guard days.contains(weekday), m >= from.minutes, m < to.minutes else { return nil }
            return at(to, on: today)
        }
        if m >= from.minutes, days.contains(weekday) {
            return at(to, on: calendar.date(byAdding: .day, value: 1, to: today)!)
        }
        let yesterday = weekday == 1 ? 7 : weekday - 1
        if m < to.minutes, days.contains(yesterday) { return at(to, on: today) }
        return nil
    }

    func isInWindow(_ now: Date) -> Bool { currentWindowEnd(now) != nil }

    /// Next start of a window after `now`, within the coming week.
    func nextStart(after now: Date) -> Date? {
        guard from != to else { return nil }
        for offset in 0..<8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  days.contains(calendar.component(.weekday, from: day)) else { continue }
            let start = at(from, on: day)
            if start > now { return start }
        }
        return nil
    }

    private func at(_ time: ClockTime, on day: Date) -> Date {
        calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day) ?? day
    }
}
