import Foundation
import Observation
import ThemeManagerCore

@MainActor @Observable
final class AppModel {
    enum Tab: Hashable { case library, source(WallpaperSource) }

    struct Toast: Equatable {
        let id = UUID()
        let message: String
        let isError: Bool
    }

    let library = WallpaperLibrary()
    let explorers = Dictionary(uniqueKeysWithValues: WallpaperSource.allCases.map { ($0, ExploreModel(source: $0)) })
    private let catalog = RemoteCatalog()

    var tab = Tab.library
    var wallpapers: [URL] = []
    var libraryNames: Set<String> = []
    var currentName = UserDefaults.standard.string(forKey: "currentWallpaper")
    /// Label of the blocking operation in progress, if any.
    var activity: String?
    var toast: Toast?
    var isImporting = false
    /// Ids of the online wallpapers being downloaded.
    var downloading: Set<String> = []

    func show(_ message: String, isError: Bool = false) {
        toast = Toast(message: message, isError: isError)
    }

    // MARK: Library

    func reload() {
        do {
            wallpapers = try library.list()
        } catch {
            show(error.localizedDescription, isError: true)
        }
        libraryNames = Set(wallpapers.map(\.lastPathComponent))
    }

    func importFiles(_ urls: [URL]) {
        var imported = 0
        var failure: String?
        for url in urls {
            do {
                try library.importImage(from: url)
                imported += 1
            } catch {
                failure = error.localizedDescription
            }
        }
        reload()
        if imported > 0 { tab = .library }
        if let failure {
            show(failure, isError: true)
        } else if imported > 0 {
            show(imported == 1 ? "Image ajoutée à la bibliothèque" : "\(imported) images ajoutées à la bibliothèque")
        }
    }

    func trash(_ url: URL) {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        } catch {
            show(error.localizedDescription, isError: true)
        }
        reload()
    }

    // MARK: Theme

    func apply(_ url: URL) async {
        guard activity == nil else { return }
        await performApply(url)
    }

    private func performApply(_ url: URL) async {
        guard let script = ThemeApplier.locateScript() else {
            activity = nil
            show(ThemeError.scriptNotFound.localizedDescription, isError: true)
            return
        }
        activity = "Application du thème…"
        defer { activity = nil }
        do {
            try await Task.detached(priority: .userInitiated) {
                try ThemeApplier.apply(image: url, script: script)
            }.value
            currentName = url.lastPathComponent
            UserDefaults.standard.set(currentName, forKey: "currentWallpaper")
            show("Thème appliqué")
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    // MARK: Online sources

    func addToLibrary(_ wallpaper: RemoteWallpaper) async {
        if await download(wallpaper) != nil {
            show("Ajouté à la bibliothèque")
        }
    }

    func downloadAndApply(_ wallpaper: RemoteWallpaper) async {
        guard activity == nil else { return }
        activity = "Téléchargement…"
        guard let url = await download(wallpaper) else {
            activity = nil
            return
        }
        await performApply(url)
    }

    private func download(_ wallpaper: RemoteWallpaper) async -> URL? {
        downloading.insert(wallpaper.id)
        defer { downloading.remove(wallpaper.id) }
        do {
            let url = try await catalog.download(wallpaper, into: library)
            reload()
            return url
        } catch {
            show(error.localizedDescription, isError: true)
            return nil
        }
    }
}

@MainActor @Observable
final class ExploreModel {
    let source: WallpaperSource
    var query = SearchQuery()
    private(set) var results: [RemoteWallpaper] = []
    private(set) var total: Int?
    private(set) var isLoading = false
    private(set) var error: String?
    /// The query the current results belong to.
    private(set) var loadedQuery: SearchQuery?

    private let catalog = RemoteCatalog()
    private var seen: Set<String> = []
    private var cursor: String?
    private var hasMore = true
    /// Bumped on every new search so a slow response for an older query is dropped.
    private var generation = 0

    init(source: WallpaperSource) {
        self.source = source
    }

    /// Starts over with the current query.
    func search() async {
        generation += 1
        loadedQuery = query
        results = []
        seen = []
        total = nil
        cursor = nil
        hasMore = true
        isLoading = false
        await loadMore()
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }
        let current = generation
        isLoading = true
        error = nil
        do {
            // Sources filtered on our side can return an empty page; keep going a little.
            var added = 0
            var attempts = 0
            while added == 0, hasMore, attempts < 5 {
                attempts += 1
                let page = try await catalog.page(of: source, query: query, cursor: cursor)
                guard current == generation else { return }
                cursor = page.next
                hasMore = page.next != nil
                total = page.total
                let fresh = page.items.filter { seen.insert($0.id).inserted }
                results += fresh
                added += fresh.count
            }
        } catch {
            guard current == generation else { return }
            let cancelled = error is CancellationError || (error as? URLError)?.code == .cancelled
            if !cancelled { self.error = error.localizedDescription }
        }
        isLoading = false
    }
}
