import SwiftUI
import ThemeManagerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let selection = Binding<AppModel.Tab?>(
            get: { model.tab },
            set: { if let tab = $0 { model.tab = tab } })

        NavigationSplitView {
            List(selection: selection) {
                Label("Bibliothèque", systemImage: "photo.on.rectangle.angled")
                    .tag(AppModel.Tab.library)
                Section("En ligne") {
                    ForEach(WallpaperSource.allCases) { source in
                        Label(source.name, systemImage: source.symbol)
                            .tag(AppModel.Tab.source(source))
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { PaletteStrip() }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            switch model.tab {
            case .library: LibraryView()
            case .source(let source): ExploreView(source: source).id(source)
            }
        }
        .overlay {
            if let activity = model.activity {
                ActivityOverlay(text: activity)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.activity)
        .animation(.spring(duration: 0.35), value: model.toast)
        .task(id: model.toast?.id) {
            guard model.toast != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { model.toast = nil }
        }
        .fileImporter(
            isPresented: $model.isImporting, allowedContentTypes: [.image], allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { model.importFiles(urls) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            model.importFiles(files)
            return !files.isEmpty
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.reload()  // pick up files added from Finder
            model.readCurrentTheme()  // and a theme applied from the command line
        }
        .task { model.reload() }
    }
}

/// Dims the window while a theme is being applied.
struct ActivityOverlay: View {
    let text: String

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text(text).font(.headline)
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }
}

struct ToastView: View {
    let toast: AppModel.Toast

    var body: some View {
        Label(toast.message, systemImage: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .symbolRenderingMode(.multicolor)
            .font(.callout.weight(.medium))
            .lineLimit(3)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            .frame(maxWidth: 520)
    }
}

/// A 16:10 wallpaper tile; details appear on hover.
struct WallpaperCard: View {
    let source: ImageSource
    var placeholder = Color.primary.opacity(0.06)
    let title: String
    let actionLabel: String
    /// SF Symbol shown in the top-right corner.
    var badge: String?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay { ThumbnailView(source: source, placeholder: placeholder) }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text(actionLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor, in: Capsule())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .opacity(hovering ? 1 : 0)
                }
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Image(systemName: badge)
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .shadow(radius: 3)
                            .padding(8)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.primary.opacity(hovering ? 0.3 : 0.1))
                }
                .shadow(color: .black.opacity(hovering ? 0.3 : 0.12), radius: hovering ? 12 : 4, y: hovering ? 6 : 2)
                .scaleEffect(hovering ? 1.015 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
        .accessibilityLabel("\(actionLabel) \(title)")
    }
}
