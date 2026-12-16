import Foundation

public enum ThemeError: LocalizedError {
    case unreadableImage(String)
    case wallpaperStore(String)
    case scriptNotFound
    case scriptFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let name): return "Image illisible : \(name)"
        case .wallpaperStore(let reason): return "Fond d'écran : \(reason)"
        case .scriptNotFound: return "Script theme.sh introuvable"
        case .scriptFailed(let output): return "Le script de thème a échoué : \(output)"
        }
    }
}

/// Sets the wallpaper everywhere, then regenerates the kitty / SketchyBar / JankyBorders theme.
public enum ThemeApplier {
    /// Blocking; call it off the main thread.
    public static func apply(image: URL, script: URL) throws {
        try WallpaperSetter.setOnAllSpaces(image)
        let color = try DominantColor.hex(of: image)
        try runThemeScript(script, image: image, color: color)
    }

    /// `theme.sh` from the app bundle, `$THEME_MANAGER_SCRIPT`, or the repo when run with `swift run`.
    public static func locateScript() -> URL? {
        let fm = FileManager.default
        if let bundled = Bundle.main.url(forResource: "theme", withExtension: "sh") {
            return bundled
        }
        if let custom = ProcessInfo.processInfo.environment["THEME_MANAGER_SCRIPT"],
           fm.fileExists(atPath: custom) {
            return URL(fileURLWithPath: custom)
        }
        var dir = Bundle.main.executableURL?.deletingLastPathComponent()
        for _ in 0..<6 {
            guard let current = dir else { break }
            let candidate = current.appendingPathComponent("scripts/theme.sh")
            if fm.fileExists(atPath: candidate.path) { return candidate }
            dir = current.deletingLastPathComponent()
        }
        return nil
    }

    static func runThemeScript(_ script: URL, image: URL, color: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, image.path, color]

        // Apps launched from Finder get a minimal PATH; add the usual tool locations.
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.cargo/bin"]
        env["PATH"] = (extra + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let text = String(decoding: output, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw ThemeError.scriptFailed(String(text.suffix(400)))
        }
    }
}
