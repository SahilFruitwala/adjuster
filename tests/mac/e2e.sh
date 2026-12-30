#!/bin/bash
# End-to-end test and comparison, for a throwaway CI Mac only: it edits the system privacy database.
set -uo pipefail
cd "$(dirname "$0")/../.."
[ "${CI:-}" = true ] || { echo "refusing to run outside CI: this edits the system TCC database" >&2; exit 1; }
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; } # limit SECONDS COMMAND...
shot() { # print a small screenshot into the log
  [ -f "$OUT/$1.png" ] || screencapture -x "$OUT/$1.png"
  sips -s format jpeg -s formatOptions 35 -Z 720 "$OUT/$1.png" --out "$OUT/$1.jpg" >/dev/null 2>&1
  echo "shot:$1:$(base64 -i "$OUT/$1.jpg" | tr -d '\n')"
}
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

# macOS 15 tiles windows at the edges by itself; off, so that only the app under test does.
for k in EnableTilingByEdgeDrag EnableTopTilingByEdgeDrag EnableTilingOptionAccelerator; do defaults write com.apple.WindowManager $k -bool false; done
killall WindowManager 2>/dev/null; sleep 2

IFS=, read -r SX SY SW SH <<< "$("$PROBE" screen)"
echo "usable display: $SX,$SY,$SW,$SH"
echo "hello" > "$OUT/note.txt"

reset_window() { echo "  window at $("$PROBE" reset TextEdit 200 150 600 400)"; }
# Within 2 points on every side, or SLACK for the position.
check() { # name got x y w h [slack]
  IFS=, read -r a b c d <<< "$2"
  local ok=1 i=0; local want=("$3" "$4" "$5" "$6")
  local slack=("${7:-2}" "${7:-2}" 2 2)
  for v in "$a" "$b" "$c" "$d"; do
    if ! [[ "$v" =~ ^-?[0-9]+$ ]] || (( v - want[i] > slack[i] || want[i] - v > slack[i] )); then ok=0; fi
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
  check "drag to left edge"    "$("$PROBE" drag TextEdit 1 $((SY+half2)) "$OUT/$1-drag.png")" "$SX" "$SY" "$h" "$SH"
  # The probe moves in big steps, so where the drag began is only known to within one.
  check "restore after that"   "$("$PROBE" press TextEdit 51)" 200 150 600 400 25
  reset_window
  check "drag to top edge"     "$("$PROBE" drag TextEdit $((SX+h)) 1 "$OUT/$1-drag2.png")" "$SX" "$SY" "$SW" "$SH"
  # Old size comes back. A half is narrower than the window was, so its left edge stays put...
  reset_window; "$PROBE" press TextEdit 123 >/dev/null
  check "drag a half away"      "$("$PROBE" drag TextEdit 600 300 "$OUT/$1-away.png")" $((600-h+60)) 288 600 400 25
  # ...and a maximized one is wider, so it moves under the pointer. How far is
  # each app's own choice; Rectangle only has to keep it there.
  reset_window; "$PROBE" press TextEdit 36 >/dev/null
  check "drag a full one away"  "$("$PROBE" drag TextEdit 500 300 "$OUT/$1-away2.png")" 200 288 600 400 $([ "$STRICT" = 1 ] && echo 25 || echo 290)
  check "restore after that"    "$("$PROBE" press TextEdit 51)" 200 150 600 400
}

same() { # name got want
  if [ "$2" = "$3" ]; then echo "  pass  $1"; else echo "  FAIL  $1: got '$2', want '$3'"; FAIL=1; fi
}

# With the window open. Rectangle has not run yet, so its settings are made up here.
import_rectangle() {
  local r=com.knollsoft.Rectangle
  defaults delete $r 2>/dev/null
  "$PROBE" click Adjuster "Import from Rectangle…"
  shot import-none
  "$PROBE" click Adjuster "OK"
  same "import without Rectangle changes nothing" "$(title 'Left Half shortcut')" "⌃⌥←"
  defaults write $r alternateDefaultShortcuts -bool false
  defaults write $r center -dict keyCode -float 0 modifierFlags -float 1835008
  defaults write $r maximize -dict
  defaults write $r almostMaximize -dict keyCode -int 65476 modifierFlags -int 1048576
  defaults write $r topLeftNinth -dict keyCode -int 18 modifierFlags -int 1835008
  "$PROBE" click Adjuster "Import from Rectangle…"
  shot import
  "$PROBE" click Adjuster "Import"
  same "import: Rectangle's default"  "$(title 'Left Half shortcut')" "⌥⌘←"
  same "import: a changed shortcut"   "$(title 'Center shortcut')" "⌃⌥⌘A"
  same "import: a cleared shortcut"   "$(title 'Maximize shortcut')" "Record Shortcut"
  same "import: a mouse button"       "$(title 'Almost Maximize shortcut')" "Record Shortcut"
  same "import: no default there"     "$(title 'First Third shortcut')" "Record Shortcut"
  same "Rectangle's settings are untouched" "$(defaults read $r center | tr -d ' \n')" "{keyCode=0;modifierFlags=1835008;}"
  shot imported
  defaults delete $r
}

