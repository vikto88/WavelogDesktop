#!/bin/sh
# Wavelog Desktop - Linux build. Needs: sudo apt install lazarus
set -e
cd "$(dirname "$0")"
# the icon lives in icons/; Lazarus takes the project icon from the project folder
cp icons/WavelogDesktop.ico WavelogDesktop.ico
trap 'rm -f WavelogDesktop.ico' EXIT
LAZDIR=""
for d in /usr/lib/lazarus /usr/share/lazarus /usr/lib64/lazarus /opt/lazarus; do
  if [ -d "$d/lcl" ]; then LAZDIR="$d"; break; fi
done
if [ -n "$LAZDIR" ]; then
  echo "Lazarus found in $LAZDIR"
  lazbuild --lazarusdir="$LAZDIR" WavelogDesktop.lpi
else
  lazbuild WavelogDesktop.lpi
fi
mkdir -p bin/lang
cp -r lang/. bin/lang/
# the window icon is inside the program; the picture is for the menu / autostart entry
mkdir -p bin/icons
cp icons/wavelogdesktop.png bin/icons/
echo "OK: bin/WavelogDesktop"
echo "Menu entry with the icon: sh install-linux.sh"
