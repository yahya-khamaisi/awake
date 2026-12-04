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

/// The switch, and the schedule folded into one line until it's opened.
struct MainPage: View {
    @EnvironmentObject var state: AppState
    let openSettings: () -> Void

    var body: some View {
        PageScroll {
            PanelTitle(text: "Open Awake")
            AwakeModule()
            ScheduleModule()
            HStack(spacing: 2) {
                Spacer()
                FooterButton(symbol: "gearshape", label: "Settings", action: openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                FooterButton(symbol: "power", label: "Quit Open Awake") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
            .frame(height: 30)
        }
    }
}

/// A Control Center–style round button and the switch.
struct AwakeModule: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Module {
            HStack(spacing: 10) {
                Button { state.toggle() } label: {
                    Image(systemName: state.isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(state.isOn ? Color.white : Color.primary)
                        .frame(width: 30, height: 30)
                        .background(state.isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                                    in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)   // the switch says the same

                VStack(alignment: .leading, spacing: 1) {
                    Text("Awake")
                    if let status = state.status {
                        Text(status).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Spacer(minLength: 8)
                Toggle("Awake", isOn: Binding(get: { state.isOn }, set: { _ in state.toggle() }))
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
                    .help("\(state.config.shortcut.display)")
            }
            .padding(.horizontal, Metrics.inset)
            .frame(minHeight: Metrics.tallRow + 4)
            .animation(.snappy(duration: 0.2), value: state.isOn)

            if !state.canPost {
                Divider().padding(.horizontal, Metrics.inset)
                Row(title: "Accessibility") {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    AllowButton()
                }
                .help("Lets chat apps see you as active")
            }
        }
    }
}

/// One line when closed: "Schedule  Weekdays · 9:00 – 17:30". Opens to days and hours.
struct ScheduleModule: View {
    @EnvironmentObject var state: AppState
    #if DEBUG
    @State private var expanded = CommandLine.arguments.contains("expanded")   // design preview
    #else
    @State private var expanded = false
    #endif

    var body: some View {
        let enabled = state.config.scheduleEnabled
        Module {
            HStack(spacing: 8) {
                Button { withAnimation(.snappy(duration: 0.25)) { expanded.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text("Schedule")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                        }
                        if enabled && !expanded {
                            Text(summary).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schedule")
                .accessibilityValue(enabled ? summary : "Off")
                .accessibilityHint(expanded ? "Hides days and hours" : "Shows days and hours")

                Toggle("Schedule", isOn: Binding(get: { enabled }, set: { on in
                    withAnimation(.snappy(duration: 0.25)) {
                        state.config.scheduleEnabled = on
                        expanded = on   // opens to set it up; closes when turned off
                    }
                }))
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            .padding(.horizontal, Metrics.inset)
            .frame(minHeight: enabled && !expanded ? Metrics.tallRow : Metrics.row + 6)

            if expanded {
                VStack(spacing: 10) {
                    DayPicker(days: $state.config.scheduleDays)
                    HStack(spacing: 6) {
                        DatePicker("From", selection: clockBinding($state.config.scheduleFrom),
                                   displayedComponents: .hourAndMinute)
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary).accessibilityHidden(true)
                        DatePicker("To", selection: clockBinding($state.config.scheduleTo),
                                   displayedComponents: .hourAndMinute)
                    }
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .fixedSize()
                }
                .padding(.horizontal, Metrics.inset)
                .padding(.top, 2)
                .padding(.bottom, 10)
                .opacity(enabled ? 1 : 0.5)
                .transition(.opacity)
            }
        }
    }

    private var summary: String {
        let c = state.config
        return "\(Format.days(c.scheduleDays)) · \(Format.time(c.scheduleFrom)) – \(Format.time(c.scheduleTo))"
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
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 24)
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
