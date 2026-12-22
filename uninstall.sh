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

# 4. Remove Star Wars: Zero Company profile from ~/.config/lsfg-vk/conf.toml (keep lsfg-vk & other games intact)
LSFG_CONF="$HOME/.config/lsfg-vk/conf.toml"
if [ -f "$LSFG_CONF" ]; then
  python3 - "$LSFG_CONF" "$APPID" <<'PYEOF'
import json, sys
from pathlib import Path

conf_path = Path(sys.argv[1])
appid = sys.argv[2]

try:
    import tomllib
except ImportError:
    sys.exit(0)

def toml_val(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False).replace("\x7f", "\\u007f")
    if isinstance(v, list):
        return "[ " + ", ".join(toml_val(x) for x in v) + " ]"
    return str(v)

try:
    parsed = tomllib.loads(conf_path.read_text(encoding="utf-8", errors="ignore"))
except Exception:
    sys.exit(0)

if parsed.get("version") != 2:
    sys.exit(0)

g = parsed.get("global", {})
kept = []
removed = False
for p in parsed.get("profile", []):
    ai = p.get("active_in", [])
    if isinstance(ai, str):
        ai = [ai]
    ai = [str(x) for x in ai if str(x)]
    if ai == [appid]:
        removed = True
        continue
    kept.append((p, ai))

if not removed:
    sys.exit(0)

lines = ["version = 2", "", "[global]"]
if g.get("dll"):
    lines.append(f"dll = {toml_val(str(g['dll']))}")
lines.append(f"allow_fp16 = {toml_val(bool(g.get('allow_fp16', True)))}")
for p, ai in kept:
    lines.extend(["", "[[profile]]", f"name = {toml_val(str(p.get('name', '')))}"])
    if ai:
        lines.append(f"active_in = {toml_val(ai)}")
    lines.extend([
        f"pacing_mode = {toml_val(str(p.get('pacing_mode', 'vsync')))}",
        f"multiplier = {int(p.get('multiplier', 2))}",
        f"flow_scale = {float(p.get('flow_scale', 0.8))}",
        f"performance_mode = {toml_val(bool(p.get('performance_mode', False)))}",
        f"override_present_mode = {toml_val(bool(p.get('override_present_mode', True)))}",
        f"preserve_swapchain_image_count = {toml_val(bool(p.get('preserve_swapchain_image_count', False)))}",
    ])

conf_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
print("[OK] Removed Star Wars: Zero Company profile from ~/.config/lsfg-vk/conf.toml")
PYEOF
fi

echo ""
echo "[OK] Uninstall complete!"
echo "Remember to clear WINEDLLOVERRIDES / ENABLE_GAMESCOPE_WSI / DXVK_HDR from Steam -> Properties -> Launch Options."
