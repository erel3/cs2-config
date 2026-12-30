# CS2 Config Installer
# Run: irm https://raw.githubusercontent.com/erel3/cs2-config/main/setup.ps1 | iex
#
# Tries multiple public GitHub mirrors in order — the first one the network
# allows wins. All are free auto-proxies of the same public repo; no deploy
# step on our side. GitHub itself goes first: it serves a push within 5 minutes,
# jsDelivr can keep the previous version for 12 hours.
# File list driven by cfg/erel3/manifest.txt; autoexec.cfg and listenserver.cfg are the repo's own.
# Everything goes into <game>/cfg/erel3/ except those two and the map guides
# (<game>/annotations/local/squad_*), so uninstall = delete these.
# Adding a new cfg = 1 line in manifest, no script edits anywhere.

$hosts = @(
    "https://raw.githubusercontent.com/erel3/cs2-config/main",
    "https://cdn.jsdelivr.net/gh/erel3/cs2-config@main",
    "https://cdn.statically.io/gh/erel3/cs2-config@main",
    "https://rawcdn.githack.com/erel3/cs2-config/main"
)

# The mirror that answered goes first for the next file, so a blocked one costs
# its 15 seconds once, not once per file.
function Fetch-File($path, $dest) {
    foreach ($h in $hosts) {
        try {
            Invoke-WebRequest "$h/$path" -OutFile $dest -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
            $script:hosts = @($h) + @($hosts -ne $h)
            return $h
        } catch { continue }
    }
    return $null
}

# Find Steam path via registry first, then fallback to common paths
$steamPath = $null
$regPath = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Valve\Steam" -Name "InstallPath" -ErrorAction SilentlyContinue).InstallPath
if ($regPath -and (Test-Path "$regPath\steamapps")) {
    $steamPath = $regPath
}

if (-not $steamPath) {
    foreach ($p in @(
        "$env:ProgramFiles\Steam",
        "${env:ProgramFiles(x86)}\Steam",
        "C:\Steam", "D:\Steam", "E:\Steam",
        "C:\Games\Steam", "D:\Games\Steam",
        "C:\SteamLibrary", "D:\SteamLibrary", "E:\SteamLibrary"
    )) {
        if (Test-Path "$p\steamapps") {
            $steamPath = $p
            break
        }
    }
}

if (-not $steamPath) {
    Write-Host "Steam not found. Enter Steam path manually (e.g. D:\Steam):" -ForegroundColor Yellow
    $steamPath = Read-Host
    if (-not (Test-Path "$steamPath\steamapps")) {
        Write-Host "Invalid path: $steamPath" -ForegroundColor Red
        Read-Host "Press Enter to close"
        return
    }
}
Write-Host "Found Steam: $steamPath" -ForegroundColor Green

# Find CS2 install by scanning all Steam library folders (libraryfolders.vdf)
$gameCfgDir = $null
$libFile = "$steamPath\steamapps\libraryfolders.vdf"
$libraries = @($steamPath)
if (Test-Path $libFile) {
    $libraries += (Select-String -Path $libFile -Pattern '"path"\s+"([^"]+)"' -AllMatches).Matches | ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' }
}
foreach ($lib in $libraries | Select-Object -Unique) {
    $candidate = "$lib\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
    if (Test-Path $candidate) { $gameCfgDir = $candidate; break }
}

if (-not $gameCfgDir) {
    Write-Host "`nCS2 not found in any Steam library. Checked:" -ForegroundColor Red
    $libraries | ForEach-Object { Write-Host "  $_" }
    Read-Host "Press Enter to close"
    return
}
Write-Host "Found CS2: $gameCfgDir" -ForegroundColor Green

# Download into a staging folder; the live erel3/ is replaced only once every
# file arrived, so a blocked network never leaves the PC half-installed.
$ourDir = "$gameCfgDir\erel3"
$stageDir = "$gameCfgDir\erel3.new"
Remove-Item -Path $stageDir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null

# Download manifest first — drives file list and autoexec
Write-Host "`nFetching manifest..." -ForegroundColor Cyan
$manifestPath = "$stageDir\manifest.txt"
$mh = Fetch-File "cfg/erel3/manifest.txt" $manifestPath
if (-not $mh) {
    Write-Host "ERROR: cfg/erel3/manifest.txt unreachable on every mirror. Nothing changed." -ForegroundColor Red
    Remove-Item -Path $stageDir -Recurse -Force -ErrorAction SilentlyContinue
    Read-Host "Press Enter to close"
    return
}

