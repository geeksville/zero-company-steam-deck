#!/usr/bin/env bash
# Star Wars: Zero Company - Steam Deck 60 FPS Optimization Mod Installer (v1.3)
# Works standalone via:
#   curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/install.sh | bash
# Or from a local clone / extracted release folder:
#   ./install.sh ["/optional/path/to/Star Wars Zero Company"]
set -euo pipefail

APPID="2075800"
REPO="leviritchie/zero-company-steam-deck"
RELEASE_ZIP_URL="https://github.com/${REPO}/releases/latest/download/SWZeroCompany_SteamDeck60.zip"

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

TMP_DIR=""
cleanup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
    chmod -R u+rwX "$TMP_DIR" 2>/dev/null || true
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

# Locate complete bundle (Layer 1 + Layer 2 including UE4SS.dll). If running via curl|bash or from git clone
# without the compiled UE4SS binaries, download the latest GitHub Release archive automatically.
PAYLOAD_DIR="$SCRIPT_DIR"
if [ -z "$PAYLOAD_DIR" ] \
   || [ ! -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/GameDir/SWZeroCompany/Content/Paks/~mods/ZZZ_SteamDeck60_P.pak" ] \
   || [ ! -f "$PAYLOAD_DIR/Layer2_Runtime_Optimizer/GameDir/SWZeroCompany/Binaries/Win64/ue4ss/UE4SS.dll" ]; then
  echo "Downloading latest Steam Deck optimization bundle from GitHub Releases..."
  TMP_DIR="$(mktemp -d)"
  curl -fsSL "$RELEASE_ZIP_URL" -o "$TMP_DIR/bundle.zip"
  unzip -qo "$TMP_DIR/bundle.zip" -d "$TMP_DIR/extracted"
  if [ -d "$TMP_DIR/extracted/SWZeroCompany_SteamDeck60" ]; then
    PAYLOAD_DIR="$TMP_DIR/extracted/SWZeroCompany_SteamDeck60"
  else
    PAYLOAD_DIR="$TMP_DIR/extracted"
  fi
  echo "[OK] Downloaded and extracted release bundle."
fi

# Auto-detect Steam library containing Star Wars Zero Company (internal SSD + microSD)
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
  echo "ERROR: Could not automatically find 'Star Wars Zero Company'."
  echo "Pass your install path manually, e.g.:"
  echo "  curl -fsSL https://raw.githubusercontent.com/${REPO}/main/install.sh | bash -s -- \"/path/to/Star Wars Zero Company\""
  exit 1
fi

# Locate Proton compatdata prefix (check both internal Steam library and the game's own steamapps library)
GAME_STEAMAPPS="$(cd "$GAME_DIR/../.." && pwd)"
COMPAT_ROOT=""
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

if [ -z "$COMPAT_ROOT" ]; then
  COMPAT_ROOT="$HOME/.local/share/Steam/steamapps/compatdata/$APPID"
  echo "[NOTE] Proton prefix not found yet; creating config directory at:"
  echo "       $COMPAT_ROOT"
  echo "       (If the game hasn't been launched once yet, Steam will use this prefix on first launch.)"
fi

COMPAT_CFG="$COMPAT_ROOT/pfx/drive_c/users/steamuser/AppData/Local/SWZeroCompany/Saved/Config/Windows"
mkdir -p "$GAME_DIR/SWZeroCompany/Content/Paks/~mods"
mkdir -p "$COMPAT_CFG"

echo "Game directory:   $GAME_DIR"
echo "Proton config:    $COMPAT_CFG"

# Clean up old WindowsEngine.ini overlay from previous version of this repo if present
OLD_WIN_ENGINE="$GAME_DIR/SWZeroCompany/Config/Windows/WindowsEngine.ini"
if [ -f "$OLD_WIN_ENGINE" ]; then
  mv -f "$OLD_WIN_ENGINE" "$OLD_WIN_ENGINE.old.bak"
  echo "[OK] Archived legacy WindowsEngine.ini -> WindowsEngine.ini.old.bak"
fi

# Backup existing user configs (only once so original stock files are preserved)
for f in Engine.ini DeviceProfiles.ini Scalability.ini GameUserSettings.ini; do
  if [ -f "$COMPAT_CFG/$f" ] && [ ! -f "$COMPAT_CFG/$f.orig.bak" ]; then
    cp "$COMPAT_CFG/$f" "$COMPAT_CFG/$f.orig.bak"
    echo "Backed up $f -> $f.orig.bak"
  fi
done

# Install Layer 1: Pak + Engine/DeviceProfiles/Scalability
cp -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/GameDir/SWZeroCompany/Content/Paks/~mods/ZZZ_SteamDeck60_P.pak" \
      "$GAME_DIR/SWZeroCompany/Content/Paks/~mods/"
cp -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/SavedConfig/Windows/Engine.ini" "$COMPAT_CFG/"
cp -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/SavedConfig/Windows/DeviceProfiles.ini" "$COMPAT_CFG/"
cp -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/SavedConfig/Windows/Scalability.ini" "$COMPAT_CFG/"

# Patch existing GameUserSettings.ini in-place (preserves user audio/subtitle/difficulty prefs),
# or install our sanitized Steam Deck template if none exists yet.
GUS="$COMPAT_CFG/GameUserSettings.ini"
if [ -f "$GUS" ]; then
  python3 - "$GUS" <<'PYEOF'
import re, sys
path = sys.argv[1]
txt = open(path, "r", encoding="utf-8", errors="ignore").read()
updates = {
    "sg.ResolutionQuality": "0",
    "sg.ViewDistanceQuality": "0",
    "sg.AntiAliasingQuality": "0",
    "sg.ShadowQuality": "0",
    "sg.GlobalIlluminationQuality": "0",
    "sg.ReflectionQuality": "0",
    "sg.PostProcessQuality": "0",
    "sg.TextureQuality": "0",
    "sg.EffectsQuality": "0",
    "sg.FoliageQuality": "0",
    "sg.ShadingQuality": "0",
    "sg.LandscapeQuality": "0",
    "bNaniteEnabled": "False",
    "bObjectHidingLiteMode": "True",
    "bUserDynResEnabled": "False",
    "bUseDynamicResolution": "False",
    "ResolutionPercentage": "100.000000",
    "MinResolutionPercentage": "100.000000",
    "TargetFrameRate": "45.000000",
    "UpscaleType": "TSR",
    "UpscaleQuality": "UpsampleAA",
    "FrameGeneration": "Off",
    "bCanApplyFrameGeneration": "Off",
    "AMDAntiLag": "False",
    "VSyncRate": "Off",
    "bUseVSync": "False",
    "NvidiaReflex": "Off",
    "bMotionBlurEnabled": "False",
    "bFilmGrainEnabled": "False",
    "bChromaticAberrationEnabled": "False",
    "bHDROutputEnabled": "False",
    "bUseHDRDisplayOutput": "False",
}
for k, v in updates.items():
    pat = re.compile(rf"(?m)^{re.escape(k)}=.*$")
    if pat.search(txt):
        txt = pat.sub(f"{k}={v}", txt)
open(path, "w", encoding="utf-8").write(txt)
PYEOF
  echo "[OK] Patched existing GameUserSettings.ini in-place (kept your personal settings)"
else
  cp -f "$PAYLOAD_DIR/Layer1_Pak_And_Config/SavedConfig/Windows/GameUserSettings.ini" "$GUS"
  echo "[OK] Installed clean Steam Deck GameUserSettings.ini template"
fi
echo "[OK] Installed Layer 1 (ZZZ_SteamDeck60_P.pak + Engine/DeviceProfiles/Scalability/GameUserSettings)"

# Install Layer 2: SWZC_DeckOptimizer v1.3 + stripped-hook UE4SS runtime
WIN64="$GAME_DIR/SWZeroCompany/Binaries/Win64"
L2_WIN64="$PAYLOAD_DIR/Layer2_Runtime_Optimizer/GameDir/SWZeroCompany/Binaries/Win64"
if [ -d "$L2_WIN64" ]; then
  if [ -d "$WIN64/ue4ss" ]; then
    chmod -R u+rwX "$WIN64/ue4ss" 2>/dev/null || true
  fi
  chmod -R u+rwX "$L2_WIN64" 2>/dev/null || true
  cp -rn "$L2_WIN64/." "$WIN64/" || true
  # Always update core Layer 2 runtime files cleanly
  cp -f "$L2_WIN64/dwmapi.dll" "$WIN64/dwmapi.dll"
  mkdir -p "$WIN64/ue4ss/Mods" "$WIN64/ue4ss/UE4SS_Signatures"
  cp -f "$L2_WIN64/ue4ss/UE4SS.dll" "$WIN64/ue4ss/UE4SS.dll"
  cp -rf "$L2_WIN64/ue4ss/UE4SS_Signatures/." "$WIN64/ue4ss/UE4SS_Signatures/"
  if [ -f "$WIN64/ue4ss/UE4SS-settings.ini" ] && [ ! -f "$WIN64/ue4ss/UE4SS-settings.ini.orig.bak" ]; then
    cp "$WIN64/ue4ss/UE4SS-settings.ini" "$WIN64/ue4ss/UE4SS-settings.ini.orig.bak"
  fi
  cp -f "$L2_WIN64/ue4ss/UE4SS-settings.ini" "$WIN64/ue4ss/UE4SS-settings.ini"
  cp -rf "$L2_WIN64/ue4ss/Mods/shared" "$WIN64/ue4ss/Mods/"
  cp -rf "$L2_WIN64/ue4ss/Mods/SWZC_DeckOptimizer" "$WIN64/ue4ss/Mods/"
  if [ ! -f "$WIN64/ue4ss/Mods/mods.txt" ]; then
    cp -f "$L2_WIN64/ue4ss/Mods/mods.txt" "$WIN64/ue4ss/Mods/mods.txt"
  else
    if grep -q '^SWZC_DeckOptimizer' "$WIN64/ue4ss/Mods/mods.txt"; then
      sed -i 's/^SWZC_DeckOptimizer\s*:.*/SWZC_DeckOptimizer : 1/' "$WIN64/ue4ss/Mods/mods.txt"
    else
      printf '\nSWZC_DeckOptimizer : 1\n' >> "$WIN64/ue4ss/Mods/mods.txt"
    fi
  fi
  echo "[OK] Installed Layer 2 (SWZC_DeckOptimizer v1.3 + low-overhead UE4SS runtime)"
fi

echo ""
echo "=================================================================="
echo "INSTALLATION COMPLETE! (v1.5.1 - Crisp Native 800p, 45 FPS OLED / lsfg-vk ready)"
echo ""
echo "FINAL STEP - In Steam -> Star Wars: Zero Company -> Properties ->"
echo "General -> Launch Options, set:"
echo ""
echo '  WINEDLLOVERRIDES="dwmapi=n,b" %command%'
echo ""
echo "(Layer 1 works even without the launch option; adding it enables"
echo " Layer 2 for the full 2.5x CPU speedup and one-shot SkyLight!)"
echo "=================================================================="
