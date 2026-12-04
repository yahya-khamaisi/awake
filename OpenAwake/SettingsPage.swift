import AppKit
import SwiftUI

/// What you set once and rarely change.
struct SettingsPage: View {
    @EnvironmentObject var state: AppState
    let back: () -> Void

    var body: some View {
        PageScroll {
            PageHeader(title: "Settings", back: back)
            Module {
                ToggleRow(title: "Open at Login", isOn: $state.config.launchAtLogin)
                Row(title: "Shortcut") {
                    ShortcutRecorder(shortcut: $state.config.shortcut, defaultShortcut: .appDefault)
                }
                Row(title: "Accessibility") { PermissionStatus(granted: state.canPost) }
                    .help("Lets chat apps see you as active")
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
            Button(recording ? "Type…" : shortcut.display) { recording ? stop() : start() }
                .monospacedDigit()
                .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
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

/// "Allow" until Accessibility is granted, then a check.
struct PermissionStatus: View {
    let granted: Bool
    var body: some View {
        if granted {
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.multicolor)
                .accessibilityLabel("Allowed")
        } else {
            AllowButton()
        }
    }
}

struct AllowButton: View {
    var body: some View {
        Button("Allow") {
            InputPoster.requestAccess()
            Permissions.openAccessibility()
        }
        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
        .help("Opens Privacy & Security in System Settings")
    }
}
