#!/bin/sh
# Wavelog Desktop - the tests (fpcunit, no window needed). Needs: sudo apt install lazarus
set -e
cd "$(dirname "$0")"
LAZDIR=""
for d in /usr/lib/lazarus /usr/share/lazarus /usr/lib64/lazarus /opt/lazarus; do
  if [ -d "$d/lcl" ]; then LAZDIR="$d"; break; fi
done
if [ -n "$LAZDIR" ]; then
  lazbuild --lazarusdir="$LAZDIR" WavelogTests.lpi
else
  lazbuild WavelogTests.lpi
fi
./bin/WavelogTests
