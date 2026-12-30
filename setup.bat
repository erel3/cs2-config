@echo off
chcp 65001 >nul 2>&1
:: Keep this file ASCII-only: after chcp 65001, cmd misreads lines holding multi-byte
:: characters (an em dash was enough) and runs fragments of words as commands.
:: CRLF line endings, also in git: with LF, cmd misses a label at some byte positions,
:: so any edit could turn a `call :name` into nothing.
title CS2 Config Installer

:: Multiple public GitHub mirrors - tried in order per file, first-reachable wins.
:: All are free auto-proxies of the public repo; no deploy step on our side.
:: GitHub itself goes first: it serves a push within 5 minutes, jsDelivr can
:: keep the previous version for 12 hours.
:: File list driven by cfg/erel3/manifest.txt; autoexec.cfg and listenserver.cfg are the repo's own.
:: Everything goes into <game>\cfg\erel3\ except those two and the map guides
:: (<game>\annotations\local\squad_*), so uninstall = delete these.
:: Adding a new cfg = 1 line in manifest, no script edits anywhere.
set "HOST1=https://raw.githubusercontent.com/erel3/cs2-config/main"
set "HOST2=https://cdn.jsdelivr.net/gh/erel3/cs2-config@main"
set "HOST3=https://cdn.statically.io/gh/erel3/cs2-config@main"
set "HOST4=https://rawcdn.githack.com/erel3/cs2-config/main"

:: Find Steam path via registry
set "STEAM="
for /f "tokens=2*" %%a in ('reg query "HKLM\SOFTWARE\Valve\Steam" /v InstallPath 2^>nul') do set "STEAM=%%b"

:: Fallback to common paths
if defined STEAM goto :found
for %%p in (
    "%ProgramFiles%\Steam"
    "%ProgramFiles(x86)%\Steam"
    "C:\Steam" "D:\Steam" "E:\Steam"
    "C:\Games\Steam" "D:\Games\Steam"
    "C:\SteamLibrary" "D:\SteamLibrary" "E:\SteamLibrary"
) do (
    if exist "%%~p\steamapps" (
        set "STEAM=%%~p"
        goto :found
    )
)

echo Steam not found. Enter Steam path:
set /p "STEAM="

:found
setlocal EnableDelayedExpansion
set "CFG="
:: First check main Steam install
if exist "%STEAM%\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg" (
    set "CFG=%STEAM%\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
)
:: libraryfolders.vdf lines read <tabs>"path"<tabs>"D:\\SteamLibrary": tokens=1* puts the quoted
:: path in the second variable whole (spaces included) and the tilde strips its quotes. Never put
:: a quote in delims:
:: cmd cannot parse that inside a ( ) block, and the whole block fails even when skipped.
if not defined CFG if exist "%STEAM%\steamapps\libraryfolders.vdf" (
    for /f "usebackq tokens=1*" %%K in (`findstr /c:"\"path\"" "%STEAM%\steamapps\libraryfolders.vdf"`) do (
        set "LIB=%%~L"
        set "LIB=!LIB:\\=\!"
        if exist "!LIB!\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg" (
            if not defined CFG set "CFG=!LIB!\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
        )
    )
)

if not defined CFG (
    echo.
    echo ERROR: CS2 not found in any Steam library.
    echo Steam path: %STEAM%
    echo Check Steam ^> Settings ^> Storage to see where CS2 is installed.
    pause
    exit /b 1
)
echo Found CS2: %CFG%

:: Download into a staging folder; the live erel3\ is replaced only once every
:: file arrived, so a blocked network never leaves the PC half-installed.
set "STAGE=%CFG%\erel3.new"
if exist "%STAGE%" rmdir /s /q "%STAGE%"
mkdir "%STAGE%"

:: Download manifest first - drives file list and autoexec
echo.
echo Fetching manifest...
set "DL_FAIL=0"
set "GOOD="
call :fetch "cfg/erel3/manifest.txt" "%STAGE%\manifest.txt"
if "%DL_FAIL%"=="1" (
    echo ERROR: cfg/erel3/manifest.txt unreachable on every mirror. Nothing changed.
    rmdir /s /q "%STAGE%"
    pause
    exit /b 1
)

echo.
echo Downloading configs

