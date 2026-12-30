# Runs the three Windows installers against a fake Steam install and checks
# what they leave behind. CI runs it on windows-latest (see validate.yml); it
# also runs on any Windows PC with pwsh, as admin (it writes the Steam
# registry key, which the installers read first).
#
# Mirrors are swapped for a local HTTP server over this checkout, so the files
# under test are this commit's, byte for byte (CI checks out with autocrlf off:
# club PCs download the LF files GitHub serves).
#
# Each case starts from a "previous install": the loose files older versions
# left in cfg/, a stale file inside erel3/, an old autoexec and one of Valve's
# own cfgs. Success must replace all of ours and keep Valve's; a failed
# download must leave every byte where it was. The online installers also run with
# a first mirror that accepts the connection and never answers, as a blocked one
# can: they must give up on it once, not once per file. Every installer also runs with
# CS2 in a second Steam library (path with spaces, found via libraryfolders.vdf),
# the lookup club PCs with a games drive go through.
#
# ExitLag and Faceplate are faked as already installed (an uninstall entry, an
# extension folder), so the extras must say so and start nothing: the download
# path would pull 60 MB and launch an installer on the runner.
#
# %APPDATA% points into the work folder, so CrosshairX's settings land there.
# Cases with CS2 in a second library also have CrosshairX set up already: its
# settings must survive. The others have none and must get the repo's.
#
# The last step, Steam's list of Workshop maps, runs against a fake Steam that closes on
# -shutdown: with CS2 in a second library the answer is Enter (list renamed, Steam started
# again), otherwise n (nothing changes).

$ErrorActionPreference = "Stop"
$repo  = Split-Path $PSScriptRoot -Parent
$work  = Join-Path ([IO.Path]::GetTempPath()) "cs2cfg-test"
$steam = Join-Path $work "steam"
$lib2  = Join-Path $work "Steam Library 2"
$game  = "steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
$cfg   = $null    # set per case by Reset-Game, as is the folder of map guides
$guides = $null
$cx    = Join-Path $work "appdata\CrosshairX"
$live  = "http://127.0.0.1:8765"
$dead  = "http://127.0.0.1:9"      # nothing listens: every download fails
$stall = "http://127.0.0.1:8766"   # accepts the connection, never answers
$fakeSteam = Join-Path $work "steam.exe"
$script:failures = 0

function Check($ok, $what) {
    if ($ok) { Write-Host "    ok    $what" }
    else     { Write-Host "    FAIL  $what" -ForegroundColor Red; $script:failures++ }
}

