#!/bin/sh
# Puts an iPhone 17 screenshot (1206 × 2622) in a drawn device frame, on a transparent background.
#   scripts/frame.sh screenshot.png framed.png
# Grab a screenshot from a connected phone with:
#   xcrun devicectl device capture screenshot --device <udid> --destination screenshot.png
set -eu
in=$1
out=$2
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

W=1206 H=2622           # screen, px
R=165                   # screen corner radius (55 pt)
BEZEL=36                # black border around the screen
EDGE=16                 # titanium edge
PAD=24                  # room for the side buttons
B=$((BEZEL + EDGE))
CW=$((W + 2 * (B + PAD)))
CH=$((H + 2 * (B + PAD)))
X0=$PAD Y0=$PAD X1=$((CW - PAD - 1)) Y1=$((CH - PAD - 1))
SX=$((PAD + B)) SY=$((PAD + B))

# Screen with rounded corners.
magick "$in" -resize "${W}x${H}!" \
  \( +clone -alpha extract -fill black -colorize 100 -fill white \
     -draw "roundrectangle 0,0 $((W - 1)),$((H - 1)) $R,$R" \) \
  -alpha off -compose CopyOpacity -composite "$tmp/screen.png"

# Side buttons (left: action, volume up, volume down; right: side button), then the body.
button() { echo "roundrectangle $1,$2 $3,$4 6,6"; }
magick -size "${CW}x${CH}" xc:none \
  -fill '#4a4a50' \
  -draw "$(button $((X0 - 10)) $((Y0 + 520)) $((X0 + 8)) $((Y0 + 640)))" \
  -draw "$(button $((X0 - 10)) $((Y0 + 760)) $((X0 + 8)) $((Y0 + 1000)))" \
  -draw "$(button $((X0 - 10)) $((Y0 + 1060)) $((X0 + 8)) $((Y0 + 1300)))" \
  -draw "$(button $((X1 - 8)) $((Y0 + 860)) $((X1 + 10)) $((Y0 + 1240)))" \
  -fill '#3c3c42' -stroke '#6b6b72' -strokewidth 4 \
  -draw "roundrectangle $X0,$Y0 $X1,$Y1 $((R + B)),$((R + B))" \
  -stroke none -fill '#050505' \
  -draw "roundrectangle $((X0 + EDGE)),$((Y0 + EDGE)) $((X1 - EDGE)),$((Y1 - EDGE)) $((R + BEZEL)),$((R + BEZEL))" \
  "$tmp/screen.png" -geometry "+$SX+$SY" -compose over -composite \
  -fill black -draw "roundrectangle $((SX + W / 2 - 186)),$((SY + 33)) $((SX + W / 2 + 186)),$((SY + 143)) 55,55" \
  "$out"
