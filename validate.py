#!/usr/bin/env python3
"""Validate every cvar/command referenced in *.cfg against the live CS2 build.

Reference = SteamDB's per-build dump (docs/convars.txt, docs/commands.txt).
Refresh (CI does this on every run):
  for f in convars commands; do curl -fsSL -o docs/$f.txt \
    https://raw.githubusercontent.com/SteamDatabase/GameTracking-CS2/master/DumpSource2/$f.txt; done

Fails on: unknown names, `hidden` cvars (legacy aliases the game keeps but
no longer renders, e.g. cl_crosshairsize after the Sep 2026 crosshair rework),
and numeric values outside the cvar's min/max.

Usage: python3 validate.py
Exit 0 = clean, 1 = problems found.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).parent
DUMPS = [ROOT / "docs" / "convars.txt", ROOT / "docs" / "commands.txt"]
SKIP_FIRST_TOKENS = {
    "bind", "unbind", "unbindall", "alias", "exec", "echo",
    "toggleconsole", "cancelselect", "switchhandsright",
    "+left", "+right", "+forward", "+back", "+jump", "+duck",
    "+sprint", "+use", "+attack", "+attack2", "+reload",
    "+lookatweapon", "+voicerecord", "+showscores", "+spray_menu",
    "+radialradio", "+radialradio2", "+qsw", "-qsw", "+dropbomb", "-dropbomb",
}

# real commands the SteamDB dump misses. Extend as needed.
KNOWN_CMDS = {
    "buyammo1", "buyammo2", "drop", "messagemode", "messagemode2",
    "jpeg", "yaw", "pitch", "playerradio",
}

# hidden but deliberately set: pins the resolution crosshair pixel values refer to
ALLOW_HIDDEN = {"cl_crosshair_screen_height"}

def load_known():
    """name -> flags string, e.g. '1 (min: 0, max: 2, clientdll archive per_user)'."""
    known = {c: "" for c in KNOWN_CMDS}
    for dump in DUMPS:
        if not dump.exists():
            sys.exit(f"Missing {dump}. Refresh command is in this file's docstring.")
        for line in dump.read_text(errors="ignore").splitlines():
            if line and not line[0].isspace():
                name, _, rest = line.partition(" ")
                known[name.lower().lstrip("+-")] = rest  # refs are looked up without +/-
    return known

def value_problem(meta, args):
    """Why `args` is not a valid value for a cvar described by `meta`, or None."""
    if re.search(r"\bhidden\b", meta):
        return "hidden/legacy cvar (renamed or no longer rendered)"
    if len(args) != 1:
        return None
    try:
        v = float(args[0].strip('"'))
    except ValueError:
        return None
    lo = re.search(r"min: (-?[\d.]+)", meta)
    hi = re.search(r"max: (-?[\d.]+)", meta)
    if lo and v < float(lo.group(1)) or hi and v > float(hi.group(1)):
        return f"value {args[0]} outside [{lo.group(1) if lo else '-inf'}, {hi.group(1) if hi else 'inf'}]"
    return None

def tokens(line):
    # strip // comment
    line = line.split("//", 1)[0].strip()
    if not line:
        return []
    # split top-level on semicolons
    return [c.strip() for c in line.split(";") if c.strip()]

def first_word(cmd):
    # grab first token, handle quoted
    m = re.match(r'^"?([^"\s]+)"?', cmd)
    return m.group(1) if m else ""

def extract_refs(cfg_path):
    """Yield (line_no, name, args) referenced in cfg; args=None where no value is set."""
    for i, raw in enumerate(cfg_path.read_text().splitlines(), 1):
        for cmd in tokens(raw):
            parts = re.findall(r'"[^"]*"|\S+', cmd)
            if not parts:
                continue
            head = first_word(parts[0])
            # bind "K" "action" → check action chain
            if head in ("bind", "unbind"):
                if len(parts) >= 3:
                    action = parts[2].strip('"')
                    for sub in action.split(";"):
                        sub = sub.strip()
                        if sub:
                            w = first_word(sub)
                            if w and not w.startswith(("+", "-")) and w not in SKIP_FIRST_TOKENS:
                                yield (i, w, None)
                continue
            # alias defines its own name — skip lhs, check rhs chain
            if head == "alias":
                if len(parts) >= 3:
                    rhs = parts[2].strip('"')
                    for sub in rhs.split(";"):
                        sub = sub.strip()
                        if sub:
                            w = first_word(sub)
                            if w and not w.startswith(("+", "-")) and w not in SKIP_FIRST_TOKENS:
                                yield (i, w, None)
                continue
            if head.startswith(("+", "-")):
                yield (i, head.lstrip("+-"), None)
                continue
            if head in SKIP_FIRST_TOKENS:
                continue
            yield (i, head, parts[1:])

OUR_DIR = ROOT / "cfg" / "erel3"
ROOT_CFGS = {"autoexec.cfg", "listenserver.cfg"}  # the game runs these by their name and place

def check_manifest():
    """Ensure cfg/erel3/manifest.txt and cfg/erel3/*.cfg are in sync, only the files of
    ROOT_CFGS lie at the cfg/ root (the installers and the uninstall know no other),
    and every `exec` in any cfg resolves to a file."""
    manifest = OUR_DIR / "manifest.txt"
    if not manifest.exists():
        return ["cfg/erel3/manifest.txt missing"]
    errs = []
    listed = set()
    for lno, raw in enumerate(manifest.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if not re.fullmatch(r"[\w.-]+\.cfg", line):
            errs.append(f"manifest.txt:{lno}  expected one cfg filename per line: {raw}")
            continue
        listed.add(line)
    actual = {p.name for p in OUR_DIR.glob("*.cfg")}
    for f in sorted(actual - listed):
        errs.append(f"cfg/erel3/{f} exists but is NOT in cfg/erel3/manifest.txt — installers will skip it")
    for f in sorted(listed - actual):
        errs.append(f"cfg/erel3/manifest.txt lists {f} but file is missing")
    for p in sorted((ROOT / "cfg").iterdir()):
        if p.name not in ROOT_CFGS | {"erel3"}:
            errs.append(f"cfg/{p.name} sits at the cfg/ root — only {', '.join(sorted(ROOT_CFGS))} belong there, move it into cfg/erel3/")
    for p in sorted((ROOT / "cfg").rglob("*.cfg")):
        for lno, raw in enumerate(p.read_text().splitlines(), 1):
            for name in re.findall(r"\bexec\s+([\w/]+)", raw.split("//", 1)[0]):
                if not (ROOT / "cfg" / f"{name}.cfg").exists():
                    errs.append(f"{p.relative_to(ROOT)}:{lno}  exec {name} — no cfg/{name}.cfg")
    return errs

CX_DIR = ROOT / "crosshairx"

def check_crosshairx():
    """Ensure crosshairx/files.txt and the files next to it are in sync, the settings
    file comes last (the installers' "already set up" mark), all are valid JSON, and
    none carries what ties it to one PC or account: this repo is public."""
    listed = [s for s in map(str.strip, (CX_DIR / "files.txt").read_text().splitlines()) if s and not s.startswith("#")]
    actual = {p.relative_to(CX_DIR).as_posix() for p in CX_DIR.rglob("*") if p.is_file()} - {"files.txt", ".DS_Store"}
    errs = [f"crosshairx/{f} exists but is NOT in crosshairx/files.txt" for f in sorted(actual - set(listed))]
    errs += [f"crosshairx/files.txt lists {f} but file is missing" for f in sorted(set(listed) - actual)]
    if not listed or listed[-1] != "crosshairx-user-preferences.json":
        errs.append("crosshairx/files.txt must end with crosshairx-user-preferences.json")
    for f in sorted(actual & set(listed)):
        try:
            data = json.loads((CX_DIR / f).read_text(encoding="utf-8"))
        except ValueError as e:
            errs.append(f"crosshairx/{f} is not valid JSON: {e}")
            continue
        for key in sorted({"uuid", "steamLocation"} & set(data)):
            errs.append(f"crosshairx/{f} holds {key}: remove it, this repo is public")
    return errs

GUIDES = ROOT / "annotations"

def check_guides():
    """Ensure annotations/files.txt and annotations/local/<name>/<name>.txt are in sync, every
    name starts with squad_ (the installers delete by it), the game can take each (its map is
    named, 300 nodes at most), and none holds a Steam id: this repo is public."""
    listed = [s for s in map(str.strip, (GUIDES / "files.txt").read_text().splitlines()) if s and not s.startswith("#")]
    actual = {p.relative_to(GUIDES / "local").as_posix() for p in (GUIDES / "local").rglob("*") if p.is_file()} - {".DS_Store"}
    errs = [f"annotations/files.txt: {g} must be squad_<map>" for g in listed if not re.fullmatch(r"squad_\w+", g)]
    wanted = {f"{g}/{g}.txt" for g in listed}
    errs += [f"annotations/local/{f} exists but is NOT in annotations/files.txt" for f in sorted(actual - wanted)]
    errs += [f"annotations/files.txt lists {f} but file is missing" for f in sorted(wanted - actual)]
    for f in sorted(actual & wanted):
        text = (GUIDES / "local" / f).read_text(encoding="utf-8")
        nodes = len(re.findall(r"^\tMapAnnotationNode\d+ = ", text, re.M))
        if not text.startswith("<!-- kv3 ") or not re.search(r'^\tMapName = "\w+"$', text, re.M) or text.count("{") != text.count("}"):
            errs.append(f"annotations/local/{f} is not a guide the game reads")
        if not 0 < nodes <= 300:
            errs.append(f"annotations/local/{f} has {nodes} nodes, the game takes 1 to 300")
        if re.search(r"7656119\d{10}|U:1:\d", text):
            errs.append(f"annotations/local/{f} holds a Steam id: this repo is public")
    return errs

def check_batch():
    """Every line of the .bat files ends in CRLF and is ASCII (why: see the top of setup.bat)."""
    errs = []
    for p in sorted(ROOT.glob("*.bat")):
        data = p.read_bytes()
        if data.count(b"\n") != data.count(b"\r\n"):
            errs.append(f"{p.name} has LF line endings: cmd misses labels in it, save it with CRLF")
        if not data.isascii():
            errs.append(f"{p.name} is not plain ASCII")
    return errs

def main():
    known = load_known()
    # known aliases defined within cfg files — collect first pass
    defined = set()
    cfgs = sorted(ROOT.rglob("*.cfg"))
    for cfg in cfgs:
        for raw in cfg.read_text().splitlines():
            m = re.match(r'\s*alias\s+"?([^\s"]+)"?', raw)
            if m:
                defined.add(m.group(1).lstrip("+-"))
    unknowns, bad = [], []
    for cfg in cfgs:
        for lno, name, args in extract_refs(cfg):
            key = name.lower()
            if name in defined:
                continue
            if key not in known:
                unknowns.append((cfg.relative_to(ROOT), lno, name))
            elif args is not None and key not in ALLOW_HIDDEN:
                why = value_problem(known[key], args)
                if why:
                    bad.append((cfg.relative_to(ROOT), lno, name, why))
    manifest_errs = check_manifest() + check_crosshairx() + check_guides() + check_batch()
    if unknowns or bad or manifest_errs:
        if unknowns:
            print("UNKNOWN cvars/commands:")
            for path, lno, name in unknowns:
                print(f"  {path}:{lno}  {name}")
        if bad:
            print("BAD cvars/values:")
            for path, lno, name, why in bad:
                print(f"  {path}:{lno}  {name}: {why}")
        if manifest_errs:
            print("MANIFEST drift:")
            for e in manifest_errs:
                print(f"  {e}")
        sys.exit(1)
    print(f"OK — all refs in {len(cfgs)} cfg(s) valid against the live-build dump; manifest in sync")

if __name__ == "__main__":
    main()
