# Zero Company Steam Deck lighting overlay

Config overlay for **STAR WARS Zero Company** on Steam Deck (Proton). It turns off extra Lumen / global illumination / virtual shadows that **in-game Low does not fully disable**. That was checked on PC: Low sliders plus this overlay looked clearly cheaper than stock Low.

This is not an official patch. It does not change game files inside `.pak` archives. Delete the two copied files to undo.

## What to download

From this repo (or the Raw links below):

| File | Where it goes on the Deck |
|---|---|
| [`WindowsEngine.ini`](WindowsEngine.ini) | Game install |
| [`Scalability.ini`](Scalability.ini) | Proton user config |

Do **not** copy a PC `GameUserSettings.ini`. That file can contain DLSS, HDR, and PC resolution.

Direct download (open on the Deck browser, then Save):

- https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/WindowsEngine.ini
- https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/Scalability.ini

The file must keep the name `WindowsEngine.ini`. A file named `Engine.ini` is ignored or deleted by this game.

## Install on Steam Deck

1. Launch Zero Company once on the Deck, then fully quit. That creates the Proton folder `compatdata/2075800`.
2. Switch to **Desktop Mode**.
3. Copy `WindowsEngine.ini` to:

   `<game install>/SWZeroCompany/Config/Windows/WindowsEngine.ini`

   Typical internal SSD install:

   `/home/deck/.local/share/Steam/steamapps/common/Star Wars Zero Company/SWZeroCompany/Config/Windows/`

   If the game is on a microSD card, look under `/run/media/deck/*/steamapps/common/`.

   Fast find: Steam → Zero Company → Properties → Installed Files → Browse. Create the `Config/Windows` folders if they do not exist.

4. Copy `Scalability.ini` to:

   `<proton prefix>/drive_c/users/steamuser/AppData/Local/SWZeroCompany/Saved/Config/Windows/Scalability.ini`

   Typical prefix:

   `/home/deck/.local/share/Steam/steamapps/compatdata/2075800/pfx/drive_c/users/steamuser/AppData/Local/SWZeroCompany/Saved/Config/Windows/`

   If the game lives on an SD Steam library, `compatdata/2075800` may be on that same card. Search the Deck for the folder `2075800`.

5. Optional Steam launch options (same kills, extra insurance). Steam → Properties → Launch Options:

   ```
   -ini:Engine:[SystemSettings]:r.Lumen.DiffuseIndirect.Allow=0 -ini:Engine:[SystemSettings]:r.DynamicGlobalIlluminationMethod=0 -ini:Engine:[SystemSettings]:r.Lumen.Reflections.Allow=0 -ini:Engine:[SystemSettings]:r.Shadow.Virtual.Enable=0 -ini:Engine:[SystemSettings]:r.Nanite=0
   ```

   Do not add `-windowed` or `-ResX` / `-ResY` on the Deck.

6. In-game: Shadows / Global Illumination / Reflections = Low. Upscaler = **FSR or XeSS**, not DLSS. Nanite off if the toggle exists. Turn action camera / glam cam off for a cleaner FPS read. Use Steam’s performance overlay while you pan the camera.

## Undo

Delete those two files and clear launch options. Steam → Verify integrity of game files if you want the install folder fully stock again.

## What this does not do

It does not magically make every mission 30 FPS. Reviewer reports of ~11–15 FPS while the camera moves are partly CPU / lighting cost, not only resolution. This overlay is the lighting half of that test.
