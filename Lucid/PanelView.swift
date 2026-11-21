import AppKit
import SwiftUI

enum PanelPage: Hashable {
    case onboarding, main, settings
}

/// The whole app UI: one menu-bar panel. Settings slides in over the main page.
struct PanelView: View {
    @State var page: PanelPage
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(initialPage: PanelPage? = nil) {
        _page = State(initialValue: initialPage ?? (Onboarding.isComplete ? .main : .onboarding))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                switch page {
                case .onboarding:
                    OnboardingPage(done: {
                        Onboarding.finish()
                        go(.main)
                    })
                case .main:
                    MainPage(openSettings: { go(.settings) })
                case .settings:
                    SettingsPage(back: { go(.main) })
                }
            }
            .id(page)
            .transition(transition)
        }
        .frame(width: Metrics.width)
        .clipped()
        .focusEffectDisabled()   // no focus ring on the first control when the panel opens
    }

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading),
                           removal: .move(edge: forward ? .leading : .trailing)).combined(with: .opacity)
    }

    private func go(_ next: PanelPage) {
        forward = next == .settings
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.28)) { page = next }
    }
}

// MARK: - Main page

/// The switch and its duration, and the schedule.
struct MainPage: View {
    @EnvironmentObject var state: AppState
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            FittedForm {
                Section {
                    Header()
                    DurationPicker()
                    if !state.canPost {
                        LabeledContent {
                            Button("Allow…") {
                                InputPoster.requestAccess()
                                Permissions.openAccessibility()
                            }
                        } label: {
                            Label {
                                Text("Allow Accessibility")
                                Text("So chat apps see you as active, not just awake.")
                            } icon: { IconTile(symbol: "exclamationmark.triangle.fill", tint: .yellow) }
                        }
                    }
                }

                Section("Schedule") {
                    Toggle(isOn: $state.config.scheduleEnabled) {
                        Label { Text("Turn on automatically") } icon: { IconTile(symbol: "calendar", tint: .orange) }
                    }
                    if state.config.scheduleEnabled {
                        DayPicker(days: $state.config.scheduleDays)
                        LabeledContent("Hours") {
                            HStack(spacing: 4) {
                                DatePicker("From", selection: clockBinding($state.config.scheduleFrom),
                                           displayedComponents: .hourAndMinute)
                                Text("–").foregroundStyle(.secondary).accessibilityHidden(true)
                                DatePicker("To", selection: clockBinding($state.config.scheduleTo),
                                           displayedComponents: .hourAndMinute)
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            }

            Divider()
            HStack(spacing: 12) {
                Text("\(state.config.shortcut.display) turns Lucid on or off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                FooterButton(symbol: "gearshape", label: "Settings", action: openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                FooterButton(symbol: "power", label: "Quit Lucid") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
            // Optical alignment: the caption's first glyph carries ~1pt of side bearing, and the
            // icons sit centred in 28pt hit targets (~4pt each side), so pull both onto the 30pt row edge.
            .padding(.leading, Metrics.contentInset - 1)
            .padding(.trailing, Metrics.contentInset - 6)
            .padding(.vertical, 6)
        }
    }
}

/// Ring, name, state and the main switch, in the Wi‑Fi / Bluetooth style.
struct Header: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 10) {
            Gauge(value: state.progress) {
                EmptyView()
            } currentValueLabel: {
                Image(systemName: state.isOn ? "moon.fill" : "moon")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(state.isOn ? Color.accentColor : Color.secondary)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(state.isOn ? Color.accentColor : Color.secondary)
            .scaleEffect(0.62)
            .frame(width: 36, height: 36)
            .animation(.linear(duration: 0.25), value: state.progress)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(state.isOn ? "Lucid is on" : "Lucid is off").font(.headline)
                Text(state.status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Toggle("Lucid", isOn: Binding(get: { state.isOn }, set: { _ in state.toggle() }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

/// 30m · 1h · 2h · 4h · ∞. Shows the running duration; a tap turns Lucid on for that long.
struct DurationPicker: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Picker("Duration", selection: Binding(get: { state.activeDuration ?? -1 },
                                              set: { state.choose(duration: $0) })) {
            ForEach(Config.durations, id: \.self) { minutes in
                Text(Format.duration(minutes))
                    .accessibilityLabel(Format.durationName(minutes))
                    .tag(minutes)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .help(state.isOn ? "Restarts the countdown from now." : "Turns Lucid on for this long.")
    }
}

/// Seven pills, in the order of the user's week. Selected days are filled with the accent colour.
struct DayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        let cal = Calendar.current
        let order = (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }
        HStack(spacing: 4) {
            ForEach(order, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.remove(day) } else { days.insert(day) }
                } label: {
                    Text(cal.veryShortWeekdaySymbols[day - 1])
                        .font(.caption.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .foregroundStyle(on ? Color.white : Color.secondary)
                        .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                                    in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(cal.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Binds a DatePicker (hour and minute) to a ClockTime.
func clockBinding(_ time: Binding<ClockTime>) -> Binding<Date> {
    Binding(
        get: { Calendar.current.date(bySettingHour: time.wrappedValue.hour, minute: time.wrappedValue.minute,
                                     second: 0, of: Date()) ?? Date() },
        set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            time.wrappedValue = ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0)
        })
}
