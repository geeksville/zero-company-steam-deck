#!/usr/bin/env bash
# Deploy the Zero Company Option B stack to an Armada OS handheld from the
# development workstation (or the repo devcontainer):
#
#   ./odin3/deploy.sh [--host USER@HOST] [--game-dir PATH] [--uninstall] [--dry-run]
#
# Steps:
#   1. Fetch the upstream release zip (UE4SS binaries / dwmapi.dll) into
#      <submodule>/.cache/ if not cached (override with ZERO_COMPANY_RELEASE_ZIP).
#   2. Build a staging bundle: release payload first, this checkout on top
#      (repo scripts, Lua and ini files win over release copies).
#   3. rsync the bundle to $HOST:~/zero-company-deploy/bundle and run
#      odin3/install_odin3.sh (or odin3/uninstall_odin3.sh) over ssh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUBMODULE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
RELEASE_URL="${ZERO_COMPANY_RELEASE_ZIP:-https://github.com/leviritchie/zero-company-steam-deck/releases/latest/download/SWZeroCompany_SteamDeck60.zip}"
HOST="${ODIN3_HOST:-armada@odin3}"
REMOTE_DIR="${ZERO_COMPANY_REMOTE_DIR:-zero-company-deploy}"
GAME_DIR=""
UNINSTALL=0
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --host)
      HOST="${2:?--host needs USER@HOST}"
      shift 2
      ;;
    --game-dir)
      GAME_DIR="${2:?--game-dir needs a path}"
      shift 2
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '2,14p' "$0"
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

CACHE_DIR="$SUBMODULE_DIR/.cache"
ZIP="$CACHE_DIR/SWZeroCompany_SteamDeck60.zip"
if [ ! -f "$ZIP" ]; then
  echo "== Downloading release payload (UE4SS binaries) =="
  mkdir -p "$CACHE_DIR"
  curl -fsSL "$RELEASE_URL" -o "$ZIP.tmp"
  mv "$ZIP.tmp" "$ZIP"
fi

STAGE_DIR="$CACHE_DIR/stage"
BUNDLE_DIR="$CACHE_DIR/bundle"
rm -rf "$STAGE_DIR" "$BUNDLE_DIR"
mkdir -p "$STAGE_DIR/release" "$BUNDLE_DIR"
python3 -m zipfile -e "$ZIP" "$STAGE_DIR/release"
REL_ROOT="$STAGE_DIR/release/SWZeroCompany_SteamDeck60"
[ -d "$REL_ROOT" ] || REL_ROOT="$STAGE_DIR/release"

# Release payload first (dwmapi.dll, ue4ss/UE4SS.dll), then our checkout on top.
if [ -d "$REL_ROOT" ]; then
  cp -a "$REL_ROOT/." "$BUNDLE_DIR/"
fi
rsync -a --exclude .git --exclude .cache --exclude __pycache__ --exclude '*.log' "$SUBMODULE_DIR/" "$BUNDLE_DIR/"

PAK="$BUNDLE_DIR/Layer1_Pak_And_Config/GameDir/SWZeroCompany/Content/Paks/~mods/ZZZ_SteamDeck60_P.pak"
UE4SS="$BUNDLE_DIR/Layer2_Runtime_Optimizer/GameDir/SWZeroCompany/Binaries/Win64/ue4ss/UE4SS.dll"
if [ ! -f "$PAK" ] || [ ! -f "$UE4SS" ]; then
  echo "ERROR: bundle incomplete (missing pak or UE4SS.dll)." >&2
  echo "  pak:   $PAK" >&2
  echo "  UE4SS: $UE4SS" >&2
  exit 1
fi

REMOTE_BUNDLE="$REMOTE_DIR/bundle"
RSYNC_OPTS=(-az --delete -e ssh)
echo "== Syncing bundle to $HOST:~/$REMOTE_BUNDLE =="
if [ "$DRY_RUN" = 1 ]; then
  rsync "${RSYNC_OPTS[@]}" --dry-run --itemize-changes "$BUNDLE_DIR/" "$HOST:$REMOTE_BUNDLE/" | tail -20
  echo "(dry run; nothing executed on the device)"
  exit 0
fi
ssh "$HOST" "mkdir -p ~/$REMOTE_DIR"
rsync "${RSYNC_OPTS[@]}" "$BUNDLE_DIR/" "$HOST:$REMOTE_BUNDLE/"

SCRIPT="install_odin3.sh"
[ "$UNINSTALL" = 1 ] && SCRIPT="uninstall_odin3.sh"
REMOTE_CMD="bash ~/$REMOTE_BUNDLE/odin3/$SCRIPT"
if [ -n "$GAME_DIR" ]; then
  REMOTE_CMD="$REMOTE_CMD --game-dir $(printf '%q' "$GAME_DIR")"
fi
ssh "$HOST" "$REMOTE_CMD"
