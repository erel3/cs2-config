#!/bin/bash
# CS2 Config Installer for macOS (CrossOver)
# Run: curl -fsL https://raw.githubusercontent.com/erel3/cs2-config/main/setup-mac.sh | bash
#
# Tries multiple public GitHub mirrors in order per file — first-reachable wins.
# All free auto-proxies of the public repo; no deploy step on our side.
# GitHub itself goes first: it serves a push within 5 minutes, jsDelivr can
# keep the previous version for 12 hours.
# File list driven by cfg/erel3/manifest.txt; autoexec.cfg is the repo's own.
# Everything goes into <game>/cfg/erel3/ except autoexec.cfg, so uninstall =
# delete that folder + autoexec.cfg.
# Adding a new cfg = 1 line in manifest, no script edits anywhere.

HOSTS=(
  "https://raw.githubusercontent.com/erel3/cs2-config/main"
  "https://cdn.jsdelivr.net/gh/erel3/cs2-config@main"
  "https://cdn.statically.io/gh/erel3/cs2-config@main"
  "https://rawcdn.githack.com/erel3/cs2-config/main"
)

fetch() {
  # $1 = relative path, $2 = destination. USED, the mirror that served the
  # manifest, goes first, so a blocked one costs its 15 seconds once, not once
  # per file. --retry-max-time keeps curl from repeating a timeout; quick errors
  # are still retried.
  local path=$1 dest=$2 h
  for h in $USED "${HOSTS[@]}"; do
    if curl -fsL --max-time 15 --retry 2 --retry-max-time 15 "$h/$path" -o "$dest"; then
      echo "$h"
      return 0
    fi
  done
  return 1
}

STEAM_ROOT="$HOME/Library/Application Support/CrossOver/Bottles/Steam/drive_c/Program Files (x86)/Steam"
GAME_CFG_DIR="$STEAM_ROOT/steamapps/common/Counter-Strike Global Offensive/game/csgo/cfg"

if [ ! -d "$GAME_CFG_DIR" ]; then
    echo "CS2 game folder not found. Is it installed in CrossOver?"
    exit 1
fi

# Download into a staging folder; the live erel3/ is replaced only once every
# file arrived, so a blocked network never leaves the game half-installed.
OUR_DIR="$GAME_CFG_DIR/erel3"
STAGE="$GAME_CFG_DIR/erel3.new"
rm -rf "$STAGE"
mkdir -p "$STAGE"

# Download manifest first — drives the file list AND autoexec composition
MANIFEST="$STAGE/manifest.txt"
echo ""
echo "Fetching manifest..."
USED=""
if ! USED=$(fetch "cfg/erel3/manifest.txt" "$MANIFEST"); then
    echo "ERROR: cfg/erel3/manifest.txt unreachable on every mirror. Nothing changed."
    rm -rf "$STAGE"
    exit 1
fi

# Manifest = one filename per line (bash 3.2 compatible). autoexec.cfg rides
# along in staging and moves to the cfg/ root after the swap.
DOWNLOADS=()
while read -r fname || [ -n "$fname" ]; do
    case "$fname" in ''|\#*) continue ;; esac
    DOWNLOADS+=("erel3/$fname")
done < "$MANIFEST"
DOWNLOADS+=("autoexec.cfg")

echo ""
echo "Downloading ${#DOWNLOADS[@]} configs"
FAILED=0
for file in "${DOWNLOADS[@]}"; do
    printf "  %s..." "$file"
    if fetch "cfg/$file" "$STAGE/${file##*/}" >/dev/null; then
        echo " OK"
    else
        echo " FAILED on all mirrors"
        FAILED=$((FAILED + 1))
    fi
done
echo "First-reachable mirror: $USED"
if [ "$FAILED" -gt 0 ]; then
    echo ""
    echo "$FAILED file(s) failed on ALL mirrors — every GitHub proxy blocked. Nothing changed."
    echo "Try a different network, or download the ZIP and run install.bat offline."
    rm -rf "$STAGE"
    exit 1
fi

# Every install starts clean: the old erel3/ goes whole, so a cfg dropped from
# the repo never lingers. Older versions installed straight into cfg/; those
# copies go too, so a stale `exec practice` cannot pick them up. Fixed list
# (every name the old layout ever shipped): it never grows.
rm -rf "$OUR_DIR"
mv "$STAGE" "$OUR_DIR"
for old in base.cfg binds.cfg crosshair.cfg crosshair_laptop.cfg crosshair_circle.cfg \
           crosshair_dynamic.cfg crosshair_old.cfg viewmodel.cfg mouse.cfg \
           practice.cfg practice_off.cfg manifest.txt; do
    rm -f "$GAME_CFG_DIR/$old"
done
mv "$OUR_DIR/autoexec.cfg" "$GAME_CFG_DIR/autoexec.cfg"
echo "Installed to $OUR_DIR + autoexec.cfg"
echo ""
echo "Done! Launch CS2 — settings apply automatically."
echo "If autoexec doesn't run, add '+exec autoexec' to CS2 launch options."
echo "For practice mode, type 'practice' in console ('practice_off' to leave)."
echo "For video settings, set them manually in-game (see README)."
