import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var defaultsObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A regular foreground app with a Dock icon, even when launched as a bare executable during development.
        NSApp.setActivationPolicy(.regular)
        AppAppearance.applyCurrent()
        defaultsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppAppearance.applyCurrent() }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if BENCHMARK
        Benchmark.run(model: AppModel.shared)
        #endif
        if Preferences.opensWindowAtLaunch {
            NSApp.activate()
        }
    }

    /// The menu bar item keeps the app useful with no windows open.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.commitEdit()
        AppModel.shared.library.saveNow()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
