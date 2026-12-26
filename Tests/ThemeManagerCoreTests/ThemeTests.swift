import XCTest
@testable import ThemeManagerCore

final class ThemeTests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: home)
    }

    /// The palette matugen 4.1 gives for `#336699` (tonal spot, dark).
    private let palette = Palette(
        mode: .dark, seed: "#336699",
        roles: [
            "background": "#111418", "on_background": "#e1e2e8", "primary": "#a0cafd", "secondary": "#bbc7db",
            "tertiary": "#d6bee4", "surface_container": "#1d2024", "outline_variant": "#42474e",
            "on_surface_variant": "#c3c7cf", "primary_container": "#194975", "on_primary_container": "#d1e4ff",
        ],
        base16: ["base08": "#ff5aa0", "base09": "#cd80a9", "base0a": "#6a9bd2", "base0b": "#00b02d"])

    private var context: ThemeContext {
        ThemeContext(
            home: home, wallpaper: URL(fileURLWithPath: "/Users/me/Wallpapers/lake view.jpg"),
            date: Date(timeIntervalSince1970: 1_700_000_000), live: false)
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: home.appendingPathComponent(path), encoding: .utf8)
    }

    private func write(_ text: String, to path: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: matugen output

    func testParsesEveryMatugenLayout() throws {
        let names = Palette.requiredRoles
        func json(_ object: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: object) }
        func each(_ value: Any) -> [String: Any] { Dictionary(uniqueKeysWithValues: names.map { ($0, value) }) }

        let v4 = try json([
            "colors": each(["dark": ["color": "#101010"], "light": ["color": "#fafafa"], "default": ["color": "#101010"]]),
            "base16": ["base08": ["dark": ["color": "#ff0000"], "light": ["color": "#aa0000"]]],
        ])
        let v3 = try json(["colors": each(["dark": "#101010", "light": "#fafafa"])])
        let v2 = try json(["colors": ["dark": each("#101010"), "light": each("#fafafa")]])

        for (data, name) in [(v4, "4.x"), (v3, "3.x"), (v2, "2.x")] {
            let dark = try Matugen.parse(data, seed: "#123456", mode: .dark)
            let light = try Matugen.parse(data, seed: "#123456", mode: .light)
            XCTAssertEqual(dark.primary, "#101010", name)
            XCTAssertEqual(light.primary, "#fafafa", name)
            XCTAssertEqual(dark.roles.count, names.count, name)
        }
        XCTAssertEqual(try Matugen.parse(v4, seed: "", mode: .light).base16, ["base08": "#aa0000"])
        XCTAssertEqual(try Matugen.parse(v3, seed: "", mode: .dark).base16, [:])
    }

    func testRejectsOutputWithoutTheNeededColors() throws {
        let incomplete = try JSONSerialization.data(withJSONObject: ["colors": ["primary": ["dark": ["color": "#101010"]]]])
        XCTAssertThrowsError(try Matugen.parse(incomplete, seed: "", mode: .dark))
        XCTAssertThrowsError(try Matugen.parse(Data("{}".utf8), seed: "", mode: .dark))
    }

    // MARK: Terminal colors

    func testHarmonizedColorsComeFromThePalette() {
        let terminal = palette.terminal(.harmonized)
        XCTAssertEqual(terminal.ansi, [
            "#111418", "#cd80a9", "#6a9bd2", "#d6bee4", "#00b02d", "#a0cafd", "#bbc7db", "#e1e2e8",
            "#42474e", "#cd80a9", "#6a9bd2", "#d6bee4", "#00b02d", "#a0cafd", "#bbc7db", "#e1e2e8",
        ])
        XCTAssertEqual(terminal.background, "#1d2024")
        XCTAssertEqual(terminal.cursor, "#a0cafd")
    }

    func testSemanticColorsKeepTheirHue() throws {
        let terminal = palette.terminal(.semantic)
        XCTAssertEqual(terminal.ansi.count, 16)
        // red, green, yellow, blue, magenta, cyan: each within 15° of its standard hue.
        for (index, expected) in zip(1...6, [5.0, 130, 48, 218, 300, 185]) {
            let hue = try XCTUnwrap(RGB(hex: terminal.ansi[index])).hsl.h
            let distance = abs((hue - expected + 540).truncatingRemainder(dividingBy: 360) - 180)
            XCTAssertLessThanOrEqual(distance, 15.5, "color\(index) hue \(hue)")
            XCTAssertNotEqual(terminal.ansi[index], terminal.ansi[index + 8], "bright differs")
        }
        XCTAssertEqual(terminal.ansi[0], "#111418")
        XCTAssertEqual(terminal.ansi[15], "#e1e2e8")
    }

    func testColorConversions() throws {
        XCTAssertEqual(RGB(hex: "#A0CAFD")?.hex, "#a0cafd")
        XCTAssertNil(RGB(hex: "#12345"))
        let hsl = try XCTUnwrap(RGB(hex: "#336699")).hsl
        XCTAssertEqual(hsl.h, 210, accuracy: 0.5)
        XCTAssertEqual(RGB(h: hsl.h, s: hsl.s, l: hsl.l).hex, "#336699")
        XCTAssertEqual("#A0CAFD".argb(), "0xffa0cafd")
        XCTAssertEqual("#a0cafd".argb(alpha: "44"), "0x44a0cafd")
    }

    // MARK: kitty

    func testKittyWritesColorsAndIncludesThemOnce() throws {
        try write("font_size 13\n", to: ".config/kitty/kitty.conf")
        for _ in 1...2 { _ = try ThemeTarget.kitty.apply(palette, context) }

        let colors = try read(".config/kitty/colors.conf")
        XCTAssertTrue(colors.hasPrefix("# Généré par Theme Manager depuis : lake view.jpg\n# "))
        XCTAssertTrue(colors.contains("\nbackground              #1d2024\n"))
        XCTAssertTrue(colors.contains("\ncolor4                  #00b02d\ncolor12                 #00b02d\n"))
        XCTAssertTrue(colors.hasSuffix("""
        url_color               #a0cafd

        active_tab_background   #a0cafd
        active_tab_foreground   #111418
        inactive_tab_background #42474e
        inactive_tab_foreground #c3c7cf
        active_border_color     #a0cafd
        inactive_border_color   #42474e

        """))
        XCTAssertEqual(try read(".config/kitty/kitty.conf"), "font_size 13\n\ninclude colors.conf\n")
    }

    // MARK: SketchyBar and JankyBorders

    func testSketchybarColors() throws {
        _ = try ThemeTarget.sketchybar.apply(palette, context)
        let lua = try read(".config/sketchybar/colors.lua")
        for line in [
            "  black       = 0xff111418,", "  red         = 0xffcd80a9,", "  orange      = 0xffff5aa0,",
            "    border = 0x60a0cafd,", "    bg     = 0xd01d2024,", "  bg1 = 0x801d2024,", "  text = 0xffa0cafd,",
        ] {
            XCTAssertTrue(lua.contains("\n\(line)\n"), line)
        }
        XCTAssertTrue(lua.contains("\n\nreturn {\n  with_alpha = function(color, alpha)\n"))
    }

    func testBordersKeepsTheUsersOptions() {
        let existing = """
        #!/bin/bash
        borders style=square width=3.0 active_color=0xff000000 inactive_color=0x00111111 blacklist="Safari,kitty" &

        """
        XCTAssertEqual(ThemeTarget.bordersConfig(palette, existing: existing), """
        #!/bin/bash
        borders style=square width=3.0 active_color=0xffa0cafd inactive_color=0x44a0cafd blacklist="Safari,kitty" &

        """)
    }

    func testBordersWritesADefaultFile() {
        for existing in [nil, "#!/bin/bash\nborders width=5.0\n"] {
            let config = ThemeTarget.bordersConfig(palette, existing: existing)
            XCTAssertTrue(config.contains("    active_color=0xffa0cafd\n    inactive_color=0x44a0cafd\n"))
            XCTAssertTrue(config.hasSuffix("borders \"${options[@]}\"\n"))
        }
    }

    // MARK: Other terminals

    func testGhosttyTheme() throws {
        _ = try ThemeTarget.ghostty.apply(palette, context)
        let theme = try read(".config/ghostty/themes/theme-manager")
        for line in [
            "background = #1d2024", "cursor-color = #a0cafd", "cursor-text = #111418",
            "selection-background = #194975", "palette = 0=#111418", "palette = 15=#e1e2e8",
        ] {
            XCTAssertTrue(theme.contains("\n\(line)\n"), line)
        }
        XCTAssertEqual(theme.components(separatedBy: "palette = ").count - 1, 16)
    }

    func testAlacrittyTheme() throws {
        _ = try ThemeTarget.alacritty.apply(palette, context)
        let theme = try read(".config/alacritty/theme-manager.toml")
        XCTAssertTrue(theme.contains("[colors.primary]\nbackground = \"#1d2024\"\nforeground = \"#e1e2e8\"\n"))
        XCTAssertTrue(theme.contains("[colors.selection]\ntext = \"#d1e4ff\"\nbackground = \"#194975\"\n"))
        XCTAssertTrue(theme.contains("[colors.normal]\nblack = \"#111418\"\nred = \"#cd80a9\"\n"))
        XCTAssertTrue(theme.contains("[colors.bright]\nblack = \"#42474e\"\n"))
        XCTAssertTrue(theme.hasSuffix("white = \"#e1e2e8\"\n"))
    }

    func testWeztermScheme() throws {
        _ = try ThemeTarget.wezterm.apply(palette, context)
        let scheme = try read(".config/wezterm/colors/theme-manager.toml")
        XCTAssertTrue(scheme.contains("[colors]\nforeground = \"#e1e2e8\"\nbackground = \"#1d2024\"\n"))
        XCTAssertTrue(scheme.contains(
            "\nansi = [\"#111418\", \"#cd80a9\", \"#6a9bd2\", \"#d6bee4\", \"#00b02d\", \"#a0cafd\", \"#bbc7db\", \"#e1e2e8\"]\n"))
        XCTAssertTrue(scheme.contains("\nbrights = [\"#42474e\", "))
        XCTAssertTrue(scheme.hasSuffix("[metadata]\nname = \"theme-manager\"\n"))
    }

    func testITermDynamicProfile() throws {
        _ = try ThemeTarget.iterm2.apply(palette, context)
        let data = try Data(contentsOf: home.appendingPathComponent(
            "Library/Application Support/iTerm2/DynamicProfiles/theme-manager.json"))
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let profile = try XCTUnwrap((document["Profiles"] as? [[String: Any]])?.first)

        XCTAssertEqual(profile["Name"] as? String, "Theme Manager")
        XCTAssertNotNil(UUID(uuidString: try XCTUnwrap(profile["Guid"] as? String)))
        for index in 0..<16 { XCTAssertNotNil(profile["Ansi \(index) Color"], "Ansi \(index)") }
        let background = try XCTUnwrap(profile["Background Color"] as? [String: Any])
        XCTAssertEqual(background["Color Space"] as? String, "sRGB")
        XCTAssertEqual(try XCTUnwrap(background["Red Component"] as? Double), 0x1d / 255.0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(background["Blue Component"] as? Double), 0x24 / 255.0, accuracy: 0.0001)
    }

    func testVersionComparison() {
        XCTAssertTrue(isVersion("1.2.0", atLeast: [1, 2, 0]))
        XCTAssertTrue(isVersion("Ghostty 1.4.1 (stable)", atLeast: [1, 2, 0]))
        XCTAssertTrue(isVersion("2.0", atLeast: [1, 2, 0]))
        XCTAssertFalse(isVersion("1.1.3", atLeast: [1, 2, 0]))
        XCTAssertFalse(isVersion("tip", atLeast: [1, 2, 0]))
    }

    // MARK: Exports

    func testExportsRoundTripAndFormats() throws {
        _ = try ThemeTarget.exports.apply(palette, context)
        let directory = context.exportDirectory

        let saved = try XCTUnwrap(Exports.load(from: directory))
        XCTAssertEqual(saved.palette, palette)
        XCTAssertEqual(saved.wallpaper?.path, "/Users/me/Wallpapers/lake view.jpg")

        let json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: directory.appendingPathComponent("colors.json"))) as? [String: Any])
        XCTAssertEqual((json["special"] as? [String: String])?["background"], "#1d2024")  // pywal layout
        XCTAssertEqual((json["colors"] as? [String: String])?["color5"], "#a0cafd")

        let shell = try read(".cache/theme-manager/colors.sh")
        XCTAssertTrue(shell.contains("\nwallpaper='/Users/me/Wallpapers/lake view.jpg'\n"))
        XCTAssertTrue(shell.contains("\ncolor0='#111418'\n"))
        XCTAssertTrue(shell.contains("\nmd_primary='#a0cafd'\n"))
        XCTAssertTrue(try read(".cache/theme-manager/colors.fish").contains("\nset -g md_surface_container '#1d2024'\n"))
        XCTAssertTrue(try read(".cache/theme-manager/colors.css").contains("\n  --md-on-background: #e1e2e8;\n"))

        let sequences = try read(".cache/theme-manager/sequences")
        XCTAssertTrue(sequences.hasPrefix("\u{1b}]4;0;#111418\u{1b}\\"))
        XCTAssertTrue(sequences.contains("\u{1b}]11;#1d2024\u{1b}\\"))
    }

    func testShellExportQuotesAwkwardPaths() {
        var context = context
        context.wallpaper = URL(fileURLWithPath: "/tmp/it's $HOME.jpg")
        let shell = Exports.shell(palette, palette.terminal(), context)
        XCTAssertTrue(shell.contains("\nwallpaper='/tmp/it'\\''s $HOME.jpg'\n"))
    }

    // MARK: Settings

    func testConfigFillsMissingKeysWithDefaults() throws {
        let file = home.appendingPathComponent("config.json")
        try #"{"scheme": "scheme-vibrant", "targets": {"osc": true}}"#.write(to: file, atomically: true, encoding: .utf8)
        let config = try ThemeConfig.load(from: file)

        XCTAssertEqual(config.scheme, .vibrant)
        XCTAssertEqual(config.targets, ["osc": true])
        XCTAssertEqual(config.appearance, .dark)
        XCTAssertTrue(config.setWallpaper)
        XCTAssertNil(config.wallpaperFolder)
    }

    func testConfigRoundTripAndErrors() throws {
        let file = home.appendingPathComponent("nested/config.json")
        XCTAssertEqual(try ThemeConfig.load(from: file), ThemeConfig())  // no file yet

        var config = ThemeConfig()
        config.appearance = .auto
        config.ansiStyle = .semantic
        config.rotationMinutes = 60
        config.wallpaperFolder = "~/Pictures/Walls"
        try config.save(to: file)
        XCTAssertEqual(try ThemeConfig.load(from: file), config)
        XCTAssertTrue(config.library.directory.path.hasSuffix("/Pictures/Walls"))

        try "{ not json".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ThemeConfig.load(from: file))  // reported, not silently reset
    }

    // MARK: Engine

    func testEngineAppliesOnlyEnabledTargetsAndRunsHooks() throws {
        var config = ThemeConfig()
        config.targets = Dictionary(uniqueKeysWithValues: ThemeTarget.all.map { ($0.id, false) })
        config.targets["ghostty"] = true
        config.targets["exports"] = true
        config.ansiStyle = .semantic

        let record = home.appendingPathComponent("hook-output.txt")
        try write("#!/bin/sh\necho \"$1|$THEME_MODE|$THEME_PRIMARY\" > '\(record.path)'\n. \"$THEME_COLORS_SH\" && echo \"$color1\" >> '\(record.path)'\n",
                  to: ".config/theme-manager/hooks/10-record.sh")
        try write("#!/bin/sh\necho boom >&2\nexit 7\n", to: ".config/theme-manager/hooks/20-fails.sh")
        try write("not executable\n", to: ".config/theme-manager/hooks/notes.txt")
        for hook in ["10-record.sh", "20-fails.sh"] {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: home.appendingPathComponent(".config/theme-manager/hooks/\(hook)").path)
        }

        let engine = ThemeEngine(config: config, context: context)
        let wallpaper = URL(fileURLWithPath: "/Users/me/Wallpapers/lake view.jpg")
        let entries = engine.apply(palette, wallpaper: wallpaper)

        XCTAssertEqual(entries.map(\.id), ["ghostty", "exports", "hook:10-record.sh", "hook:20-fails.sh"])
        XCTAssertEqual(entries.filter { $0.error != nil }.map(\.id), ["hook:20-fails.sh"])
        XCTAssertTrue(try XCTUnwrap(entries.last?.error).contains("boom"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent(".config/kitty").path))

        // The hook got the wallpaper, the mode and the palette, and could source colors.sh.
        let semanticRed = palette.terminal(.semantic).ansi[1]
        XCTAssertEqual(try String(contentsOf: record, encoding: .utf8),
                       "/Users/me/Wallpapers/lake view.jpg|dark|#a0cafd\n\(semanticRed)\n")
        XCTAssertTrue(try read(".config/ghostty/themes/theme-manager").contains("palette = 1=\(semanticRed)\n"))
    }

    func testOptInTargetsStayOffUntilEnabled() {
        var config = ThemeConfig()
        XCTAssertFalse(ThemeEngine(config: config, context: context).isEnabled(.openTerminals))
        XCTAssertTrue(ThemeEngine(config: config, context: context).isEnabled(.exports))
        config.targets["osc"] = true
        config.targets["exports"] = false
        XCTAssertTrue(ThemeEngine(config: config, context: context).isEnabled(.openTerminals))
        XCTAssertFalse(ThemeEngine(config: config, context: context).isEnabled(.exports))
    }

    func testTargetIdsAreUnique() {
        XCTAssertEqual(Set(ThemeTarget.all.map(\.id)).count, ThemeTarget.all.count)
    }
}
