# Changelog

## 2.1.0

- Theme engine rewritten in Swift: `theme.sh` and its Python dependency are gone
- New terminal targets: Ghostty, Alacritty, WezTerm, iTerm2, and escape sequences for any open terminal (opt-in)
- kitty tabs and window borders follow the palette
- Targets are detected, can be switched on and off, and fail independently; a tool that is not running no longer aborts the apply
- JankyBorders keeps your own `bordersrc` options and is updated in place instead of restarted and relaunched
- Palette exported to `~/.cache/theme-manager/` as JSON, shell, fish, CSS and escape sequences (pywal-compatible names)
- Hooks: executables in `~/.config/theme-manager/hooks/` run after every apply
- Command line: `apply`, `random`, `refresh`, `palette`, `targets`
- Settings window: wallpaper folder, light / dark / automatic appearance, scheme variant, contrast, harmonized or semantic ANSI colors
- Menu bar icon, wallpaper rotation, open at login
- Settings stored in `~/.config/theme-manager/config.json`
- matugen is looked up in Homebrew, cargo, nix and `~/.local/bin` locations; versions 2.x to 4.x are supported
- Removed: `THEME_MANAGER_SCRIPT` and `THEME_LOG` (use a hook instead)

## 2.0.0

- Rewritten as a native SwiftUI app; Python, Flask and pywebview are no longer needed
- Import images into the library (button, `⌘O`, drag and drop); move them to the Trash from the context menu
- Online galleries with preview, download and apply: Wallhaven, Wikimedia Commons, Bing photo of the day, Unsplash
- 4K landscape results by default, infinite scrolling
- App icon

## 1.0.0

- Wallpaper gallery UI (Flask + pywebview)
- Sets the wallpaper on all Spaces and displays
- Generates kitty, SketchyBar and JankyBorders themes with matugen
