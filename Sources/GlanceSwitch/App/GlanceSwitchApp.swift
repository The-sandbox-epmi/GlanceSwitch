import AppKit
import GlanceSwitchCore
import SwiftUI

@main
struct GlanceSwitchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Glance Switch", systemImage: "eye") {
            MenuBarContentView(engine: appDelegate.engine, settings: appDelegate.engine.settings)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Owns the engine's lifecycle. Using an AppDelegate (rather than a Scene `.onAppear`,
/// which doesn't fire reliably for MenuBarExtra-only apps) guarantees `start()` runs exactly
/// once, right as the app finishes launching — before the user can open the menu.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = GlanceSwitchEngine()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        engine.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }
}
