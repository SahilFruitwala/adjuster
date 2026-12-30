#!/bin/bash
# End-to-end test and comparison, for a throwaway CI Mac only: it edits the system privacy database.
set -uo pipefail
cd "$(dirname "$0")/../.."
[ "${CI:-}" = true ] || { echo "refusing to run outside CI: this edits the system TCC database" >&2; exit 1; }
OUT=.build/e2e; mkdir -p "$OUT"
FAIL=0
swiftc -O tests/mac/probe.swift -o .build/probe || exit 1
PROBE=$PWD/.build/probe

grant() { # client type
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
    "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) VALUES('kTCCServiceAccessibility','$1',$2,2,3,1,'UNUSED',0);"
}
grant io.github.sahilfruitwala.adjuster 0
grant com.knollsoft.Rectangle 0
grant "$PROBE" 1
sudo pkill -x tccd; sleep 1
echo "probe trusted: $("$PROBE" trusted)"

IFS=, read -r SX SY SW SH <<< "$("$PROBE" screen)"
echo "usable display: $SX,$SY,$SW,$SH"
echo "hello" > "$OUT/note.txt"

reset_window() {
  osascript -e 'tell application "TextEdit" to set bounds of front window to {200, 150, 800, 550}' >/dev/null 2>&1
  osascript -e 'tell application "TextEdit" to activate' >/dev/null 2>&1
  sleep 1
}
# Within 2 points on every side.
check() { # name got x y w h
  IFS=, read -r a b c d <<< "$2"
  local ok=1 i=0; local want=("$3" "$4" "$5" "$6")
  for v in "$a" "$b" "$c" "$d"; do
    if ! [[ "$v" =~ ^-?[0-9]+$ ]] || (( v - want[i] > 2 || want[i] - v > 2 )); then ok=0; fi
    i=$((i+1))
  done
  if [ $ok = 1 ]; then echo "  pass  $1"; else echo "  FAIL  $1: got $2, want $3,$4,$5,$6"; [ "$STRICT" = 1 ] && FAIL=1; fi
}

behavior() {
  local h=$((SW/2)) half2=$((SH/2))
  reset_window
  check "left half"            "$("$PROBE" press TextEdit 123)" "$SX" "$SY" "$h" "$SH"
  check "left half again: 2/3" "$("$PROBE" press TextEdit 123)" "$SX" "$SY" $((SW*2/3)) "$SH"
  check "left half again: 1/3" "$("$PROBE" press TextEdit 123)" "$SX" "$SY" $((SW/3)) "$SH"
  check "restore"              "$("$PROBE" press TextEdit 51)" 200 150 600 400
  check "right half"           "$("$PROBE" press TextEdit 124)" $((SX+h)) "$SY" "$h" "$SH"
  check "top left"             "$("$PROBE" press TextEdit 32)" "$SX" "$SY" "$h" "$half2"
  check "center third"         "$("$PROBE" press TextEdit 3)" $((SX+SW/3)) "$SY" $((SW/3)) "$SH"
  check "maximize"             "$("$PROBE" press TextEdit 36)" "$SX" "$SY" "$SW" "$SH"
  reset_window
  check "drag to left edge"    "$("$PROBE" drag TextEdit 1 $((SY+half2)))" "$SX" "$SY" "$h" "$SH"
  reset_window
  check "drag to top edge"     "$("$PROBE" drag TextEdit $((SX+h)) 1)" "$SX" "$SY" "$SW" "$SH"
}

cpu_ms() { ps -o cputime= -p "$1" | awk -F'[:.]' '{print (($1*60)+$2)*1000+$3*10}'; }

measure() { # name app-path process
  echo "== $1 =="
  open -a TextEdit "$OUT/note.txt"; sleep 3
  open -g "$2"; sleep 8
  local pid; pid=$(pgrep -x "$3") || { echo "  not running"; [ "$STRICT" = 1 ] && FAIL=1; return; }
  behavior
  reset_window
  local lat; lat=$("$PROBE" latency TextEdit 40)
  sleep 5
  local c0 c1 c2; c0=$(cpu_ms "$pid"); sleep 30; c1=$(cpu_ms "$pid"); "$PROBE" wiggle 20; c2=$(cpu_ms "$pid")
  local foot; foot=$(sudo footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' | head -1)
  {
    echo "app=$1"
    echo "bundle_kb=$(du -sk "$2" | cut -f1)"
    echo "binary_kb=$(( $(stat -f %z "$2/Contents/MacOS/$3") / 1024 ))"
    echo "footprint=$foot"
    echo "rss_kb=$(ps -o rss= -p "$pid" | tr -d ' ')"
    echo "threads=$(ps -M -p "$pid" | tail -n +2 | wc -l | tr -d ' ')"
    echo "shortcut $lat"
    echo "cpu_ms_idle_30s=$((c1-c0))"
    echo "cpu_ms_dragging_20s=$((c2-c1))"
  } | tee "$OUT/$1.txt" | sed 's/^/  /'
  screencapture -x "$OUT/$1.png"
  kill "$pid"; sleep 1
}

STRICT=1; measure Adjuster "$PWD/.build/Adjuster.app" Adjuster
if [ -d /Applications/Rectangle.app ]; then
  # Rectangle's own recommended shortcuts, which are the ones the probe presses.
  defaults write com.knollsoft.Rectangle alternateDefaultShortcuts -bool true
  defaults write com.knollsoft.Rectangle subsequentExecutionMode -int 0
  defaults write com.knollsoft.Rectangle SUEnableAutomaticChecks -bool false
  STRICT=0; measure Rectangle /Applications/Rectangle.app Rectangle
fi
exit $FAIL
