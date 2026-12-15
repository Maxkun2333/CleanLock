import SwiftUI
import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        InputLockManager.shared.refreshAccessibilityStatus()
        installSafetySignalHandlers()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !InputLockManager.shared.isLocked {
            InputLockManager.shared.refreshAccessibilityStatus()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return !InputLockManager.shared.isLocked
    }

    func applicationWillTerminate(_ notification: Notification) {
        InputLockManager.shared.unlock()
    }

    private func installSafetySignalHandlers() {
        signal(SIGTERM) { _ in
            PowerButtonGuard.restoreIfNeeded()
            CGAssociateMouseAndMouseCursorPosition(1)
            exit(0)
        }
        signal(SIGINT) { _ in
            PowerButtonGuard.restoreIfNeeded()
            CGAssociateMouseAndMouseCursorPosition(1)
            exit(0)
        }
    }
}

@main
struct CleanLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var lockManager = InputLockManager.shared

    var body: some Scene {
        Window("净键锁 CleanLock", id: "main") {
            MainView(manager: lockManager)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
