# Theme Manager

A small macOS app: pick a wallpaper from a gallery and it sets it on every Space and display, then regenerates a matching color theme for **kitty**, **SketchyBar** and **JankyBorders** (palette generated with [matugen](https://github.com/InioX/matugen)).

## Requirements

- macOS Ventura or later, Python 3.9+
- [matugen](https://github.com/InioX/matugen) (`cargo install matugen`)
- [kitty](https://sw.kovidgoyal.net/kitty/), [SketchyBar](https://github.com/FelixKratz/SketchyBar), [JankyBorders](https://github.com/FelixKratz/JankyBorders)

## Install

```sh
git clone https://github.com/LOI-mln/theme-manager.git
cd theme-manager
pip3 install -e .
```

## Download

A prebuilt, unsigned Apple Silicon `ThemeManager.app` is attached to each [release](https://github.com/LOI-mln/theme-manager/releases). On first launch, right-click the app and choose **Open** (Gatekeeper). You still need matugen, kitty, SketchyBar and JankyBorders installed. To build it yourself: `scripts/build_app.sh`.

## Usage

```sh
python3 -m theme_manager   # run the app
./install.sh               # or build ~/Applications/ThemeManager.app
```

| Variable | Default | Purpose |
|---|---|---|
| `THEME_MANAGER_WALLPAPERS` | `~/Wallpapers` | Folder scanned for images |
| `THEME_LOG` | unset | File where `theme.sh` appends its log |

The theme script also works standalone:

```sh
scripts/theme.sh [/path/to/image.jpg]   # defaults to the current wallpaper
```

## Project layout

```
theme_manager/   Flask backend, UI templates and static assets
scripts/         theme.sh (palette + config generation), set_wallpaper_all_spaces.py
tests/           pytest suite
```

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT
