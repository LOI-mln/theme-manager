import Foundation

/// Where and how a theme is applied; tests point `home` at a scratch folder and turn `live` off.
public struct ThemeContext: Sendable {
    public var home: URL
    public var wallpaper: URL?
    public var date: Date
    public var ansiStyle: AnsiStyle
    /// Reload running apps after writing their files.
    public var live: Bool

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, wallpaper: URL? = nil,
        date: Date = Date(), ansiStyle: AnsiStyle = .harmonized, live: Bool = true
    ) {
        self.home = home
        self.wallpaper = wallpaper
        self.date = date
        self.ansiStyle = ansiStyle
        self.live = live
    }

    public var configHome: URL { home.appendingPathComponent(".config") }
    /// Generated palette files that any tool can read.
    public var exportDirectory: URL { home.appendingPathComponent(".cache/theme-manager") }
    /// Settings and hooks.
    public var settingsDirectory: URL { configHome.appendingPathComponent("theme-manager") }
    public var hooksDirectory: URL { settingsDirectory.appendingPathComponent("hooks") }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `# Généré par Theme Manager depuis : image.jpg` and the date, as comment lines.
    func header(comment: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let source = wallpaper.map { " depuis : \($0.lastPathComponent)" } ?? ""
        return "\(comment) Généré par Theme Manager\(source)\n\(comment) \(formatter.string(from: date))\n"
    }
}

/// One thing that can be themed: a terminal, the bar, the window borders, a set of export files.
public struct ThemeTarget: Identifiable, Sendable {
    public enum Kind: String, Sendable { case terminal, desktop, export }

    public struct Outcome: Sendable {
        public var files: [URL] = []
        /// Something the user should know, e.g. "not running, will apply at next launch".
        public var note: String?
    }

    public let id: String
    public let name: String
    public let kind: Kind
    /// What gets written, shown in the settings.
    public let summary: String
    /// A line the user has to add once to their own config, if any.
    public let setup: String?
    /// On by default when detected; opt-in targets stay off until enabled.
    public let optIn: Bool
    let detect: @Sendable (ThemeContext) -> Bool
    let apply: @Sendable (Palette, ThemeContext) throws -> Outcome

    public func isDetected(in context: ThemeContext) -> Bool { detect(context) }

    /// Every target, in the order they are applied.
    public static let all: [ThemeTarget] = [
        .kitty, .ghostty, .alacritty, .wezterm, .iterm2, .openTerminals, .sketchybar, .borders, .exports,
    ]
}

// MARK: - Desktop

extension ThemeTarget {
    static let sketchybar = ThemeTarget(
        id: "sketchybar", name: "SketchyBar", kind: .desktop,
        summary: "~/.config/sketchybar/colors.lua", setup: nil, optIn: false,
        detect: { $0.exists($0.configHome.appendingPathComponent("sketchybar")) },
        apply: { palette, context in
            let file = context.configHome.appendingPathComponent("sketchybar/colors.lua")
            try context.write(sketchybarColors(palette, context), to: file)
            guard context.live else { return Outcome(files: [file]) }
            guard Shell.isRunning("sketchybar"), let sketchybar = Shell.find("sketchybar") else {
                return Outcome(files: [file], note: "non lancé, appliqué au prochain démarrage")
            }
            let result = try Shell.run(sketchybar, ["--reload"])
            guard result.succeeded else { throw ThemeError.commandFailed("sketchybar --reload : \(result.output)") }
            return Outcome(files: [file])
        })

