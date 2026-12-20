#!/bin/bash
# Runs setup-mac.sh against a fake CrossOver Steam install and checks what it
# leaves behind. Mirrors become file:// over this checkout, so the files under
# test are this commit's. Same cases as tests/windows.ps1: a previous install
# (loose old files, a stale erel3/ file, an old autoexec, one of Valve's cfgs)
# must be replaced on success and left byte-for-byte alone when every
# download fails. A first mirror that accepts the connection and never answers, as
# a blocked one can, must be waited for once, not once per file. Runs in CI on
# ubuntu-latest and locally on the Mac.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
python3 -c 'import socket, time; s = socket.create_server(("127.0.0.1", 8766)); time.sleep(300)' &
STALL=$!
trap 'kill $STALL; rm -rf "$WORK"' EXIT
CFG="$WORK/steam/steamapps/common/Counter-Strike Global Offensive/game/csgo/cfg"
FAILURES=0

check() {  # $1 = description, rest = test command
    local what=$1; shift
    if "$@"; then echo "    ok    $what"; else echo "    FAIL  $what"; FAILURES=$((FAILURES + 1)); fi
}

reset_game() {
    rm -rf "$CFG"
    mkdir -p "$CFG/erel3"
    for f in base.cfg crosshair_laptop.cfg practice.cfg manifest.txt gamemode_competitive.cfg autoexec.cfg; do
        echo old > "$CFG/$f"
    done
    echo old > "$CFG/erel3/removed.cfg"
}

patched() {  # $1 = mirror URLs, quoted; prints the path of a patched setup-mac.sh
    sed -e "s#^STEAM_ROOT=.*#STEAM_ROOT=\"$WORK/steam\"#" \
        -e "/^HOSTS=(/,/^)/c\\
HOSTS=($1)
" "$REPO/setup-mac.sh" > "$WORK/run.sh"
    echo "$WORK/run.sh"
}

echo "=== setup-mac.sh online"
reset_game
bash "$(patched "'file://$REPO'")" </dev/null
echo "  checks:"
while read -r f; do
    case "$f" in ''|\#*) continue ;; esac
    check "erel3/$f matches the repo" cmp -s "$CFG/erel3/$f" "$REPO/cfg/erel3/$f"
done < "$REPO/cfg/erel3/manifest.txt"
check "erel3/manifest.txt matches the repo" cmp -s "$CFG/erel3/manifest.txt" "$REPO/cfg/erel3/manifest.txt"
check "autoexec.cfg matches the repo" cmp -s "$CFG/autoexec.cfg" "$REPO/cfg/autoexec.cfg"
check "stale erel3/removed.cfg is gone" test ! -e "$CFG/erel3/removed.cfg"
for f in base.cfg crosshair_laptop.cfg practice.cfg manifest.txt; do
    check "old loose $f is gone" test ! -e "$CFG/$f"
done
check "Valve's gamemode_competitive.cfg is kept" test -e "$CFG/gamemode_competitive.cfg"
check "no staging folder left" test ! -e "$CFG/erel3.new"

echo; echo "=== setup-mac.sh mirrors down"
reset_game
bash "$(patched "'file:///nonexistent'")" </dev/null
echo "  checks:"
check "autoexec.cfg unchanged" grep -qx old "$CFG/autoexec.cfg"
check "old erel3/ unchanged" test -e "$CFG/erel3/removed.cfg"
check "old loose base.cfg unchanged" test -e "$CFG/base.cfg"
check "no staging folder left" test ! -e "$CFG/erel3.new"

echo; echo "=== setup-mac.sh first mirror stalls"
reset_game
SECONDS=0
bash "$(patched "'http://127.0.0.1:8766' 'file://$REPO'")" </dev/null
waited=$SECONDS
echo "  checks:"
check "waited for the stalled mirror once ($waited s)" test "$waited" -ge 14 -a "$waited" -lt 30
check "installed from the next mirror" cmp -s "$CFG/autoexec.cfg" "$REPO/cfg/autoexec.cfg"

echo
if [ "$FAILURES" -gt 0 ]; then echo "$FAILURES check(s) failed"; exit 1; fi
echo "All installer checks passed"
