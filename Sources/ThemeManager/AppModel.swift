import Foundation
import Observation
import ServiceManagement
import ThemeManagerCore

@MainActor @Observable
final class AppModel {
    enum Tab: Hashable { case library, source(WallpaperSource) }

    struct Toast: Equatable {
        let id = UUID()
        let message: String
        let isError: Bool
    }

    /// Saved to `~/.config/theme-manager/config.json` on every change.
    var config: ThemeConfig {
        didSet { configDidChange(from: oldValue) }
    }
    private(set) var library: WallpaperLibrary
    let explorers = Dictionary(uniqueKeysWithValues: WallpaperSource.allCases.map { ($0, ExploreModel(source: $0)) })
    private let catalog = RemoteCatalog()

    var tab = Tab.library
    var wallpapers: [URL] = []
    var libraryNames: Set<String> = []
    /// The wallpaper and palette of the last apply, from this app or the command line.
    private(set) var currentWallpaper: URL?
    private(set) var palette: Palette?
    private(set) var lastReport: ApplyReport?
    /// Most recently applied first.
    private(set) var recents: [URL] = []
    /// Label of the blocking operation in progress, if any.
    var activity: String?
    var toast: Toast?
    var isImporting = false
    /// Ids of the online wallpapers being downloaded.
    var downloading: Set<String> = []

    private var rotation: Timer?
    private var pendingRetheme: Task<Void, Never>?
    private var appearanceObserver: NSObjectProtocol?

    init() {
        var loadError: String?
        var loaded = ThemeConfig()
        do {
            loaded = try ThemeConfig.load()
        } catch {
            loadError = "config.json est invalide, réglages par défaut utilisés : \(error.localizedDescription)"
        }
        config = loaded
        library = loaded.library
        recents = (UserDefaults.standard.stringArray(forKey: "recentWallpapers") ?? [])
            .map { URL(fileURLWithPath: $0) }
        readCurrentTheme()
        scheduleRotation()
        AppDelegate.terminateAfterLastWindowClosed = !config.showMenuBarIcon
        if let loadError { show(loadError, isError: true) }

        // In automatic appearance, follow the system when it switches between light and dark.
        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.config.appearance == .auto else { return }
                self.scheduleRetheme(after: .seconds(1))
            }
        }
    }

    func show(_ message: String, isError: Bool = false) {
        toast = Toast(message: message, isError: isError)
    }

    // MARK: Settings

    private func configDidChange(from old: ThemeConfig) {
        guard config != old else { return }
        do {
            try config.save()
        } catch {
            show("Réglages non enregistrés : \(error.localizedDescription)", isError: true)
        }
        if config.wallpaperFolder != old.wallpaperFolder {
            library = config.library
            reload()
        }
        if config.rotationMinutes != old.rotationMinutes { scheduleRotation() }
        AppDelegate.terminateAfterLastWindowClosed = !config.showMenuBarIcon

        // Anything that changes the generated files is applied right away, so settings preview live.
        let themeChanged = config.scheme != old.scheme || config.appearance != old.appearance
            || config.ansiStyle != old.ansiStyle || config.contrast != old.contrast
            || config.targets != old.targets
        if themeChanged { scheduleRetheme(after: .milliseconds(400)) }
    }

    func isEnabled(_ target: ThemeTarget) -> Bool {
        ThemeEngine(config: config).isEnabled(target)
    }

    func setEnabled(_ enabled: Bool, for target: ThemeTarget) {
        config.targets[target.id] = enabled
    }

    /// Bumped after each change so views re-read the system's login item state.
    private var loginItemRevision = 0

    var launchesAtLogin: Bool {
        get {
            _ = loginItemRevision
            return SMAppService.mainApp.status == .enabled
        }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                show("Ouverture à la connexion : \(error.localizedDescription)", isError: true)
            }
            loginItemRevision += 1
        }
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
        await performApply(url, setWallpaper: nil)
    }

    /// Applies a random wallpaper of the library, other than the current one.
    func applyRandom() async {
        if wallpapers.isEmpty { reload() }
        let candidates = wallpapers.filter { $0.standardizedFileURL != currentWallpaper?.standardizedFileURL }
        guard let pick = (candidates.isEmpty ? wallpapers : candidates).randomElement() else {
            show("La bibliothèque est vide", isError: true)
            return
        }
        await apply(pick)
    }

    /// Regenerates the theme from the current wallpaper without setting it again.
    func retheme() async {
        guard activity == nil, let current = currentWallpaper,
              FileManager.default.fileExists(atPath: current.path) else { return }
        await performApply(current, setWallpaper: false)
    }

    private func scheduleRetheme(after delay: Duration) {
        pendingRetheme?.cancel()
        pendingRetheme = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await retheme()
        }
    }

    private func performApply(_ url: URL, setWallpaper: Bool?) async {
        activity = "Application du thème…"
        defer { activity = nil }
        let engine = ThemeEngine(config: config)
        do {
            let report = try await Task.detached(priority: .userInitiated) {
                try engine.apply(image: url, setWallpaper: setWallpaper)
            }.value
            lastReport = report
            palette = report.palette
            currentWallpaper = url
            remember(url)
            if let failure = report.failures.first {
                let others = report.failures.count > 1 ? " (+\(report.failures.count - 1))" : ""
                show("Thème appliqué, sauf \(failure.name)\(others) : \(failure.error ?? "")", isError: true)
            } else {
                show("Thème appliqué")
            }
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    private func remember(_ url: URL) {
        recents.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
        recents.insert(url, at: 0)
        recents = Array(recents.prefix(8))
        UserDefaults.standard.set(recents.map(\.path), forKey: "recentWallpapers")
    }

    /// Picks up the last apply, including one made from the command line.
    func readCurrentTheme() {
        guard let saved = Exports.load(from: ThemeContext().exportDirectory) else { return }
        palette = saved.palette
        currentWallpaper = saved.wallpaper
    }

    private func scheduleRotation() {
        rotation?.invalidate()
        rotation = nil
        guard config.rotationMinutes > 0 else { return }
        rotation = Timer.scheduledTimer(withTimeInterval: TimeInterval(config.rotationMinutes * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.applyRandom() }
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
        await performApply(url, setWallpaper: nil)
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
