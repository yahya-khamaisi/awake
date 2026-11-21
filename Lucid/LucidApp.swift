import AppKit
import SwiftUI

/// Lucid lives entirely in one menu-bar panel: no Dock icon, no windows.
@main
struct LucidApp: App {
    @StateObject private var state = AppState.shared

    init() {
        #if DEBUG
        if DesignPreview.runIfRequested() { return }
        #endif
        Onboarding.presentIfNeeded()
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: state.isOn ? "moon.fill" : "moon")
                    .opacity(state.isOn ? 1 : 0.5)
                if let left = state.timeLeft {
                    Text(left).monospacedDigit()
                }
            }
            .accessibilityLabel(state.isOn ? "Lucid, on" : "Lucid, off")
        }
        .menuBarExtraStyle(.window)
    }
}

extension AppState {
    static let shared = AppState()
}

#if DEBUG
/// `-preview [main|settings|onboarding|all] [light|dark]` shows the panel in a borderless,
/// menu-like window so it can be captured for design review without the menu bar.
enum DesignPreview {
    /// Returns true when running as a design preview.
    @discardableResult
    @MainActor static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard args.contains("-preview") else { return false }
        let pages: [PanelPage] = args.contains("settings") ? [.settings]
            : args.contains("onboarding") ? [.onboarding]
            : args.contains("all") ? [.main, .settings] : [.main]
        DispatchQueue.main.async {
            if args.contains("schedule") { AppState.shared.config.scheduleEnabled = true }
            if args.contains("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
            if args.contains("light") { NSApp.appearance = NSAppearance(named: .aqua) }
            for page in pages {
                let panel = GlassPanel(rootView: PanelView(initialPage: page).environmentObject(AppState.shared))
                panel.title = "Lucid \(page)"
                panel.hasShadow = false   // keep captures to exactly what the app draws
                panel.showUnderMenuBar()
            }
        }
        return true
    }
}
#endif