# Manifest = one filename per line (skip blanks and #-comments). The two files of the
# cfg/ root ride along in the staging folder and move there after the swap.
function Read-List($path) { @(Get-Content $path | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") }) }
$rootFiles = "autoexec.cfg", "listenserver.cfg"
$downloads = @(Read-List $manifestPath | ForEach-Object { "erel3/$_" }) + $rootFiles

Write-Host "`nDownloading $($downloads.Count) configs" -ForegroundColor Cyan
$failed = 0
$usedHost = $null
foreach ($f in $downloads) {
    Write-Host "  $f..." -NoNewline
    $h = Fetch-File "cfg/$f" "$stageDir\$(Split-Path $f -Leaf)"
    if ($h) {
        Write-Host " OK" -ForegroundColor Green
        if (-not $usedHost) { $usedHost = $h }
    } else {
        Write-Host " FAILED on all mirrors" -ForegroundColor Red
        $failed++
    }
}
if ($usedHost) {
    Write-Host "`nFirst-reachable mirror: $usedHost" -ForegroundColor Cyan
}
if ($failed -gt 0) {
    Write-Host "`n$failed file(s) failed on ALL mirrors — every GitHub proxy was blocked. Nothing changed." -ForegroundColor Red
    Write-Host "Try a mobile hotspot and re-run, or use Method 4 (zip + install.bat) from the README." -ForegroundColor Yellow
    Remove-Item -Path $stageDir -Recurse -Force -ErrorAction SilentlyContinue
    Read-Host "Press Enter to close"
    return
}

# Every install starts clean: the old erel3/ goes whole, so a cfg dropped from
# the repo never lingers. Older versions installed straight into cfg/; those
# copies go too, so a stale `exec practice` cannot pick them up. Fixed list
# (every name the old layout ever shipped): it never grows.
Remove-Item -Path $ourDir -Recurse -Force -ErrorAction SilentlyContinue
Rename-Item -Path $stageDir -NewName "erel3"
foreach ($old in @("base.cfg", "binds.cfg", "crosshair.cfg", "crosshair_laptop.cfg", "crosshair_circle.cfg",
                   "crosshair_dynamic.cfg", "crosshair_old.cfg", "viewmodel.cfg", "mouse.cfg",
                   "practice.cfg", "practice_off.cfg", "manifest.txt")) {
    Remove-Item -Path "$gameCfgDir\$old" -ErrorAction SilentlyContinue
}
foreach ($f in $rootFiles) { Move-Item -Path "$ourDir\$f" -Destination "$gameCfgDir\$f" -Force }
Write-Host "Installed to $ourDir + $($rootFiles -join ' + ')" -ForegroundColor Green

# Our map guides. The old ones go only once every new one arrived; without them the
# configs still work, so a failure here is only said.
Write-Host "`nDownloading map guides" -ForegroundColor Cyan
$guideDir = Join-Path (Split-Path $gameCfgDir) "annotations\local"
$guideStage = "$env:TEMP\squad-guides"
Remove-Item $guideStage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $guideStage | Out-Null
$guidesOk = [bool](Fetch-File "annotations/files.txt" "$guideStage\files.txt")
$guides = @(if ($guidesOk) { Read-List "$guideStage\files.txt" })
foreach ($g in $guides) {
    if ($guidesOk) { $guidesOk = [bool](Fetch-File "annotations/local/$g/$g.txt" "$guideStage\$g.txt") }
}
if ($guidesOk) {
    Remove-Item "$guideDir\squad_*" -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($g in $guides) {
        New-Item -ItemType Directory -Force -Path "$guideDir\$g" | Out-Null
        Move-Item "$guideStage\$g.txt" "$guideDir\$g\$g.txt"
        Write-Host "  $g OK" -ForegroundColor Green
    }
} else { Write-Host "Map guides failed on all mirrors, the old ones are kept: run this again later" -ForegroundColor Yellow }

# CrosshairX settings (the AK spray overlay), placed before the app is installed so
# that its first start finds them. Only where it has none yet: on the home PC the
# live settings are newer than the repo's.
$cxDir = "$env:APPDATA\CrosshairX"
if (Test-Path "$cxDir\crosshairx-user-preferences.json") {
    Write-Host "`nCrosshairX already has settings, left alone (to take the repo's: delete $cxDir, run this again)" -ForegroundColor Green
} else {
    Write-Host "`nDownloading CrosshairX settings" -ForegroundColor Cyan
    $cxList = "$env:TEMP\crosshairx-files.txt"
    $cxOk = [bool](Fetch-File "crosshairx/files.txt" $cxList)
    if ($cxOk) {
        foreach ($f in Read-List $cxList) {
            $dest = Join-Path $cxDir $f
            New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
            if (-not (Fetch-File "crosshairx/$f" $dest)) {
                Remove-Item $dest -Force -ErrorAction SilentlyContinue
                $cxOk = $false
                break
            }
        }
    }
    if ($cxOk) { Write-Host "CrosshairX settings placed: install it from Steam" -ForegroundColor Green }
    else { Write-Host "CrosshairX settings failed on all mirrors: run this again later" -ForegroundColor Yellow }
}

# Faceplate's store page, skipped when it is already in Chrome.
$faceplate = "https://chromewebstore.google.com/detail/fjkapngckegjppadponpdjpcjheemedh"
if (Test-Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Extensions\fjkapngckegjppadponpdjpcjheemedh") {
    Write-Host "`nFaceplate already in Chrome" -ForegroundColor Green
} else {
    Write-Host "`nOpening Faceplate in Chrome Web Store: press 'Add to Chrome'" -ForegroundColor Cyan
    try { Start-Process chrome $faceplate -ErrorAction Stop } catch { Start-Process $faceplate }
}

# Optional. Steam keeps one list of Workshop maps per PC, whoever subscribed, and updates
# all of them: in a club that is gigabytes of other people's maps before your own. Without
# the list it downloads only the maps of the account that is signed in. Renamed, not
# deleted: the old name brings it back. Steam writes the list when it exits, so it has to
# be closed first.
$mapList = Join-Path $gameCfgDir "..\..\..\..\..\workshop\appworkshop_730.acf"
if (Test-Path $mapList) {
    Write-Host "`nOptional: stop Steam from updating other people's Workshop maps on this PC." -ForegroundColor Cyan
    Write-Host "Steam restarts (you may have to sign in again), then downloads only your own maps."
    if ((Read-Host "Press Enter to do it, type n to skip") -eq "") {
        $steamExe = "$steamPath\steam.exe"
        if (Get-Process cs2 -ErrorAction SilentlyContinue) {
            Write-Host "CS2 is running, nothing changed: close it, then run this again" -ForegroundColor Yellow
        } else {
            if ((Get-Process steam -ErrorAction SilentlyContinue) -and (Test-Path $steamExe)) { Start-Process $steamExe "-shutdown" }
            for ($i = 0; $i -lt 30 -and (Get-Process steam -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
            if (Get-Process steam -ErrorAction SilentlyContinue) {
                Write-Host "Steam is still running, nothing changed: exit it from its tray icon, then run this again" -ForegroundColor Yellow
            } else {
                Move-Item $mapList "$mapList.bak" -Force -ErrorAction SilentlyContinue
                if (Test-Path $mapList) { Write-Host "Could not rename $mapList, nothing changed" -ForegroundColor Yellow }
                else { Write-Host "Steam forgot the old maps. Let it download yours before you start CS2." -ForegroundColor Green }
                if (Test-Path $steamExe) { Start-Process $steamExe }
            }
        }
    }
}

Write-Host "`nDone! Launch CS2 — settings apply automatically." -ForegroundColor Green
Write-Host "If autoexec doesn't run, add '+exec autoexec' to CS2 launch options." -ForegroundColor Yellow
Write-Host "For practice mode, type 'practice' in console (F11 or 'practice_off' to leave)." -ForegroundColor Yellow
Write-Host "For video settings, set them manually in-game (see README)." -ForegroundColor Yellow

# ExitLag's installer, skipped when it is already there. Last, after "Done": it is the slowest
# download and nobody has to wait for it to play. go.erel3.me/exitlag always points at the
# latest installer the owner dropped, so a new ExitLag version needs no edit here.
$uninstall = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
             "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
             "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
if (Get-ItemProperty $uninstall -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "ExitLag*" }) {
    Write-Host "`nExitLag already installed" -ForegroundColor Green
} else {
    Write-Host "`nDownloading ExitLag..." -ForegroundColor Cyan
    $exitlag = "$env:TEMP\SetupExitLag.exe"
    # curl.exe, not Invoke-WebRequest: its progress bar makes a 60 MB download crawl in PowerShell 5.1
    curl.exe -fL --progress-bar "https://go.erel3.me/exitlag" -o $exitlag
    if ($LASTEXITCODE -eq 0) { Start-Process $exitlag }
    else { Write-Host "ExitLag download failed: open https://go.erel3.me/exitlag in the browser" -ForegroundColor Yellow }
}
