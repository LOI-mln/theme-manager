<p align="center">
  <img src="assets/icon.png" width="128" alt="Theme Manager icon">
</p>

<h1 align="center">Theme Manager</h1>

<p align="center">
  Pick a wallpaper, get a matching desktop.<br>
  A native macOS app that sets your wallpaper on every Space and recolors your terminal,
  <b>SketchyBar</b>, <b>JankyBorders</b> and anything you can script to match.
</p>

<p align="center">
  <a href="https://github.com/LOI-mln/theme-manager/actions/workflows/ci.yml"><img src="https://github.com/LOI-mln/theme-manager/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-orange" alt="SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

---

## Contents

- [Features](#features)
- [How it works](#how-it-works)
- [What gets themed](#what-gets-themed)
- [Online galleries](#online-galleries)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Command line](#command-line)
- [Palette files and hooks](#palette-files-and-hooks)
- [Settings](#settings)
- [Files it writes](#files-it-writes)
- [Network and privacy](#network-and-privacy)
- [Project layout](#project-layout)
- [Development](#development)
- [Troubleshooting](#troubleshooting)
- [Credits](#credits)
- [License](#license)

## Features

- **Native app.** SwiftUI, no Python, no shell script, no background server. One small binary.
- **One click to re-theme.** Click a wallpaper: it is set on *every* Space and display, and everything below is recolored from it.
- **Any terminal.** kitty, Ghostty, Alacritty, WezTerm and iTerm2 each get a native theme file; any other terminal that is open can be recolored live with escape sequences.
- **Nothing is all-or-nothing.** Targets are detected, can be switched on and off, and fail independently: a bar that is not running no longer stops your terminal from being themed.
- **Scriptable.** The palette is exported as JSON, shell, fish and CSS, your own hook scripts run after every apply, and the app doubles as a command-line tool.
- **Light, dark or automatic.** Nine Material You scheme variants, a contrast setting, and an automatic mode that re-themes when macOS switches appearance.
- **Rotation and menu bar.** A random wallpaper every 15 minutes to every day, and a menu bar icon for a random pick or a recent wallpaper without opening the window.
- **Local library.** Shows the images of `~/Wallpapers` (or any folder you choose), most recently added first. Import with the **+** button, `⌘O`, or by dropping files on the window.
- **Huge online galleries.** Wallhaven, Wikimedia Commons, Bing's photo of the day and Unsplash, in 4K by default, with preview before you download. No account, no API key.

The interface is in French.

## How it works

```mermaid
flowchart LR
    A[Wallpaper<br>local or downloaded] --> B[Set on every Space<br>and display]
    A --> C[Average color]
    C --> D[matugen<br>Material You palette]
    D --> E[Terminals]
    D --> F[SketchyBar<br>JankyBorders]
    D --> G[Palette files<br>JSON, sh, fish, CSS]
    G --> H[Your hooks]
```

1. **Wallpaper.** macOS only lets apps change the wallpaper of the current Space. To change all of them, the app rewrites the wallpaper store (`~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`) so every Space and display points at the image, then restarts `WallpaperAgent`. Screen saver settings are left alone.
2. **Seed color.** The image is reduced to 50 pixels and averaged into one `#rrggbb` color.
3. **Palette.** [`matugen`](https://github.com/InioX/matugen) turns that color into a Material You palette, in the scheme and appearance you chose.
4. **Targets.** Each enabled target writes its own file and reloads its tool. Then the palette files are exported and your hooks run.

## What gets themed

| Target | File written | One-time setup | Live reload |
|---|---|---|---|
| **kitty** | `~/.config/kitty/colors.conf` | None: `include colors.conf` is appended to `kitty.conf` once | Yes (`SIGUSR1`) |
| **Ghostty** | `~/.config/ghostty/themes/theme-manager` | `theme = theme-manager` | Yes on 1.2+ (`SIGUSR2`); older versions: `⌘⇧,` |
| **Alacritty** | `~/.config/alacritty/theme-manager.toml` | `[general]`<br>`import = ["theme-manager.toml"]` | Yes on 0.14+ (config watcher) |
| **WezTerm** | `~/.config/wezterm/colors/theme-manager.toml` | `config.color_scheme = 'theme-manager'` | Yes (the app touches `wezterm.lua`) |
| **iTerm2** | Dynamic profile "Theme Manager" | Select the profile, or set it as default | New sessions; see note |
| **Any open terminal** | Escape sequences sent to every open terminal | Opt-in; add `cat ~/.cache/theme-manager/sequences` to your shell startup for new windows | Yes |
| **SketchyBar** | `~/.config/sketchybar/colors.lua` | None (layout of [FelixKratz's Lua config](https://github.com/FelixKratz/dotfiles)) | Yes (`sketchybar --reload`) |
| **JankyBorders** | `~/.config/borders/bordersrc` | None | Yes (settings sent to the running instance) |
| **Palette files** | `~/.cache/theme-manager/` | Use them from your own configs | — |

Things worth knowing:

- A target is on when its tool is detected (its config folder or app exists). Switch any of them in **Réglages › Cibles**, where the setup line can be copied.
- Apart from kitty's include line, your own config files are never edited: each terminal gets a separate theme file that you reference once.
- **JankyBorders**: only the two colors of an existing `bordersrc` are replaced, so your width, style and lists are kept. A running instance is updated in place rather than restarted.
- **SketchyBar** and JankyBorders that are not running are simply themed for their next start.
- **ANSI colors** come in two styles. *Harmonized* (default) takes all sixteen colors from the palette, so the terminal matches the wallpaper but "red" may be pink or blue. *Semantic* keeps red, green, yellow, blue, magenta and cyan recognizable, nudged toward the palette; choose it if you rely on colors in `git diff` or test output.
- **Apple's Terminal** has no supported way to change its ANSI colors from outside and ignores the escape sequences.
- **Tested here**: kitty, SketchyBar and JankyBorders. Ghostty, Alacritty, WezTerm and iTerm2 support was written against each project's documentation and source; whether open iTerm2 sessions recolor without reselecting the profile is not confirmed. Reports are welcome.

## Online galleries

| Source | Content | Search | Filters | Size of the catalog |
|---|---|:---:|:---:|---|
| [Wallhaven](https://wallhaven.cc) | Community wallpapers: general and anime (safe-for-work only) | ✅ | Sorting, period, categories, orientation, resolution | ~80,000 in 4K landscape, ~500,000 in total |
| [Wikimedia Commons](https://commons.wikimedia.org) | Featured pictures by default; any search covers all of Commons | ✅ | Orientation, resolution | ~14,000 featured pictures in 4K, millions when searching |
| Bing | The photo of the day, always 3840×2160 | — | — | One per day since late 2023 |
| Unsplash | A curated set of Unsplash photos | — | Orientation, resolution | About 400 in 4K |

Details worth knowing:

- **Wallhaven** opens on *Les plus aimés* (most favorited of all time). The *Top* sorting only ranks a recent period (a day to a year), so it returns far fewer results; that is expected.
- **Wikimedia Commons** originals can be 100 MB panoramas. Images wider than 3840 px are downloaded as a 3840 px rendition; smaller ones as the original file.
- **Bing** only publishes the last two weeks itself. The list of older days comes from the community [Bing Wallpaper Archive](https://github.com/npanuhin/Bing-Wallpaper-Archive); the images themselves are still served by Bing. If the archive is unreachable the app falls back to Bing's own two weeks.
- **Unsplash**'s API needs a key, so the app uses the public photo list of [Lorem Picsum](https://picsum.photos), which serves Unsplash photos. It has no search.

Downloaded files are named after their source (`wallhaven-rqwpmj.png`, `bing-2026-12-16.jpg`, …), which is how the app knows an online image is already in your library.

## Requirements

| | |
|---|---|
| **System** | macOS 14 (Sonoma) or later, Apple Silicon or Intel |
| **Palette** | [matugen](https://github.com/InioX/matugen) 2.x to 4.x (`cargo install matugen` or `brew install matugen`), found in Homebrew, cargo, nix and `~/.local/bin` locations |
| **Themed tools** | Whichever you use: [kitty](https://sw.kovidgoyal.net/kitty/), [Ghostty](https://ghostty.org), [Alacritty](https://alacritty.org), [WezTerm](https://wezterm.org), [iTerm2](https://iterm2.com), [SketchyBar](https://github.com/FelixKratz/SketchyBar), [JankyBorders](https://github.com/FelixKratz/JankyBorders). None is required. |
| **To build** | Xcode 16 or the Swift 6 toolchain |

## Installation

### Download

A prebuilt, unsigned Apple Silicon `ThemeManager.app` is attached to each [release](https://github.com/LOI-mln/theme-manager/releases). The app is not notarized: on first launch, right-click it and choose **Open**.

### Build from source

```sh
git clone https://github.com/LOI-mln/theme-manager.git
cd theme-manager
./install.sh
```

`install.sh` builds a release binary, wraps it in an app bundle and installs it as `~/Applications/ThemeManager.app`.

Other ways to run it:

```sh
scripts/build_app.sh     # only build dist/ThemeManager.app (and a zip)
swift run ThemeManager   # run from source, no bundle
```

## Usage

### Library

| Action | How |
|---|---|
| Apply a wallpaper and its theme | Click it |
| Random wallpaper | `⌘R`, or the menu bar icon |
| Regenerate the theme without changing the wallpaper | `⇧⌘R` |
| Import images | **+** in the toolbar, `⌘O`, or drop files on the window |
| Open the wallpaper folder | Folder button in the toolbar |
| Show a file in the Finder / move it to the Trash | Right-click the wallpaper |
| Copy a color of the current palette | Click it at the bottom of the sidebar |
| Settings | `⌘,` |

Anything you add to the folder from the Finder shows up when you come back to the app.

### Online galleries

| Action | How |
|---|---|
| Choose a source | Sidebar, under **En ligne** |
| Search (Wallhaven, Wikimedia Commons) | Search field, then `Return` |
| Sort and filter | Toolbar pickers and the **Filtres** menu |
| Preview | Click an image |
| Add to the library | **Ajouter** in the preview, or right-click the image |
| Download and apply in one step | **Appliquer** in the preview (`Return`), or right-click the image |
| Open the image's web page | **Voir sur …** in the preview |

Images already in your library carry a download badge.

### Menu bar and rotation

With the menu bar icon on (the default), the app keeps running after you close its window. The icon offers a random wallpaper, your recent ones, and the settings. **Réglages › Automatisation** sets a rotation interval and opens the app at login; rotation runs for as long as the app does.

## Command line

The app binary is also a command-line tool that uses the same settings. Install a short name once (the exact command is in **Réglages › Automatisation**):

```sh
mkdir -p ~/.local/bin && ln -sf ~/Applications/ThemeManager.app/Contents/MacOS/ThemeManager ~/.local/bin/theme-manager
```

| Command | Effect |
|---|---|
| `theme-manager apply <image>` | Set the wallpaper and theme everything. `--no-wallpaper` only themes. |
| `theme-manager random` | Apply a random image of the library |
| `theme-manager refresh` | Regenerate the theme from the current wallpaper, e.g. after editing `config.json` |
| `theme-manager palette` | Show the current palette as color swatches; `--json` prints `colors.json` |
| `theme-manager targets` | List the targets, whether each is enabled and detected, and your hooks |
| `theme-manager help` | Usage |

`apply` prints one line per target and exits with status 3 if any target failed, so it is safe in scripts. Bind `theme-manager random` to a key in skhd or Raycast, or run it from `cron` or `launchd`.

## Palette files and hooks

Every apply writes the palette to `~/.cache/theme-manager/`:

| File | Use |
|---|---|
| `colors.json` | Everything: wallpaper path, mode, the 16 terminal colors, all Material roles, base16 |
| `colors.sh` | `. ~/.cache/theme-manager/colors.sh` in any POSIX shell script |
| `colors.fish` | `source ~/.cache/theme-manager/colors.fish` |
| `colors.css` | `@import` it for CSS custom properties (`--color4`, `--md-primary`, …) |
| `sequences` | `cat` it to recolor the current terminal |

Variable names follow [pywal](https://github.com/dylanaraps/pywal) (`wallpaper`, `background`, `foreground`, `cursor`, `color0` … `color15`, and `special` / `colors` in the JSON), so configs written for pywal work by changing one path. Material roles are added with an `md_` prefix (`md_primary`, `md_surface_container`, …).

**Hooks** theme anything else. Every executable file in `~/.config/theme-manager/hooks/` runs after each apply, in name order, with the wallpaper path as its argument and these variables: `THEME_WALLPAPER`, `THEME_MODE`, `THEME_COLORS_JSON`, `THEME_COLORS_SH`, `THEME_BACKGROUND`, `THEME_FOREGROUND`, `THEME_PRIMARY`, `THEME_SECONDARY`, `THEME_TERTIARY`. A hook has 30 seconds; a failing hook is reported and does not stop the others.

```sh
#!/bin/sh
# ~/.config/theme-manager/hooks/10-tmux.sh  (chmod +x)
. "$THEME_COLORS_SH"
tmux set -g status-style "bg=$background,fg=$foreground" 2>/dev/null
tmux set -g pane-active-border-style "fg=$md_primary" 2>/dev/null
exit 0
```

## Settings

Settings live in `~/.config/theme-manager/config.json`, so they can go in your dotfiles; the app and the command line share them. Every key is optional.

| Key | Default | Values |
|---|---|---|
| `appearance` | `"dark"` | `"dark"`, `"light"`, `"auto"` (follows macOS) |
| `scheme` | `"scheme-tonal-spot"` | `scheme-vibrant`, `scheme-expressive`, `scheme-fidelity`, `scheme-content`, `scheme-neutral`, `scheme-monochrome`, `scheme-rainbow`, `scheme-fruit-salad` |
| `ansiStyle` | `"harmonized"` | `"harmonized"`, `"semantic"` |
| `contrast` | `0` | `-1` to `1` |
| `targets` | `{}` | Explicit choices, e.g. `{"osc": true, "sketchybar": false}`; a target that is not listed is on when detected |
| `setWallpaper` | `true` | `false` to only theme |
| `runHooks` | `true` | |
| `wallpaperFolder` | unset | A folder; otherwise `$THEME_MANAGER_WALLPAPERS`, then `~/Wallpapers` |
| `rotationMinutes` | `0` | Minutes between random wallpapers; `0` is off |
| `showMenuBarIcon` | `true` | |

Target ids are `kitty`, `ghostty`, `alacritty`, `wezterm`, `iterm2`, `osc`, `sketchybar`, `borders` and `exports`. An invalid file is reported and left untouched until you change a setting in the app.

## Files it writes

| Path | Why |
|---|---|
| `~/Wallpapers/` (or your folder) | Imported and downloaded images |
| `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` | Wallpaper of every Space and display |
| The theme file of each enabled target | See [What gets themed](#what-gets-themed) |
| `~/.config/kitty/kitty.conf` | `include colors.conf` appended once if missing |
| `~/.cache/theme-manager/` | Palette files |
| `~/.config/theme-manager/config.json` | Settings, written when you change one |
| `~/Library/Caches/com.thememanager.app/` | Thumbnail and network caches; safe to delete |

Theme files are **overwritten** on every apply. Keep your own tweaks in your main config, or in a hook.

## Network and privacy

The app has no telemetry and no account. It only talks to the gallery you are browsing:

| Source | Hosts |
|---|---|
| Wallhaven | `wallhaven.cc`, `th.wallhaven.cc`, `w.wallhaven.cc` |
| Wikimedia Commons | `commons.wikimedia.org`, `upload.wikimedia.org`, `thumb.wikimedia.org` |
| Bing | `bing.npanuhin.me` (list of days), `bing.com` (images) |
| Unsplash | `picsum.photos` |

Requests carry the search text and a generic `ThemeManager/2.0` user agent, nothing else. Wallhaven is always queried in safe-for-work mode.

Images belong to their authors. Wallpapers from these sources are fine for personal use on your desktop; check the license on the image's page before reusing one elsewhere.

## Project layout

```
Package.swift
Sources/
  ThemeManagerCore/        No UI, fully unit-tested
    WallpaperLibrary.swift   The local folder: listing, importing
    WallpaperSetter.swift    Wallpaper on every Space and display
    DominantColor.swift      Seed color of an image
    Matugen.swift            Runs matugen and reads its output
    Palette.swift            Palette, the 16 terminal colors, color math
    ThemeTarget.swift        Target model; SketchyBar, JankyBorders, exports
    Terminals.swift          kitty, Ghostty, Alacritty, WezTerm, iTerm2, escape sequences
    Exports.swift            colors.json, .sh, .fish, .css, sequences
    ThemeEngine.swift        Settings, apply, hooks, report
    Shell.swift              Finding and running command-line tools
    RemoteCatalog.swift      Shared model, query and downloads for online sources
    Wallhaven.swift  Wikimedia.swift  Bing.swift  Unsplash.swift
  ThemeManager/            SwiftUI app
    main.swift               Command line or app
    CommandLineTool.swift    apply, random, refresh, palette, targets
    ThemeManagerApp.swift    Window, settings, menu bar, menu commands
    AppModel.swift           App state, rotation; one ExploreModel per online source
    ContentView.swift        Sidebar, toast, wallpaper tile
    LibraryView.swift        Local library
    ExploreView.swift        Online gallery, filters, preview sheet
    SettingsView.swift       Settings tabs, palette strip
    ImageLoader.swift        Async thumbnails with memory and disk caches
Tests/ThemeManagerCoreTests/
scripts/
  build_app.sh             Builds dist/ThemeManager.app
  make_icon.swift          Draws assets/AppIcon.icns
assets/                    App icon
```

### Adding a target

A target is a `ThemeTarget` value: an id, a name, how to detect the tool, and a closure that writes its file from a `Palette` and reloads the tool. Add it next to the others in `Terminals.swift` or `ThemeTarget.swift` and list it in `ThemeTarget.all`; it then appears in the settings, the command line and the reports. For something personal, a [hook](#palette-files-and-hooks) is quicker.

### Adding a source

1. Add a case to `WallpaperSource` in `RemoteCatalog.swift`.
2. Write a `page(…)` function that returns a `RemotePage` of `RemoteWallpaper`, next to the existing sources, and route to it from `RemoteCatalog.page(of:query:cursor:)`.
3. Give it a name, a tagline and an SF Symbol in the `WallpaperSource` extension at the bottom of `ExploreView.swift`.

The sidebar, grid, preview and download then work without further changes.

## Development

```sh
swift build
swift test
shellcheck scripts/build_app.sh install.sh
swift scripts/make_icon.swift   # regenerate the icon
```

CI runs the build and tests on macOS and `shellcheck` on the scripts. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Troubleshooting

**"ThemeManager can't be opened because Apple cannot check it"**
The app is not notarized. Right-click it, choose **Open**, then confirm. Or build it yourself with `./install.sh`.

**"matugen est introuvable"**
Install it with `cargo install matugen` or `brew install matugen`. The app looks in `/opt/homebrew/bin`, `/usr/local/bin`, `~/.cargo/bin`, `~/.local/bin` and the nix profile locations.

**One target did not change**
The toast names the first target that failed, and **Réglages › Cibles** shows the error or note under each target. From a terminal, `theme-manager refresh` prints a line per target.

**My terminal did not change**
Ghostty, Alacritty, WezTerm and iTerm2 need their one-time setup line (see [What gets themed](#what-gets-themed)). In Alacritty, colors set in `alacritty.toml` itself win over the imported file.

**The wallpaper does not change**
The wallpaper store only exists on macOS 14 and later, after a wallpaper has been set once in System Settings. Set any wallpaper there, then try again.

**A source shows "Trop de requêtes"**
Wallhaven allows 45 requests per minute without an API key. Wait a minute and press the refresh button.

**Bing only shows about two weeks of photos**
The archive that lists older days was unreachable, so the app fell back to Bing's own list. Press the refresh button later.

**Rotation stopped**
Rotation runs while the app does. Keep the menu bar icon on, or schedule `theme-manager random` with `launchd` or `cron` instead.

## Credits

- [matugen](https://github.com/InioX/matugen) for the Material You palette
- [Wallhaven](https://wallhaven.cc), [Wikimedia Commons](https://commons.wikimedia.org), Bing, [Unsplash](https://unsplash.com) and their contributors for the images
- [Bing Wallpaper Archive](https://github.com/npanuhin/Bing-Wallpaper-Archive) and [Lorem Picsum](https://picsum.photos) for the open image lists
- [kitty](https://sw.kovidgoyal.net/kitty/), [SketchyBar](https://github.com/FelixKratz/SketchyBar) and [JankyBorders](https://github.com/FelixKratz/JankyBorders)

## License

[MIT](LICENSE)
