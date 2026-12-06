#!/bin/bash
# MangoOS wallpapers (original artwork, GPL-3.0-or-later): soft colour
# fields with two liquid waves, a light and a dark version from the same
# shapes. Writes Plasma wallpaper packages next to this script.
# Needs ImageMagick. Run once; the generated packages are what ships.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
paint() { # out base c1 c2 c3 c4 highlight shadow
  local out=$1 base=$2 a=$3 b=$4 c=$5 d=$6 hl=$7 sh=$8 W=1920 H=1080
  magick -size ${W}x${H} xc:"$base" \
    -fill "$a" -draw "ellipse 380,820 720,520 0,360" \
    -fill "$b" -draw "ellipse 1500,260 760,480 0,360" \
    -fill "$c" -draw "ellipse 1250,980 620,400 0,360" \
    -fill "$d" -draw "ellipse 260,160 520,360 0,360" \
    -blur 0x160 \
    \( -size ${W}x${H} xc:none -fill "$sh" \
       -draw "path 'M -100,860 C 400,640 900,1060 1400,720 S 2100,520 2100,520 L 2100,680 C 1700,700 1300,1040 900,1120 S 200,820 -100,1000 Z'" \
       -blur 0x70 -channel A -evaluate multiply 0.45 +channel \) -compose over -composite \
    \( -size ${W}x${H} xc:none -fill "$hl" \
       -draw "path 'M -100,760 C 400,520 900,980 1400,620 S 2100,420 2100,420 L 2100,500 C 1700,540 1300,880 900,980 S 200,690 -100,860 Z'" \
       -blur 0x42 -channel A -evaluate multiply 0.7 +channel \) -compose screen -composite \
    \( -size ${W}x${H} xc:none -fill "$hl" \
       -draw "path 'M -100,420 C 500,260 800,640 1300,380 S 2100,140 2100,140 L 2100,190 C 1600,250 1200,550 700,510 S 100,370 -100,470 Z'" \
       -blur 0x70 -channel A -evaluate multiply 0.4 +channel \) -compose screen -composite \
    -attenuate 0.3 +noise Gaussian -resize 3840x2160 -quality 88 "$out"; }
package() { # id name light... dark...
  local id=$1 name=$2; shift 2
  local dir="$HERE/MangoOS-$id"
  mkdir -p "$dir/contents/images" "$dir/contents/images_dark"
  paint "$dir/contents/images/3840x2160.jpg" "${@:1:7}"
  paint "$dir/contents/images_dark/3840x2160.jpg" "${@:8:7}"
  magick "$dir/contents/images/3840x2160.jpg" -resize 400x225 "$dir/contents/screenshot.png"
  cat > "$dir/metadata.json" <<JSON
{
    "KPlugin": {
        "Id": "MangoOS-$id",
        "Name": "$name",
        "Description": "MangoOS wallpaper (changes with Light and Dark appearance)",
        "Authors": [{ "Name": "MangoOS" }],
        "License": "GPL-3.0-or-later"
    }
}
JSON
}
package Mango "Mango" \
  "#ffd9a8" "#ff9a3c" "#ff5f7e" "#ffc93c" "#ffb07a" "#fff4e0" "#c2410c" \
  "#2a1208" "#b8460e" "#8a1f45" "#c9861a" "#5a2410" "#ffb36b" "#0d0503"
package Lagoon "Lagoon" \
  "#cfe9ff" "#3aa0ff" "#28d0c0" "#7ab8ff" "#9ef0e0" "#ffffff" "#0b4a8f" \
  "#04121f" "#0b4a8f" "#06706a" "#1a3f8a" "#0a5560" "#5fd0ff" "#01070d"
package Orchard "Orchard" \
  "#e3f5d0" "#6cc46a" "#c8e04a" "#2fae8e" "#a8e08a" "#ffffff" "#1d6a33" \
  "#08160c" "#1d6a33" "#5b7a12" "#0c5a4a" "#24502a" "#8fe08a" "#020804"
package Dusk "Dusk" \
  "#eadcff" "#a46bff" "#ff7ac6" "#6f8cff" "#d2a0ff" "#ffffff" "#4a1d9e" \
  "#120a24" "#4a1d9e" "#8a1e6a" "#22307a" "#3b1460" "#c79bff" "#05020c"
