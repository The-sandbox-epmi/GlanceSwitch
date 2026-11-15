import AppKit
import Combine
import GlanceSwitchCore
import SwiftUI

/// Renders the "follow a dot around each screen" overlay: a small borderless, click-through
/// window that repositions itself to each calibration target point as CalibrationManager
/// advances. Lives in Matching (not App) because it's purely a view onto CalibrationManager's
/// state, with no engine wiring of its own.
final class CalibrationOverlayController {
    private var window: NSWindow?
    private var cancellable: AnyCancellable?

    func bind(to manager: CalibrationManager) {
        cancellable = manager.$state.sink { [weak self] state in
            self?.apply(state)
        }
    }

    private func apply(_ state: CalibrationManager.State) {
        switch state {
        case .idle, .finished:
            window?.orderOut(nil)
        case .running(_, let targetPoint, _, _):
            show(at: targetPoint)
        }
    }

    private func show(at quartzPoint: CGPoint) {
        // CalibrationManager's target points come from Display.frame, which is Quartz space;
        // NSWindow positioning is Cocoa space (see ScreenCoordinates).
        let point = ScreenCoordinates.cocoaPoint(fromQuartz: quartzPoint)
        let dotSize: CGFloat = 28
        if window == nil {
            let panel = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: dotSize, height: dotSize),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.level = .screenSaver
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
            panel.contentView = NSHostingView(rootView: CalibrationDotView())
            window = panel
        }

        window?.setFrameOrigin(CGPoint(x: point.x - dotSize / 2, y: point.y - dotSize / 2))
        window?.orderFrontRegardless()
    }

    func dismiss() {
        window?.orderOut(nil)
    }
}

private struct CalibrationDotView: View {
    var body: some View {
        Circle()
            .fill(Color.red)
            .frame(width: 16, height: 16)
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
    }
}
