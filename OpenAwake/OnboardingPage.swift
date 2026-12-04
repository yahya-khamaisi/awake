import AppKit
import SwiftUI

enum Onboarding {
    private static let key = "onboarding.completed"

    static var isComplete: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    private static var panel: GlassPanel?

    /// On first launch, shows the welcome page in a glass panel under the menu bar.
    /// (MenuBarExtra has no public API to open its own panel, and on recent macOS the
    /// status item is hosted out of process, so we present the same page ourselves.)
    @MainActor static func presentIfNeeded() {
        guard !isComplete else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let page = OnboardingPage(done: finish).environmentObject(AppState.shared)
            let panel = GlassPanel(rootView: page.frame(width: Metrics.width).focusEffectDisabled())
            panel.showUnderMenuBar()
            self.panel = panel
        }
    }

    @MainActor static func finish() {
        isComplete = true
        panel?.close()
        panel = nil
    }
}

/// First run: the name, the one permission, and a button.
struct OnboardingPage: View {
    @EnvironmentObject var state: AppState
    let done: () -> Void

    var body: some View {
        PageScroll {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                Text("Open Awake").font(.system(size: 15, weight: .semibold))
                Text("Keeps your Mac awake and you active.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)

            Module {
                Row(title: "Accessibility") { PermissionStatus(granted: state.canPost) }
                    .help("Lets chat apps see you as active. Your cursor never moves.")
            }

            HStack {
                Spacer()
                Button(state.canPost ? "Done" : "Later", action: done)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
            }
            .padding(.top, 4)
        }
    }
}
