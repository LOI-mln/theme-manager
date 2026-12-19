import Foundation

public enum ThemeError: LocalizedError {
    case unreadableImage(String)
    case wallpaperStore(String)
    case matugenNotFound
    case matugenOutput(String)
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let name): return "Image illisible : \(name)"
        case .wallpaperStore(let reason): return "Fond d'écran : \(reason)"
        case .matugenNotFound: return "matugen est introuvable (cargo install matugen, ou brew install matugen)"
        case .matugenOutput(let reason): return "Sortie de matugen inattendue : \(reason)"
        case .commandFailed(let output): return output
        }
    }
}

/// User settings, stored as `~/.config/theme-manager/config.json` so they can live in dotfiles
/// and are shared by the app and the command line.
public struct ThemeConfig: Codable, Equatable, Sendable {
    public enum Appearance: String, Codable, CaseIterable, Sendable {
        case dark, light
        /// Follows the system appearance.
        case auto
    }

    public var scheme = SchemeType.tonalSpot
    public var appearance = Appearance.dark
    public var ansiStyle = AnsiStyle.harmonized
    /// -1 … 1, matugen's contrast level.
    public var contrast = 0.0
    /// Explicit choices by target id; a target that is not listed is on when it is detected.
    public var targets: [String: Bool] = [:]
    public var setWallpaper = true
    public var runHooks = true
    /// Folder shown in the library; `nil` for `$THEME_MANAGER_WALLPAPERS` or `~/Wallpapers`.
    public var wallpaperFolder: String?
    /// Apply a random wallpaper of the library every N minutes while the app runs; 0 turns it off.
    public var rotationMinutes = 0
    public var showMenuBarIcon = true

    public init() {}

    // Every key is optional so a hand-written or older file keeps working.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ThemeConfig()
        scheme = try values.decodeIfPresent(SchemeType.self, forKey: .scheme) ?? defaults.scheme
        appearance = try values.decodeIfPresent(Appearance.self, forKey: .appearance) ?? defaults.appearance
        ansiStyle = try values.decodeIfPresent(AnsiStyle.self, forKey: .ansiStyle) ?? defaults.ansiStyle
        contrast = try values.decodeIfPresent(Double.self, forKey: .contrast) ?? defaults.contrast
        targets = try values.decodeIfPresent([String: Bool].self, forKey: .targets) ?? defaults.targets
        setWallpaper = try values.decodeIfPresent(Bool.self, forKey: .setWallpaper) ?? defaults.setWallpaper
        runHooks = try values.decodeIfPresent(Bool.self, forKey: .runHooks) ?? defaults.runHooks
        wallpaperFolder = try values.decodeIfPresent(String.self, forKey: .wallpaperFolder)
        rotationMinutes = try values.decodeIfPresent(Int.self, forKey: .rotationMinutes) ?? defaults.rotationMinutes
        showMenuBarIcon = try values.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? defaults.showMenuBarIcon
    }

    public static func fileURL(in context: ThemeContext = ThemeContext()) -> URL {
        context.settingsDirectory.appendingPathComponent("config.json")
    }

    /// The saved settings, or the defaults when there is no file. Throws when the file is invalid,
    /// so a typo is reported instead of silently replaced.
    public static func load(from url: URL = fileURL()) throws -> ThemeConfig {
        guard FileManager.default.fileExists(atPath: url.path) else { return ThemeConfig() }
        return try JSONDecoder().decode(ThemeConfig.self, from: Data(contentsOf: url))
    }

    public func save(to url: URL = fileURL()) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (encoder.encode(self) + Data("\n".utf8)).write(to: url, options: .atomic)
    }

    public var library: WallpaperLibrary {
        guard let folder = wallpaperFolder, !folder.isEmpty else { return WallpaperLibrary() }
        return WallpaperLibrary(directory: URL(fileURLWithPath: (folder as NSString).expandingTildeInPath))
    }

    /// `auto` resolved against the system appearance.
    public var mode: Palette.Mode {
        switch appearance {
        case .dark: return .dark
        case .light: return .light
        case .auto: return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" ? .dark : .light
        }
    }
}

