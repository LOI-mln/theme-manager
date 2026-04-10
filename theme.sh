#!/bin/bash
# theme.sh — Génère automatiquement le thème kitty + sketchybar depuis le wallpaper actif
# Usage: theme
# Ou avec un wallpaper spécifique: theme /chemin/vers/image.jpg

set -e
exec > /tmp/theme.log 2>&1
echo "--- Script started at $(date) ---"
echo "Args: $@"

# ─── Config ───────────────────────────────────────────────────────────────────
export PYTHONPATH="$HOME/Library/Python/3.9/lib/python/site-packages:${PYTHONPATH:-}"
export PATH="/opt/homebrew/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"
SKETCHYBAR_COLORS="$HOME/.config/sketchybar/colors.lua"
KITTY_COLORS_FILE="$HOME/.config/kitty/colors.conf"
KITTY_CONF="$HOME/.config/kitty/kitty.conf"
BORDERS_CONFIG="$HOME/.config/borders/bordersrc"
MATUGEN="$HOME/.cargo/bin/matugen"

# ─── 1. Trouver le wallpaper actif ────────────────────────────────────────────
if [ -n "$1" ]; then
  WALLPAPER="$1"
else
  WALLPAPER=$(osascript -e 'tell application "System Events" to get picture of current desktop')
fi

if [ -z "$WALLPAPER" ] || [ ! -f "$WALLPAPER" ]; then
  echo "❌ Wallpaper introuvable: $WALLPAPER"
  exit 1
fi

echo "🖼  Wallpaper: $WALLPAPER"

# ─── 2. Extraire la couleur dominante de l'image ─────────────────────────────
echo "🎨 Extraction de la couleur dominante..."
if [ -n "$2" ]; then
  # Couleur pré-extraite passée en argument
  FIRST_COLOR="$2"
