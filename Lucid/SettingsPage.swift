import AppKit
import SwiftUI

/// What you set once and rarely change, in the same panel, laid out like System Settings.
struct SettingsPage: View {
    @EnvironmentObject var state: AppState
    let back: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Settings", back: back)

            FittedForm(topEdge: 4) {
                Section("General") {
                    Toggle("Open at login", isOn: $state.config.launchAtLogin)
                    LabeledContent("Shortcut") {
                        ShortcutRecorder(shortcut: $state.config.shortcut, defaultShortcut: .lucidDefault)
                    }
                }

                Section {
                    PermissionRow(title: "Accessibility", detail: "Lets Lucid keep your chat status active.",
                                  granted: state.canPost)
                } header: {
                    Text("Permissions")
                } footer: {
                    VStack(spacing: 6) {
                        Text("Lucid turns off by itself at \(AppState.batteryFloor)% battery.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Lucid \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A standard push button that records the next key combination.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    let defaultShortcut: Shortcut
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            if shortcut != defaultShortcut && !recording {
                Button { shortcut = defaultShortcut } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless)
                    .help("Reset to \(defaultShortcut.display)")
                    .accessibilityLabel("Reset shortcut")
            }
            Button(recording ? "Type Shortcut…" : shortcut.display) { recording ? stop() : start() }
                .monospacedDigit()
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil }   // Esc cancels
            let mods = event.modifierFlags.intersection([.command, .option, .control])
            if mods.isEmpty { NSSound.beep(); return nil }  // require ⌘, ⌥ or ⌃
            shortcut = Shortcut(event: event)
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

enum Permissions {
    static func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool

    var body: some View {
        LabeledContent {
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(.secondary)
            } else {
                Button("Allow…") {
                    InputPoster.requestAccess()
                    Permissions.openAccessibility()
                }
                .help("Opens Privacy & Security in System Settings")
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}
