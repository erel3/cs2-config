@echo off
chcp 65001 >nul 2>&1
:: Keep this file ASCII-only: after chcp 65001, cmd misreads lines holding multi-byte
:: characters (an em dash was enough) and runs fragments of words as commands.
title CS2 Config Installer (offline)

:: This script installs configs from the same folder it's in.
:: Download the ZIP, extract, double-click install.bat.
:: File list driven by cfg\erel3\manifest.txt; autoexec.cfg is the repo's own.
:: Everything goes into <game>\cfg\erel3\ except autoexec.cfg, so uninstall =
:: delete that folder + autoexec.cfg.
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

copy /y "%HERE%cfg\autoexec.cfg" "%CFG%\autoexec.cfg" >nul
echo   autoexec.cfg OK

echo.
echo Done! Launch CS2 - settings apply automatically.
echo If autoexec doesn't run, add '+exec autoexec' to CS2 launch options.
echo For practice mode, type 'practice' in console ('practice_off' to leave).
pause
