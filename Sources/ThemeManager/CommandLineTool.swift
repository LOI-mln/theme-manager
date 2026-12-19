import Foundation
import ThemeManagerCore

/// The same binary works from a shell, for scripts, cron and keyboard shortcuts:
/// `ThemeManager apply ~/Wallpapers/lake.jpg`. It uses the settings of the app.
enum CommandLineTool {
    static let usage = """
    Theme Manager \(themeManagerVersion)

    Usage : theme-manager <commande>

      apply <image> [--no-wallpaper]   Applique l'image et son thème
      random                           Applique une image au hasard de la bibliothèque
      refresh                          Régénère le thème depuis le fond d'écran actuel
      palette [--json]                 Affiche la palette actuelle
      targets                          Liste les cibles et leur état
      version
      help

    Sans commande, l'application s'ouvre.
    Réglages : ~/.config/theme-manager/config.json
    Palette  : ~/.cache/theme-manager/ (colors.json, colors.sh, colors.fish, colors.css, sequences)
    Hooks    : exécutables de ~/.config/theme-manager/hooks/, lancés après chaque application
    """

    private static let commands: Set<String> = [
        "apply", "random", "refresh", "palette", "targets", "version", "--version", "help", "--help", "-h",
    ]

    /// The exit status, or `nil` when the arguments are not a command and the app should open
    /// (Finder and Xcode pass their own arguments).
    static func run(_ arguments: [String]) -> Int32? {
        guard let command = arguments.first, commands.contains(command) else { return nil }
        do {
            try execute(command, Array(arguments.dropFirst()))
            return 0
        } catch let error as Failure {
            FileHandle.standardError.write(Data("theme-manager : \(error.message)\n".utf8))
            return error.status
        } catch {
            FileHandle.standardError.write(Data("theme-manager : \(error.localizedDescription)\n".utf8))
            return 1
        }
    }

    private struct Failure: Error {
        let message: String
        var status: Int32 = 1
    }

    private static func execute(_ command: String, _ arguments: [String]) throws {
        switch command {
        case "help", "--help", "-h":
            print(usage)
        case "version", "--version":
            print(themeManagerVersion)
        case "targets":
            let engine = ThemeEngine(config: try ThemeConfig.load())
            for target in ThemeTarget.all {
                let state = engine.isEnabled(target) ? "activé  " : "inactif "
                let detected = target.isDetected(in: engine.context) ? "" : " (non détecté)"
                print("\(state) \(target.id.padding(toLength: 11, withPad: " ", startingAt: 0)) \(target.name)\(detected)")
            }
            let hooks = engine.hooks(in: engine.context)
            if !hooks.isEmpty { print("hooks    \(hooks.map(\.lastPathComponent).joined(separator: ", "))") }
        case "palette":
            let directory = ThemeContext().exportDirectory
            guard let saved = Exports.load(from: directory) else {
                throw Failure(message: "aucune palette, appliquez d'abord un fond d'écran")
            }
            if arguments.contains("--json") {
                print(try String(contentsOf: directory.appendingPathComponent("colors.json"), encoding: .utf8), terminator: "")
            } else {
                let config = (try? ThemeConfig.load()) ?? ThemeConfig()
                printPalette(saved.palette, wallpaper: saved.wallpaper, style: config.ansiStyle)
            }
        case "apply":
            guard let path = arguments.first(where: { !$0.hasPrefix("--") }) else {
                throw Failure(message: "apply attend le chemin d'une image", status: 2)
            }
            let image = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
            try apply(image, setWallpaper: arguments.contains("--no-wallpaper") ? false : nil)
        case "random":
            let config = try ThemeConfig.load()
            let current = Exports.load(from: ThemeContext().exportDirectory)?.wallpaper?.standardizedFileURL
            let images = try config.library.list()
            let others = images.filter { $0.standardizedFileURL != current }
            guard let pick = (others.isEmpty ? images : others).randomElement() else {
                throw Failure(message: "la bibliothèque \(config.library.directory.path) est vide")
            }
            try apply(pick, setWallpaper: nil)
        case "refresh":
            guard let current = Exports.load(from: ThemeContext().exportDirectory)?.wallpaper else {
                throw Failure(message: "aucun fond d'écran connu, utilisez apply")
            }
            try apply(current, setWallpaper: false)
        default:
            print(usage)
        }
    }

    private static func apply(_ image: URL, setWallpaper: Bool?) throws {
        guard FileManager.default.fileExists(atPath: image.path) else {
            throw Failure(message: "fichier introuvable : \(image.path)")
        }
        let report = try ThemeEngine(config: try ThemeConfig.load()).apply(image: image, setWallpaper: setWallpaper)
        print("\(image.lastPathComponent) · \(report.palette.mode.rawValue) · source \(report.palette.seed)")
        for entry in report.entries {
            if let error = entry.error {
                print("  ✗ \(entry.name) : \(error)")
            } else {
                print("  ✓ \(entry.name)" + (entry.note.map { " (\($0))" } ?? ""))
            }
        }
        if !report.failures.isEmpty {
            throw Failure(message: "\(report.failures.count) cible(s) en échec", status: 3)
        }
    }

    /// Color swatches using 24-bit escape codes.
    private static func printPalette(_ palette: Palette, wallpaper: URL?, style: AnsiStyle) {
        func swatch(_ hex: String) -> String {
            let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
            return "\u{1b}[48;2;\((value >> 16) & 0xff);\((value >> 8) & 0xff);\(value & 0xff)m    \u{1b}[0m \(hex)"
        }
        if let wallpaper { print(wallpaper.path) }
        print("mode \(palette.mode.rawValue), source \(palette.seed)\n")
        for role in ["primary", "secondary", "tertiary", "background", "surface_container", "on_background"] {
            print("\(swatch(palette.role(role)))  \(role)")
        }
        print("")
        for (index, hex) in palette.terminal(style).ansi.enumerated() {
            print("\(swatch(hex))  color\(index)")
        }
    }
}
