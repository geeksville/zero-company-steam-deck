#!/usr/bin/env bash
# Remove the Zero Company optimization stack on an Armada OS handheld (odin3)
# and restore the Armada launch environment.
#
# Usage (on the device; odin3/deploy.sh --uninstall does this for you):
#   ./odin3/uninstall_odin3.sh [--game-dir "/path/to/Star Wars Zero Company"]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUNDLE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
GAME_DIR="${GAME_DIR:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --game-dir)
      GAME_DIR="${2:?--game-dir needs a path}"
      shift 2
      ;;
    -h|--help)
      sed -n '2,7p' "$0"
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

echo "== Removing Layer 1 + Layer 2 =="
if [ -f "$BUNDLE_DIR/uninstall.sh" ]; then
  bash "$BUNDLE_DIR/uninstall.sh" "$GAME_DIR"
else
  echo "ERROR: $BUNDLE_DIR/uninstall.sh not found; run from a full checkout." >&2
  exit 1
fi

echo
echo "== Clearing Armada launch environment =="
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if sudo -n true 2>/dev/null; then
    SUDO="sudo -n"
  else
    echo "ERROR: passwordless sudo is required to edit /etc/armada/game-tweaks.json." >&2
    exit 1
  fi
fi
$SUDO python3 "$SCRIPT_DIR/armada_tweaks.py" clear-env

echo
echo "== Removing UE5 background-worker thread tuner =="
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now swzc-thread-tuner.service 2>/dev/null || true
  rm -f "$HOME/.config/systemd/user/swzc-thread-tuner.service"
  systemctl --user daemon-reload 2>/dev/null || true
fi
rm -rf "$HOME/.local/share/zero-company-odin3"
echo "[OK] Removed swzc-thread-tuner.service"

echo
echo "== Zero Company Option B removed from odin3 =="
echo "- No lsfg-vk config existed to clean up (Option B never creates one)."
