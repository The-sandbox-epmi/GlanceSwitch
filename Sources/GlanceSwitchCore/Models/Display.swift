import AppKit
import CoreGraphics

/// Wraps a display with a stable identity we can key calibration/window-memory data on.
/// CGDirectDisplayID is stable across a session but can change across reboots/reconnects,
/// which is why CalibrationStore also keys by a human-readable name for recalibration prompts.
///
/// `frame` is in Quartz global-display coordinates (origin top-left, y increasing downward) —
/// the same space as AXUIElement position/size attributes and CGEvent/CGWarpMouseCursorPosition.
/// We deliberately build it from `CGDisplayBounds` rather than `NSScreen.frame`, which is
/// Cocoa space (origin bottom-left, y increasing upward): mixing the two silently breaks any
/// `frame.contains(point)` check against an AX-derived window frame, which is exactly how
/// WindowRegistry ends up with no window recorded for a display.
public struct Display: Identifiable, Hashable {
    public let id: CGDirectDisplayID
    public let frame: CGRect
    public let name: String

    public init(id: CGDirectDisplayID, frame: CGRect, name: String) {
        self.id = id
        self.frame = frame
        self.name = name
    }

    public static func current() -> [Display] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                return nil
            }
            return Display(id: number, frame: CGDisplayBounds(number), name: screen.localizedName)
        }
    }

    /// Nearest display to a point in Quartz global-display coordinates.
    public static func display(containing point: CGPoint, in displays: [Display]) -> Display? {
        displays.first { $0.frame.contains(point) }
    }
}
