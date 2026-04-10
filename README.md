# Theme Manager

A small macOS app: pick a wallpaper from a gallery and it sets it on every Space and display, then regenerates a matching color theme for **kitty**, **SketchyBar** and **JankyBorders** (palette generated with [matugen](https://github.com/InioX/matugen)).

## Requirements

- macOS (Ventura or later)
- Python 3 with `flask`, `pywebview` (`pip3 install -r requirements.txt`) and `pillow`
- [matugen](https://github.com/InioX/matugen) (`cargo install matugen`)
- [kitty](https://sw.kovidgoyal.net/kitty/), [SketchyBar](https://github.com/FelixKratz/SketchyBar), [JankyBorders](https://github.com/FelixKratz/JankyBorders)

## Usage

```sh
python3 app.py          # run directly
./install.sh            # or build ~/Applications/ThemeManager.app
```

Wallpapers are read from `~/Wallpapers` (override with `THEME_MANAGER_WALLPAPERS=/path`).

You can also run the theme script on its own:

```sh
./theme.sh [/path/to/image.jpg]   # defaults to the current wallpaper
```

## Files

| File | Role |
|---|---|
| `app.py` | Flask + pywebview gallery UI |
| `theme.sh` | Extracts dominant color, runs matugen, writes kitty / SketchyBar / borders configs and reloads them |
| `set_wallpaper_all_spaces.py` | Patches the macOS wallpaper plist to set the image on all Spaces |

## License

MIT
