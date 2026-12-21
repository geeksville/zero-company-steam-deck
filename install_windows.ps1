param(
    [string]$GameDir = "C:\Program Files (x86)\Steam\steamapps\common\Star Wars Zero Company"
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$LocalCfg = Join-Path $env:LOCALAPPDATA "SWZeroCompany\Saved\Config\Windows"
$ReleaseZipUrl = "https://github.com/leviritchie/zero-company-steam-deck/releases/latest/download/SWZeroCompany_SteamDeck60.zip"

if (-not (Test-Path (Join-Path $GameDir "SWZeroCompany"))) {
    $candidates = @(
        "C:\Program Files (x86)\Steam\steamapps\common\Star Wars Zero Company",
        "D:\SteamLibrary\steamapps\common\Star Wars Zero Company",
        "V:\SteamLibrary\steamapps\common\Star Wars Zero Company"
    )
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "SWZeroCompany")) { $GameDir = $c; break }
    }
}
if (-not (Test-Path (Join-Path $GameDir "SWZeroCompany"))) {
    throw "Game directory not found: $GameDir. Pass -GameDir '<path>'."
}

$PayloadDir = $Root
$TempDir = $null
if (-not (Test-Path (Join-Path $PayloadDir "Layer2_Runtime_Optimizer\GameDir\SWZeroCompany\Binaries\Win64\ue4ss\UE4SS.dll"))) {
    Write-Host "Downloading latest release bundle from GitHub Releases..."
    $TempDir = Join-Path $env:TEMP ("swzc_deck60_" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null
    $zipPath = Join-Path $TempDir "bundle.zip"
    Invoke-WebRequest -Uri $ReleaseZipUrl -OutFile $zipPath -UseBasicParsing
    Expand-Archive -Path $zipPath -DestinationPath (Join-Path $TempDir "ext") -Force
    $sub = Join-Path $TempDir "ext\SWZeroCompany_SteamDeck60"
    $PayloadDir = if (Test-Path $sub) { $sub } else { Join-Path $TempDir "ext" }
}

try {
    New-Item -ItemType Directory -Force -Path (Join-Path $GameDir "SWZeroCompany\Content\Paks\~mods") | Out-Null
    New-Item -ItemType Directory -Force -Path $LocalCfg | Out-Null

    foreach ($f in @("Engine.ini","DeviceProfiles.ini","Scalability.ini","GameUserSettings.ini")) {
        $dst = Join-Path $LocalCfg $f
        if ((Test-Path $dst) -and -not (Test-Path "$dst.orig.bak")) {
            Copy-Item $dst "$dst.orig.bak" -Force
            Write-Host "Backed up $f -> $f.orig.bak"
        }
    }

    # Layer 1
    Copy-Item (Join-Path $PayloadDir "Layer1_Pak_And_Config\GameDir\SWZeroCompany\Content\Paks\~mods\ZZZ_SteamDeck60_P.pak") `
              (Join-Path $GameDir "SWZeroCompany\Content\Paks\~mods\ZZZ_SteamDeck60_P.pak") -Force
    foreach ($cfg in @("Engine.ini","DeviceProfiles.ini","Scalability.ini")) {
        Copy-Item (Join-Path $PayloadDir "Layer1_Pak_And_Config\SavedConfig\Windows\$cfg") (Join-Path $LocalCfg $cfg) -Force
    }
    $gusDst = Join-Path $LocalCfg "GameUserSettings.ini"
    if (-not (Test-Path $gusDst)) {
        Copy-Item (Join-Path $PayloadDir "Layer1_Pak_And_Config\SavedConfig\Windows\GameUserSettings.ini") $gusDst -Force
    }
    Write-Host "[OK] Installed Layer 1 (ZZZ_SteamDeck60_P.pak + Configs)"

    # Layer 2
    $Win64Dst = Join-Path $GameDir "SWZeroCompany\Binaries\Win64"
    $L2Src = Join-Path $PayloadDir "Layer2_Runtime_Optimizer\GameDir\SWZeroCompany\Binaries\Win64"
    Copy-Item (Join-Path $L2Src "dwmapi.dll") (Join-Path $Win64Dst "dwmapi.dll") -Force
    $Ue4ssDst = Join-Path $Win64Dst "ue4ss"
    $Ue4ssSrc = Join-Path $L2Src "ue4ss"
    if (-not (Test-Path $Ue4ssDst)) {
        Copy-Item $Ue4ssSrc $Ue4ssDst -Recurse -Force
    } else {
        Copy-Item (Join-Path $Ue4ssSrc "UE4SS.dll") (Join-Path $Ue4ssDst "UE4SS.dll") -Force
        Copy-Item (Join-Path $Ue4ssSrc "UE4SS_Signatures\*") (Join-Path $Ue4ssDst "UE4SS_Signatures") -Recurse -Force
        $iniDst = Join-Path $Ue4ssDst "UE4SS-settings.ini"
        if ((Test-Path $iniDst) -and -not (Test-Path "$iniDst.orig.bak")) {
            Copy-Item $iniDst "$iniDst.orig.bak" -Force
        }
        Copy-Item (Join-Path $Ue4ssSrc "UE4SS-settings.ini") $iniDst -Force
        New-Item -ItemType Directory -Force -Path (Join-Path $Ue4ssDst "Mods\SWZC_DeckOptimizer") | Out-Null
        Copy-Item (Join-Path $Ue4ssSrc "Mods\shared") (Join-Path $Ue4ssDst "Mods") -Recurse -Force
        Copy-Item (Join-Path $Ue4ssSrc "Mods\SWZC_DeckOptimizer\*") (Join-Path $Ue4ssDst "Mods\SWZC_DeckOptimizer") -Recurse -Force
        $modsTxt = Join-Path $Ue4ssDst "Mods\mods.txt"
        if (Test-Path $modsTxt) {
            $c = Get-Content $modsTxt -Raw
            if ($c -notmatch '(?m)^SWZC_DeckOptimizer\s*:') {
                Add-Content -Path $modsTxt -Value "`r`nSWZC_DeckOptimizer : 1"
            } else {
                $c = [regex]::Replace($c, '(?m)^SWZC_DeckOptimizer\s*:\s*0', 'SWZC_DeckOptimizer : 1')
                Set-Content -Path $modsTxt -Value $c -NoNewline
            }
        } else {
            Copy-Item (Join-Path $Ue4ssSrc "Mods\mods.txt") $modsTxt -Force
        }
    }
    Write-Host "[OK] Installed Layer 2 (SWZC_DeckOptimizer v1.3 + low-overhead UE4SS runtime)"
    Write-Host "Done! Launch Star Wars: Zero Company."
} finally {
    if ($TempDir -and (Test-Path $TempDir)) { Remove-Item -Recurse -Force $TempDir }
}
