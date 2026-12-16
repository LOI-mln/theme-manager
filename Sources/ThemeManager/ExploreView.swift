import SwiftUI
import ThemeManagerCore

/// Browses one online source.
struct ExploreView: View {
    let source: WallpaperSource

    @Environment(AppModel.self) private var model
    @State private var searchText = ""
    @State private var selected: RemoteWallpaper?

    private let columns = [GridItem(.adaptive(minimum: 240, maximum: 420), spacing: 16)]

    var body: some View {
        let explore = model.explorers[source]!

        Group {
            if explore.results.isEmpty {
                emptyState(explore)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(explore.results) { wallpaper in
                            card(for: wallpaper)
                                .onAppear {
                                    // Infinite scroll: fetch the next page when the last tile shows up.
                                    if wallpaper.id == explore.results.last?.id {
                                        Task { await explore.loadMore() }
                                    }
                                }
                        }
                    }
                    .padding(20)

                    footer(explore)
                }
            }
        }
        .navigationTitle(source.name)
        .navigationSubtitle(subtitle(explore))
        .modifier(SearchField(enabled: source.supportsSearch, text: $searchText, prompt: "Rechercher sur \(source.name)"))
        .onSubmit(of: .search) { explore.query.text = searchText }
        .onChange(of: searchText) { _, text in
            if text.isEmpty { explore.query.text = "" }  // search field cleared
        }
        .onAppear { searchText = explore.query.text }
        .task(id: explore.query) {
            // Coming back to a source keeps what was already loaded.
            if explore.results.isEmpty || explore.loadedQuery != explore.query { await explore.search() }
        }
        .toolbar { filters(explore) }
        .sheet(item: $selected) { WallpaperDetailView(wallpaper: $0) }
    }

    private func subtitle(_ explore: ExploreModel) -> String {
        guard let total = explore.total, total > 0 else { return source.tagline }
        return "\(total.formatted()) fonds d'écran · \(source.tagline)"
    }

    private func card(for wallpaper: RemoteWallpaper) -> some View {
        let inLibrary = model.libraryNames.contains(wallpaper.fileName)
        return WallpaperCard(
            source: .remote(wallpaper.thumbnail),
            placeholder: wallpaper.colors.first.flatMap(Color.init(hex:)) ?? Color.primary.opacity(0.06),
            title: wallpaper.cardTitle,
            actionLabel: "Aperçu",
            badge: inLibrary ? "arrow.down.circle.fill" : nil
        ) {
            selected = wallpaper
        }
        .contextMenu {
            Button("Appliquer") { Task { await model.downloadAndApply(wallpaper) } }
            Button("Ajouter à la bibliothèque") { Task { await model.addToLibrary(wallpaper) } }
                .disabled(inLibrary)
            if let page = wallpaper.page {
                Divider()
                Button("Voir sur \(source.name)") { NSWorkspace.shared.open(page) }
            }
        }
    }

    @ViewBuilder
    private func emptyState(_ explore: ExploreModel) -> some View {
        if let error = explore.error {
            ContentUnavailableView {
                Label("\(source.name) est injoignable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Réessayer") { Task { await explore.search() } }
            }
        } else if explore.isLoading || explore.loadedQuery != explore.query {
            ProgressView().controlSize(.large)
        } else if explore.query.text.isEmpty {
            ContentUnavailableView(
                "Aucun résultat", systemImage: "photo.on.rectangle.angled",
                description: Text("Essayez d'assouplir les filtres."))
        } else {
            ContentUnavailableView.search(text: explore.query.text)
        }
    }

    @ViewBuilder
    private func footer(_ explore: ExploreModel) -> some View {
        if explore.isLoading {
            ProgressView().padding(.bottom, 24)
        } else if let error = explore.error {
            VStack(spacing: 8) {
                Text(error).foregroundStyle(.secondary)
                Button("Réessayer") { Task { await explore.loadMore() } }
            }
            .padding(.bottom, 24)
        }
    }

    @ToolbarContentBuilder
    private func filters(_ explore: ExploreModel) -> some ToolbarContent {
        @Bindable var explore = explore

        ToolbarItemGroup {
            if source == .wallhaven {
                Picker("Tri", selection: $explore.query.sorting) {
                    ForEach(SearchQuery.Sorting.allCases) { Text($0.label).tag($0) }
                }
                .help("Trier les résultats")

                if explore.query.sorting == .toplist {
                    Picker("Période", selection: $explore.query.topRange) {
                        ForEach(SearchQuery.TopRange.allCases) { Text($0.label).tag($0) }
                    }
                    .help("Période du classement")
                }
            }

            if source.supportsFilters {
                Menu {
                    if source == .wallhaven {
                        Section("Catégories") {
                            Toggle("Général", isOn: $explore.query.general)
                            Toggle("Anime", isOn: $explore.query.anime)
                            Toggle("Personnes", isOn: $explore.query.people)
                        }
                    }
                    Section("Format") {
                        Toggle("Paysage uniquement", isOn: $explore.query.landscapeOnly)
                        Picker("Résolution minimale", selection: $explore.query.minimumResolution) {
                            Text("Toutes").tag("")
                            Text("Full HD (1920×1080)").tag("1920x1080")
                            Text("QHD (2560×1440)").tag("2560x1440")
                            Text("4K (3840×2160)").tag("3840x2160")
                            Text("5K (5120×2880)").tag("5120x2880")
                        }
                    }
                } label: {
                    Label("Filtres", systemImage: "line.3.horizontal.decrease.circle")
                }
                .help("Filtres")
            }

            Button {
                Task { await explore.search() }
            } label: {
                Label("Actualiser", systemImage: "arrow.clockwise")
            }
            .help("Actualiser")
        }
    }
}

