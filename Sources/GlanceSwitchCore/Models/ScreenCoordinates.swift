import AppKit
import CoreGraphics

/// Converts between the two screen-coordinate systems macOS APIs use:
///
///   - Cocoa space: origin at the bottom-left of the primary display, y increases upward.
///     `NSScreen.frame`, `NSEvent.mouseLocation`, and `NSWindow` positioning all use this.
///   - Quartz space: origin at the top-left of the primary display, y increases downward.
///     `AXUIElement` position/size attributes, `CGEvent`, and `CGWarpMouseCursorPosition`
///     all use this — which is also what `Display.frame` is built in (see Display.swift).
///
/// Everything in GlanceSwitchCore that touches screen geometry should be in Quartz space;
/// this is the only place Cocoa space should leak in or out.
public enum ScreenCoordinates {
    public static func quartzPoint(fromCocoa point: CGPoint) -> CGPoint {
        flippedVertically(point)
    }

    public static func cocoaPoint(fromQuartz point: CGPoint) -> CGPoint {
        flippedVertically(point)
    }

    /// Both conversions are the same flip around the primary display's height.
    private static func flippedVertically(_ point: CGPoint) -> CGPoint {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return point }
        return CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
