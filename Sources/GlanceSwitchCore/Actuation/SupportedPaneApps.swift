import Foundation

/// Bundle identifiers for apps that get split-pane-level targeting instead of whole-window
/// switching. Everything not in this set (browsers, chat, docs) switches as a whole window,
/// so a page region can never grab focus on its own.
///
/// Vendors do rename bundle IDs across major versions/channels (Insiders builds, App Store
/// vs. direct download, etc.) — treat this list as a starting point to verify against
/// `osascript -e 'id of app "X"'` or `mdls -name kMDItemCFBundleIdentifier` for your installs.
public enum SupportedPaneApps {
    public static let bundleIdentifiers: Set<String> = [
        "com.googlecode.iterm2",        // iTerm2
        "com.apple.Terminal",           // Terminal
        "com.mitchellh.ghostty",        // Ghostty
        "dev.warp.Warp-Stable",         // Warp
        "net.kovidgoyal.kitty",         // kitty
        "com.github.wez.wezterm",       // WezTerm
        "co.zeit.hyper",                // Hyper
        "com.microsoft.VSCode",         // VS Code
        "com.todesktop.230313mzl4w4u92", // Cursor
        "com.exafunction.windsurf",     // Windsurf
        "com.vscodium",                 // VSCodium
        "dev.zed.Zed",                  // Zed
        "com.sublimetext.4",            // Sublime Text
        "com.apple.dt.Xcode",           // Xcode
        "com.google.android.studio",    // Android Studio
    ]

    /// JetBrains ships one bundle ID per product line (IntelliJ, PyCharm, GoLand, ...),
    /// so these are matched by prefix rather than exact string.
    public static let bundleIdentifierPrefixes: [String] = [
        "com.jetbrains."
    ]

    public static func supportsPaneTargeting(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        if bundleIdentifiers.contains(bundleIdentifier) { return true }
        return bundleIdentifierPrefixes.contains { bundleIdentifier.hasPrefix($0) }
    }
}
