import AppKit
import Foundation

/// Watches global keyboard and mouse/trackpad activity so DebounceEngine can implement
/// the typing guard and mouse-priority rules. Uses NSEvent's global monitor rather than
/// a raw CGEventTap — we only need "did an event of this type happen," not to inspect or
/// consume the event, and the global monitor doesn't require Input Monitoring permission
/// (Accessibility trust is enough, which we need anyway for Type).
public final class ActivityMonitor {
    public var onKeyActivity: (() -> Void)?
    public var onMouseActivity: (() -> Void)?

    private var keyMonitor: Any?
    private var mouseMonitor: Any?

    public init() {}

    public func start() {
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
            self?.onKeyActivity?()
        }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .scrollWheel]
        ) { [weak self] _ in
            self?.onMouseActivity?()
        }
    }

    public func stop() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        keyMonitor = nil
        mouseMonitor = nil
    }

    /// Separate global monitor on left-mouse-up, used only to feed Match's online learning
    /// (you look where you click) — distinct from the monitors above because this one
    /// needs the click location, not just the fact that a click happened.
    public static func addClickLocationObserver(_ handler: @escaping (CGPoint) -> Void) -> Any? {
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { _ in
            handler(NSEvent.mouseLocation)
        }
    }
}
