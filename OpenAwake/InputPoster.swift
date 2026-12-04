import AppKit
import CoreGraphics
import IOKit.pwr_mgt

/// Makes the Mac look active without moving anything you can see.
///
/// Chat apps (Teams, Slack, Zoom, Discord…) decide you're away from the system's idle timer,
/// the one `CGEventSource.secondsSinceLastEventType` reads. Only a real input event resets it
/// (declaring user activity to power management doesn't), so a nudge posts a mouse-moved event
/// *at the cursor's current position*: the pointer stays put. If the system ever ignores a
/// zero-distance move, Open Awake switches to a 1‑point move and back, posted back to back, which
/// lands within a single frame. Posting events needs Accessibility.
@MainActor
enum InputPoster {
    private static let source = CGEventSource(stateID: .hidSystemState)

    /// When we last nudged, so ActivityMonitor can tell our event from real input.
    private(set) static var lastPosted = Date.distantPast
    /// Set once an in-place event turns out not to reset the idle timer.
    private static var needsMicroMove = false

    static var canPost: Bool { CGPreflightPostEventAccess() }

    /// Shows the system prompt and adds Open Awake to the Accessibility list.
    static func requestAccess() {
        if !canPost { CGRequestPostEventAccess() }
    }

    static func nudge() {
        // Keeps the display awake and the screen from locking; doesn't fool chat apps by itself.
        var id: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Open Awake" as CFString, kIOPMUserActiveLocal, &id)
        guard canPost, let here = CGEvent(source: nil)?.location else { return }
        lastPosted = Date()
        if needsMicroMove {
            post(at: CGPoint(x: here.x + (here.x >= 1 ? -1 : 1), y: here.y))
            post(at: here)
            return
        }
        post(at: here)
        // The idle timer updates asynchronously; check it shortly after.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if systemIdleSeconds() > 0.6 { needsMicroMove = true }
        }
    }

    static func systemIdleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    private static func post(at p: CGPoint) {
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }
}
