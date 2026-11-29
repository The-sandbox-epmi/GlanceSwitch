import AppKit
import ApplicationServices
import Foundation

/// Remembers the last window used on each display.
///
/// Entries are refreshed on app activation (NSWorkspace) by checking which display the
/// newly-focused window's frame falls on. AXUIElement references are opaque proxies that
/// can outlive a closed window, so `lastWindow(for:)` always re-validates by re-reading
/// the window's frame before handing it back.
public final class WindowRegistry {
    private struct Entry {
        let pid: pid_t
        let window: AXUIElement
    }

    private var lastWindowByDisplay: [CGDirectDisplayID: Entry] = [:]
    private var observer: NSObjectProtocol?

    public init() {}

    public func startObserving(displays: @escaping () -> [Display]) {
        // NSWorkspace posts its own notifications (app activation, sleep/wake, etc.) on its
        // dedicated notification center, not NotificationCenter.default — using the wrong
        // one means this observer silently never fires.
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self.recordActiveWindow(pid: app.processIdentifier, displays: displays())
        }
    }

    public func stopObserving() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    private func recordActiveWindow(pid: pid_t, displays: [Display]) {
        guard let window = AccessibilityBridge.focusedWindow(forPID: pid),
              let frame = AccessibilityBridge.frame(of: window) else { return }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard let display = Display.display(containing: center, in: displays) else { return }
        lastWindowByDisplay[display.id] = Entry(pid: pid, window: window)
    }

    public func lastWindow(for display: Display) -> (pid: pid_t, window: AXUIElement)? {
        guard let entry = lastWindowByDisplay[display.id] else { return nil }
        // Re-validate: a stale AXUIElement for a closed window fails attribute reads.
        guard AccessibilityBridge.frame(of: entry.window) != nil else {
            lastWindowByDisplay.removeValue(forKey: display.id)
            return nil
        }
        return (entry.pid, entry.window)
    }
}