# A previous install, with CS2 in the main Steam folder or, with -Library, only
# in a second library that libraryfolders.vdf points to (backslashes doubled,
# as Steam writes them).
function Reset-Game([switch]$Library) {
    Get-Process steam -ErrorAction SilentlyContinue | Where-Object Path -like "*\cs2cfg-test\steam\steam.exe" | Stop-Process -Force -PassThru | Wait-Process
    Remove-Item $steam, $lib2, (Split-Path $cx) -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path "$steam\steamapps", (Split-Path $cx) | Out-Null
    if ($Library) {
        New-Item -ItemType Directory -Force -Path $cx | Out-Null
        Set-Content "$cx\crosshairx-user-preferences.json" "mine"
        $script:cfg = Join-Path $lib2 $game
        $paths = ($steam, $lib2 | ForEach-Object { "`t`t`"path`"`t`t`"$($_ -replace '\\', '\\')`"" }) -join "`n"
        Set-Content "$steam\steamapps\libraryfolders.vdf" "`"libraryfolders`"`n{`n$paths`n}"
    } else {
        $script:cfg = Join-Path $steam $game
    }
    $script:guides = Join-Path (Split-Path $cfg) "annotations\local"
    New-Item -ItemType Directory -Force -Path "$cfg\erel3", "$guides\squad_old", "$guides\mine" | Out-Null
    Set-Content "$guides\squad_old\squad_old.txt" "old"
    Set-Content "$guides\mine\mine.txt" "mine"
    foreach ($f in "base.cfg", "crosshair_laptop.cfg", "practice.cfg", "manifest.txt", "gamemode_competitive.cfg") {
        Set-Content "$cfg\$f" "old"
    }
    Set-Content "$cfg\erel3\removed.cfg" "old"
    Set-Content "$cfg\autoexec.cfg" "old"
    Set-Content "$cfg\listenserver.cfg" "old"
    $script:mapList = [IO.Path]::GetFullPath("$cfg\..\..\..\..\..\workshop\appworkshop_730.acf")
    New-Item -ItemType Directory -Force -Path (Split-Path $mapList) | Out-Null
    Set-Content $mapList "everybody's maps"
    Copy-Item $fakeSteam "$steam\steam.exe"
    $script:steamId = (Start-Process "$steam\steam.exe" -PassThru).Id
}

function Same($installed, $original) {
    (Test-Path $installed) -and (Get-FileHash $installed).Hash -eq (Get-FileHash $original).Hash
}

function Assert-Installed {
    $files = Get-Content "$repo\cfg\erel3\manifest.txt" | Where-Object { $_.Trim() -and -not $_.StartsWith("#") }
    foreach ($f in @($files) + "manifest.txt") {
        Check (Same "$cfg\erel3\$f" "$repo\cfg\erel3\$f") "erel3\$f matches the repo"
    }
    foreach ($f in "autoexec.cfg", "listenserver.cfg") {
        Check (Same "$cfg\$f" "$repo\cfg\$f") "$f matches the repo"
        Check (-not (Test-Path "$cfg\erel3\$f")) "$f not left in erel3"
    }
    Check (-not (Test-Path "$cfg\erel3\removed.cfg")) "stale erel3\removed.cfg is gone"
    foreach ($f in "base.cfg", "crosshair_laptop.cfg", "practice.cfg", "manifest.txt") {
        Check (-not (Test-Path "$cfg\$f")) "old loose $f is gone"
    }
    Check (Test-Path "$cfg\gamemode_competitive.cfg") "Valve's gamemode_competitive.cfg is kept"
    Check (-not (Test-Path "$cfg\erel3.new")) "no staging folder left"
}

function Assert-Guides([switch]$Missing) {
    Check ((Get-Content "$guides\mine\mine.txt") -eq "mine") "the player's own guide is kept"
    if ($Missing) {
        Check (Test-Path "$guides\squad_old\squad_old.txt") "old map guide kept"
        Check (@(Get-ChildItem $guides).Count -eq 2) "no new one half placed"
        return
    }
    foreach ($g in Get-Content "$repo\annotations\files.txt" | Where-Object { $_.Trim() -and -not $_.StartsWith("#") }) {
        Check (Same "$guides\$g\$g.txt" "$repo\annotations\local\$g\$g.txt") "map guide $g matches the repo"
    }
    Check (-not (Test-Path "$guides\squad_old")) "a guide dropped from the repo is gone"
}

function Assert-CrosshairX([switch]$HadSettings) {
    if ($HadSettings) {
        Check ((Get-Content "$cx\crosshairx-user-preferences.json") -eq "mine") "CrosshairX: existing settings kept"
        Check (-not (Test-Path "$cx\crosshair-store")) "CrosshairX: nothing added next to them"
        return
    }
    $files = @(Get-Content "$repo\crosshairx\files.txt" | Where-Object { $_.Trim() -and -not $_.StartsWith("#") })
    foreach ($f in $files) { Check (Same "$cx\$f" "$repo\crosshairx\$f") "CrosshairX: $f matches the repo" }
    Check (@(Get-ChildItem $cx -Recurse -File).Count -eq $files.Count) "CrosshairX: no other file placed"
}

function Assert-MapList([switch]$Renamed) {
    $running = @(Get-Process steam -ErrorAction SilentlyContinue | Where-Object Path -like "*\cs2cfg-test\steam\steam.exe")
    if ($Renamed) {
        Check (-not (Test-Path $mapList)) "Workshop list: gone"
        Check ((Get-Content "$mapList.bak") -eq "everybody's maps") "Workshop list: kept as .bak"
        Check ($running.Count -eq 1 -and $running[0].Id -ne $steamId) "Steam was closed and started again"
        return
    }
    Check ((Get-Content $mapList) -eq "everybody's maps") "Workshop list: unchanged"
    Check ($running.Count -eq 1 -and $running[0].Id -eq $steamId) "Steam was left running"
}

function Assert-Untouched {
    Check ((Get-Content "$cfg\autoexec.cfg") -eq "old") "autoexec.cfg unchanged"
    Check (Test-Path "$cfg\erel3\removed.cfg") "old erel3\ unchanged"
    Check (Test-Path "$cfg\base.cfg") "old loose base.cfg unchanged"
    Check ((Get-Content "$cfg\listenserver.cfg") -eq "old") "listenserver.cfg unchanged"
    Check (Test-Path "$guides\squad_old\squad_old.txt") "old map guide unchanged"
    Check (-not (Test-Path "$cfg\erel3.new")) "no staging folder left"
    Check (-not (Test-Path $cx)) "CrosshairX: nothing placed"
}

# Copy of an online installer with every mirror replaced by $url, the first one by $first;
# with -NoGuides it asks for map guides no mirror has.
function Patched($name, $url, $first = $url, [switch]$NoGuides) {
    $src = Get-Content -Raw "$repo\$name"
    if ($name -eq "setup.ps1") { $src = $src -replace '(?s)\$hosts = @\(.*?\)', "`$hosts = @(`"$first`", `"$url`")" }
    else                       { $src = $src -replace '(set "HOST\d=)[^"]+', "`${1}$url" -replace '(set "HOST1=)[^"]+', "`${1}$first" }
    Check ($src -notmatch 'cs2-config(@|/)main"') "${name}: every mirror replaced"
    if ($NoGuides) { $src = $src.Replace("annotations/local/", "annotations/none/") }
    $out = Join-Path $work $name
    Set-Content -Path $out -Value $src -NoNewline -Encoding utf8NoBOM
    $out
}

# setup.ps1 the way the README runs it: text piped into iex under Windows PowerShell 5.1.
function Run-Ps1($path) { Run "powershell.exe" "-NoProfile -ExecutionPolicy Bypass -Command `"Get-Content -Raw -Encoding UTF8 '$path' | Invoke-Expression`"" }
# The answer comes through a pipe: after chcp 65001 `set /p` reads nothing from a redirected file.
function Run-Bat($path) { Run "cmd.exe" "/c `"type `"$work\answer.txt`" | `"$path`"`"" }
# Prints what the installer printed and returns it, for the extras checks. stdin is the answer
# to the last step; every `pause` after it returns at once. Output goes through a file: the
# Steam an installer starts would hold a pipe open.
function Run($exe, $arguments) {
    $p = Start-Process $exe $arguments -PassThru -NoNewWindow -RedirectStandardInput "$work\answer.txt" -RedirectStandardOutput "$work\out.txt" -RedirectStandardError "$work\err.txt"
    $p.WaitForExit()
    $out = Get-Content "$work\out.txt", "$work\err.txt" | Out-String
    Write-Host $out
    $out
}

Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $work | Out-Null
# Windows PowerShell builds it: pwsh cannot make an .exe
powershell.exe -NoProfile -Command "Add-Type -OutputType WindowsApplication -OutputAssembly '$fakeSteam' -TypeDefinition 'using System.Diagnostics; class P { static void Main(string[] a) { var me = Process.GetCurrentProcess(); if (a.Length == 0) System.Threading.Thread.Sleep(180000); else foreach (var p in Process.GetProcessesByName(me.ProcessName)) if (p.Id != me.Id) p.Kill(); } }'"
New-Item -Path "HKLM:\SOFTWARE\Valve\Steam" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\Valve\Steam" -Name InstallPath -Value $steam
$fakeExitLag = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ExitLag-ci"
New-Item -Path $fakeExitLag -Force | Out-Null
Set-ItemProperty -Path $fakeExitLag -Name DisplayName -Value "ExitLag"
New-Item -ItemType Directory -Force -Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Extensions\fjkapngckegjppadponpdjpcjheemedh" | Out-Null

$realAppData = $env:APPDATA
$env:APPDATA = Split-Path $cx
$blocked = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 8766)
$blocked.Start()
$server = Start-Process python -ArgumentList "-m", "http.server", "8765", "--bind", "127.0.0.1", "--directory", $repo -PassThru -WindowStyle Hidden
try {
    for ($i = 0; $i -lt 50; $i++) {
        try { Invoke-WebRequest "$live/cfg/autoexec.cfg" -UseBasicParsing | Out-Null; break } catch { Start-Sleep -Milliseconds 200 }
    }

    $runs = @{
        "setup.ps1 online"         = { Run-Ps1 (Patched "setup.ps1" $live) }
        "setup.ps1 mirrors down"   = { Run-Ps1 (Patched "setup.ps1" $dead) }
        "setup.ps1 first mirror stalls" = { Run-Ps1 (Patched "setup.ps1" $live $stall) }
        "setup.ps1 guide missing"  = { Run-Ps1 (Patched "setup.ps1" $live -NoGuides) }
        "setup.bat guide missing"  = { Run-Bat (Patched "setup.bat" $live -NoGuides) }
        "setup.bat online"         = { Run-Bat (Patched "setup.bat" $live) }
        "setup.bat mirrors down"   = { Run-Bat (Patched "setup.bat" $dead) }
        "setup.bat first mirror stalls" = { Run-Bat (Patched "setup.bat" $live $stall) }
        "install.bat from the zip" = { Run-Bat "$repo\install.bat" }
    }
    $cases = @(
        @{ Run = "setup.ps1 online";         Library = $false; Expect = "installed" },
        @{ Run = "setup.ps1 online";         Library = $true;  Expect = "installed" },
        @{ Run = "setup.ps1 mirrors down";   Library = $false; Expect = "untouched" },
        @{ Run = "setup.ps1 first mirror stalls"; Library = $false; Expect = "installed" },
        @{ Run = "setup.ps1 guide missing";  Library = $false; Expect = "installed" },
        @{ Run = "setup.bat guide missing";  Library = $false; Expect = "installed" },
        @{ Run = "setup.bat online";         Library = $false; Expect = "installed" },
        @{ Run = "setup.bat online";         Library = $true;  Expect = "installed" },
        @{ Run = "setup.bat mirrors down";   Library = $false; Expect = "untouched" },
        @{ Run = "setup.bat first mirror stalls"; Library = $false; Expect = "installed" },
        @{ Run = "install.bat from the zip"; Library = $false; Expect = "installed" },
        @{ Run = "install.bat from the zip"; Library = $true;  Expect = "installed" }
    )
    foreach ($c in $cases) {
        Write-Host "`n=== $($c.Run)$(if ($c.Library) { ', CS2 in a second library' })" -ForegroundColor Cyan
        Reset-Game -Library:$c.Library
        Set-Content "$work\answer.txt" $(if ($c.Library) { "" } else { "n" })
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $out = & $runs[$c.Run]
        Write-Host "  checks:"
        if ($c.Run -like "*stalls") {
            $s = [int]$clock.Elapsed.TotalSeconds
            Check ($s -ge 14 -and $s -lt 30) "waited for the stalled mirror once ($s s)"
        }
        if ($c.Expect -eq "installed") {
            Assert-Installed
            Assert-Guides -Missing:($c.Run -like "*guide missing")
            Assert-CrosshairX -HadSettings:$c.Library
            Check ($out -match "ExitLag already installed") "extras: installed ExitLag is skipped"
            Check ($out -match "Faceplate already in Chrome") "extras: installed Faceplate is skipped"
            Check ($out -match "(?s)Faceplate already.*Optional: stop Steam.*Done.*ExitLag already") "order: Faceplate, maps, done, ExitLag last"
        } else { Assert-Untouched }
        Assert-MapList -Renamed:$c.Library
    }
} finally {
    $env:APPDATA = $realAppData
    $blocked.Stop()
    Get-Process steam -ErrorAction SilentlyContinue | Where-Object Path -like "*\cs2cfg-test\steam\steam.exe" | Stop-Process -Force
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}

if ($script:failures) { Write-Host "`n$($script:failures) check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host "`nAll installer checks passed" -ForegroundColor Green
