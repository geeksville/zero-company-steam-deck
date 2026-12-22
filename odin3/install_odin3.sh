#!/usr/bin/env bash
# Install the SWZC "Option B" (native only, no frame gen) optimization stack on
# an Armada OS handheld (odin3) and wire up Armada's launch environment.
#
# Usage (on the device; odin3/deploy.sh copies this checkout to
# ~/zero-company-deploy/bundle and runs this for you):
#   ./odin3/install_odin3.sh [--game-dir "/path/to/Star Wars Zero Company"]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUNDLE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APPID="2075800"
GAME_DIR="${GAME_DIR:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --game-dir)
      GAME_DIR="${2:?--game-dir needs a path}"
      shift 2
      ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *)
      GAME_DIR="$1"
      shift
      ;;
  esac
done

find_game_dir() {
  local c
  for c in \
    "$HOME/.local/share/Steam/steamapps/common/Star Wars Zero Company" \
    "$HOME/.steam/steam/steamapps/common/Star Wars Zero Company" \
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/common/Star Wars Zero Company" \
    /run/media/*/steamapps/common/"Star Wars Zero Company"; do
    if [ -d "$c/SWZeroCompany" ]; then
      printf '%s\n' "$c"
      return 0
    fi
  done
  return 1
}

if [ -z "$GAME_DIR" ]; then
  GAME_DIR="$(find_game_dir || true)"
fi
if [ -z "$GAME_DIR" ] || [ ! -d "$GAME_DIR/SWZeroCompany" ]; then
  echo "ERROR: could not find 'Star Wars Zero Company'. Pass --game-dir PATH." >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: python3 is required (install.sh patches GameUserSettings.ini with it)." >&2
  exit 1
fi

echo "== Installing Layer 1 + Layer 2 (Option B, no lsfg-vk) =="
# The upstream installer does the file work: backs up the original .ini files,
# copies the pak + Saved/Config overrides, patches GameUserSettings.ini and
# installs UE4SS + SWZC_DeckOptimizer. It fetches the GitHub release zip for
# the UE4SS binaries when they are missing from the bundle.
if [ ! -f "$BUNDLE_DIR/install.sh" ]; then
  echo "ERROR: $BUNDLE_DIR/install.sh not found; run from a full checkout." >&2
  exit 1
fi
bash "$BUNDLE_DIR/install.sh" --no-framegen "$GAME_DIR"

echo
echo "== Configuring Armada launch environment =="
# On a Steam Deck the user adds this to the game's Steam launch options:
#   WINEDLLOVERRIDES="dwmapi=n,b" %command%
# Armada wraps games with `/usr/libexec/armada/armada-game-launch %command%`,
# which applies the per-game "env" dict from /etc/armada/game-tweaks.json.
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if sudo -n true 2>/dev/null; then
    SUDO="sudo -n"
  else
    echo "ERROR: passwordless sudo is required to edit /etc/armada/game-tweaks.json." >&2
    exit 1
  fi
fi
$SUDO python3 "$SCRIPT_DIR/armada_tweaks.py" set-env

check_launch_options() {
  local f opts
  for f in "$HOME"/.local/share/Steam/userdata/*/config/localconfig.vdf; do
    [ -f "$f" ] || continue
    opts="$(python3 - "$f" "$APPID" <<'PY' || true
import re, sys
path, appid = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8", errors="ignore").read()
m = re.search(r'"' + re.escape(appid) + r'"\s*\{.{0,4000}?"LaunchOptions"\s+"([^"]*)"',
              text, re.S)
if m:
    print(m.group(1))
PY
)"
    if [ -n "${opts:-}" ]; then
      echo "Steam LaunchOptions: $opts"
      if ! printf '%s' "$opts" | grep -q 'armada-game-launch'; then
        echo "WARNING: LaunchOptions does not invoke armada-game-launch, so the" >&2
        echo "         game-tweaks env will not be applied. Restore the Armada launch" >&2
        echo "         option (/usr/libexec/armada/armada-game-launch %command%)." >&2
      fi
      return 0
    fi
  done
  return 1
}
if ! check_launch_options; then
  echo "NOTE: could not read Steam LaunchOptions for $APPID; make sure Steam launches"
  echo "      the game through /usr/libexec/armada/armada-game-launch %command%."
fi

echo
echo "== Installing UE5 background-worker thread tuner (keeps Prime cores free) =="
TUNER_DIR="$HOME/.local/share/zero-company-odin3"
UNIT_DIR="$HOME/.config/systemd/user"
mkdir -p "$TUNER_DIR" "$UNIT_DIR"
install -m 0755 "$SCRIPT_DIR/thread_tuner.py" "$TUNER_DIR/thread_tuner.py"
install -m 0644 "$SCRIPT_DIR/swzc-thread-tuner.service" "$UNIT_DIR/swzc-thread-tuner.service"
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload
  systemctl --user enable --now swzc-thread-tuner.service
  echo "[OK] Enabled and started user service swzc-thread-tuner.service"
else
  echo "NOTE: systemctl not found; run $TUNER_DIR/thread_tuner.py manually if needed."
fi

echo
echo "== Zero Company Option B installed on odin3 =="
echo "- Installed to: $GAME_DIR"
echo "- Background-worker thread tuner: swzc-thread-tuner.service (pins UE5 Background Work off Prime cores)"
echo "- No lsfg-vk profile was created; use Vela via the Decky plugin for frame gen."
echo "- Start the game from Steam Game Mode as usual."
