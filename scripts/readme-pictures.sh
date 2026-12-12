#!/bin/zsh
# Takes the README pictures with Cap (https://cap.so), window alone, 2x, see-through corners.
# Makes the demo manual (scripts/demo-manual.py, all invented), then for each shot starts the
# app with the picture switch (the -shot… launch arguments, OpsManual/App/ShotMode.swift),
# waits, captures the window, quits that app by its pid, and goes on. The switch reads and
# writes none of the owner's saved settings, so nothing needs backing up.
#
#   scripts/readme-pictures.sh [app] [out-dir]
#     app      default /Applications/Personal Ops Manual.app (a build with the switch)
#     out-dir  default docs/screenshots
#   DEMO_DIR=/Users/Shared/Ops-manual-demo  SHOT_SIZE=1440x900  ONLY=06-search  (one shot)
# Afterwards: oxipng -o 4 --strip safe docs/screenshots/*.png (lossless, about half the size).
#   DRY_RUN=1  prints each launch line instead of running it
#
# Needs: Cap's command line (`cap`) with screen recording allowed; the app quit beforehand.
set -euo pipefail
cd "$(dirname "$0")/.."
APP=${1:-"/Applications/Personal Ops Manual.app"}
OUT=${2:-docs/screenshots}
DEMO=${DEMO_DIR:-/Users/Shared/Ops-manual-demo}
SIZE=${SHOT_SIZE:-1440x900}
BIN="$APP/Contents/MacOS/Personal Ops Manual"
DRY=${DRY_RUN:-}

[[ -x "$BIN" ]] || { echo "No app at $APP"; exit 1; }
if [[ -z "$DRY" ]]; then
  command -v cap >/dev/null || { echo "cap not found (Cap's command line)"; exit 1; }
  pgrep -f "$BIN" >/dev/null && { echo "Personal Ops Manual is running: quit it first"; exit 1; }
fi
mkdir -p "$OUT"
python3 -I scripts/demo-manual.py "$DEMO"

# The window id Cap knows for the app: the main window, or the Settings window.
# `cap targets --json` gives {"screens": [...], "windows": [{id, name, ownerName,
# bundleIdentifier, bounds, ...}]}; one copy of the app runs at a time, so the bundle id is enough.
window_id() {
  local kind=$1
  cap targets --json | python3 -I -c '
import json, sys
kind = sys.argv[1]
wins = [w for w in json.load(sys.stdin).get("windows", []) if w.get("bundleIdentifier") == "com.kikalab.opsmanual"]
settings = [w for w in wins if str(w.get("name", "")).endswith("Settings")]
main = [w for w in wins if w not in settings]
pick = settings if kind == "settings" else main
if not pick:
    sys.exit("no %s window of Personal Ops Manual in cap targets" % kind)
print(pick[0]["id"])
' "$kind"
}

# shot <file> <light|dark> <seconds to wait> [-shot… arguments]
shot() {
  local name=$1 look=$2 wait=$3; shift 3
  [[ -n "${ONLY:-}" && "$name" != "$ONLY" ]] && return 0
  local kind=main
  [[ " $* " == *" -shotSettings "* ]] && kind=settings
  # Colored window buttons and blue accents even when the Mac runs the Graphite look.
  local args=(-documentsPath "$DEMO" -appearance "$look" -ApplePersistenceIgnoreState YES -shotWindowSize "$SIZE"
              -AppleAquaColorVariant 1 -AppleAccentColor 4 "$@")
  if [[ -n "$DRY" ]]; then print -r -- "$name: \"$BIN\" ${(q)args[@]}"; return 0; fi
  # Through LaunchServices, so the app comes to the front (an inactive window shows grey traffic lights).
  open -n "$APP" --args "${args[@]}"
  local pid=""
  for _ in {1..20}; do pid=$(pgrep -n -f "$BIN" || true); [[ -n "$pid" ]] && break; sleep 0.25; done
  [[ -n "$pid" ]] || { echo "$name: the app did not start"; exit 1; }
  sleep "$wait"
  local id; id=$(window_id "$kind")
  cap screenshot --window "$id" --path "$OUT/$name.png" --json
  kill "$pid" 2>/dev/null || true   # the app puts its window frames back and quits
  while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
}

# Dark
shot 00-hero-dark                dark 4  -shotSidebar Machines   -shotPage Atlas
shot 01-agents-claude-code       dark 4  -shotSidebar Agents     -shotPage "Claude Code"
shot 03-linked-from-frontmatter  dark 4  -shotSidebar Machines   -shotPage Vault -shotFrontmatter YES
shot 06-search                   dark 4  -shotSidebar Machines   -shotPage Atlas -shotSearch vault
shot 07-settings-agents          dark 4  -shotSidebar Machines   -shotPage Atlas -shotSettings agents
shot 10-recovery-restore         dark 4  -shotSidebar Recovery   -shotPage "Restore Atlas from Time Machine" -shotScrollTo Steps
shot 12-drift                    dark 12 -shotSidebar Drift
# Light (13-inbox after 12-drift: the Drift check writes its "Out of date" section into the demo inbox)
shot 00-hero-light               light 4  -shotSidebar Machines    -shotPage Atlas
shot 08-settings-general         light 4  -shotSidebar Machines    -shotPage Atlas -shotSettings general
shot 09-service-photo-library    light 4  -shotSidebar Services    -shotPage "Photo library"
shot 11-automations-nightly      light 4  -shotSidebar Automations -shotPage "Nightly jobs"
shot 13-inbox                    light 10 -shotSidebar Inbox       -shotPage Jellyfin

echo "Pictures in $OUT"