    /// The `colors.lua` layout of FelixKratz's Lua configuration.
    static func sketchybarColors(_ palette: Palette, _ context: ThemeContext) -> String {
        let p = palette
        let b16 = { (name: String, fallback: String) in (p.base16[name] ?? fallback).argb() }
        return """
        \(context.header(comment: "--"))
        return {
          with_alpha = function(color, alpha)
            if alpha < 0.0 then alpha = 0.0 elseif alpha > 1.0 then alpha = 1.0 end
            return (color & 0x00ffffff) | (math.floor(alpha * 255.0) << 24)
          end,

          black       = \(p.background.argb()),
          white       = \(p.onBackground.argb()),
          red         = \(b16("base09", p.tertiary)),
          green       = \(b16("base0a", p.secondary)),
          blue        = \(b16("base0b", p.primary)),
          cyan        = \(p.secondary.argb()),
          yellow      = \(p.tertiary.argb()),
          orange      = \(b16("base08", p.tertiary)),
          magenta     = \(p.primary.argb()),
          grey        = \(p.onSurfaceVariant.argb()),
          transparent = 0x00000000,

          bar = {
            bg     = \(p.background.argb()),
            border = \(p.primary.argb(alpha: "60")),
          },
          popup = {
            bg     = \(p.surfaceContainer.argb(alpha: "d0")),
            border = \(p.outlineVariant.argb()),
          },
          bg1 = \(p.surfaceContainer.argb(alpha: "80")),
          bg2 = \(p.outlineVariant.argb()),

          text = \(p.primary.argb()),
        }

        """
    }

    static let borders = ThemeTarget(
        id: "borders", name: "JankyBorders", kind: .desktop,
        summary: "~/.config/borders/bordersrc", setup: nil, optIn: false,
        detect: { $0.exists($0.configHome.appendingPathComponent("borders")) || Shell.find("borders") != nil },
        apply: { palette, context in
            let file = context.configHome.appendingPathComponent("borders/bordersrc")
            let existing = try? String(contentsOf: file, encoding: .utf8)
            try context.write(bordersConfig(palette, existing: existing), to: file)
            guard context.live else { return Outcome(files: [file]) }
            // A running instance takes new settings from a second invocation; no restart needed.
            guard Shell.isRunning("borders"), let borders = Shell.find("borders") else {
                return Outcome(files: [file], note: "non lancé, appliqué au prochain démarrage")
            }
            let colors = bordersColors(palette)
            try Shell.run(borders, ["active_color=\(colors.active)", "inactive_color=\(colors.inactive)"], timeout: 5)
            return Outcome(files: [file])
        })

    static func bordersColors(_ palette: Palette) -> (active: String, inactive: String) {
        (palette.primary.argb(), palette.primary.argb(alpha: "44"))
    }

    /// Updates the two colors of an existing `bordersrc` in place, keeping the user's width,
    /// style and lists; writes a default file when there is none or it has no colors.
    static func bordersConfig(_ palette: Palette, existing: String?) -> String {
        let colors = bordersColors(palette)
        if var text = existing {
            var replaced = 0
            for (key, value) in [("active_color", colors.active), ("inactive_color", colors.inactive)] {
                // `(?<![a-z_])` keeps `active_color` from matching inside `inactive_color`.
                let pattern = "(?<![A-Za-z_])\(key)=[^\\s\"')]+"
                if text.range(of: pattern, options: .regularExpression) != nil {
                    text = text.replacingOccurrences(of: pattern, with: "\(key)=\(value)", options: .regularExpression)
                    replaced += 1
                }
            }
            if replaced == 2 { return text }
        }
        return """
        #!/bin/bash

        options=(
            style=round
            width=6.0
            hidpi=on
            active_color=\(colors.active)
            inactive_color=\(colors.inactive)
        )

        borders "${options[@]}"

        """
    }
}

// MARK: - Exports

extension ThemeTarget {
    static let exports = ThemeTarget(
        id: "exports", name: "Fichiers de palette", kind: .export,
        summary: "~/.cache/theme-manager/ : colors.json, colors.sh, colors.fish, colors.css, sequences",
        setup: nil, optIn: false,
        detect: { _ in true },
        apply: { palette, context in
            let directory = context.exportDirectory
            let files = Exports.files(palette, context)
            for (name, text) in files {
                try context.write(text, to: directory.appendingPathComponent(name))
            }
            return Outcome(files: files.map { directory.appendingPathComponent($0.name) })
        })
}
