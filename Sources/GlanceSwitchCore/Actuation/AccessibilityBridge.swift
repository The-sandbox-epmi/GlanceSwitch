import ApplicationServices
import AppKit
import Foundation

/// Thin wrapper around the raw Accessibility (AX) API calls Type needs. Kept separate from
/// FocusManager so the "which window/pane to target" policy stays readable and this file
/// stays a dumb, testable-by-inspection set of C-API calls.
public enum AccessibilityBridge {
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Prompts the user via the system Accessibility consent dialog if not yet trusted.
    @discardableResult
    public static func requestTrust() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public static func windows(forPID pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        guard result == .success, let windows = value as? [AXUIElement] else { return [] }
        return windows
    }

    public static func focusedWindow(forPID pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value)
        guard result == .success, let value else { return nil }
        return (value as! AXUIElement)
    }

    /// Raises the window and activates its owning app — the core of Type's "raise(w)"
    /// rather than synthesizing a click.
    @discardableResult
    public static func raise(window: AXUIElement, ownerPID: pid_t) -> Bool {
        let raiseResult = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)

        if let app = NSRunningApplication(processIdentifier: ownerPID) {
            app.activate(options: [])
        }
        return raiseResult == .success
    }

    public static func frame(of window: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success else {
            return nil
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    /// Returns the deepest AX element at a screen point — used for pane-level targeting
    /// in split-capable apps (terminals, editors).
    public static func element(atGlobalPoint point: CGPoint, pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        var element: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &element)
        guard result == .success else { return nil }
        return element
    }

    /// Tries to focus an element directly via AX. Some terminals/editors don't honor this
    /// for individual panes — FocusManager falls back to a synthetic click when it returns false.
    @discardableResult
    public static func focus(element: AXUIElement) -> Bool {
        AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }
}
