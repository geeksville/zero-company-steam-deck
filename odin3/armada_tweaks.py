#!/usr/bin/env python3
"""Armada OS per-game tweaks for the Zero Company optimization mod.

Armada launches Steam games through /usr/libexec/armada/armada-game-launch,
which reads /etc/armada/game-tweaks.json and applies the per-game "env" dict
to the game's environment. The Steam Deck installer asks the user to set
WINEDLLOVERRIDES="dwmapi=n,b" in Steam launch options; on Armada that is
expressed as a game-tweaks env override instead of touching Steam's
localconfig.vdf.

Usage (on the device, as root via sudo, or with --file for a copy):
  armada_tweaks.py set-env   [--file PATH]
  armada_tweaks.py clear-env [--file PATH]

Only the dwmapi token we own is added or removed; every other setting and
game entry is preserved.
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import sys
import tempfile

APPID = "2075800"
DEFAULT_FILE = pathlib.Path("/etc/armada/game-tweaks.json")
BACKUP_SUFFIX = ".zero-company.bak"
ENV_KEY = "WINEDLLOVERRIDES"
DLL_KEY = "dwmapi"
DLL_OVERRIDE = "dwmapi=n,b"


def load(path):
    try:
        with path.open(encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return {}
    except ValueError as exc:
        sys.exit(f"error: {path}: invalid JSON: {exc}")
    if not isinstance(data, dict):
        sys.exit(f"error: {path}: top level is not a JSON object")
    return data


def atomic_write(path, data):
    # Match the formatting of Armada's own file: 2-space indent, sorted keys,
    # ASCII escapes, trailing newline.
    text = json.dumps(data, indent=2, sort_keys=True) + "\n"
    tmp = None
    try:
        mode = path.stat().st_mode & 0o777 if path.exists() else 0o644
        fd, tmp = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
        tmp = None
    finally:
        if tmp is not None:
            pathlib.Path(tmp).unlink(missing_ok=True)


# WINEDLLOVERRIDES: entries separated by ';', DLL names in an entry separated
# by comma/space/tab, then '=' and a load-order mode that may itself contain a
# comma (e.g. "dwmapi=n,b"). Same parsing as Armada's game_fixes.py.
def split_entries(value):
    return [entry for entry in str(value or "").split(";") if entry.strip()]


def dll_key(name):
    name = re.split(r"[\\/]", name.strip().lower())[-1].lstrip("*")
    return name[:-4] if name.endswith(".dll") else name


def entry_parts(entry):
    dlls, sep, mode = entry.partition("=")
    names = [n.strip() for n in re.split(r"[, \t]", dlls) if n.strip()]
    return names, sep, mode


def set_dwmapi(value):
    """Return value with a canonical dwmapi=n,b entry (replacing any old one)."""
    entries = []
    for entry in split_entries(value):
        names, sep, mode = entry_parts(entry)
        if not sep:
            entries.append(entry)
            continue
        keep = [n for n in names if dll_key(n) != DLL_KEY]
        if keep:
            entries.append(",".join(keep) + "=" + mode)
    entries.append(DLL_OVERRIDE)
    return ";".join(entries)


def clear_dwmapi(value):
    """Return value with dwmapi removed from every entry (dropping empty ones)."""
    entries = []
    for entry in split_entries(value):
        names, sep, mode = entry_parts(entry)
        if not sep:
            entries.append(entry)
            continue
        keep = [n for n in names if dll_key(n) != DLL_KEY]
        if keep:
            entries.append(",".join(keep) + "=" + mode)
    return ";".join(entries)


def game_entry(data, create):
    games = data.get("games")
    if not isinstance(games, dict):
        games = {}
        data["games"] = games
    game = games.get(APPID)
    if not isinstance(game, dict):
        if not create:
            return None
        game = {"enabled": True}
        games[APPID] = game
    return game


def backup(path):
    if not path.exists():
        return None
    target = path.with_name(path.name + BACKUP_SUFFIX)
    if not target.exists():
        shutil.copy2(path, target)
        return target
    return None


def cmd_set_env(path):
    data = load(path)
    game = game_entry(data, create=True)
    env = game.get("env")
    if not isinstance(env, dict):
        env = {}
        game["env"] = env

    new_value = set_dwmapi(env.get(ENV_KEY))
    if env.get(ENV_KEY) == new_value:
        print(f"[OK] {path}: game {APPID} already sets {ENV_KEY}={new_value}")
        return 0

    old_value = env.get(ENV_KEY)
    bak = backup(path)
    env[ENV_KEY] = new_value
    path.parent.mkdir(parents=True, exist_ok=True)
    atomic_write(path, data)
    if bak is not None:
        print(f"[OK] backup written to {bak}")
    print(f"[OK] {path}: game {APPID} {ENV_KEY}: {old_value!r} -> {new_value!r}")
    return 0


def cmd_clear_env(path):
    data = load(path)
    game = game_entry(data, create=False)
    if game is None:
        print(f"[OK] {path}: no game {APPID} entry, nothing to clear")
        return 0
    env = game.get("env")
    changed = False
    if isinstance(env, dict):
        old_value = env.get(ENV_KEY)
        if old_value is not None:
            new_value = clear_dwmapi(old_value)
            if new_value != old_value:
                if new_value:
                    env[ENV_KEY] = new_value
                else:
                    del env[ENV_KEY]
                changed = True
            if changed:
                print(f"[OK] {path}: game {APPID} {ENV_KEY}: {old_value!r} -> "
                      f"{env.get(ENV_KEY)!r}")
        if not env:
            del game["env"]
            changed = True
    if changed:
        atomic_write(path, data)
    else:
        print(f"[OK] {path}: game {APPID} has no {DLL_KEY} override to remove")

    bak = path.with_name(path.name + BACKUP_SUFFIX)
    if bak.exists():
        bak.unlink()
        print(f"[OK] removed backup {bak}")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=("set-env", "clear-env"))
    parser.add_argument("--file", type=pathlib.Path, default=DEFAULT_FILE,
                        help=f"game-tweaks JSON file (default: {DEFAULT_FILE})")
    args = parser.parse_args(argv)
    if args.command == "set-env":
        return cmd_set_env(args.file)
    return cmd_clear_env(args.file)


if __name__ == "__main__":
    sys.exit(main())
