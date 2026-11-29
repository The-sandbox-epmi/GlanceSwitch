import AppKit
import GlanceSwitchCore
import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var engine: GlanceSwitchEngine
    @ObservedObject var settings: SettingsStore
    @State private var showingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PoseDebugRow(pose: engine.latestPose)
                .padding(.horizontal, 12)
                .padding(.top, 10)

            OnboardingHintRow(engine: engine)
                .padding(.horizontal, 12)

            Divider()

            Toggle(isOn: Binding(
                get: { settings.paused },
                set: { _ in engine.togglePause() }
            )) {
                HStack {
                    Text("Paused")
                    Spacer()
                    Text("⇧⌘G")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .keyboardShortcut("g", modifiers: [.shift, .command])

            Button("Run Calibration…") { engine.runCalibration() }
                .padding(.horizontal, 12)

            Button("Settings…") { showingSettings = true }
                .padding(.horizontal, 12)

            Divider()

            Button("Quit Glance Switch") { NSApp.terminate(nil) }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
        .frame(width: 280)
        .sheet(isPresented: $showingSettings) {
            SettingsView(settings: settings, engine: engine)
        }
    }
}

/// The raw pose signal, shown live (e.g. yaw −12.4°, pitch 3.1°).
private struct PoseDebugRow: View {
    let pose: PoseSample?

    var body: some View {
        HStack {
            Image(systemName: "eye.fill")
            if let pose {
                Text(String(format: "yaw %.1f°  pitch %.1f°", pose.yaw, pose.pitch))
                    .font(.system(.caption, design: .monospaced))
            } else {
                Text("No face detected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Walks the user through the one-time setup this app needs before gaze switching does
/// anything visible: permissions, then calibration, then "touch" each display once so
/// WindowRegistry has something to raise there. Shows exactly one step at a time —
/// whichever is the next blocking one — rather than a static wall of instructions.
private struct OnboardingHintRow: View {
    @ObservedObject var engine: GlanceSwitchEngine

    var body: some View {
        if let hint {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(.blue)
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hint: String? {
        if engine.calibrationFailed {
            return "Calibration didn't see your face. Check the camera and lighting, then run it again."
        }
        if engine.hasEverFocusedSuccessfully {
            return nil
        }
        if !engine.isCameraAuthorized {
            return "Grant Camera access in System Settings so Glance Switch can see which way you're facing."
        }
        if !engine.isAccessibilityTrusted {
            return "Grant Accessibility access in System Settings so Glance Switch can move keyboard focus."
        }
        if !engine.hasCalibration {
            return "Run Calibration below, then follow the dot with your eyes on each screen."
        }
        return "Click into a window on each display once so Glance Switch knows what to focus there — then look between screens."
    }
}
