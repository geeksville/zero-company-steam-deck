# Star Wars: Zero Company — Steam Deck OLED 90 Hz Optimization Mod (v1.8)

Optimizes **Star Wars: Zero Company** (UE 5.6.1, Steam AppID `2075800`, Build `26445778`) to run smoothly at **crisp 100% native `1280×800` (~40–45 FPS)** on Steam Deck — with full-resolution holograms, stylized Clone Wars character lighting (Medium shading + half-res skin SSS + Capsule Shadows + full character key/rim lights + SSAO + one-shot SkyLight bounce), rock-solid character poses, buttery-smooth camera motion, and automatic Vulkan-layer **`lsfg-vk 2.0.0`** setup for stutter-free **2× Frame Generation (~80–90 FPS on Steam Deck OLED)** using your Steam copy of **Lossless Scaling**.

> **Note:** This two-layer optimization stack supersedes the earlier `WindowsEngine.ini` + `Scalability.ini` lighting-only overlay. If you installed the older version, `install.sh` automatically archives `WindowsEngine.ini` and upgrades you cleanly.

---

## Install Entirely on Steam Deck (1 Command)

1. **Launch *Star Wars: Zero Company* once** on your Steam Deck to the main menu, then quit (this creates the Proton prefix `compatdata/2075800`).
2. *(For 2× Vulkan Frame Gen on OLED 90 Hz)* Install **Lossless Scaling** on Steam, then open **Lossless Scaling → Properties → Betas** and select the **`lsfg-vk`** branch so Steam downloads `lsfg-vk.dll`.
3. Switch to **Desktop Mode** (`STEAM` → **Power** → **Switch to Desktop**), open **Konsole**, and run:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/install.sh | bash
   ```
   *(Auto-detects internal SSD & microSD Steam libraries, backs up your original `.ini` files to `*.orig.bak`, patches `GameUserSettings.ini` in place so your personal settings stay untouched, installs Layer 1 + Layer 2, and installs + auto-configures `lsfg-vk 2.0.0` in `~/.local` & `~/.config/lsfg-vk/conf.toml` without `sudo`.)*
   - If your game is installed in an unusual location, pass the folder path:
     ```bash
     curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/install.sh | bash -s -- "/path/to/Star Wars Zero Company"
     ```
4. Return to **Gaming Mode** → **Star Wars: Zero Company** → gear icon (**Properties**) → **General** → **Launch Options**, and paste:
   ```text
   WINEDLLOVERRIDES="dwmapi=n,b" ENABLE_GAMESCOPE_WSI=0 DXVK_HDR=0 %command%
   ```
   - `WINEDLLOVERRIDES="dwmapi=n,b"` enables **Layer 2** (2.5× CPU speedup + one-shot SkyLight recapture).
   - `ENABLE_GAMESCOPE_WSI=0 DXVK_HDR=0` ensures stutter-free **`lsfg-vk` 2× Vulkan Frame Generation** inside Steam Deck Gaming Mode. *(Tip: prepend `DISABLE_LSFGVK=1` anytime to compare native 40–45 FPS vs 2×!)*
5. **Recommended SteamOS Quick Access (`...`) Settings (OLED 90 Hz):**
   - **Refresh Rate / Frame Limit:** `90 FPS / 90 Hz` (or **Disable Frame Limit**) when using `lsfg-vk` 2× — or `45 FPS / 90 Hz` if playing native without frame gen *(in-game DX12 FSR4 Frame Gen is intentionally kept Off because AMD's DX12 swapchain proxy desyncs under VKD3D-Proton/Gamescope)*.
   - **TDP Limit:** Off (`15W` auto)
   - **Scaling Filter:** `Linear` (`v1.6` renders natively at `1280×800`, including 100% full-res holograms)

---

## Uninstall (1 Command)

In Steam Deck **Konsole** (Desktop Mode):
```bash
curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/uninstall.sh | bash
```
Then clear `WINEDLLOVERRIDES="dwmapi=n,b" ENABLE_GAMESCOPE_WSI=0 DXVK_HDR=0 %command%` from Steam Launch Options. All backed-up `.ini` files are restored automatically and the `Star Wars: Zero Company` profile is cleanly removed from `~/.config/lsfg-vk/conf.toml` (leaving other games untouched).

---

## Windows / Windows Handhelds Install

Download `SWZeroCompany_SteamDeck60.zip` from [Releases](https://github.com/leviritchie/zero-company-steam-deck/releases/latest), extract it, and run:
```powershell
powershell -ExecutionPolicy Bypass -File .\install_windows.ps1 -GameDir "C:\Program Files (x86)\Steam\steamapps\common\Star Wars Zero Company"
```
To uninstall on Windows:
```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall_windows.ps1 -GameDir "<path>" -RemoveUE4SS
```

---

## Why Stock Low Runs at 10–22 FPS on Steam Deck

Forensic extraction of `pakchunk0-Windows.pak`, compiled CVars, GPU pass profiling, and PDB-symbolized CPU callstacks revealed five root causes:
1. **Empty Steam Deck DeviceProfile:** `[Windows_SteamDeck DeviceProfile]` exists in `DefaultDeviceProfiles.ini`, yet ships completely empty.
2. **"Low" Preset Leaves Heavy UE5 Pipelines Active:** Even at `sg.*=0`, shipping `DefaultScalability.ini` / `BaseScalability.ini` leave **Lumen GI, Lumen Translucency Volume + Radiance Cache, Distance Field AO, Virtual Shadow Maps, Volumetric Fog, LOD0 skeletal meshes, 100% view distance, a 2 GB texture pool, and 1.4 GB of unscalable Virtual Texture pools** enabled.
3. **Shipping Debug/UI Overhead Flags:** `DefaultEngine.ini` ships with `r.GPUCrashDebugging=True`, `r.RayTracing=True`, `r.Nanite.Tessellation=1`, `r.MegaLights.EnableForProject=True`, `Slate.CopyBackbufferToSlatePostRenderTargets=1`, and `Slate.EnableGlobalInvalidation=0` (~22% GameThread spent in `SRichTextBlock` layout recalculation).
4. **Severe CPU Tick & Cloth Saturation:** `HUB_Root` ticks 393+ skeletal meshes (486 with Chaos cloth active, only 82 with URO), 686 visible lights, 17 shipping-active `BP_EditorTickable_C_C` editor components, 141 `AkComponent`s, and a hidden per-frame `SceneCaptureComponent2D`; tactical combat maps tick 209–360 skeletal meshes with cloth + full roof/wall-hiding raycasts.
5. **Nanite + VSM Trap:** Disabling Virtual Shadow Maps while leaving Nanite on explodes draw calls from 4,100 → 18,504 and doubles GPU time. Pairing **`r.Nanite=0` + `r.Shadow.Virtual.Enable=0` + cached 1-cascade 768 px CSM** cuts `stat unit GPU Time` by **3.5×–5×** with 0.05 ms total shadow cost.

---

## Architecture (Two Layers)

### Layer 1 — Pure Engine Pak & Configs (`Layer1_Pak_And_Config/`)
- **`ZZZ_SteamDeck60_P.pak`** (185 KB, UE 5.6.1 Pak V11) + `DeviceProfiles.ini`, `Scalability.ini`, `Engine.ini`, and sanitized `GameUserSettings.ini`.
- Populates `[Windows_SteamDeck DeviceProfile]` and `[Windows DeviceProfile]`, kills Lumen/VSM/Nanite/DFAO/VolumetricFog/RayTracing/MegaLights/HairStrands/GPUCrashDebugging, sets cached 1-cascade 768 px CSM + `r.SkylightIntensityMultiplier=0.95` + cheap HeightFog (`r.Fog=1`) + lightweight **SSAO L1** (`+0.02–0.04 ms` GPU, `+11 MB` VRAM).
- Renders **100% native `1280×800`** (`r.ScreenPercentage=100`, `r.VRS.Enable=0`, `r.Streaming.MipBias=0`, `r.MaxAnisotropy=4`, `r.TemporalAA.Quality=1`, `r.Tonemapper.Sharpen=0.6`) with `TEXTUREGROUP_UI` untouched (`TMGS_NoMipMaps`).
- Enables `Slate.EnableGlobalInvalidation=1` and makes all Virtual Texture pools scalable (`r.VT.PoolSizeScale=0.3`), saving **1.2–1.5 GB of unified memory**.

### Layer 2 — `SWZC_DeckOptimizer v1.3` Runtime Optimizer (`Layer2_Runtime_Optimizer/`)
- Lightweight Lua mod running on a **stripped-hook UE4SS runtime** (all 13 unnecessary hot-path hooks disabled; only `HookEngineTick=1` active for near-zero overhead).
- Runs **only on map transitions** (three settlement passes at `+1.5s`, `+5.0s`, `+12.0s`; **zero sweeps during gameplay** → zero hitches).
- Fires a **one-shot `SkyLightComponent:RecaptureSky()`** on Pass 1 for planet-accurate cached sky bounce at 0.0 ms ongoing cost.
- Enables UE-interpolated URO, disables Chaos cloth, sets `VisibilityBasedAnimTickOption=3` (`OnlyTickPoseWhenRendered`), enables `br.graphics.EnableCutdownObjectHiding=1`, disables shipping `BP_EditorTickable_C_C` components and telemetry, trims tiny accent shadows (`<350 cm` indoors in `HUB_Root` to prevent wall light bleed; `<1000 cm` outdoors), and throttles only background tickers — **never** throttling camera, SpringArm, unit movement, or floating unit flags so panning stays 100% smooth.

---

## Verified Benchmarks (1280×800, PresentMon v2.6.1)

Measured on **i5-11600K** (full 6c/12t + **4c/8t pinned** to match Steam Deck CPU topology) + **RTX 5070 Ti** (~2840 MHz); Game VRAM = total VRAM minus 3,116 MB idle baseline:

| Scene (1280×800) | Config | 6c/12t FPS | 4c/8t FPS | 4c/8t 1% Low | 4c/8t CPU | GPU Busy (`stat unit`) | Game VRAM |
|---|---|---:|---:|---:|---:|---:|---:|
| **`HUB_Root`** | Stock Low (Vanilla) | 75.2 | 70.5 | 54.1 | 13.81 ms | 8.53 ms (7.35 ms) | 3,923 MB |
| **`HUB_Root`** | **v1.3 (Native 800p)** | **179.7** | **168.5** | **109.6** | **5.48 ms** | **3.01 ms** | **2,541 MB** |
| **`SK_Serolonis_010`** | Stock Low (Vanilla) | 92.4 | — | 72.6 (6c) | 10.42 ms (6c) | 6.96 ms | 4,457 MB |
| **`SK_Serolonis_010`** | **v1.3 (Native 800p)** | **134.7** | **126.5** | **87.3** | **7.44 ms** | **2.65 ms (1.88 ms)** | **3,207 MB** |
| **`SK_Brentaal_010` (Still)** | **v1.3 (Native 800p)** | **173.0** | **133.3** | **88.6** | **7.07 ms** | **3.16 ms (2.09 ms)** | **2,887 MB** |
| **`SK_Brentaal_010` (Panning)** | **v1.3 (Native 800p)** | **110.2** | **108.2** | **80.7** | **8.89 ms** | **3.04 ms (2.07 ms)** | **2,895 MB** |

---

## Troubleshooting & Optional Tweaks

- **Verify Layer 2 loaded under Proton:** Open `<game dir>/SWZeroCompany/Binaries/Win64/ue4ss/UE4SS.log` in Desktop Mode and confirm:
  ```text
  [SWZC_DeckOptimizer] v1.8 loaded (100% native 800p, full-rate VFX/cinematics/holos, indoor spotlight char shadows, denoised SSAO, Medium shading + HalfRes SSS).
  ```
- **Need extra GPU / battery headroom on heavy missions?** Edit `r.ScreenPercentage` from `100` to `85` (and `r.TemporalAA.Upsampling` to `1`) in `<game dir>/SWZeroCompany/Binaries/Win64/ue4ss/Mods/SWZC_DeckOptimizer/Scripts/main.lua` (`1088×680` upscaled to `1280×800`, keeping UI 100% native).
- **Credits:** Uses the open-source [RE-UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) runtime (`MIT` license included in `Layer2_Runtime_Optimizer/.../ue4ss/LICENSE`), packaged in GitHub Releases so the git repository stays lightweight.
