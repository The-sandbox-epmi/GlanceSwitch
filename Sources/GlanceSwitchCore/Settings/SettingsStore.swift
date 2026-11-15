import Foundation
import Combine

/// All user-tunable knobs from the "debounce / stability" layer, backed by UserDefaults
/// so they survive relaunches and can be edited from SettingsView without plumbing.
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()

    private enum Key {
        static let dwellMs = "dwellMs"
        static let typingGuardMs = "typingGuardMs"
        static let mouseCooldownMs = "mouseCooldownMs"
        static let hysteresisDegrees = "hysteresisDegrees"
        static let deadZoneConfidence = "deadZoneConfidence"
        static let paneClickFallbackEnabled = "paneClickFallbackEnabled"
        static let onlineLearningEnabled = "onlineLearningEnabled"
        static let pointerFollowsFocus = "pointerFollowsFocus"
        static let paused = "paused"
    }

    @Published public var dwellMs: Double {
        didSet { defaults.set(dwellMs, forKey: Key.dwellMs) }
    }
    @Published public var typingGuardMs: Double {
        didSet { defaults.set(typingGuardMs, forKey: Key.typingGuardMs) }
    }
    @Published public var mouseCooldownMs: Double {
        didSet { defaults.set(mouseCooldownMs, forKey: Key.mouseCooldownMs) }
    }
    /// Extra turn (degrees) required to re-cross a boundary you just left — kills edge ping-pong.
    @Published public var hysteresisDegrees: Double {
        didSet { defaults.set(hysteresisDegrees, forKey: Key.hysteresisDegrees) }
    }
    @Published public var deadZoneConfidence: Double {
        didSet { defaults.set(deadZoneConfidence, forKey: Key.deadZoneConfidence) }
    }
    @Published public var paneClickFallbackEnabled: Bool {
        didSet { defaults.set(paneClickFallbackEnabled, forKey: Key.paneClickFallbackEnabled) }
    }
    @Published public var onlineLearningEnabled: Bool {
        didSet { defaults.set(onlineLearningEnabled, forKey: Key.onlineLearningEnabled) }
    }
    @Published public var pointerFollowsFocus: Bool {
        didSet { defaults.set(pointerFollowsFocus, forKey: Key.pointerFollowsFocus) }
    }
    @Published public var paused: Bool {
        didSet { defaults.set(paused, forKey: Key.paused) }
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.dwellMs: 300.0,
            Key.typingGuardMs: 2000.0,
            Key.mouseCooldownMs: 1500.0,
            Key.hysteresisDegrees: 4.0,
            Key.deadZoneConfidence: 0.35,
            Key.paneClickFallbackEnabled: true,
            Key.onlineLearningEnabled: true,
            Key.pointerFollowsFocus: true,
            Key.paused: false,
        ])
        dwellMs = defaults.double(forKey: Key.dwellMs)
        typingGuardMs = defaults.double(forKey: Key.typingGuardMs)
        mouseCooldownMs = defaults.double(forKey: Key.mouseCooldownMs)
        hysteresisDegrees = defaults.double(forKey: Key.hysteresisDegrees)
        deadZoneConfidence = defaults.double(forKey: Key.deadZoneConfidence)
        paneClickFallbackEnabled = defaults.bool(forKey: Key.paneClickFallbackEnabled)
        onlineLearningEnabled = defaults.bool(forKey: Key.onlineLearningEnabled)
        pointerFollowsFocus = defaults.bool(forKey: Key.pointerFollowsFocus)
        paused = defaults.bool(forKey: Key.paused)
    }
}
