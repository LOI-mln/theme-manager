import Foundation

/// Online galleries the app can browse. None of them needs an account or an API key.
public enum WallpaperSource: String, CaseIterable, Identifiable, Sendable {
    case wallhaven, wikimedia, bing, unsplash

    public var id: String { rawValue }
}

/// A wallpaper from any online source.
public struct RemoteWallpaper: Identifiable, Hashable, Sendable {
    /// Unique across sources, e.g. `wallhaven-rqwpmj`.
    public let id: String
    public let source: WallpaperSource
    public let thumbnail: URL
    /// The image that gets downloaded.
    public let full: URL
    /// File name used in the local library.
    public let fileName: String
    /// Web page of the image, if it has one.
    public var page: URL?
    public let width: Int
    public let height: Int
    public var title: String?
    public var credit: String?
    public var fileSize: Int?
    public var favorites: Int?
    public var views: Int?
    public var colors: [String] = []

    public var aspectRatio: Double { Double(width) / Double(max(height, 1)) }
}

public struct RemotePage: Sendable {
    public let items: [RemoteWallpaper]
    /// Opaque cursor for the next page; `nil` when there is nothing more.
    public let next: String?
    public let total: Int?
}

/// What to look for. Each source uses the fields it understands.
public struct SearchQuery: Equatable, Sendable {
    public enum Sorting: String, CaseIterable, Identifiable, Sendable {
        case favorites, toplist, hot, dateAdded = "date_added", random, views, relevance
        public var id: String { rawValue }
    }

    public enum TopRange: String, CaseIterable, Identifiable, Sendable {
        case day = "1d", threeDays = "3d", week = "1w", month = "1M",
             threeMonths = "3M", sixMonths = "6M", year = "1y"
        public var id: String { rawValue }
    }

    public var text = ""
    /// Minimum resolution such as `3840x2160`; empty for any.
    public var minimumResolution = "3840x2160"
    /// Only landscape images, which is what a desktop wants.
    public var landscapeOnly = true

    // Wallhaven only.
    public var sorting = Sorting.favorites
    public var topRange = TopRange.year
    public var general = true
    public var anime = true
    public var people = false

    public init() {}

    var trimmedText: String { text.trimmingCharacters(in: .whitespaces) }

    /// `minimumResolution` as numbers, `(0, 0)` when there is no minimum.
    var minimumSize: (width: Int, height: Int) {
        let parts = minimumResolution.split(separator: "x").compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : (0, 0)
    }

    /// Client-side filter for sources that cannot filter on the server.
    func accepts(width: Int, height: Int) -> Bool {
        let minimum = minimumSize
        guard width >= minimum.width, height >= minimum.height else { return false }
        guard landscapeOnly else { return true }
        let ratio = Double(width) / Double(max(height, 1))
        return ratio >= 1.2 && ratio <= 2.6  // no portraits, no stitched panoramas
    }
}

public enum RemoteError: LocalizedError {
    case rateLimited
    case http(Int)

    public var errorDescription: String? {
        switch self {
        case .rateLimited: return "Trop de requêtes, réessayez dans une minute"
        case .http(let code): return "Le serveur a répondu avec l'erreur \(code)"
        }
    }
}

/// Browses the online sources and downloads from them.
public struct RemoteCatalog: Sendable {
    /// Shared session; Wikimedia asks clients to identify themselves.
    public static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.httpAdditionalHeaders = ["User-Agent": "ThemeManager/2.0 (macOS wallpaper app)"]
        configuration.urlCache = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
        return URLSession(configuration: configuration)
    }()

    let session: URLSession

    public init(session: URLSession = RemoteCatalog.session) {
        self.session = session
    }

    public func page(of source: WallpaperSource, query: SearchQuery, cursor: String? = nil) async throws -> RemotePage {
        let fetch: Fetch = { try await self.fetch($0) }
        switch source {
        case .wallhaven: return try await Wallhaven.page(query, cursor: cursor, fetch: fetch)
        case .wikimedia: return try await Wikimedia.page(query, cursor: cursor, fetch: fetch)
        case .bing: return try await Bing.page(cursor: cursor, fetch: fetch)
        case .unsplash: return try await Unsplash.page(query, cursor: cursor, fetch: fetch)
        }
    }

    /// Downloads the full image into the library (no-op if it is already there).
    public func download(_ wallpaper: RemoteWallpaper, into library: WallpaperLibrary) async throws -> URL {
        let destination = library.url(named: wallpaper.fileName)
        if FileManager.default.fileExists(atPath: destination.path) { return destination }

        // A data task (not a download task) so a preview already in the URL cache is reused.
        let data = try await fetch(wallpaper.full)
        try FileManager.default.createDirectory(at: library.directory, withIntermediateDirectories: true)
        try data.write(to: destination, options: .atomic)
        return destination
    }

    func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 429 { throw RemoteError.rateLimited }
            guard (200..<300).contains(http.statusCode) else { throw RemoteError.http(http.statusCode) }
        }
        return data
    }
}

typealias Fetch = @Sendable (URL) async throws -> Data
