@echo off
chcp 65001 >nul 2>&1
:: Keep this file ASCII-only: after chcp 65001, cmd misreads lines holding multi-byte
:: characters (an em dash was enough) and runs fragments of words as commands.
:: CRLF line endings, also in git: with LF, cmd misses a label at some byte positions,
:: so any edit could turn a `call :name` into nothing.
title CS2 Config Installer (offline)

:: This script installs configs from the same folder it's in.
:: Download the ZIP, extract, double-click install.bat.
:: File list driven by cfg\erel3\manifest.txt; autoexec.cfg and listenserver.cfg are the repo's own.
:: Everything goes into <game>\cfg\erel3\ except those two and the map guides
:: (<game>\annotations\local\squad_*), so uninstall = delete these.
:: Adding a new cfg = 1 line in manifest, no script edits anywhere.

set "HERE=%~dp0"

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

set "SRC=%HERE%cfg\erel3"
if not exist "%SRC%\manifest.txt" (
    echo.
    echo ERROR: %SRC%\manifest.txt missing. Re-extract the zip.
    pause
    exit /b 1
)

echo.
echo Copying configs to %CFG%\erel3

:: Every install starts clean: the old erel3\ goes whole, so a cfg dropped from
:: the repo never lingers. Older versions installed straight into cfg\ - those
:: copies go too, so a stale `exec practice` cannot pick them up. Fixed list
:: (every name the old layout ever shipped): it never grows.
if exist "%CFG%\erel3" rmdir /s /q "%CFG%\erel3"
mkdir "%CFG%\erel3"
for %%f in (base.cfg binds.cfg crosshair.cfg crosshair_laptop.cfg crosshair_circle.cfg crosshair_dynamic.cfg crosshair_old.cfg viewmodel.cfg mouse.cfg practice.cfg practice_off.cfg manifest.txt) do (
    if exist "%CFG%\%%f" del /q "%CFG%\%%f"
)

:: Copy manifest itself + all listed cfgs (eol=# skips comments)
copy /y "%SRC%\manifest.txt" "%CFG%\erel3\manifest.txt" >nul
for /f "usebackq eol=#" %%a in ("%SRC%\manifest.txt") do (
    if exist "%SRC%\%%a" (
        copy /y "%SRC%\%%a" "%CFG%\erel3\%%a" >nul
        echo   %%a OK
    ) else (
        echo   %%a MISSING in %SRC%
    )
)

for %%f in (autoexec.cfg listenserver.cfg) do (
    copy /y "%HERE%cfg\%%f" "%CFG%\%%f" >nul
    echo   %%f OK
)

:: Our map guides
for /d %%d in ("%CFG%\..\annotations\local\squad_*") do rmdir /s /q "%%d"
xcopy "%HERE%annotations\local" "%CFG%\..\annotations\local" /e /i /q /y >nul && echo   map guides OK || echo   map guides NOT copied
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
xcopy "%HERE%crosshairx" "%CXDIR%" /e /i /q /y >nul && echo CrosshairX settings placed: install it from Steam || echo CrosshairX settings NOT copied
if exist "%CXDIR%\files.txt" del /q "%CXDIR%\files.txt"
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
