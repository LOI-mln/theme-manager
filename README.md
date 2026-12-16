<p align="center">
  <img src="assets/icon.png" width="128" alt="Theme Manager icon">
</p>

<h1 align="center">Theme Manager</h1>

<p align="center">
  Pick a wallpaper, get a matching desktop.<br>
  A native macOS app that sets your wallpaper on every Space and recolors
  <b>kitty</b>, <b>SketchyBar</b> and <b>JankyBorders</b> to match.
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
- [Online galleries](#online-galleries)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Configuration](#configuration)
- [Files it writes](#files-it-writes)
- [Network and privacy](#network-and-privacy)
- [Project layout](#project-layout)
- [Development](#development)
- [Troubleshooting](#troubleshooting)
- [Credits](#credits)
- [License](#license)

## Features

- **Native app.** SwiftUI, no Python, no web view, no background server. One small binary.
- **One click to re-theme.** Click a wallpaper: it is set on *every* Space and display, and the terminal, bar and window borders are recolored from it.
- **Local library.** Shows the images of `~/Wallpapers`, most recently added first, with a check mark on the one in use.
- **Import your own images.** Use the **+** button, `⌘O`, or drop files anywhere on the window. Files are copied into the library, never moved or overwritten.
- **Huge online galleries.** Browse Wallhaven, Wikimedia Commons, Bing's photo of the day and Unsplash from the sidebar, with infinite scrolling. No account, no API key.
- **4K by default.** Online results are landscape images of at least 3840×2160 unless you change the filter.
- **Preview before you commit.** Click an online image for a full-size preview, then add it to the library or apply it directly.
- **Fast.** Thumbnails are downsampled off the main thread and cached on disk, so even 60-megapixel upscaled PNGs do not slow the grid down.

The interface is in French.

## How it works

```mermaid
flowchart LR
    A[Wallpaper<br>local or downloaded] --> B[Set on every Space<br>and display]
    A --> C[Average color]
    C --> D[matugen<br>Material You palette]
    D --> E[kitty<br>colors.conf]
    D --> F[SketchyBar<br>colors.lua]
    D --> G[JankyBorders<br>bordersrc]
    E & F & G --> H[Reload the three tools]
```

1. **Wallpaper.** macOS only lets apps change the wallpaper of the current Space. To change all of them, the app rewrites the wallpaper store (`~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`) so every Space and display points at the image, then restarts `WallpaperAgent`. Screen saver settings are left alone.
2. **Seed color.** The image is reduced to 50 pixels and averaged into one `#rrggbb` color.
3. **Palette.** [`matugen`](https://github.com/InioX/matugen) turns that color into a dark Material You palette (`scheme-tonal-spot`).
4. **Configs.** `scripts/theme.sh` writes the palette into the kitty, SketchyBar and JankyBorders config files and reloads the three tools.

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
| **Palette** | [matugen](https://github.com/InioX/matugen), installed with `cargo install matugen` (expected at `~/.cargo/bin/matugen`) |
| **Themed tools** | [kitty](https://sw.kovidgoyal.net/kitty/), [SketchyBar](https://github.com/FelixKratz/SketchyBar), [JankyBorders](https://github.com/FelixKratz/JankyBorders) |
| **To build** | Xcode 16 or the Swift 6 toolchain |
| **For `theme.sh`** | `python3` on the `PATH` (the one shipped with the Xcode command line tools is enough) |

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
| Import images | **+** in the toolbar, `⌘O`, or drop files on the window |
| Open the wallpaper folder | Folder button in the toolbar |
| Show a file in the Finder / move it to the Trash | Right-click the wallpaper |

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

### From the terminal

The theme script works on its own, without the app. It then needs Python 3 with Pillow to compute the seed color:

```sh
scripts/theme.sh                      # theme from the current wallpaper
scripts/theme.sh /path/to/image.jpg   # theme from a given image
```

It only regenerates the theme; it does not change the wallpaper.

## Configuration

| Variable | Default | Purpose |
|---|---|---|
| `THEME_MANAGER_WALLPAPERS` | `~/Wallpapers` | Folder shown in the library; imports and downloads land there |
| `THEME_MANAGER_SCRIPT` | the bundled `theme.sh` | Run another theme script (it receives the image path and the seed color) |
| `THEME_LOG` | unset | File where `theme.sh` appends its output |

Environment variables are read when the app starts, so launch it from a shell to use them:

```sh
THEME_MANAGER_WALLPAPERS=~/Pictures/Walls open ~/Applications/ThemeManager.app
```

To theme other tools, edit `scripts/theme.sh`: the palette is available there as shell variables (`$PRIMARY`, `$BG`, `$SURFACE`, …).

## Files it writes

| Path | Why |
|---|---|
| `~/Wallpapers/` | Imported and downloaded images |
| `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` | Wallpaper of every Space and display |
| `~/.config/kitty/colors.conf` | kitty colors; `include colors.conf` is appended to `kitty.conf` once if missing |
| `~/.config/sketchybar/colors.lua` | SketchyBar colors |
| `~/.config/borders/bordersrc` | JankyBorders colors and options |
| `~/Library/Caches/com.thememanager.app/` | Thumbnail and network caches; safe to delete |

The three config files are **overwritten** on every apply. Keep your own tweaks elsewhere, or put them in `theme.sh`.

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
    ThemeApplier.swift       Wallpaper + color + theme.sh
    RemoteCatalog.swift      Shared model, query and downloads for online sources
    Wallhaven.swift  Wikimedia.swift  Bing.swift  Unsplash.swift
  ThemeManager/            SwiftUI app
    ThemeManagerApp.swift    Entry point, window, menu commands
    AppModel.swift           App state; one ExploreModel per online source
    ContentView.swift        Sidebar, toast, wallpaper tile
    LibraryView.swift        Local library
    ExploreView.swift        Online gallery, filters, preview sheet
    ImageLoader.swift        Async thumbnails with memory and disk caches
Tests/ThemeManagerCoreTests/
scripts/
  theme.sh                 Palette and config generation
  build_app.sh             Builds dist/ThemeManager.app
  make_icon.swift          Draws assets/AppIcon.icns
assets/                    App icon
```

### Adding a source

1. Add a case to `WallpaperSource` in `RemoteCatalog.swift`.
2. Write a `page(…)` function that returns a `RemotePage` of `RemoteWallpaper`, next to the existing sources, and route to it from `RemoteCatalog.page(of:query:cursor:)`.
3. Give it a name, a tagline and an SF Symbol in the `WallpaperSource` extension at the bottom of `ExploreView.swift`.

The sidebar, grid, preview and download then work without further changes.

## Development

```sh
swift build
swift test
shellcheck scripts/theme.sh scripts/build_app.sh install.sh
swift scripts/make_icon.swift   # regenerate the icon
```

CI runs the build and tests on macOS and `shellcheck` on the scripts. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Troubleshooting

**"ThemeManager can't be opened because Apple cannot check it"**
The app is not notarized. Right-click it, choose **Open**, then confirm. Or build it yourself with `./install.sh`.

**The wallpaper changes but the colors do not**
The error is shown at the bottom of the window. The usual causes are matugen missing from `~/.cargo/bin/`, or SketchyBar not running. Run `scripts/theme.sh ~/Wallpapers/some-image.jpg` in a terminal to see the full output, or set `THEME_LOG`.

**The colors change but the wallpaper does not**
The wallpaper store only exists on macOS 14 and later, after a wallpaper has been set once in System Settings. Set any wallpaper there, then try again.

**A source shows "Trop de requêtes"**
Wallhaven allows 45 requests per minute without an API key. Wait a minute and press the refresh button.

**Bing only shows about two weeks of photos**
The archive that lists older days was unreachable, so the app fell back to Bing's own list. Press the refresh button later.

**kitty does not pick up the new colors**
Check that `kitty.conf` contains `include colors.conf`. kitty reloads its config on `SIGUSR1`, which the script sends to the first kitty process it finds.

## Credits

- [matugen](https://github.com/InioX/matugen) for the Material You palette
- [Wallhaven](https://wallhaven.cc), [Wikimedia Commons](https://commons.wikimedia.org), Bing, [Unsplash](https://unsplash.com) and their contributors for the images
- [Bing Wallpaper Archive](https://github.com/npanuhin/Bing-Wallpaper-Archive) and [Lorem Picsum](https://picsum.photos) for the open image lists
- [kitty](https://sw.kovidgoyal.net/kitty/), [SketchyBar](https://github.com/FelixKratz/SketchyBar) and [JankyBorders](https://github.com/FelixKratz/JankyBorders)

## License

[MIT](LICENSE)
