import SwiftUI
import ColorStillCore
#if canImport(MaclovingKit)
import MaclovingKit
#endif

@main
struct ColorStillApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared
    @AppStorage(PreferenceKey.showMenuBarExtra) private var showMenuBarExtra = true
    #if canImport(MaclovingKit)
    // Sparkle updates from macloving.app. Only the Xcode project (the release build) links MaclovingKit;
    // `swift build` and script/build_and_run.sh build without it.
    @StateObject private var macloving = Macloving(appSlug: "colorstill")
    #endif

    var body: some Scene {
        WindowGroup("ColorStill", id: SceneID.main) {
            MainWindowView()
                .environment(model)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(Preferences.opensWindowAtLaunch ? .presented : .suppressed)
        .commands {
            AppCommands(model: model)
            #if canImport(MaclovingKit)
            MaclovingCommands(macloving: macloving)
            #endif
        }

        Settings {
            SettingsView()
                .environment(model)
        }

        MenuBarExtra(isInserted: $showMenuBarExtra) {
            MenuBarContent()
                .environment(model)
        } label: {
            Image(nsImage: DropletShape.menuBarImage)
                .accessibilityLabel("ColorStill")
        }
        .menuBarExtraStyle(.menu)
    }
}

enum SceneID {
    static let main = "main"
}