else
  FIRST_COLOR=$(/usr/bin/python3 -c "
from PIL import Image
img = Image.open('$WALLPAPER').convert('RGB')
img.thumbnail((50,50))
pixels = list(img.getdata())
r = sum(p[0] for p in pixels)//len(pixels)
g = sum(p[1] for p in pixels)//len(pixels)
b = sum(p[2] for p in pixels)//len(pixels)
print(f'#{r:02x}{g:02x}{b:02x}')
" 2>/dev/null || true)
fi

if [ -z "$FIRST_COLOR" ]; then
  echo "❌ Impossible d'extraire la couleur (pillow installé ?)"
  echo "   pip3 install pillow --break-system-packages"
  exit 1
fi

echo "   Couleur source: $FIRST_COLOR"

# ─── 3. Générer la palette matugen ────────────────────────────────────────────
echo "🎨 Génération de la palette..."
JSON=$("$MATUGEN" color hex "$FIRST_COLOR" --json hex --type scheme-tonal-spot) || {
  echo "❌ Erreur lors de l'exécution de matugen:"
  "$MATUGEN" color hex "$FIRST_COLOR" --json hex --type scheme-tonal-spot
  exit 1
}

if [ -z "$JSON" ]; then
  echo "❌ matugen n'a pas retourné de résultat"
  exit 1
fi

# ─── 4. Extraire les couleurs depuis le JSON ──────────────────────────────────
get_color() {
  printf "%s" "$JSON" | /usr/bin/python3 -c "
import json, sys
try:
    data = json.load(sys.stdin)
    keys = '$1'.split('.')
    val = data
    for k in keys:
        val = val[k]
    print(val['color'])
except Exception as e:
    print(f'Erreur Python sur la clé {sys.argv[1]}: {e}', file=sys.stderr)
    sys.exit(1)
" "$1"
}

BG=$(get_color "colors.background.dark")
FG=$(get_color "colors.on_background.dark")
PRIMARY=$(get_color "colors.primary.dark")
SECONDARY=$(get_color "colors.secondary.dark")
TERTIARY=$(get_color "colors.tertiary.dark")
SURFACE=$(get_color "colors.surface_container.dark")
OUTLINE=$(get_color "colors.outline_variant.dark")
ON_SURFACE=$(get_color "colors.on_surface_variant.dark")
PRIMARY_CONTAINER=$(get_color "colors.primary_container.dark")
ON_PRIMARY_CONTAINER=$(get_color "colors.on_primary_container.dark")

BASE08=$(get_color "base16.base08.dark")
BASE09=$(get_color "base16.base09.dark")
BASE0A=$(get_color "base16.base0a.dark")
BASE0B=$(get_color "base16.base0b.dark")

echo "✅ Couleurs extraites"
if [ -z "$PRIMARY" ]; then PRIMARY="#3b82f6"; fi
if [ -z "$BG" ]; then BG="#0f172a"; fi
echo "   Background : $BG"
echo "   Primary    : $PRIMARY"
echo "   Secondary  : $SECONDARY"

# ─── 5. Convertir hex en format Lua 0xff ─────────────────────────────────────
to_lua() {
  echo "0xff${1#\#}" | tr '[:upper:]' '[:lower:]'
}

to_lua_alpha() {
  local hex="${1#\#}"
  local alpha="$2"
  echo "0x${alpha}${hex}" | tr '[:upper:]' '[:lower:]'
}

# ─── 6. Écrire colors.lua ────────────────────────────────────────────────────
echo "📝 Mise à jour de $SKETCHYBAR_COLORS..."

cat > "$SKETCHYBAR_COLORS" << EOF
-- Auto-généré par theme.sh depuis: $(basename "$WALLPAPER")
-- $(date "+%Y-%m-%d %H:%M")

return {
  with_alpha = function(color, alpha)
    if alpha < 0.0 then alpha = 0.0 elseif alpha > 1.0 then alpha = 1.0 end
    return (color & 0x00ffffff) | (math.floor(alpha * 255.0) << 24)
  end,

  black       = $(to_lua "$BG"),
  white       = $(to_lua "$FG"),
  red         = $(to_lua "$BASE09"),
  green       = $(to_lua "$BASE0A"),
  blue        = $(to_lua "$BASE0B"),
  cyan        = $(to_lua "$SECONDARY"),
  yellow      = $(to_lua "$TERTIARY"),
  orange      = $(to_lua "$BASE08"),
  magenta     = $(to_lua "$PRIMARY"),
  grey        = $(to_lua "$ON_SURFACE"),
  transparent = 0x00000000,

  bar = {
    bg     = $(to_lua_alpha "${BG#\#}" "ff"),
    border = $(to_lua_alpha "${PRIMARY#\#}" "60"),
  },
  popup = {
    bg     = $(to_lua_alpha "${SURFACE#\#}" "d0"),
    border = $(to_lua "$OUTLINE"),
  },
  bg1 = $(to_lua_alpha "${SURFACE#\#}" "80"),
  bg2 = $(to_lua "$OUTLINE"),

  text = $(to_lua "$PRIMARY"),
}
EOF

# ─── 7. Écrire colors.conf pour kitty ────────────────────────────────────────
echo "🐱 Mise à jour des couleurs kitty..."

cat > "$KITTY_COLORS_FILE" << EOF
# Auto-généré par theme.sh depuis: $(basename "$WALLPAPER")
# $(date "+%Y-%m-%d %H:%M")

background              $SURFACE
foreground              $FG

cursor                  $PRIMARY
cursor_text_color       $BG

selection_background    $PRIMARY_CONTAINER
selection_foreground    $ON_PRIMARY_CONTAINER

color0                  $BG
color8                  $OUTLINE

color1                  $BASE09
color9                  $BASE09

color2                  $BASE0A
color10                 $BASE0A

color3                  $TERTIARY
color11                 $TERTIARY

color4                  $BASE0B
color12                 $BASE0B

color5                  $PRIMARY
color13                 $PRIMARY

color6                  $SECONDARY
color14                 $SECONDARY

color7                  $FG
color15                 $FG

url_color               $PRIMARY
EOF

# S'assurer que kitty.conf inclut colors.conf
if ! grep -q "include colors.conf" "$KITTY_CONF" 2>/dev/null; then
  echo "" >> "$KITTY_CONF"
  echo "include colors.conf" >> "$KITTY_CONF"
  echo "✅ Ajout de 'include colors.conf' dans kitty.conf"
fi

# ─── 8. Écrire bordersrc ─────────────────────────────────────────────────────
echo "🔲 Mise à jour de JankyBorders..."

# Préparer les couleurs pour borders (format 0xaarrggbb)
# On s'assure que c'est en minuscules pour éviter tout souci
P_HEX=$(echo "${PRIMARY#\#}" | tr '[:upper:]' '[:lower:]')
B_ACTIVE="0xff$P_HEX"
B_INACTIVE="0x44$P_HEX"

cat > "$BORDERS_CONFIG" << EOF
#!/bin/bash

options=(
    style=round
    width=6.0
    hidpi=on
    active_color=$B_ACTIVE
    inactive_color=$B_INACTIVE
)

borders "\${options[@]}"
EOF

# ─── 9. Recharger ─────────────────────────────────────────────────────────────
echo "🔄 Rechargement sketchybar..."
sketchybar --reload

echo "🔄 Rechargement kitty..."
kill -SIGUSR1 $(pgrep -f "kitty" | head -1) 2>/dev/null || true

echo "🔄 Rechargement JankyBorders..."
killall borders 2>/dev/null || true
# On redirige tout pour éviter que le script ne bloque l'app (important !)
bash "$BORDERS_CONFIG" > /dev/null 2>&1 &

echo ""
echo "✨ Thème appliqué depuis $(basename "$WALLPAPER") !"
