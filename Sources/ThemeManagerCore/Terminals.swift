import Foundation

// Terminal emulators. kitty includes its color file by itself; the others get a theme file
// next to their config and need one line added once (`setup`), so the user's own config
// is never rewritten.

private let ansiNames = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]

/// `/Applications/<name>.app` or `~/Applications/<name>.app`.
private func application(_ name: String) -> URL? {
    [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        .map { $0.appendingPathComponent("\(name).app") }
        .first { FileManager.default.fileExists(atPath: $0.path) }
}

/// Sets a file's modification date to now, which makes a config watcher reload it.
private func touch(_ url: URL) {
    try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
}

/// `1.2.3` ≥ `[1, 2, 0]`; false when the text has no version in it.
func isVersion(_ text: String, atLeast minimum: [Int]) -> Bool {
    guard let match = text.range(of: #"\d+(\.\d+)+"#, options: .regularExpression) else { return false }
    let parts = text[match].split(separator: ".").compactMap { Int($0) }
    for (index, required) in minimum.enumerated() {
        let actual = index < parts.count ? parts[index] : 0
        if actual != required { return actual > required }
    }
    return true
}

extension ThemeTarget {
    // MARK: kitty

    static let kitty = ThemeTarget(
        id: "kitty", name: "kitty", kind: .terminal,
        summary: "~/.config/kitty/colors.conf, inclus dans kitty.conf", setup: nil, optIn: false,
        detect: { $0.exists($0.configHome.appendingPathComponent("kitty")) || application("kitty") != nil },
        apply: { palette, context in
            let directory = context.configHome.appendingPathComponent("kitty")
            let colors = directory.appendingPathComponent("colors.conf")
            try context.write(kittyColors(palette, context), to: colors)

            // kitty.conf has to include the file; add the line once.
            let config = directory.appendingPathComponent("kitty.conf")
            let existing = (try? String(contentsOf: config, encoding: .utf8)) ?? ""
            if !existing.contains("include colors.conf") {
                try context.write(existing + "\ninclude colors.conf\n", to: config)
            }
            if context.live { Shell.signal("USR1", to: "kitty") }  // reloads the config
            return Outcome(files: [colors])
        })

    static func kittyColors(_ palette: Palette, _ context: ThemeContext) -> String {
        let t = palette.terminal(context.ansiStyle)
        var lines = [
            context.header(comment: "#"),
            "background              \(t.background)",
            "foreground              \(t.foreground)",
            "",
            "cursor                  \(t.cursor)",
            "cursor_text_color       \(t.cursorText)",
            "",
            "selection_background    \(t.selectionBackground)",
            "selection_foreground    \(t.selectionForeground)",
            "",
        ]
        // Normal and bright of each color side by side: color0/color8, color1/color9…
        for index in 0..<8 {
            lines.append("color\(index)".padding(toLength: 24, withPad: " ", startingAt: 0) + t.ansi[index])
            lines.append("color\(index + 8)".padding(toLength: 24, withPad: " ", startingAt: 0) + t.ansi[index + 8])
            lines.append("")
        }
        lines += [
            "url_color               \(t.url)",
            "",
            "active_tab_background   \(palette.primary)",
            "active_tab_foreground   \(palette.background)",
            "inactive_tab_background \(palette.outlineVariant)",
            "inactive_tab_foreground \(palette.onSurfaceVariant)",
            "active_border_color     \(palette.primary)",
            "inactive_border_color   \(palette.outlineVariant)",
        ]
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: Ghostty

    static let ghostty = ThemeTarget(
        id: "ghostty", name: "Ghostty", kind: .terminal,
        summary: "~/.config/ghostty/themes/theme-manager",
        setup: "theme = theme-manager", optIn: false,
        detect: { $0.exists($0.configHome.appendingPathComponent("ghostty")) || application("Ghostty") != nil },
        apply: { palette, context in
            let file = context.configHome.appendingPathComponent("ghostty/themes/theme-manager")
            try context.write(ghosttyTheme(palette.terminal(context.ansiStyle), context), to: file)
            guard context.live, Shell.isRunning("ghostty") else { return Outcome(files: [file]) }

            // Ghostty reloads on SIGUSR2 since 1.2.0; older versions would quit on that signal.
            let installed = application("Ghostty").flatMap { Bundle(url: $0)?.infoDictionary?["CFBundleShortVersionString"] as? String }
            guard let installed, isVersion(installed, atLeast: [1, 2, 0]) else {
                return Outcome(files: [file], note: "rechargez la configuration avec ⌘⇧,")
            }
            Shell.signal("USR2", to: "ghostty")
            return Outcome(files: [file])
        })

    static func ghosttyTheme(_ t: TerminalColors, _ context: ThemeContext) -> String {
        var lines = [
            context.header(comment: "#"),
            "background = \(t.background)",
            "foreground = \(t.foreground)",
            "cursor-color = \(t.cursor)",
            "cursor-text = \(t.cursorText)",
            "selection-background = \(t.selectionBackground)",
            "selection-foreground = \(t.selectionForeground)",
        ]
        lines += t.ansi.enumerated().map { "palette = \($0.offset)=\($0.element)" }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: Alacritty

    static let alacritty = ThemeTarget(
        id: "alacritty", name: "Alacritty", kind: .terminal,
        summary: "~/.config/alacritty/theme-manager.toml",
        setup: "[general]\nimport = [\"theme-manager.toml\"]", optIn: false,
        detect: { $0.exists($0.configHome.appendingPathComponent("alacritty")) || application("Alacritty") != nil },
        apply: { palette, context in
            let directory = context.configHome.appendingPathComponent("alacritty")
            let file = directory.appendingPathComponent("theme-manager.toml")
            let isNew = !context.exists(file)
            try context.write(alacrittyTheme(palette.terminal(context.ansiStyle), context), to: file)

            // Alacritty (0.14+) reloads imported files by itself, but only watches those that
            // existed when it read its config; the first time, nudge the main config.
            let config = directory.appendingPathComponent("alacritty.toml")
            if context.live, isNew, context.exists(config) { touch(config) }
            return Outcome(files: [file])
        })

    static func alacrittyTheme(_ t: TerminalColors, _ context: ThemeContext) -> String {
        func table(_ name: String, _ colors: ArraySlice<String>) -> [String] {
            ["", "[colors.\(name)]"] + zip(ansiNames, colors).map { "\($0) = \"\($1)\"" }
        }
        var lines = [
            context.header(comment: "#"),
            "[colors.primary]",
            "background = \"\(t.background)\"",
            "foreground = \"\(t.foreground)\"",
            "",
            "[colors.cursor]",
            "text = \"\(t.cursorText)\"",
            "cursor = \"\(t.cursor)\"",
            "",
            "[colors.selection]",
            "text = \"\(t.selectionForeground)\"",
            "background = \"\(t.selectionBackground)\"",
        ]
        lines += table("normal", t.ansi[0..<8])
        lines += table("bright", t.ansi[8..<16])
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: WezTerm

    static let wezterm = ThemeTarget(
        id: "wezterm", name: "WezTerm", kind: .terminal,
        summary: "~/.config/wezterm/colors/theme-manager.toml",
        setup: "config.color_scheme = 'theme-manager'", optIn: false,
        detect: {
            $0.exists($0.configHome.appendingPathComponent("wezterm")) || $0.exists($0.home.appendingPathComponent(".wezterm.lua"))
                || application("WezTerm") != nil
        },
        apply: { palette, context in
            let file = context.configHome.appendingPathComponent("wezterm/colors/theme-manager.toml")
            try context.write(weztermScheme(palette.terminal(context.ansiStyle), context), to: file)

            // WezTerm watches its config file, not the colors folder; a reload re-reads the schemes.
            if context.live {
                [context.configHome.appendingPathComponent("wezterm/wezterm.lua"), context.home.appendingPathComponent(".wezterm.lua")]
                    .filter(context.exists).forEach(touch)
            }
            return Outcome(files: [file])
        })

    static func weztermScheme(_ t: TerminalColors, _ context: ThemeContext) -> String {
        func array(_ colors: ArraySlice<String>) -> String {
            "[" + colors.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
        }
        return [
            context.header(comment: "#"),
            "[colors]",
            "foreground = \"\(t.foreground)\"",
            "background = \"\(t.background)\"",
            "cursor_bg = \"\(t.cursor)\"",
            "cursor_border = \"\(t.cursor)\"",
            "cursor_fg = \"\(t.cursorText)\"",
            "selection_bg = \"\(t.selectionBackground)\"",
            "selection_fg = \"\(t.selectionForeground)\"",
            "ansi = \(array(t.ansi[0..<8]))",
            "brights = \(array(t.ansi[8..<16]))",
            "",
            "[metadata]",
            "name = \"theme-manager\"",
        ].joined(separator: "\n") + "\n"
    }

    // MARK: iTerm2

    static let iterm2 = ThemeTarget(
        id: "iterm2", name: "iTerm2", kind: .terminal,
        summary: "Profil dynamique « Theme Manager » (~/Library/Application Support/iTerm2/DynamicProfiles)",
        setup: "Réglages › Profiles › « Theme Manager » › Other Actions › Set as Default", optIn: false,
        detect: { $0.exists($0.home.appendingPathComponent("Library/Application Support/iTerm2")) || application("iTerm") != nil },
        apply: { palette, context in
            // iTerm2 watches this folder and ignores every file in it if one is malformed,
            // which is why the write is atomic.
            let file = context.home.appendingPathComponent(
                "Library/Application Support/iTerm2/DynamicProfiles/theme-manager.json")
            try context.write(itermProfile(palette.terminal(context.ansiStyle)), to: file)
            return Outcome(files: [file])
        })

    static func itermProfile(_ t: TerminalColors) -> String {
        func color(_ hex: String) -> [String: Any] {
            let rgb = RGB(hex: hex) ?? RGB(r: 0, g: 0, b: 0)
            return [
                "Red Component": rgb.r, "Green Component": rgb.g, "Blue Component": rgb.b,
                "Alpha Component": 1, "Color Space": "sRGB",
            ]
        }
        var profile: [String: Any] = [
            "Name": "Theme Manager",
            "Guid": "7B6F2C1E-54A1-4D0B-9E0C-7A3D5E1F2B60",  // fixed, so the profile is updated in place
            "Background Color": color(t.background),
            "Foreground Color": color(t.foreground),
            "Bold Color": color(t.foreground),
            "Link Color": color(t.url),
            "Cursor Color": color(t.cursor),
            "Cursor Text Color": color(t.cursorText),
            "Selection Color": color(t.selectionBackground),
            "Selected Text Color": color(t.selectionForeground),
        ]
        for (index, hex) in t.ansi.enumerated() { profile["Ansi \(index) Color"] = color(hex) }
        let data = (try? JSONSerialization.data(
            withJSONObject: ["Profiles": [profile]], options: [.prettyPrinted, .sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    // MARK: Any open terminal

    /// Recolors the terminals that are open right now, whatever they are, the way pywal does:
    /// by writing color escape sequences to every terminal device of the user.
    static let openTerminals = ThemeTarget(
        id: "osc", name: "Terminaux ouverts (séquences OSC)", kind: .terminal,
        summary: "Recolore à chaud tous les terminaux ouverts ; l'app Terminal d'Apple les ignore",
        setup: "cat ~/.cache/theme-manager/sequences   # dans le fichier de démarrage du shell, pour les nouveaux terminaux",
        optIn: true,
        detect: { _ in true },
        apply: { palette, context in
            guard context.live else { return Outcome() }
            let sequences = Data(Exports.sequences(palette.terminal(context.ansiStyle)).utf8)
            let devices = ((try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? [])
                .filter { $0.range(of: #"^ttys\d+$"#, options: .regularExpression) != nil }
            var written = 0
            for device in devices {
                // Non-blocking: a terminal that is not reading must not stall the apply.
                let descriptor = open("/dev/\(device)", O_WRONLY | O_NONBLOCK | O_NOCTTY)
                guard descriptor >= 0 else { continue }
                defer { close(descriptor) }
                let count = sequences.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
                if count == sequences.count { written += 1 }
            }
            return Outcome(note: written == 0 ? "aucun terminal ouvert" : nil)
        })
}
