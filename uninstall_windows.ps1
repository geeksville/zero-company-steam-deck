param(
    [string]$GameDir = "V:\SteamLibrary\steamapps\common\Star Wars Zero Company",
    [switch]$RemoveUE4SS
)
$ErrorActionPreference = "Stop"
$LocalCfg = Join-Path $env:LOCALAPPDATA "SWZeroCompany\Saved\Config\Windows"

# 1. Remove Layer 1 Pak
$pak = Join-Path $GameDir "SWZeroCompany\Content\Paks\~mods\ZZZ_SteamDeck60_P.pak"
if (Test-Path $pak) {
    Remove-Item $pak -Force
    Write-Host "[OK] Removed $pak"
}

# 2. Restore backed-up configs (or remove added config files that had no original)
foreach ($f in @("Engine.ini","DeviceProfiles.ini","Scalability.ini","GameUserSettings.ini")) {
    $dst = Join-Path $LocalCfg $f
    $bak = "$dst.orig.bak"
    if (Test-Path $bak) {
        Move-Item $bak $dst -Force
        Write-Host "[OK] Restored $f from backup"
    } elseif ($f -ne "GameUserSettings.ini" -and (Test-Path $dst)) {
        Remove-Item $dst -Force
        Write-Host "[OK] Removed added config $f"
    }
}

# 3. Remove Layer 2 SWZC_DeckOptimizer mod and restore UE4SS-settings.ini
$Win64 = Join-Path $GameDir "SWZeroCompany\Binaries\Win64"
$ModDir = Join-Path $Win64 "ue4ss\Mods\SWZC_DeckOptimizer"
if (Test-Path $ModDir) {
    Remove-Item $ModDir -Recurse -Force
    Write-Host "[OK] Removed SWZC_DeckOptimizer mod"
}
$modsTxt = Join-Path $Win64 "ue4ss\Mods\mods.txt"
if (Test-Path $modsTxt) {
    $c = Get-Content $modsTxt -Raw
    $c = [regex]::Replace($c, '(?m)^SWZC_DeckOptimizer\s*:\s*1', 'SWZC_DeckOptimizer : 0')
    Set-Content -Path $modsTxt -Value $c -NoNewline
}
$iniBak = Join-Path $Win64 "ue4ss\UE4SS-settings.ini.orig.bak"
if (Test-Path $iniBak) {
    Move-Item $iniBak (Join-Path $Win64 "ue4ss\UE4SS-settings.ini") -Force
    Write-Host "[OK] Restored UE4SS-settings.ini from backup"
}

if ($RemoveUE4SS) {
    $dwm = Join-Path $Win64 "dwmapi.dll"
    $ue4 = Join-Path $Win64 "ue4ss"
    if (Test-Path $dwm) { Remove-Item $dwm -Force }
    if (Test-Path $ue4) { Remove-Item $ue4 -Recurse -Force }
    Write-Host "[OK] Removed UE4SS runtime completely"
}

Write-Host "Uninstall complete! Game restored to stock graphics settings."
