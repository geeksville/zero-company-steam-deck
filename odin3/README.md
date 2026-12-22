# odin3 / Armada OS (Option B — native only, no lsfg-vk)

Deployment of the Zero Company optimization stack for an AYN Odin 3 running
Armada OS. This is the **Option B** stack (Layer 1 configs + Layer 2 UE4SS
`SWZC_DeckOptimizer`), without `lsfg-vk` / Lossless Scaling: on this device
frame generation is handled by **Vela via the Decky plugin**.

## Differences from the Steam Deck installer

| Steam Deck (upstream) | odin3 / Armada OS (this directory) |
| --- | --- |
| Launch option `WINEDLLOVERRIDES="dwmapi=n,b" %command%` | Armada wraps games with `/usr/libexec/armada/armada-game-launch %command%`, which applies per-game `env` from `/etc/armada/game-tweaks.json`. `armada_tweaks.py` adds `"env": {"WINEDLLOVERRIDES": "dwmapi=n,b"}` to game `2075800`. |
| Option A installs/links `lsfg-vk` under `~/.local` and writes `~/.config/lsfg-vk/conf.toml` | Not used. `install.sh --no-framegen` only removes any leftover Zero Company lsfg-vk profile; nothing is created. Use Vela + Decky for frame gen. |
| SD-card library globs (`/run/media/mmcblk0p1`, `/run/media/deck/*`) | Internal library path plus Armada's `/run/media/*/steamapps/common/...` (user `armada`). |
| Display 1280x800 @ 90 Hz (Deck OLED) | Display 1920x1080 @ 120 Hz. Upstream configs target 1280x800; 1080p tuning (e.g. `r.ScreenPercentage`, Vela FSR4 upscaling, frame limit) is a separate follow-up. |

## Usage

From the repo devcontainer (or any workstation with ssh + rsync):

```bash
# install / update
./odin3/deploy.sh
# optional: --host armada@odin3, --game-dir "/path/to/Star Wars Zero Company", --dry-run
./odin3/deploy.sh --dry-run

# uninstall
./odin3/deploy.sh --uninstall
```

`deploy.sh` caches the upstream release zip (UE4SS binaries) in `.cache/`,
merges it with this checkout into `.cache/bundle/`, rsyncs the bundle to
`armada@odin3:~/zero-company-deploy/bundle` and runs `install_odin3.sh` /
`uninstall_odin3.sh` there.

On the device the scripts can also be run directly from a full checkout:

```bash
./odin3/install_odin3.sh [--game-dir PATH]
./odin3/uninstall_odin3.sh [--game-dir PATH]
```

`install_odin3.sh` calls the upstream `install.sh --no-framegen` (needs the
release payload's `dwmapi.dll` + `ue4ss/UE4SS.dll`, or network access so
`install.sh` can download them) and then runs `armada_tweaks.py set-env` with
`sudo`.

## What gets changed on the device

- `steamapps/common/Star Wars Zero Company/SWZeroCompany/Content/Paks/~mods/ZZZ_SteamDeck60_P.pak`
- `steamapps/common/Star Wars Zero Company/SWZeroCompany/Binaries/Win64/{dwmapi.dll,ue4ss/...}`
- `compatdata/2075800/pfx/drive_c/users/steamuser/AppData/Local/SWZeroCompany/Saved/Config/Windows/{Engine,DeviceProfiles,Scalability}.ini`
- `.../Saved/Config/Windows/GameUserSettings.ini` (patched in place; original saved as `GameUserSettings.ini.orig.bak`)
- `/etc/armada/game-tweaks.json`: game `2075800` gets `env.WINEDLLOVERRIDES="dwmapi=n,b"` (once-only backup `game-tweaks.json.zero-company.bak`)
- `~/.local/share/zero-company-odin3/thread_tuner.py` + user service `~/.config/systemd/user/swzc-thread-tuner.service` (unprivileged; dynamically detects Prime vs non-Prime CPUs and pins UE5's `Background Work` / `PSOPrecompilePo` / `BackgroundThrea` threads to non-Prime cores at `nice 15`, keeping the Prime cores free and cooler for `GameThread` and `RenderThread 0`)

`uninstall_odin3.sh` restores the backed-up `GameUserSettings.ini`, removes the
added configs / `ue4ss` runtime (when no other mods exist), stops/removes
`swzc-thread-tuner.service`, and removes only the `dwmapi` token from the
Armada game-tweaks env.

## Verifying

After launching the game from Steam Game Mode, check:

```bash
tail -50 ~/.local/share/Steam/steamapps/common/"Star Wars Zero Company"/SWZeroCompany/Binaries/Win64/ue4ss/UE4SS.log
```

It should contain `[SWZC_DeckOptimizer] v1.8 loaded (...)` and per-map
`MapLoadPassN [HUB|MISSION]: ...` lines. Also confirm the game environment
has the override:

```bash
grep -a -o 'WINEDLLOVERRIDES=[^ ]*' /proc/<SWZeroCompany pid>/environ
```

## Notes from the odin3 launch test (2026-12-22)

- `UE4SS.log` shows `PS scan successful`, four Lua signature scans (~11–13 s
  each under FEX) and `[SWZC_DeckOptimizer] v1.8 loaded`; map passes run
  (`MapLoadPass1/2/3 [MISSION]: ...`). Expect ~1–1.5 min of extra startup CPU
  before the Lua mod is loaded.
- Vela's `vela-launch` sets `WINEDLLOVERRIDES=dxgi=n;dxgi=n,b` before Armada's
  `armada-game-launch`, which then replaces it with our game-tweaks
  `dwmapi=n,b`. Vela's OptiScaler still loads (kit overlay `dxgi.dll` +
  Proton's `dxgi=n`; see `kits/2075800/OptiScaler.log`), but if Vela upscaling
  misbehaves, consider including `dxgi=n,b` alongside `dwmapi=n,b`.
- Upstream forces `UpscaleType=TAAU` / `ScreenPercentage=100` and disables
  FSR/NGX/FrameGen; this may bypass Vela's upscaler (Vela frame gen is
  separate). Revisit when tuning for 1920x1080.

## Known limitations / TODO

- Layer 1 still uses the upstream config pak (`ZZZ_SteamDeck60_P.pak`), which
  contains full copies of the game's `SWZeroCompany/Config/Default*.ini`
  (including an 82 KB per-map `DefaultVTPools.ini`). A follow-up will turn
  Layer 1 into patches applied on top of the game's own files so no publisher
  content is redistributed.
- The config is tuned for 1280x800 / 90 Hz; Odin 3 is 1920x1080 / 120 Hz.
- Tested with `armada-proton` + FEX `compatible` and `user:armada-turnip`;
  the mod's Lua and UE4SS run as x86_64 code under FEX.
