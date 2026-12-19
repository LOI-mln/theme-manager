import Foundation

/// Material color scheme variants offered by matugen.
public enum SchemeType: String, Codable, CaseIterable, Identifiable, Sendable {
    case tonalSpot = "scheme-tonal-spot"
    case vibrant = "scheme-vibrant"
    case expressive = "scheme-expressive"
    case fidelity = "scheme-fidelity"
    case content = "scheme-content"
    case neutral = "scheme-neutral"
    case monochrome = "scheme-monochrome"
    case rainbow = "scheme-rainbow"
    case fruitSalad = "scheme-fruit-salad"

    public var id: String { rawValue }
}

/// Generates palettes with the `matugen` command-line tool.
public enum Matugen {
    public static func locate() -> URL? { Shell.find("matugen") }

    public static func palette(
        seed: String, scheme: SchemeType = .tonalSpot, mode: Palette.Mode = .dark, contrast: Double = 0
    ) throws -> Palette {
        guard let matugen = locate() else { throw ThemeError.matugenNotFound }
        var arguments = ["color", "hex", seed, "--json", "hex", "--type", scheme.rawValue, "--mode", mode.rawValue]
        if contrast != 0 { arguments += ["--contrast", String(format: "%.2f", min(max(contrast, -1), 1))] }
        let result = try Shell.run(matugen, arguments)
        guard result.succeeded else { throw ThemeError.commandFailed("matugen : \(String(result.output.suffix(300)))") }
        // matugen may print warnings before the JSON document.
        guard let start = result.output.firstIndex(of: "{") else { throw ThemeError.matugenOutput("pas de JSON") }
        return try parse(Data(result.output[start...].utf8), seed: seed, mode: mode)
    }

    /// Reads matugen's `--json hex` output. Three layouts exist depending on the version:
    /// `colors.<role>.<mode>.color` (4.x), `colors.<role>.<mode>` (3.x) and `colors.<mode>.<role>` (2.x).
    static func parse(_ data: Data, seed: String, mode: Palette.Mode) throws -> Palette {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let colors = root["colors"] as? [String: Any] else { throw ThemeError.matugenOutput("clé « colors » absente") }

        func hex(_ value: Any?) -> String? {
            if let string = value as? String { return string }
            return (value as? [String: Any])?["color"] as? String
        }
        func table(_ source: [String: Any]) -> [String: String] {
            if let byMode = source[mode.rawValue] as? [String: Any], !byMode.isEmpty,
               byMode.values.allSatisfy({ $0 is String }) {
                return byMode.compactMapValues { $0 as? String }  // 2.x: mode first
            }
            return source.compactMapValues { hex(($0 as? [String: Any])?[mode.rawValue]) }
        }

        let roles = table(colors)
        let missing = Palette.requiredRoles.filter { roles[$0] == nil }
        guard missing.isEmpty else { throw ThemeError.matugenOutput("couleurs absentes : \(missing.joined(separator: ", "))") }
        let base16 = (root["base16"] as? [String: Any]).map(table) ?? [:]
        return Palette(mode: mode, seed: seed, roles: roles, base16: base16)
    }
}