:: Download every listed file (eol=# skips comments, blanks auto-skip), plus the two
:: of the cfg\ root, which ride along in staging and move there after the swap
for /f "usebackq eol=#" %%a in ("%STAGE%\manifest.txt") do call :fetch "cfg/erel3/%%a" "%STAGE%\%%a"
for %%f in (autoexec.cfg listenserver.cfg) do call :fetch "cfg/%%f" "%STAGE%\%%f"
if "%DL_FAIL%"=="1" (
    echo.
    echo One or more downloads failed on ALL mirrors - every GitHub proxy blocked. Nothing changed.
    echo Try a mobile hotspot and re-run, or use Method 4 ^(zip + install.bat^) from the README.
    rmdir /s /q "%STAGE%"
    pause
    exit /b 1
)

:: Every install starts clean: the old erel3\ goes whole, so a cfg dropped from
:: the repo never lingers. Older versions installed straight into cfg\; those
:: copies go too, so a stale `exec practice` cannot pick them up. Fixed list
:: (every name the old layout ever shipped): it never grows.
if exist "%CFG%\erel3" rmdir /s /q "%CFG%\erel3"
ren "%STAGE%" erel3
for %%f in (base.cfg binds.cfg crosshair.cfg crosshair_laptop.cfg crosshair_circle.cfg crosshair_dynamic.cfg crosshair_old.cfg viewmodel.cfg mouse.cfg practice.cfg practice_off.cfg manifest.txt) do (
    if exist "%CFG%\%%f" del /q "%CFG%\%%f"
)
for %%f in (autoexec.cfg listenserver.cfg) do move /y "%CFG%\erel3\%%f" "%CFG%\%%f" >nul
echo Installed to %CFG%\erel3 + autoexec.cfg + listenserver.cfg
call :guides
call :crosshairx
call :faceplate
call :workshop

echo.
echo Done! Launch CS2 - settings apply automatically.
echo If autoexec doesn't run, add '+exec autoexec' to CS2 launch options.
echo For practice mode, type 'practice' in console (F11 or 'practice_off' to leave).
call :exitlag
pause
exit /b 0

:: Our map guides. The old ones go only once every new one arrived; without them the
:: configs still work, so a failure here is only said.
:guides
set "GUIDES=%CFG%\..\annotations\local"
set "GSTAGE=%TEMP%\squad-guides"
echo.
echo Downloading map guides
if exist "%GSTAGE%" rmdir /s /q "%GSTAGE%"
set "DL_FAIL=0"
call :fetch "annotations/files.txt" "%GSTAGE%\files.txt"
if "%DL_FAIL%"=="0" for /f "usebackq eol=#" %%a in ("%GSTAGE%\files.txt") do (
    if "!DL_FAIL!"=="0" call :fetch "annotations/local/%%a/%%a.txt" "%GSTAGE%\%%a.txt"
)
if not "%DL_FAIL%"=="0" (
    echo Map guides failed, the old ones are kept: run this again later
    exit /b 0
)
for /d %%d in ("%GUIDES%\squad_*") do rmdir /s /q "%%d"
for /f "usebackq eol=#" %%a in ("%GSTAGE%\files.txt") do (
    mkdir "%GUIDES%\%%a"
    move /y "%GSTAGE%\%%a.txt" "%GUIDES%\%%a\%%a.txt" >nul
)
exit /b 0

:: CrosshairX settings (the AK spray overlay), placed before the app is installed so
:: that its first start finds them. Only where it has none yet: on the home PC the
:: live settings are newer than the repo's.
:crosshairx
set "CXDIR=%APPDATA%\CrosshairX"
echo.
if exist "%CXDIR%\crosshairx-user-preferences.json" (
    echo CrosshairX already has settings, left alone. To take the repo's: delete "%CXDIR%", run this again
    exit /b 0
)
echo Downloading CrosshairX settings
set "DL_FAIL=0"
call :fetch "crosshairx/files.txt" "%TEMP%\crosshairx-files.txt"
if "%DL_FAIL%"=="0" for /f "usebackq eol=#" %%a in ("%TEMP%\crosshairx-files.txt") do (
    if "!DL_FAIL!"=="0" call :fetch "crosshairx/%%a" "%CXDIR%\%%a"
)
if "%DL_FAIL%"=="0" (echo CrosshairX settings placed: install it from Steam) else (echo CrosshairX settings failed: run this again later)
exit /b 0

:: Faceplate's store page, skipped when it is already in Chrome.
:faceplate
set "FACEPLATE=https://chromewebstore.google.com/detail/fjkapngckegjppadponpdjpcjheemedh"
echo.
if exist "%LOCALAPPDATA%\Google\Chrome\User Data\Default\Extensions\fjkapngckegjppadponpdjpcjheemedh" (
    echo Faceplate already in Chrome
    exit /b 0
)
echo Opening Faceplate in Chrome Web Store: press "Add to Chrome"
set "CHROME="
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe" >nul 2>&1 && set "CHROME=1"
reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe" >nul 2>&1 && set "CHROME=1"
if defined CHROME (start "" chrome "%FACEPLATE%") else (start "" "%FACEPLATE%")
exit /b 0

:: Optional. Steam keeps one list of Workshop maps per PC, whoever subscribed, and updates
:: all of them: in a club that is gigabytes of other people's maps before your own. Without
:: the list it downloads only the maps of the account that is signed in. Renamed, not
:: deleted: the old name brings it back. Steam writes the list when it exits, so it has to
:: be closed first.
:: ping is the pause: timeout refuses to run when stdin is redirected.
:workshop
set "MAPLIST=%CFG%\..\..\..\..\..\workshop\appworkshop_730.acf"
if not exist "%MAPLIST%" exit /b 0
echo.
echo Optional: stop Steam from updating other people's Workshop maps on this PC.
echo Steam restarts (you may have to sign in again), then downloads only your own maps.
set "ANSWER="
set /p "ANSWER=Press Enter to do it, type n to skip: "
echo.
if defined ANSWER exit /b 0
call :running cs2.exe && (
    echo CS2 is running, nothing changed: close it, then run this again
    exit /b 0
)
call :running steam.exe && if exist "%STEAM%\steam.exe" start "" "%STEAM%\steam.exe" -shutdown
for /l %%i in (1,1,30) do call :running steam.exe && ping -n 2 127.0.0.1 >nul
call :running steam.exe && (
    echo Steam is still running, nothing changed: exit it from its tray icon, then run this again
    exit /b 0
)
move /y "%MAPLIST%" "%MAPLIST%.bak" >nul 2>&1 && echo Steam forgot the old maps. Let it download yours before you start CS2. || echo Could not rename the list, nothing changed
if exist "%STEAM%\steam.exe" start "" "%STEAM%\steam.exe"
exit /b 0

:: ExitLag's installer, skipped when it is already there. Last, after "Done": it is the slowest
:: download and nobody has to wait for it to play. go.erel3.me/exitlag always points at the
:: latest installer the owner dropped, so a new ExitLag version needs no edit here.
:: Detection pipes through findstr instead of trusting reg's exit code.
:exitlag
set "HAVE="
for %%k in ("HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall" "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall" "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall") do (
    reg query %%k /s /f "ExitLag" /d 2>nul | findstr /i "ExitLag" >nul && set "HAVE=1"
)
echo.
if defined HAVE (
    echo ExitLag already installed
) else (
    echo Downloading ExitLag...
    curl -fL --progress-bar "https://go.erel3.me/exitlag" -o "%TEMP%\SetupExitLag.exe" && start "" "%TEMP%\SetupExitLag.exe" || echo ExitLag download failed: open https://go.erel3.me/exitlag in the browser
)
exit /b 0

:: call :running <image name>: errorlevel 0 when such a process runs
:running
tasklist /fi "imagename eq %~1" 2>nul | findstr /i /c:"%~1" >nul
exit /b %errorlevel%

:: call :fetch <path in the repo> <destination file>. First mirror that answers wins;
:: a file that failed on all of them is removed, never left half-written.
:: GOOD, the mirror that answered last, goes first for the next file, so a blocked
:: one costs its 15 seconds once, not once per file. --retry-max-time keeps curl
:: from repeating a timeout; quick errors are still retried.
:fetch
set "OK="
set "DEST=%~2"
set "DEST=%DEST:/=\%"
for %%h in (%GOOD% "%HOST1%" "%HOST2%" "%HOST3%" "%HOST4%") do (
    if not defined OK (
        curl -fL --max-time 15 --retry 2 --retry-max-time 15 --create-dirs "%%~h/%~1" -o "%DEST%" >nul 2>&1 && set "OK=%%~h"
    )
)
if defined OK (
    set GOOD="%OK%"
    echo   %~1 OK ^(%OK%^)
) else (
    echo   %~1 FAILED on all mirrors
    if exist "%DEST%" del /q "%DEST%"
    set "DL_FAIL=1"
)
exit /b 0
