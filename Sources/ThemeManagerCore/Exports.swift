import Foundation

/// The palette in formats any script or tool can read, written to `~/.cache/theme-manager/`.
/// Names follow pywal (`wallpaper`, `background`, `foreground`, `cursor`, `color0`…`color15`)
/// so existing pywal-based configs work by changing one path; Material roles are prefixed `md_`.
public enum Exports {
    static func files(_ palette: Palette, _ context: ThemeContext) -> [(name: String, text: String)] {
        let terminal = palette.terminal(context.ansiStyle)
        return [
            ("colors.json", json(palette, terminal, context)),
            ("colors.sh", shell(palette, terminal, context)),
            ("colors.fish", fish(palette, terminal, context)),
            ("colors.css", css(palette, terminal, context)),
            ("sequences", sequences(terminal)),
        ]
    }

    /// `special` and `colors` as pywal lays them out, then everything matugen produced.
    static func json(_ palette: Palette, _ terminal: TerminalColors, _ context: ThemeContext) -> String {
        let document: [String: Any] = [
            "wallpaper": context.wallpaper?.path ?? "",
            "mode": palette.mode.rawValue,
            "seed": palette.seed,
            "ansi_style": context.ansiStyle.rawValue,
            "special": [
                "background": terminal.background, "foreground": terminal.foreground, "cursor": terminal.cursor,
            ],
            "colors": Dictionary(uniqueKeysWithValues: terminal.ansi.enumerated().map { ("color\($0.offset)", $0.element) }),
            "material": palette.roles,
            "base16": palette.base16,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/") + "\n"
    }

    /// The palette of the last apply, read back from `colors.json`.
    public static func load(from directory: URL) -> (palette: Palette, wallpaper: URL?)? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("colors.json")),
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mode = (document["mode"] as? String).flatMap(Palette.Mode.init(rawValue:)),
              let roles = document["material"] as? [String: String] else { return nil }
        let palette = Palette(
            mode: mode, seed: document["seed"] as? String ?? "", roles: roles,
            base16: document["base16"] as? [String: String] ?? [:])
        let path = document["wallpaper"] as? String ?? ""
        return (palette, path.isEmpty ? nil : URL(fileURLWithPath: path))
    }

    /// name → value pairs shared by the shell, fish and CSS files.
    private static func variables(_ palette: Palette, _ terminal: TerminalColors) -> [(String, String)] {
        var pairs = [
            ("background", terminal.background), ("foreground", terminal.foreground), ("cursor", terminal.cursor),
        ]
        pairs += terminal.ansi.enumerated().map { ("color\($0.offset)", $0.element) }
        pairs += palette.roles.sorted { $0.key < $1.key }.map { ("md_\($0.key)", $0.value) }
        return pairs
    }

    private static func quoted(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    static func shell(_ palette: Palette, _ terminal: TerminalColors, _ context: ThemeContext) -> String {
        var lines = ["# Theme Manager palette. Usage: . ~/.cache/theme-manager/colors.sh"]
        lines.append("wallpaper=\(quoted(context.wallpaper?.path ?? ""))")
        lines.append("mode=\(quoted(palette.mode.rawValue))")
        lines += variables(palette, terminal).map { "\($0.0)=\(quoted($0.1))" }
        return lines.joined(separator: "\n") + "\n"
    }

    static func fish(_ palette: Palette, _ terminal: TerminalColors, _ context: ThemeContext) -> String {
        var lines = ["# Theme Manager palette. Usage: source ~/.cache/theme-manager/colors.fish"]
        lines.append("set -g wallpaper \(quoted(context.wallpaper?.path ?? ""))")
        lines.append("set -g mode \(quoted(palette.mode.rawValue))")
        lines += variables(palette, terminal).map { "set -g \($0.0) \(quoted($0.1))" }
        return lines.joined(separator: "\n") + "\n"
    }

    static func css(_ palette: Palette, _ terminal: TerminalColors, _ context: ThemeContext) -> String {
        var lines = ["/* Theme Manager palette */", ":root {"]
        if let wallpaper = context.wallpaper {
            lines.append("  --wallpaper: url(\"\(wallpaper.path.replacingOccurrences(of: "\"", with: "\\\""))\");")
        }
        lines += variables(palette, terminal).map { "  --\($0.0.replacingOccurrences(of: "_", with: "-")): \($0.1);" }
        lines.append("}")
        return lines.joined(separator: "\n") + "\n"
    }

    /// OSC escape sequences that recolor a terminal in place: `cat ~/.cache/theme-manager/sequences`.
    /// OSC 4 sets a palette entry, 10/11/12 the foreground, background and cursor, 17/19 the selection.
    static func sequences(_ terminal: TerminalColors) -> String {
        let esc = "\u{1b}", st = "\u{1b}\\"
        var text = terminal.ansi.enumerated().map { "\(esc)]4;\($0.offset);\($0.element)\(st)" }.joined()
        text += "\(esc)]10;\(terminal.foreground)\(st)"
        text += "\(esc)]11;\(terminal.background)\(st)"
        text += "\(esc)]12;\(terminal.cursor)\(st)"
        text += "\(esc)]17;\(terminal.selectionBackground)\(st)"
        text += "\(esc)]19;\(terminal.selectionForeground)\(st)"
        return text
    }
}
