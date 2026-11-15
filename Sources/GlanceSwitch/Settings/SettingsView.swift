import AppKit
import GlanceSwitchCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var engine: GlanceSwitchEngine

    var body: some View {
        Form {
            Section("Stability") {
                LabeledSlider(label: "Dwell threshold", value: $settings.dwellMs, range: 100...800, unit: "ms")
                LabeledSlider(label: "Typing guard", value: $settings.typingGuardMs, range: 500...4000, unit: "ms")
                LabeledSlider(label: "Mouse cooldown", value: $settings.mouseCooldownMs, range: 300...3000, unit: "ms")
                LabeledSlider(label: "Boundary hysteresis", value: $settings.hysteresisDegrees, range: 0...10, unit: "°")
            }

            Section("Targeting") {
                Toggle("Pointer follows focus", isOn: $settings.pointerFollowsFocus)
                Toggle("Click fallback for unsupported panes", isOn: $settings.paneClickFallbackEnabled)
            }

            Section("Learning") {
                Toggle("Refine mapping from clicks", isOn: $settings.onlineLearningEnabled)
                if !engine.degradedDisplays.isEmpty {
                    ForEach(engine.degradedDisplays) { display in
                        HStack {
                            Text("Focus often misses on \(display.name)")
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("Recalibrate") { engine.runCalibration() }
                        }
                    }
                }
            }

            Section("Permissions") {
                PermissionRow(label: "Camera", granted: engine.isCameraAuthorized)
                PermissionRow(label: "Accessibility", granted: engine.isAccessibilityTrusted)
            }

            Section {
                Button("Run Calibration…") { engine.runCalibration() }
            }
        }
        .padding()
        .frame(width: 420)
    }
}

private struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(label)
                Spacer()
                Text("\(Int(value)) \(unit)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $value, in: range)
        }
    }
}

private struct PermissionRow: View {
    let label: String
    let granted: Bool

    var body: some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(granted ? .green : .orange)
            Text(label)
            Spacer()
            if !granted {
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
                }
            }
        }
    }
}
