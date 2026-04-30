#!/bin/bash
# ============================================================
#  StreamGo App Icon Generator
#  Converts the SVG source into all required PNG sizes
#  as specified in Assets.xcassets/AppIcon.appiconset/Contents.json
#
#  Requirements: rsvg-convert (librsvg) or inkscape or ImageMagick
#    brew install librsvg    # macOS
#    apt install librsvg2-bin # Linux
# ============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ICONSET="${SCRIPT_DIR}/StreamGo/Resources/Assets.xcassets/AppIcon.appiconset"
SVG_SOURCE="${ICONSET}/icon.svg"

# Check prerequisites
if ! command -v rsvg-convert &>/dev/null && ! command -v convert &>/dev/null && ! command -v python3 &>/dev/null; then
    echo "ERROR: No SVG-to-PNG converter found."
    echo "Install one of: librsvg (rsvg-convert), ImageMagick (convert), or Python 3 with Pillow"
    echo ""
    echo "  brew install librsvg     # macOS"
    echo "  apt install librsvg2-bin  # Linux"
    exit 1
fi

# Pick converter
if command -v rsvg-convert &>/dev/null; then
    CONVERTER="rsvg"
elif command -v convert &>/dev/null; then
    CONVERTER="imagemagick"
else
    CONVERTER="python"
fi

echo "Using converter: ${CONVERTER}"
echo "SVG source:     ${SVG_SOURCE}"
echo "Output dir:     ${ICONSET}"
echo ""

# ── Size definitions (logical-size, scale, filename) ──
# Format: "width:scale:filename"
SIZES=(
    "20:2:icon-20@2x.png"
    "20:3:icon-20@3x.png"
    "29:2:icon-29@2x.png"
    "29:3:icon-29@3x.png"
    "40:2:icon-40@2x.png"
    "40:3:icon-40@3x.png"
    "60:2:icon-60@2x.png"
    "60:3:icon-60@3x.png"
    "20:1:icon-20.png"
    "29:1:icon-29.png"
    "40:1:icon-40.png"
    "76:1:icon-76.png"
    "76:2:icon-76@2x.png"
    "83.5:2:icon-83.5@2x.png"
    "1024:1:icon-1024.png"
)

success=0
failed=0

for entry in "${SIZES[@]}"; do
    IFS=':' read -r logical scale filename <<< "$entry"

    # Calculate pixel size (logical * scale, rounded)
    pixels=$(echo "$logical * $scale" | bc -l | awk '{printf "%.0f", $0}')
    output="${ICONSET}/${filename}"

    printf "  %-20s  →  %sx%spx  " "${filename}" "${pixels}" "${pixels}"

    case "$CONVERTER" in
        rsvg)
            if rsvg-convert -w "$pixels" -h "$pixels" -o "$output" "$SVG_SOURCE" 2>/dev/null; then
                echo "✓"
                ((success++))
            else
                echo "✗"
                ((failed++))
            fi
            ;;
        imagemagick)
            if convert -background none -density 300 -resize "${pixels}x${pixels}" "$SVG_SOURCE" "$output" 2>/dev/null; then
                echo "✓"
                ((success++))
            else
                echo "✗"
                ((failed++))
            fi
            ;;
        python)
            python3 -c "
from PIL import Image
# Python SVG rendering limited — skipping
print('SKIP')
" 2>/dev/null || {
                echo "(Python — install librsvg for native conversion)"
                ((failed++))
            }
            ;;
    esac
done

echo ""
echo "Generated ${success} icons, ${failed} failed."
echo ""
echo "Icon set: ${ICONSET}"
echo ""
echo "Next: Add this path to Xcode project, then build:"
echo "  ./build.sh"
echo ""