/// `.searchable`, only for the sources that can search.
private struct SearchField: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    let prompt: String

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, prompt: prompt)
        } else {
            content
        }
    }
}

/// Full-size preview of an online wallpaper with the download and apply actions.
struct WallpaperDetailView: View {
    let wallpaper: RemoteWallpaper

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let width: CGFloat = 900

    var body: some View {
        let inLibrary = model.libraryNames.contains(wallpaper.fileName)
        let isDownloading = model.downloading.contains(wallpaper.id)

        VStack(spacing: 0) {
            ZStack {
                Color.black
                // Thumbnail first, replaced by the full image once it has loaded.
                ThumbnailView(source: .remote(wallpaper.thumbnail), contentMode: .fit, placeholder: .clear)
                ThumbnailView(source: .remote(wallpaper.full), maxPixel: 2400, contentMode: .fit, placeholder: .clear)
            }
            .frame(width: width, height: min(560, width / wallpaper.aspectRatio))

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(wallpaper.title ?? "\(wallpaper.width) × \(wallpaper.height)")
                        .font(.headline)
                        .lineLimit(1)
                    Text(details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .help(details)

                if !wallpaper.colors.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(wallpaper.colors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex) ?? .clear)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
                        }
                    }
                    .accessibilityHidden(true)
                }

                Spacer(minLength: 0)

                if let page = wallpaper.page {
                    Link("Voir sur \(wallpaper.source.name)", destination: page)
                        .font(.subheadline)
                        .fixedSize()
                }

                Button("Fermer") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button {
                    Task { await model.addToLibrary(wallpaper) }
                } label: {
                    if isDownloading {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(inLibrary ? "Dans la bibliothèque" : "Ajouter", systemImage: inLibrary ? "checkmark" : "arrow.down.circle")
                    }
                }
                .disabled(inLibrary || isDownloading)
                .fixedSize()

                Button("Appliquer") {
                    dismiss()
                    Task { await model.downloadAndApply(wallpaper) }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: width)
    }

    private var details: String {
        var parts: [String] = []
        if wallpaper.title != nil { parts.append("\(wallpaper.width) × \(wallpaper.height)") }
        parts.append(wallpaper.full.pathExtension.isEmpty ? "JPG" : wallpaper.full.pathExtension.uppercased())
        if let size = wallpaper.fileSize {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        }
        if let views = wallpaper.views { parts.append("\(views.formatted()) vues") }
        if let favorites = wallpaper.favorites { parts.append("\(favorites.formatted()) favoris") }
        if let credit = wallpaper.credit { parts.append(credit) }
        return parts.joined(separator: " · ")
    }
}

extension RemoteWallpaper {
    /// One line shown on the tile when hovering.
    var cardTitle: String {
        let resolution = "\(width)×\(height)"
        if let favorites { return "\(resolution)  ·  ♥ \(favorites.formatted())" }
        if let label = title ?? credit { return "\(label)  ·  \(resolution)" }
        return resolution
    }
}

extension WallpaperSource {
    var name: String {
        switch self {
        case .wallhaven: return "Wallhaven"
        case .wikimedia: return "Wikimedia Commons"
        case .bing: return "Bing"
        case .unsplash: return "Unsplash"
        }
    }

    var tagline: String {
        switch self {
        case .wallhaven: return "wallhaven.cc"
        case .wikimedia: return "images remarquables de Wikimedia Commons"
        case .bing: return "photos du jour de Bing en 4K"
        case .unsplash: return "sélection de photos Unsplash (picsum.photos)"
        }
    }

    var symbol: String {
        switch self {
        case .wallhaven: return "sparkles"
        case .wikimedia: return "building.columns"
        case .bing: return "calendar"
        case .unsplash: return "camera"
        }
    }

    var supportsSearch: Bool { self == .wallhaven || self == .wikimedia }
    var supportsFilters: Bool { self != .bing }
}

extension SearchQuery.Sorting {
    var label: String {
        switch self {
        case .favorites: return "Les plus aimés"
        case .toplist: return "Top"
        case .hot: return "Tendances"
        case .dateAdded: return "Récents"
        case .random: return "Aléatoire"
        case .views: return "Les plus vus"
        case .relevance: return "Pertinence"
        }
    }
}

extension SearchQuery.TopRange {
    var label: String {
        switch self {
        case .day: return "24 heures"
        case .threeDays: return "3 jours"
        case .week: return "Semaine"
        case .month: return "Mois"
        case .threeMonths: return "3 mois"
        case .sixMonths: return "6 mois"
        case .year: return "Année"
        }
    }
}
