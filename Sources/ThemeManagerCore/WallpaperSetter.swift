import Foundation

/// Sets the same wallpaper on every Space and display (macOS Ventura+) by patching the
/// wallpaper store, which `NSWorkspace.setDesktopImageURL` cannot do (current Space only).
public enum WallpaperSetter {
    public static var defaultIndexURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/com.apple.wallpaper/Store/Index.plist")
    }

    public static func setOnAllSpaces(_ image: URL, indexURL: URL = defaultIndexURL) throws {
        guard FileManager.default.fileExists(atPath: image.path) else {
            throw ThemeError.unreadableImage(image.lastPathComponent)
        }
        let original = try Data(contentsOf: indexURL)
        let patched = try patchedIndex(original, image: image, now: Date())
        try patched.write(to: indexURL, options: .atomic)

        // WallpaperAgent re-reads the store when it restarts.
        let killall = Process()
        killall.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killall.arguments = ["WallpaperAgent"]
        killall.standardOutput = FileHandle.nullDevice
        killall.standardError = FileHandle.nullDevice
        try? killall.run()
        killall.waitUntilExit()
    }

    /// Returns the store with every desktop (system default, each Space, each display)
    /// pointing at `image`. Screen saver ("Idle") entries are left untouched.
    public static func patchedIndex(_ data: Data, image: URL, now: Date) throws -> Data {
        guard let root = try PropertyListSerialization.propertyList(
            from: data, options: .mutableContainers, format: nil) as? NSMutableDictionary
        else { throw ThemeError.wallpaperStore("format inattendu") }

        let configuration = try PropertyListSerialization.data(
            fromPropertyList: [
                "type": "imageFile",
                "url": ["relative": image.resolvingSymlinksInPath().absoluteString],
            ],
            format: .binary, options: 0)

        func patch(_ entry: NSMutableDictionary) {
            let desktop = entry["Desktop"] as? NSMutableDictionary ?? NSMutableDictionary()
            desktop["Content"] = [
                "Choices": [[
                    "Configuration": configuration,
                    "Files": [Any](),
                    "Provider": "com.apple.wallpaper.choice.image",
                ] as [String: Any]],
                "EncodedOptionValues": "$null",
                "Shuffle": "$null",
            ] as [String: Any]
            desktop["LastSet"] = now
            desktop["LastUse"] = now
            entry["Desktop"] = desktop
            entry["Type"] = "individual"
        }

        func patchAll(in container: Any?) {
            guard let container = container as? NSMutableDictionary else { return }
            for value in container.allValues {
                if let entry = value as? NSMutableDictionary { patch(entry) }
            }
        }

        if let systemDefault = root["SystemDefault"] as? NSMutableDictionary {
            patch(systemDefault)
        }
        if let spaces = root["Spaces"] as? NSMutableDictionary {
            for value in spaces.allValues {
                guard let space = value as? NSMutableDictionary else { continue }
                if let spaceDefault = space["Default"] as? NSMutableDictionary {
                    patch(spaceDefault)
                }
                patchAll(in: space["Displays"])
            }
        }
        patchAll(in: root["Displays"])

        return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }
}
