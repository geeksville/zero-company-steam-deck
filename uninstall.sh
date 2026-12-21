#!/usr/bin/env bash
# Star Wars: Zero Company - Steam Deck 60 FPS Optimization Mod Uninstaller
# Works standalone via:
#   curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/uninstall.sh | bash
set -euo pipefail

APPID="2075800"
GAME_DIR="${1:-}"
if [ -z "$GAME_DIR" ]; then
  shopt -s nullglob
  CANDIDATES=(
    "$HOME/.local/share/Steam/steamapps/common/Star Wars Zero Company"
    "$HOME/.steam/steam/steamapps/common/Star Wars Zero Company"
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/common/Star Wars Zero Company"
    /run/media/mmcblk0p1/steamapps/common/"Star Wars Zero Company"
    /run/media/deck/*/steamapps/common/"Star Wars Zero Company"
    /run/media/*/steamapps/common/"Star Wars Zero Company"
  )
  shopt -u nullglob
  for m in "${CANDIDATES[@]}"; do
    if [ -d "$m/SWZeroCompany" ]; then
      GAME_DIR="$m"
      break
    fi
  done
fi

if [ -z "$GAME_DIR" ] || [ ! -d "$GAME_DIR/SWZeroCompany" ]; then
  echo "ERROR: Could not find 'Star Wars Zero Company'."
  echo "Usage: $0 \"/path/to/steamapps/common/Star Wars Zero Company\""
  exit 1
fi

GAME_STEAMAPPS="$(cd "$GAME_DIR/../.." && pwd)"
COMPAT_ROOT="$HOME/.local/share/Steam/steamapps/compatdata/$APPID"
for p in \
  "$GAME_STEAMAPPS/compatdata/$APPID" \
  "$HOME/.local/share/Steam/steamapps/compatdata/$APPID" \
  "$HOME/.steam/steam/steamapps/compatdata/$APPID" \
  "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/compatdata/$APPID"; do
  if [ -d "$p/pfx" ]; then
    COMPAT_ROOT="$p"
    break
  fi
done

COMPAT_CFG="$COMPAT_ROOT/pfx/drive_c/users/steamuser/AppData/Local/SWZeroCompany/Saved/Config/Windows"

# 1. Remove Layer 1 Pak & legacy WindowsEngine.ini
rm -f "$GAME_DIR/SWZeroCompany/Content/Paks/~mods/ZZZ_SteamDeck60_P.pak"
rm -f "$GAME_DIR/SWZeroCompany/Config/Windows/WindowsEngine.ini"
rm -f "$GAME_DIR/SWZeroCompany/Config/Windows/WindowsEngine.ini.old.bak"

# 2. Restore backed-up configs
for f in Engine.ini DeviceProfiles.ini Scalability.ini GameUserSettings.ini; do
  if [ -f "$COMPAT_CFG/$f.orig.bak" ]; then
    mv -f "$COMPAT_CFG/$f.orig.bak" "$COMPAT_CFG/$f"
    echo "[OK] Restored $f from backup"
  elif [ "$f" != "GameUserSettings.ini" ] && [ -f "$COMPAT_CFG/$f" ]; then
    rm -f "$COMPAT_CFG/$f"
    echo "[OK] Removed added config $f"
  fi
done

# 3. Remove Layer 2 optimizer & UE4SS runtime
WIN64="$GAME_DIR/SWZeroCompany/Binaries/Win64"
rm -rf "$WIN64/ue4ss/Mods/SWZC_DeckOptimizer"
if [ -f "$WIN64/ue4ss/UE4SS-settings.ini.orig.bak" ]; then
  mv -f "$WIN64/ue4ss/UE4SS-settings.ini.orig.bak" "$WIN64/ue4ss/UE4SS-settings.ini"
fi
if [ -f "$WIN64/ue4ss/Mods/mods.txt" ]; then
  sed -i 's/^SWZC_DeckOptimizer\s*:\s*1/SWZC_DeckOptimizer : 0/' "$WIN64/ue4ss/Mods/mods.txt" || true
fi
# Remove dwmapi.dll + ue4ss only if no other user mods are present
if [ -d "$WIN64/ue4ss/Mods" ]; then
  OTHER_MODS=$(find "$WIN64/ue4ss/Mods" -mindepth 1 -maxdepth 1 -type d ! -name shared | wc -l)
  if [ "$OTHER_MODS" -eq 0 ]; then
    rm -f "$WIN64/dwmapi.dll"
    rm -rf "$WIN64/ue4ss"
    echo "[OK] Removed UE4SS runtime (no other mods installed)"
  fi
fi

echo ""
echo "[OK] Uninstall complete!"
echo "Remember to clear WINEDLLOVERRIDES from Steam -> Properties -> Launch Options."
