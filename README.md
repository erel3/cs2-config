# CS2 Config

Portable CS2 configuration for quick setup at computer clubs.

## Club PC Extras

The Windows installers (Methods 1, 2 and 4) finish by setting these up, in this order, each skipped when it is already there:

- **CrosshairX settings** (AK spray overlay, `Shift+Alt+Z` toggles it): placed in `%APPDATA%\CrosshairX` before the app is there. Then install CrosshairX from Steam; its first start finds them. A PC where CrosshairX already has settings is left alone: delete that folder and run the installer again to take the repo's.
- **Faceplate** (FACEIT stats in the match room, auto-accept): opens its [Chrome Web Store](https://chromewebstore.google.com/detail/fjkapngckegjppadponpdjpcjheemedh) page (unlisted) in Chrome; press "Add to Chrome".
- **Other people's Workshop maps** (optional: Enter does it, `n` skips it). Steam keeps one list of Workshop maps per PC, whoever subscribed, and updates all of them, which can be gigabytes in a club before your own maps arrive. The installer closes Steam, renames `steamapps/workshop/appworkshop_730.acf` to `.bak` and starts Steam again; you may have to sign in. Steam then downloads only your own maps: let it finish before you start CS2. To undo, exit Steam and give the file its old name back.
- **ExitLag**: downloads [go.erel3.me/exitlag](https://go.erel3.me/exitlag) and starts the installer. The link always points at the latest drop, so a new ExitLag version needs no change here. Last, after "Done!": it is the slowest download, and you can play without waiting for it.

The links above are the fallback when an installer cannot run.

**Steam Cloud for CrosshairX** should be off (its Properties → General): with it on, Steam finds its own copy next to the installed one and asks which to keep.

**After changing the crosshair at home**, copy `crosshair-store/` from the home `%APPDATA%\CrosshairX` into `crosshairx/`, update `crosshairx/files.txt` if a file name changed, and refresh the settings file, keeping only the keys it already has (the rest holds an install id and paths):

```sh
cd crosshairx && f=crosshairx-user-preferences.json
jq --tab --slurpfile old $f 'with_entries(select(.key as $k | $old[0] | has($k)))' <home copy of $f> > new.json && mv new.json $f
```

**Mouse software** (G HUB for the club's Logitech): 3200 DPI, 8000 Hz polling.

## Quick Setup (Windows — pick whichever works)

Try methods top to bottom. If one fails, move to the next.

### Method 1: PowerShell (fastest)

Short link, easy to type by hand (`https://` is required; it leads to the primary URL below):

```powershell
irm https://go.erel3.me/cs2 | iex
```

If it fails, paste these into PowerShell. Try the primary URL first; if the network blocks it, fall through the list:

```powershell
# Primary — GitHub itself (newest version; may be blocked in KZ and similar regions)
irm https://raw.githubusercontent.com/erel3/cs2-config/main/setup.ps1 | iex

# Fallback 1 — jsDelivr CDN (usually unblocked; can be up to 12 hours behind)
irm https://cdn.jsdelivr.net/gh/erel3/cs2-config@main/setup.ps1 | iex

# Fallback 2 — statically.io (different CDN infra)
irm https://cdn.statically.io/gh/erel3/cs2-config@main/setup.ps1 | iex

# Fallback 3 — githack (another raw-file proxy)
irm https://rawcdn.githack.com/erel3/cs2-config/main/setup.ps1 | iex
```

Pipes the script into memory — no `.ps1` file on disk, so ExecutionPolicy doesn't apply.

**Why multiple hosts?** jsDelivr and statically.io are *public CDNs that auto-mirror any open-source GitHub repo* — nothing is deployed or pushed to them. The moment a file exists in a public GitHub repo, it's reachable at `cdn.jsdelivr.net/gh/<user>/<repo>@<branch>/<path>` (syntax: `@main`, `@<tag>`, or `@<commit-sha>`). The price is age: GitHub serves a push within 5 minutes, jsDelivr can keep the previous version for 12 hours, and clearing its cache by hand did not help (it fetched the old version again, then throttled the requests). So GitHub goes first everywhere, and the installers move on to the next host when one does not answer within 15 seconds. Statically.io works the same way on a different CDN backbone (Cloudflare), and `rawcdn.githack.com` proxies raw GitHub URLs directly. All three are free, unmetered, no signup. Each lives on different IP ranges / DNS infra, so regional filters (like some KZ PC clubs blocking `raw.githubusercontent.com`) rarely catch all of them at once. No GitHub Pages, no release pipeline — push to `main`, URLs update automatically.

### Method 2: cmd.exe + batch file

If PowerShell is blocked entirely, paste into **cmd.exe**:
```cmd
curl -fL --retry 2 https://raw.githubusercontent.com/erel3/cs2-config/main/setup.bat -o %TEMP%\cs2.bat && %TEMP%\cs2.bat
```
If GitHub is blocked:
```cmd
curl -fL --retry 2 https://cdn.statically.io/gh/erel3/cs2-config@main/setup.bat -o %TEMP%\cs2.bat && %TEMP%\cs2.bat
```
Uses only `curl.exe` (built into Windows 10+) + batch. No PowerShell needed. The fallback is statically.io because jsDelivr refuses `.bat` (it strips Windows executable extensions as a safety measure); the downloaded `.bat` itself then fetches all configs from the first host that answers. The script pauses on error so you can read the message if something fails.

### Method 3: cmd.exe one-liner (no prompts, installs everything)

Absolute fallback, through jsDelivr, for when GitHub is blocked too — clears old files, downloads all configs and the repo's `autoexec.cfg` (all modules). Paste line by line:
```cmd
set "C=%ProgramFiles(x86)%\Steam\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
for %f in (base.cfg binds.cfg crosshair.cfg crosshair_laptop.cfg crosshair_circle.cfg crosshair_dynamic.cfg crosshair_old.cfg viewmodel.cfg mouse.cfg practice.cfg practice_off.cfg manifest.txt) do del /q "%C%\%f" 2>nul
rmdir /s /q "%C%\erel3" 2>nul & mkdir "%C%\erel3"
for %f in (base.cfg binds.cfg crosshair.cfg viewmodel.cfg mouse.cfg practice.cfg practice_off.cfg practice_keys_off.cfg fresh.cfg) do curl -fL --retry 2 https://cdn.jsdelivr.net/gh/erel3/cs2-config@main/cfg/erel3/%f -o "%C%\erel3\%f"
for %f in (autoexec.cfg listenserver.cfg) do curl -fL --retry 2 https://cdn.jsdelivr.net/gh/erel3/cs2-config@main/cfg/%f -o "%C%\%f"
for %f in (squad_dust2) do curl -fL --retry 2 --create-dirs https://cdn.jsdelivr.net/gh/erel3/cs2-config@main/annotations/local/%f/%f.txt -o "%C%\..\annotations\local\%f\%f.txt"
```
> **Note:** If Steam is not in `Program Files (x86)`, replace the path in the first line. Check Steam → Settings → Storage for the actual path.

### Method 4: Download ZIP + auto-install

1. Download [github.com/erel3/cs2-config](https://github.com/erel3/cs2-config) → Code → Download ZIP
2. Extract anywhere
3. Double-click `install.bat` — finds Steam automatically, copies files

No internet needed after download. No PowerShell, no curl.

### Method 5: Fully manual

1. Download ZIP (same as above)
2. Copy **everything inside `cfg/`** into `...\Counter-Strike Global Offensive\game\csgo\cfg\` — `autoexec.cfg`, `listenserver.cfg` plus the `erel3` folder (delete any old `erel3` folder first) — and the folder `annotations/` into `...\game\csgo\`
3. If autoexec doesn't run, add `+exec autoexec` to CS2 launch options

### macOS (CrossOver)

```bash
bash <(curl -fsL --retry 2 https://raw.githubusercontent.com/erel3/cs2-config/main/setup-mac.sh)
# if GitHub is blocked
bash <(curl -fsL --retry 2 https://cdn.jsdelivr.net/gh/erel3/cs2-config@main/setup-mac.sh)
```

Every method installs everything: the repo's `cfg/autoexec.cfg` decides what runs at game start. To skip a module, delete its `exec` line there.

## Where Files Go

Only `autoexec.cfg` and `listenserver.cfg` sit in the game's `cfg/` folder, where the game itself runs them: the first at its start, the second at the start of every map you host yourself. Every other file lives in `cfg/erel3/` and is loaded with `exec erel3/<name>`. Our map guides go into `annotations/local/squad_<map>/`, beside `cfg/`. The repo has the same layout.

- **Reinstall = clean install.** The scripts download into `erel3.new`, then replace `erel3/` whole, delete the loose files older versions put straight into `cfg/`, and rewrite `autoexec.cfg` and `listenserver.cfg`. Map guides named `squad_*` are replaced too, any other guide is left alone. A config dropped from the repo disappears from the PC on the next run. If any download fails on every mirror, nothing on the PC is touched.
- **Uninstall:** delete `cfg/erel3/`, `cfg/autoexec.cfg`, `cfg/listenserver.cfg` and `annotations/local/squad_*`. Nothing else is ours.

## What's Changed

### Base

**Keybinds reset** — `base.cfg` starts with `unbindall` and then restores all **pure CS2 defaults** (from `user_keys_default.vcfg`). This wipes any leftover binds from previous users/sessions. Customizations live only in `binds.cfg`.

**Audio** — Crisp EQ, all music disabled in every game mode (except 10-sec bomb warning at ~35% — cvar is `0.1225` because the in-game slider uses a square-root scale), lower audio latency, MVP music muted when players alive.

**Team info** — teammate data always visible through walls (`cl_teamid_overhead_mode 3`): pips + names + health + equipment.

**Radar** — zoomed out (0.25), no rotation, not centered. `TAB` toggles between overview and zoomed+rotating mode.

**Visibility** — no first-person bullet tracers, teammate loadouts visible through walls, right-hand viewmodel.

**Performance** — FPS cap 400 (200 in menus), low latency mode, instant alt-tab return, no glass/vent debris, facial animations off.

**HUD/Game** — teammate colors, no tutorial hints, no silencer detach, instant grenade lineup reticle, no damage prediction effects, **FPS-only telemetry** (ping/network indicators disabled), hide enemy name under crosshair.

### Keybinds (`binds.cfg`)

Overrides applied on top of the restored defaults.

| Key | Action |
|-----|--------|
| `Z / X / C / V` | Flash / Smoke / HE / Molotov |
| `Q` | Quick switch (AWP no-rescope) |
| `Mwheeldown` | Jump (bhop) |
| `CapsLock` | Drop bomb (switch to C4, drop, switch back) |
| `/` | Toggle mute all incoming voice (audio feedback) |
| `Backspace` | Clutch mode (mutes voice + distracting sounds until round end / death) |
| `,` `.` | Bot hold position / follow |
| `TAB` | Radar zoom toggle (replaces default scoreboard) |

**Unbound** (freed for other uses): `i`, `h`, `MWHEELUP`.

Number keys `1..9` stay default — required for spectator/demo POV switch to player N.

### Crosshair

Static cross, tiny solid plus — length 2 px, thickness 1 px, gap 0, center dot (pixels at `cl_crosshair_screen_height 533`: 3x on a 2560x1600 laptop, ~2x on a 1080p club monitor) — black (0/0/0), no outline, no recoil follow, full alpha.

Uses the pixel-unit cvars from the Sep 22 2026 "Rush Hour" crosshair rework (`cl_crosshair_length`, `cl_crosshair_thickness`, `cl_crosshair_gap`, `cl_crosshaircolor_r/g/b/a`). Pre-update cvars (`cl_crosshairsize`, `cl_crosshairgap`, `cl_crosshaircolor`, `cl_crosshairalpha`, ...) and old share codes no longer work. `validate.py` checks every cfg against Valve's live cvar dump (weekly in CI).

Used to pin 1080 (1x on a 1080p monitor) with a separate 3x laptop variant; the laptop setting also won on the club monitor (where it renders ~2x), so it is now the only crosshair.

Dynamic styles (0/1/5/7) were tried and dropped: they draw real weapon spread, so the gap never closes.

### Viewmodel

m0NESY preset — FOV 68, offset 2.5/0/-1.5. Max FOV, weapon pushed right and slightly down.

### Mouse

Sensitivity **1.00** @ 3200 DPI (eDPI 3200), zoom sensitivity 1.0.

## Practice Mode

1. **Play → Practice with Bots → Competitive** → pick map → invite friends (optional) → Go
2. Open console (`~`), type `practice` (alias for `exec erel3/practice`)
3. For our lineups: `Esc` → **No Map Guide** (top left) → **Local Storage: squad_<map>**, see [Map guides](#map-guides)
4. When done, press `F11` — `practice_off` and back to the main menu. `practice_off` alone resets bot state, cheats, timescale, xray, and unbinds practice keys

**Forgot to leave?** The next map you host starts clean by itself: `listenserver.cfg` runs `erel3/fresh.cfg`, which resets what practice changed (frozen bots, cheats, keys). It does not run on other servers, so before FACEIT or matchmaking leave with `F11`, or the practice keys stay until the game restarts.

**Competitive sub-mode (NOT Casual).** Casual on Ancient/Shoots loads the **night** variant (Aug 2025+) with different lighting — lineup landmarks shift. Competitive loads the same day build as FACEIT / Premier — lineups transfer 1:1.

**FACEIT 2026 pool** (all available in Practice with Bots → Competitive map list): Dust 2, Mirage, Nuke, Ancient, Inferno, Anubis, Overpass, Cache. Cache added to CS2 Apr 29 2026; on FACEIT since Apr 22 2026; not yet in Premier Active Duty (expected post-IEM Cologne 2026).

**Skip workshop practice maps** (yprac_*, lineup packs) for active-duty lineups — frozen snapshots from upload date. Valve patches active duty regularly (Aug 14 2025 Ancient: Temple-to-A-Main angle removed, Cave wallbang surface changed). Old snapshot ≠ current geometry → lineups silently break. Train on the official map only.

Gives you: infinite grenades + full kit on spawn, trajectory preview, auto-respawn, god mode, x-ray, buy anywhere, unlimited money, random spawns, frozen bots.

| Key | Action |
|-----|--------|
| `'` | Restart round (random spawn) |
| `J` | Clear all grenades/fire |
| `K` | Rethrow last grenade |
| `L` | Noclip (fly through walls) |
| `I` / `O` | Add T / CT bot at crosshair (use this to "respawn" a bot where one died — aim at the spot, press the key) |
| `P` | Kick all bots |
| `[` `]` | Toggle bots freeze/move, crouch/stand |
| `=` | Toggle debug info (pos, impacts, penetration) |
| `H` | Slow-mo toggle (1x ↔ 0.25x) |
| `-` | No-spread toggle |
| `F8` / `F9` | Seed T / CT spawn at crosshair, tagged `seed_mark` (wallbang drill) |
| `F10` | Wipe custom seeds only — map defaults stay intact |
| `F11` | Leave: `practice_off` and back to the main menu |
| `F12` | Toggle spawn visualizer (bbox + text overlay) |

### Map guides

Our approved lineups as the game's own map guides, `annotations/local/squad_<map>/`: a circle where to stand, a mark where to aim, how to throw, a small picture of where it lands, and for a running throw a line along the run. The maps so far: `annotations/files.txt`.

- **Pick it once per map after every start of the game** in the Esc menu, before or after `practice`: only guides of the current map are listed, and the picked one comes back after every restart (`'`) and map change, until the game is closed. Without `practice` the game shows only the first 30 points of a guide, the ten most thrown lineups. A cfg cannot pick it: the game keeps the pick in its memory and only that menu sets it. `annotation_load` takes the name of a map and loads what was picked for it, or answers `Missing file ''` (tried in the game on 2026-12-25).
- **New lineups:** every install brings the guides of that moment. `just guides` in the workspace above this repo writes the approved ones here, checks and pushes them.

**Wallbang drill:** CS2 has no "respawn at death position" cvar. Workaround — seed custom spawn entities at your chosen angles, then let random respawn cycle bots through them (alongside the map's built-in spawns):

1. `practice`
2. `F12` → see the current spawn pool (map defaults visible as orange bboxes).
3. Noclip (`L`) to each hot angle, aim at floor, press `F8` (T) or `F9` (CT) to seed. Each new entity gets `targetname seed_mark` so you can undo later.
4. `F10` → wipes only your seeds (retry / tweak positions). Map defaults are never touched.
5. `bot_quota N` (N = total number of spawns you want populated, defaults + your seeds). `bot_quota_mode fill` is already on, so dying bots auto-refill.
6. Shoot through walls; bots die and respawn at a random spawn from the combined pool.

Overflow caveat: if `bot_quota` exceeds available spawns, extra bots land at invalid fallback navmesh positions (stuck in walls / on edges). Count the bboxes after `F12` and match `bot_quota` to that number.

## Video Settings (set manually in-game)

Not scripted — set once in Settings → Video, syncs via Steam Cloud.

| Setting | Value | Why |
|---------|-------|-----|
| V-Sync | Off | Less input lag |
| MSAA | 8x (4x on Mac) | Spot enemies easier |
| Shadow Quality | Very High | See enemy shadows around corners |
| Dynamic Shadows | All | Player shadows visible |
| Texture Detail | Medium | No gameplay impact |
| Texture Filtering | Anisotropic 16x | Free FPS, cleaner textures |
| Shader Detail | Low | Big FPS gain |
| Particle Detail | Medium | Higher = thicker smokes (worse) |
| Ambient Occlusion | Disabled | Costs FPS |
| HDR | Performance | Less bloom |

## Launch Options (manual)

Not part of the config — set these yourself once in Steam → right-click CS2 → Properties → Launch Options:

```
+exec autoexec -nojoy -language english
```

`+exec autoexec` loads the config at startup even where CS2 skips autoexec.cfg on its own (if it doesn't skip it, the second run is harmless). `-nojoy` skips controller init (faster startup). `-language english` forces English UI (useful in PC clubs with foreign Steam accounts). Syncs via Steam account.

Dropped: `-tickrate 128` (CS2 has no tickrate setting; sub-tick servers ignore it) and `-high` (no measurable gain, and reported to cause trouble on some PCs).

## Notes

- **autoexec.cfg** runs at game start; `+exec autoexec` in [Launch Options](#launch-options-manual) makes sure of it.
- Re-run the setup script anytime to update — see [Where Files Go](#where-files-go).
- Video settings sync via Steam Cloud across PCs.
- Voice push-to-talk: default is `MOUSE4`. If you prefer `MOUSE5` or another key, set it via in-game Settings → Keyboard/Mouse (Steam Cloud syncs it). `unbindall` in base.cfg would wipe any menu-level override, so re-apply after running the setup.
