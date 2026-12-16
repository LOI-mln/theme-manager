import Foundation

/// The local folder of wallpapers shown in the app.
public struct WallpaperLibrary: Sendable {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic"]

    public let directory: URL

    /// Defaults to `$THEME_MANAGER_WALLPAPERS`, then `~/Wallpapers`.
    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else if let custom = ProcessInfo.processInfo.environment["THEME_MANAGER_WALLPAPERS"],
                  !custom.isEmpty {
            self.directory = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
        } else {
            self.directory = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Wallpapers")
        }
    }

    public static func isImage(_ url: URL) -> Bool {
        imageExtensions.contains(url.pathExtension.lowercased())
    }

    /// Images in the folder, most recently added first.
    public func list() throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let keys: [URLResourceKey] = [.isRegularFileKey, .addedToDirectoryDateKey]
        let files = try fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )
        let dated: [(url: URL, added: Date)] = files.compactMap { url in
            guard Self.isImage(url),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { return nil }
            return (url, values.addedToDirectoryDate ?? .distantPast)
        }
        return dated.sorted {
            $0.added != $1.added
                ? $0.added > $1.added
                : $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent)
                    == .orderedAscending
        }.map(\.url)
    }

    public func url(named name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    public func contains(named name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(named: name).path)
    }

    /// A destination in the folder that does not overwrite an existing file:
    /// `photo.jpg`, then `photo 2.jpg`, `photo 3.jpg`...
    public func uniqueDestination(forName name: String) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = url(named: name)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let next = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = url(named: next)
            index += 1
        }
        return candidate
    }

    /// Copies an image into the folder and returns its new location.
    @discardableResult
    public func importImage(from source: URL) throws -> URL {
        guard Self.isImage(source) else { throw LibraryError.unsupportedFormat(source.lastPathComponent) }
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if source.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL {
            return source  // already in the library
        }
        let destination = uniqueDestination(forName: source.lastPathComponent)
        try fm.copyItem(at: source, to: destination)
        return destination
    }
}

public enum LibraryError: LocalizedError {
    case unsupportedFormat(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let name):
            return "Format non pris en charge : \(name)"
        }
    }
}
