import SwiftUI
import ThemeManagerCore

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("Général", systemImage: "gearshape") }
            TargetSettings()
                .tabItem { Label("Cibles", systemImage: "scope") }
            AutomationSettings()
                .tabItem { Label("Automatisation", systemImage: "clock.arrow.2.circlepath") }
        }
        .frame(width: 580, height: 540)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Form {
            Section("Bibliothèque") {
                LabeledContent("Dossier") {
                    Text(model.library.directory.path)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    if model.config.wallpaperFolder != nil {
                        Button("Par défaut") { model.config.wallpaperFolder = nil }
                    }
                    Button("Choisir…", action: chooseFolder)
                }
            }

            Section {
                Picker("Apparence", selection: $model.config.appearance) {
                    Text("Sombre").tag(ThemeConfig.Appearance.dark)
                    Text("Claire").tag(ThemeConfig.Appearance.light)
                    Text("Automatique (suit le système)").tag(ThemeConfig.Appearance.auto)
                }
                Picker("Schéma", selection: $model.config.scheme) {
                    ForEach(SchemeType.allCases) { Text($0.label).tag($0) }
                }
                Picker("Couleurs ANSI", selection: $model.config.ansiStyle) {
                    Text("Harmonisées avec le fond d'écran").tag(AnsiStyle.harmonized)
                    Text("Sémantiques (le rouge reste rouge)").tag(AnsiStyle.semantic)
                }
                LabeledContent("Contraste") {
                    Slider(value: $model.config.contrast, in: -1...1, step: 0.25) {
                        EmptyView()
                    } minimumValueLabel: {
                        Text("−")
                    } maximumValueLabel: {
                        Text("+")
                    }
                    .frame(width: 220)
                }
                Toggle("Changer aussi le fond d'écran sur tous les bureaux", isOn: $model.config.setWallpaper)
            } header: {
                Text("Thème")
            } footer: {
                Text("Les changements de thème sont appliqués tout de suite au fond d'écran actuel.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = model.library.directory
        panel.prompt = "Choisir"
        if panel.runModal() == .OK, let url = panel.url {
            model.config.wallpaperFolder = url.path
        }
    }
}

// MARK: - Targets

private struct TargetSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let context = ThemeContext()
        let hooks = ThemeEngine(config: model.config).hooks(in: context)

        Form {
            section("Terminaux", kind: .terminal, context)
            section("Bureau", kind: .desktop, context)
            section("Pour vos propres scripts", kind: .export, context)

            Section {
                Toggle("Lancer les hooks après chaque application", isOn: $model.config.runHooks)
                LabeledContent(hooks.isEmpty ? "Aucun hook" : hooks.map(\.lastPathComponent).joined(separator: ", ")) {
                    Button("Ouvrir le dossier") {
                        try? FileManager.default.createDirectory(at: context.hooksDirectory, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(context.hooksDirectory)
                    }
                }
            } header: {
                Text("Hooks")
            } footer: {
                Text("Tout fichier exécutable de ce dossier est lancé avec le chemin du fond d'écran en argument et la palette dans l'environnement (THEME_PRIMARY, THEME_COLORS_JSON…).")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func section(_ title: String, kind: ThemeTarget.Kind, _ context: ThemeContext) -> some View {
        Section(title) {
            ForEach(ThemeTarget.all.filter { $0.kind == kind }) { target in
                TargetRow(target: target, detected: target.isDetected(in: context))
            }
        }
    }
}

private struct TargetRow: View {
    let target: ThemeTarget
    let detected: Bool

    @Environment(AppModel.self) private var model

    var body: some View {
        let enabled = model.isEnabled(target)
        let result = model.lastReport?.entries.first { $0.id == target.id }

        Toggle(isOn: Binding(get: { enabled }, set: { model.setEnabled($0, for: target) })) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(target.name)
                    if !detected {
                        Text("non détecté")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(target.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if enabled, let setup = target.setup {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(setup)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(setup, forType: .string)
                            model.show("Copié")
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                        .help("Copier. À ajouter une fois à votre configuration.")
                    }
                }

                if enabled, let result {
                    if let error = result.error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    } else if let note = result.note {
                        Label(note, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - Automation

private struct AutomationSettings: View {
    @Environment(AppModel.self) private var model

    private var installCommand: String {
        let binary = Bundle.main.executablePath ?? "ThemeManager"
        return "mkdir -p ~/.local/bin && ln -sf \"\(binary)\" ~/.local/bin/theme-manager"
    }

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                Picker("Changer de fond d'écran", selection: $model.config.rotationMinutes) {
                    Text("Jamais").tag(0)
                    Text("Toutes les 15 minutes").tag(15)
                    Text("Toutes les 30 minutes").tag(30)
                    Text("Toutes les heures").tag(60)
                    Text("Toutes les 3 heures").tag(180)
                    Text("Toutes les 6 heures").tag(360)
                    Text("Tous les jours").tag(1440)
                }
                Toggle("Icône dans la barre des menus", isOn: $model.config.showMenuBarIcon)
                Toggle("Ouvrir à la connexion", isOn: $model.launchesAtLogin)
            } header: {
                Text("Rotation")
            } footer: {
                Text("La rotation choisit une image au hasard dans la bibliothèque tant que l'app tourne. Avec l'icône dans la barre des menus, l'app continue de tourner une fois la fenêtre fermée.")
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack(alignment: .firstTextBaseline) {
                    Text(installCommand)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(3)
                    Spacer()
                    Button("Copier") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(installCommand, forType: .string)
                        model.show("Copié")
                    }
                }
            } header: {
                Text("Ligne de commande")
            } footer: {
                Text("Installe la commande theme-manager (apply, random, refresh, palette, targets) pour vos scripts et raccourcis clavier.")
                    .foregroundStyle(.secondary)
            }

            Section("Fichiers") {
                LabeledContent("Réglages") {
                    Button("Afficher config.json") {
                        NSWorkspace.shared.activateFileViewerSelecting([ThemeConfig.fileURL()])
                    }
                }
                LabeledContent("Palette exportée") {
                    Button("Ouvrir le dossier") { NSWorkspace.shared.open(ThemeContext().exportDirectory) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

extension SchemeType {
    var label: String {
        switch self {
        case .tonalSpot: return "Tonal (par défaut)"
        case .vibrant: return "Vif"
        case .expressive: return "Expressif"
        case .fidelity: return "Fidèle à la couleur source"
        case .content: return "Contenu"
        case .neutral: return "Neutre"
        case .monochrome: return "Monochrome"
        case .rainbow: return "Arc-en-ciel"
        case .fruitSalad: return "Salade de fruits"
        }
    }
}

// MARK: - Palette

/// The current palette, at the bottom of the sidebar. Click a color to copy it.
struct PaletteStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let palette = model.palette {
            let terminal = palette.terminal(model.config.ansiStyle)
            let swatches: [(String, String)] = [
                ("Primaire", palette.primary), ("Secondaire", palette.secondary), ("Tertiaire", palette.tertiary),
                ("Fond", terminal.background), ("Texte", terminal.foreground),
            ] + zip(["Rouge", "Vert", "Jaune", "Bleu", "Magenta", "Cyan"], terminal.ansi[1...6]).map { ($0, $1) }

            VStack(alignment: .leading, spacing: 8) {
                Text("Palette actuelle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 6), count: 6), alignment: .leading, spacing: 6) {
                    ForEach(swatches, id: \.0) { name, hex in
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(hex, forType: .string)
                            model.show("\(hex) copié")
                        } label: {
                            Circle()
                                .fill(Color(hex: hex) ?? .clear)
                                .frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                        .help("\(name) · \(hex)")
                        .accessibilityLabel("\(name), \(hex)")
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