/// What happened for each target of an apply.
public struct ApplyReport: Sendable {
    public struct Entry: Identifiable, Sendable {
        public let id: String
        public let name: String
        /// `nil` when it worked.
        public let error: String?
        public let note: String?
    }

    public let wallpaper: URL
    public let palette: Palette
    public let entries: [Entry]

    public var failures: [Entry] { entries.filter { $0.error != nil } }
    public var appliedCount: Int { entries.count - failures.count }
}

/// Sets the wallpaper, generates the palette and applies it to every enabled target.
/// One target failing (a tool that is not installed, a bar that is not running) never stops the others.
public struct ThemeEngine: Sendable {
    public var config: ThemeConfig
    public var context: ThemeContext

    public init(config: ThemeConfig, context: ThemeContext = ThemeContext()) {
        self.config = config
        self.context = context
    }

    public func isEnabled(_ target: ThemeTarget) -> Bool {
        config.targets[target.id] ?? (!target.optIn && target.isDetected(in: context))
    }

    /// Blocking; call it off the main thread. Throws only when no palette can be produced.
    public func apply(image: URL, setWallpaper: Bool? = nil) throws -> ApplyReport {
        var entries: [ApplyReport.Entry] = []
        if setWallpaper ?? config.setWallpaper, context.live {
            entries.append(entry(id: "wallpaper", name: "Fond d'écran") {
                try WallpaperSetter.setOnAllSpaces(image)
                return nil
            })
        }
        let palette = try Matugen.palette(
            seed: DominantColor.hex(of: image), scheme: config.scheme, mode: config.mode, contrast: config.contrast)
        entries += apply(palette, wallpaper: image)
        return ApplyReport(wallpaper: image, palette: palette, entries: entries)
    }

    /// Writes an existing palette to the enabled targets, then runs the hooks.
    public func apply(_ palette: Palette, wallpaper: URL?) -> [ApplyReport.Entry] {
        var context = context
        context.wallpaper = wallpaper
        context.ansiStyle = config.ansiStyle
        context.date = Date()

        var entries = ThemeTarget.all.filter(isEnabled).map { target in
            entry(id: target.id, name: target.name) { try target.apply(palette, context).note }
        }
        if config.runHooks {
            entries += hooks(in: context).map { hook in
                entry(id: "hook:\(hook.lastPathComponent)", name: hook.lastPathComponent) {
                    let result = try Shell.run(
                        hook, [wallpaper?.path ?? ""], environment: hookEnvironment(palette, context))
                    guard result.succeeded else {
                        throw ThemeError.commandFailed("code \(result.status) : \(String(result.output.suffix(200)))")
                    }
                    return nil
                }
            }
        }
        return entries
    }

    /// Executable files of `~/.config/theme-manager/hooks/`, in name order.
    public func hooks(in context: ThemeContext) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: context.hooksDirectory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []
        return files
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .filter { FileManager.default.isExecutableFile(atPath: $0.path) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func hookEnvironment(_ palette: Palette, _ context: ThemeContext) -> [String: String] {
        let terminal = palette.terminal(context.ansiStyle)
        let exports = context.exportDirectory
        return [
            "THEME_WALLPAPER": context.wallpaper?.path ?? "",
            "THEME_MODE": palette.mode.rawValue,
            "THEME_COLORS_JSON": exports.appendingPathComponent("colors.json").path,
            "THEME_COLORS_SH": exports.appendingPathComponent("colors.sh").path,
            "THEME_BACKGROUND": terminal.background,
            "THEME_FOREGROUND": terminal.foreground,
            "THEME_PRIMARY": palette.primary,
            "THEME_SECONDARY": palette.secondary,
            "THEME_TERTIARY": palette.tertiary,
        ]
    }

    private func entry(id: String, name: String, _ body: () throws -> String?) -> ApplyReport.Entry {
        do {
            return ApplyReport.Entry(id: id, name: name, error: nil, note: try body())
        } catch {
            return ApplyReport.Entry(id: id, name: name, error: error.localizedDescription, note: nil)
        }
    }
}
