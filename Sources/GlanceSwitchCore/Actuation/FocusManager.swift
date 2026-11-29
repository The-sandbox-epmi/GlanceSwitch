import AppKit
import ApplicationServices
import Foundation

/// Type: turns a committed Match/Stability decision ("switch to this display") into an
/// actual focus change via the Accessibility API: raises the last window used on that
/// display, then applies pointer-follows-focus and whole-window-vs-pane targeting.
public final class FocusManager {
    private let registry: WindowRegistry
    private let settings: SettingsStore

    public init(registry: WindowRegistry, settings: SettingsStore) {
        self.registry = registry
        self.settings = settings
    }

    @discardableResult
    public func focus(_ display: Display) -> Bool {
        guard let (pid, window) = registry.lastWindow(for: display) else {
            // Nothing remembered for this display yet — nothing to raise. The user will
            // need to interact with that display once so WindowRegistry can learn it.
            return false
        }

        guard AccessibilityBridge.raise(window: window, ownerPID: pid) else { return false }

        if settings.pointerFollowsFocus {
            let target = pointerTarget(forWindow: window, on: display)
            PointerController.movePointer(to: target)
        }

        applyGranularity(window: window, pid: pid, display: display)
        return true
    }

    /// Browsers/chat/docs get whole-window focus only — a page region can't steal it.
    /// Terminals/editors (SupportedPaneApps) get pane-level targeting via AX, falling back
    /// to a synthetic click at the target point for the apps that don't expose panes to AX,
    /// unless the user has toggled that fallback off.
    private func applyGranularity(window: AXUIElement, pid: pid_t, display: Display) {
        guard let app = NSRunningApplication(processIdentifier: pid),
              SupportedPaneApps.supportsPaneTargeting(bundleIdentifier: app.bundleIdentifier) else {
            return
        }

        let point = pointerTarget(forWindow: window, on: display)
        guard let element = AccessibilityBridge.element(atGlobalPoint: point, pid: pid) else { return }

        if !AccessibilityBridge.focus(element: element), settings.paneClickFallbackEnabled {
            PointerController.synthesizeClick(at: point)
        }
    }

    /// Where to park the pointer / probe for a pane element: the center of the remembered
    /// window if it's still within the target display, otherwise the display's center.
    private func pointerTarget(forWindow window: AXUIElement, on display: Display) -> CGPoint {
        if let frame = AccessibilityBridge.frame(of: window), display.frame.intersects(frame) {
            return CGPoint(x: frame.midX, y: frame.midY)
        }
        return CGPoint(x: display.frame.midX, y: display.frame.midY)
    }
}
