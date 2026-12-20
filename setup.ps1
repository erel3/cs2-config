# CS2 Config Installer
# Run: irm https://raw.githubusercontent.com/erel3/cs2-config/main/setup.ps1 | iex
#
# Tries multiple public GitHub mirrors in order — the first one the network
# allows wins. All are free auto-proxies of the same public repo; no deploy
# step on our side. GitHub itself goes first: it serves a push within 5 minutes,
# jsDelivr can keep the previous version for 12 hours.
# File list driven by cfg/erel3/manifest.txt; autoexec.cfg is the repo's own.
# Everything goes into <game>/cfg/erel3/ except autoexec.cfg, so uninstall =
# delete that folder + autoexec.cfg.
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

# Manifest = one filename per line (skip blanks and #-comments). autoexec.cfg
# rides along in the staging folder and moves to the cfg/ root after the swap.
$files = @(Get-Content $manifestPath | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") })
$downloads = @($files | ForEach-Object { "erel3/$_" }) + "autoexec.cfg"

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
Move-Item -Path "$ourDir\autoexec.cfg" -Destination "$gameCfgDir\autoexec.cfg" -Force
Write-Host "Installed to $ourDir + autoexec.cfg" -ForegroundColor Green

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
        foreach ($f in Get-Content $cxList | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") }) {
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

# Club PC extras: ExitLag's installer and Faceplate's store page, each skipped
# when it is already there. go.erel3.me/exitlag always points at the latest
# installer the owner dropped, so a new ExitLag version needs no edit here.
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
$faceplate = "https://chromewebstore.google.com/detail/fjkapngckegjppadponpdjpcjheemedh"
if (Test-Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Extensions\fjkapngckegjppadponpdjpcjheemedh") {
    Write-Host "Faceplate already in Chrome" -ForegroundColor Green
} else {
    Write-Host "Opening Faceplate in Chrome Web Store: press 'Add to Chrome'" -ForegroundColor Cyan
    try { Start-Process chrome $faceplate -ErrorAction Stop } catch { Start-Process $faceplate }
}
Write-Host "`nDone! Launch CS2 — settings apply automatically." -ForegroundColor Green
Write-Host "If autoexec doesn't run, add '+exec autoexec' to CS2 launch options." -ForegroundColor Yellow
Write-Host "For practice mode, type 'practice' in console ('practice_off' to leave)." -ForegroundColor Yellow
Write-Host "For video settings, set them manually in-game (see README)." -ForegroundColor Yellow
