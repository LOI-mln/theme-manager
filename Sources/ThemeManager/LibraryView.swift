import SwiftUI
import ThemeManagerCore

struct LibraryView: View {
    @Environment(AppModel.self) private var model

    private let columns = [GridItem(.adaptive(minimum: 240, maximum: 420), spacing: 16)]

    var body: some View {
        Group {
            if model.wallpapers.isEmpty {
                ContentUnavailableView {
                    Label("Aucun fond d'écran", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Importez des images, glissez-les dans la fenêtre ou parcourez les galeries en ligne.")
                } actions: {
                    Button("Importer des images…") { model.isImporting = true }
                    Button("Parcourir Wallhaven") { model.tab = .source(.wallhaven) }
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(model.wallpapers, id: \.self) { url in
                            card(for: url)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle("Bibliothèque")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItemGroup {
                Button {
                    NSWorkspace.shared.open(model.library.directory)
                } label: {
                    Label("Ouvrir le dossier", systemImage: "folder")
                }
                .help("Ouvrir le dossier des fonds d'écran dans le Finder")

                Button {
                    model.isImporting = true
                } label: {
                    Label("Importer", systemImage: "plus")
                }
                .help("Importer des images (⌘O)")
            }
        }
    }

    private var subtitle: String {
        switch model.wallpapers.count {
        case 0: return ""
        case 1: return "1 fond d'écran"
        case let count: return "\(count) fonds d'écran"
        }
    }

    private func card(for url: URL) -> some View {
        let name = url.lastPathComponent
        return WallpaperCard(
            source: .file(url),
            title: name,
            actionLabel: "Appliquer",
            badge: url.standardizedFileURL == model.currentWallpaper?.standardizedFileURL ? "checkmark.circle.fill" : nil
        ) {
            Task { await model.apply(url) }
        }
        .contextMenu {
            Button("Appliquer") { Task { await model.apply(url) } }
            Button("Afficher dans le Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Divider()
            Button("Placer dans la corbeille", role: .destructive) { model.trash(url) }
        }
    }
}
