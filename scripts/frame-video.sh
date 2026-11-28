#!/bin/sh
# Puts an iPhone 17 screen recording (1206 × 2622) in the same drawn frame as frame.sh, as a small
# mp4 on a white background.
#   scripts/frame-video.sh recording.mov framed.mp4 [start seconds] [width]
# Record the simulator with:
#   xcrun simctl io booted recordVideo --codec h264 recording.mov   (Ctrl-C to stop)
set -eu
in=$1
out=$2
start=${3:-0}
width=${4:-460}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Same geometry as frame.sh.
W=1206 H=2622 R=165 BEZEL=36 EDGE=16 PAD=24
B=$((BEZEL + EDGE))
CW=$((W + 2 * (B + PAD)))
CH=$((H + 2 * (B + PAD)))
SX=$((PAD + B)) SY=$((PAD + B))

# The frame around a black screen, the Dynamic Island on its own, and the screen's rounded mask.
magick -size "${W}x${H}" xc:black "$tmp/black.png"
"$here/frame.sh" "$tmp/black.png" "$tmp/body.png"
magick -size "${CW}x${CH}" xc:none -fill black \
  -draw "roundrectangle $((SX + W / 2 - 186)),$((SY + 33)) $((SX + W / 2 + 186)),$((SY + 143)) 55,55" \
  "$tmp/island.png"
magick -size "${W}x${H}" xc:black -fill white \
  -draw "roundrectangle 0,0 $((W - 1)),$((H - 1)) $R,$R" "$tmp/mask.png"

ffmpeg -v error -y \
  -ss "$start" -i "$in" -i "$tmp/body.png" -i "$tmp/mask.png" -i "$tmp/island.png" \
  -f lavfi -i "color=c=white:s=${CW}x${CH}:r=30" \
  -filter_complex "
    [0:v]fps=30,scale=${W}:${H},format=rgba[v];
    [2:v]format=gray[m];
    [v][m]alphamerge[screen];
    [4:v][1:v]overlay=0:0[bg];
    [bg][screen]overlay=${SX}:${SY}:shortest=1[framed];
    [framed][3:v]overlay=0:0,tpad=stop_mode=clone:stop_duration=2,scale=${width}:-2,format=yuv420p[out]" \
  -map "[out]" -an -c:v libx264 -preset slow -crf 30 -movflags +faststart "$out"
