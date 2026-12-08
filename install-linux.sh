#!/bin/sh
# Wavelog Desktop - adds the program to the application menu (current user only).
# Run in the unpacked release folder, or in the source folder after build.sh.
# Remove again: sh install-linux.sh --remove
set -e
cd "$(dirname "$0")"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
if [ "$1" = "--remove" ]; then
  rm -f "$APPS/wavelogdesktop.desktop" "$ICONS/wavelogdesktop.png"
  echo "Removed."
  exit 0
fi
# works in the source folder (after build.sh) and in the unpacked release
if [ -x bin/WavelogDesktop ]; then
  DIR="$(pwd)/bin"
elif [ -x WavelogDesktop ]; then
  DIR="$(pwd)"
else
  echo "WavelogDesktop not found - in the source folder run: sh build.sh"
  exit 1
fi
mkdir -p "$APPS" "$ICONS"
if [ -f icons/wavelogdesktop.png ]; then
  cp icons/wavelogdesktop.png "$ICONS/wavelogdesktop.png"
else
  cp "$DIR/icons/wavelogdesktop.png" "$ICONS/wavelogdesktop.png"
fi
cat > "$APPS/wavelogdesktop.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Wavelog Desktop
Comment=Logbook client for Wavelog
Exec="$DIR/WavelogDesktop"
Path=$DIR
Icon=wavelogdesktop
Terminal=false
Categories=HamRadio;Network;
StartupWMClass=WavelogDesktop
DESKTOP
chmod +x "$APPS/wavelogdesktop.desktop"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" 2>/dev/null || true
echo "Done: Wavelog Desktop is in the application menu."
