import SwiftUI
import ThemeManagerCore

struct ThemeManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        @Bindable var model = model

        Window("Theme Manager", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Importer des images…") { model.isImporting = true }
                    .keyboardShortcut("o")
                Divider()
                Button("Fond d'écran aléatoire") { Task { await model.applyRandom() } }
                    .keyboardShortcut("r")
                Button("Régénérer le thème") { Task { await model.retheme() } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(model.currentWallpaper == nil)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }

        MenuBarExtra("Theme Manager", systemImage: "paintpalette", isInserted: $model.config.showMenuBarIcon) {
            MenuBarContent()
                .environment(model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// With the menu bar icon shown, the app keeps running (and rotating) without a window.
    @MainActor static var terminateAfterLastWindowClosed = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when started with `swift run` (no bundle): show in the Dock and take focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        Self.terminateAfterLastWindowClosed
    }
}

/// The menu shown by the menu bar icon.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Fond d'écran aléatoire") { Task { await model.applyRandom() } }
        Button("Régénérer le thème") { Task { await model.retheme() } }
            .disabled(model.currentWallpaper == nil)

        if !model.recents.isEmpty {
            Menu("Récents") {
                ForEach(model.recents, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { Task { await model.apply(url) } }
                }
            }
        }

        Divider()
        Button("Ouvrir Theme Manager") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        SettingsLink { Text("Réglages…") }
        Divider()
        Button("Quitter") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
