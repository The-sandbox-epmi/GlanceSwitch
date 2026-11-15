import CoreGraphics
import Foundation

/// "Pointer follows focus: it drags the mouse pointer to the target screen too, so Spaces,
/// Mission Control, and new-window placement all follow." Uses CGWarpMouseCursorPosition
/// rather than synthesizing a click/drag event — it relocates the cursor without generating
/// mouse-moved events that could be mistaken for user input by mouse-priority logic elsewhere.
public enum PointerController {
    public static func movePointer(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
        // Re-associate the mouse with the cursor position so trackpad deltas resume correctly;
        // CGWarpMouseCursorPosition alone can leave CGEvent input desynced from the new location.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    public static func synthesizeClick(at point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