# Adjuster's Keyboard Shortcuts window, worked by clicks and key presses.
shortcut_window() {
  local file="$HOME/Library/Application Support/Adjuster/settings.txt"
  title() { "$PROBE" title Adjuster "$1"; }
  reset_window
  limit 20 open adjuster://shortcuts; sleep 2
  same "shortcuts window opens"      "$(title 'Left Half shortcut')" "⌃⌥←"
  shot shortcuts
  "$PROBE" click Adjuster "Center Half shortcut"
  same "a click starts recording"    "$(title 'Center Half shortcut')" "Type Shortcut"
  "$PROBE" key 4 shift
  same "shift alone is refused"      "$(title 'Center Half shortcut')" "Type Shortcut"
  shot shortcuts-recording
  "$PROBE" key 4 ctrl opt shift
  same "keys are recorded"           "$(title 'Center Half shortcut')" "⌃⌥⇧H"
  same "and saved"                   "$(grep -c '^shortcut.center-half = ctrl+opt+shift+h$' "$file")" 1
  reset_window
  check "the new shortcut works"     "$("$PROBE" press TextEdit 4 shift)" $((SX+SW/4)) "$SY" $((SW/2)) "$SH"
  limit 20 open adjuster://shortcuts; sleep 1
  "$PROBE" click Adjuster "Center shortcut"
  "$PROBE" key 123 ctrl opt
  same "a shortcut in use can be recorded" "$(title 'Center shortcut')" "⌃⌥←"
  same "and leaves the other action" "$(title 'Left Half shortcut')" "Record Shortcut"
  shot shortcuts-taken
  "$PROBE" click Adjuster "Right Half shortcut"; "$PROBE" key 53
  same "Esc cancels"                 "$(title 'Right Half shortcut')" "⌃⌥→"
  "$PROBE" click Adjuster "Clear Center shortcut"
  same "clear"                       "$(title 'Center shortcut')" "Record Shortcut"
  "$PROBE" click Adjuster "Restore Defaults…"
  "$PROBE" click Adjuster "Restore"
  same "restore defaults"            "$(title 'Left Half shortcut') $(title 'Center Half shortcut') $(grep -c '^shortcut' "$file")" "⌃⌥← Record Shortcut 0"
  import_rectangle
  "$PROBE" click Adjuster "Restore Defaults…"
  "$PROBE" click Adjuster "Restore"
  "$PROBE" key 13 cmd
  same "Command-W closes"            "$(title 'Left Half shortcut')" "none"
  reset_window
  check "shortcuts work afterwards"  "$("$PROBE" press TextEdit 123)" "$SX" "$SY" $((SW/2)) "$SH"
}

cpu_ms() { ps -o cputime= -p "$1" | awk -F'[:.]' '{print (($1*60)+$2)*1000+$3*10}'; }

measure() { # name app-path process
  echo "== $1 =="
  limit 20 open -a TextEdit "$OUT/note.txt"; sleep 3
  limit 20 open -g "$2"; sleep 8
  shot "$1-start"
  local pid; pid=$(pgrep -x "$3") || { echo "  not running"; shot "$1-missing"; [ "$STRICT" = 1 ] && FAIL=1; return; }
  echo "  event taps: $("$PROBE" taps "$pid")"
  behavior "$1"
  shot "$1-drag"
  reset_window
  local lat; lat=$("$PROBE" latency TextEdit 30)
  sleep 5
  local c0 c1 c2; c0=$(cpu_ms "$pid"); sleep 15; c1=$(cpu_ms "$pid"); "$PROBE" wiggle 15; c2=$(cpu_ms "$pid")
  local foot; foot=$(sudo footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' | head -1)
  {
    echo "app=$1"
    echo "bundle_kb=$(du -sk "$2" | cut -f1)"
    echo "binary_kb=$(( $(stat -f %z "$2/Contents/MacOS/$3") / 1024 ))"
    echo "footprint=$foot"
    echo "rss_kb=$(ps -o rss= -p "$pid" | tr -d ' ')"
    echo "threads=$(ps -M -p "$pid" | tail -n +2 | wc -l | tr -d ' ')"
    echo "shortcut $lat"
    echo "cpu_ms_idle_15s=$((c1-c0))"
    echo "cpu_ms_dragging_15s=$((c2-c1))"
  } | tee "$OUT/$1.txt" | sed 's/^/  /'
  shot "$1-end"
  if [ "$1" = Adjuster ]; then
    shortcut_window
    echo "  footprint after using the window: $(sudo footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' | head -1)"
  fi
  kill "$pid"; sleep 1
}

STRICT=1; measure Adjuster "$PWD/.build/Adjuster.app" Adjuster
if [ -d /Applications/Rectangle.app ]; then
  # Rectangle's own recommended shortcuts, which are the ones the probe presses.
  defaults write com.knollsoft.Rectangle alternateDefaultShortcuts -bool true
  defaults write com.knollsoft.Rectangle subsequentExecutionMode -int 0
  defaults write com.knollsoft.Rectangle SUEnableAutomaticChecks -bool false
  sudo xattr -dr com.apple.quarantine /Applications/Rectangle.app
  echo "Rectangle $(defaults read /Applications/Rectangle.app/Contents/Info CFBundleShortVersionString)"
  STRICT=0; measure Rectangle /Applications/Rectangle.app Rectangle
fi
exit $FAIL
