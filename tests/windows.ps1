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
# download must leave every byte where it was.

$ErrorActionPreference = "Stop"
$repo  = Split-Path $PSScriptRoot -Parent
$work  = Join-Path ([IO.Path]::GetTempPath()) "cs2cfg-test"
$steam = Join-Path $work "steam"
$cfg   = Join-Path $steam "steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
$live  = "http://127.0.0.1:8765"
$dead  = "http://127.0.0.1:9"      # nothing listens: every download fails
$script:failures = 0

function Check($ok, $what) {
    if ($ok) { Write-Host "    ok    $what" }
    else     { Write-Host "    FAIL  $what" -ForegroundColor Red; $script:failures++ }
}

function Reset-Game {
    Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path "$cfg\erel3" | Out-Null
    foreach ($f in "base.cfg", "crosshair_laptop.cfg", "practice.cfg", "manifest.txt", "gamemode_competitive.cfg") {
        Set-Content "$cfg\$f" "old"
    }
    Set-Content "$cfg\erel3\removed.cfg" "old"
    Set-Content "$cfg\autoexec.cfg" "old"
}

function Assert-Installed {
    $files = Get-Content "$repo\cfg\erel3\manifest.txt" | Where-Object { $_.Trim() -and -not $_.StartsWith("#") }
    foreach ($f in @($files) + "manifest.txt") {
        Check ((Get-FileHash "$cfg\erel3\$f").Hash -eq (Get-FileHash "$repo\cfg\erel3\$f").Hash) "erel3\$f matches the repo"
    }
    Check ((Get-FileHash "$cfg\autoexec.cfg").Hash -eq (Get-FileHash "$repo\cfg\autoexec.cfg").Hash) "autoexec.cfg matches the repo"
    Check (-not (Test-Path "$cfg\erel3\removed.cfg")) "stale erel3\removed.cfg is gone"
    foreach ($f in "base.cfg", "crosshair_laptop.cfg", "practice.cfg", "manifest.txt") {
        Check (-not (Test-Path "$cfg\$f")) "old loose $f is gone"
    }
    Check (Test-Path "$cfg\gamemode_competitive.cfg") "Valve's gamemode_competitive.cfg is kept"
    Check (-not (Test-Path "$cfg\erel3.new")) "no staging folder left"
}

function Assert-Untouched {
    Check ((Get-Content "$cfg\autoexec.cfg") -eq "old") "autoexec.cfg unchanged"
    Check (Test-Path "$cfg\erel3\removed.cfg") "old erel3\ unchanged"
    Check (Test-Path "$cfg\base.cfg") "old loose base.cfg unchanged"
    Check (-not (Test-Path "$cfg\erel3.new")) "no staging folder left"
}

# Copy of an online installer with every mirror replaced by $url.
function Patched($name, $url) {
    $src = Get-Content -Raw "$repo\$name"
    if ($name -eq "setup.ps1") { $src = $src -replace '(?s)\$hosts = @\(.*?\)', "`$hosts = @(`"$url`")" }
    else                       { $src = $src -replace '(set "HOST\d=)[^"]+', "`${1}$url" }
    Check ($src -notmatch 'cs2-config(@|/)main"') "${name}: every mirror replaced"
    $out = Join-Path $work $name
    Set-Content -Path $out -Value $src -NoNewline -Encoding utf8NoBOM
    $out
}

# setup.ps1 the way the README runs it: text piped into iex under Windows PowerShell 5.1.
function Run-Ps1($path) {
    powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Get-Content -Raw -Encoding UTF8 '$path' | Invoke-Expression" | Out-Host
}
# stdin from NUL so every `pause` returns at once.
function Run-Bat($path) { cmd.exe /c "`"$path`" < NUL" | Out-Host }

Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "$steam\steamapps" | Out-Null
New-Item -Path "HKLM:\SOFTWARE\Valve\Steam" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\Valve\Steam" -Name InstallPath -Value $steam

$server = Start-Process python -ArgumentList "-m", "http.server", "8765", "--bind", "127.0.0.1", "--directory", $repo -PassThru -WindowStyle Hidden
try {
    for ($i = 0; $i -lt 50; $i++) {
        try { Invoke-WebRequest "$live/cfg/autoexec.cfg" -UseBasicParsing | Out-Null; break } catch { Start-Sleep -Milliseconds 200 }
    }

    $cases = @(
        @{ Name = "setup.ps1 online";        Run = { Run-Ps1 (Patched "setup.ps1" $live) }; Expect = "installed" },
        @{ Name = "setup.ps1 mirrors down";  Run = { Run-Ps1 (Patched "setup.ps1" $dead) }; Expect = "untouched" },
        @{ Name = "setup.bat online";        Run = { Run-Bat (Patched "setup.bat" $live) }; Expect = "installed" },
        @{ Name = "setup.bat mirrors down";  Run = { Run-Bat (Patched "setup.bat" $dead) }; Expect = "untouched" },
        @{ Name = "install.bat from the zip"; Run = { Run-Bat "$repo\install.bat" };         Expect = "installed" }
    )
    foreach ($c in $cases) {
        Write-Host "`n=== $($c.Name)" -ForegroundColor Cyan
        Reset-Game
        & $c.Run
        Write-Host "  checks:"
        if ($c.Expect -eq "installed") { Assert-Installed } else { Assert-Untouched }
    }
} finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}

if ($script:failures) { Write-Host "`n$($script:failures) check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host "`nAll installer checks passed" -ForegroundColor Green
