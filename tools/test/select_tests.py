"""Pick only the headless Godot tests a change actually touches (quick feature loop).

Running all ~40 test scenes costs a Godot start each. While a feature is developed only the
scenes that can see the change are worth running. A scene is selected when its own .gd /
.tscn text (or a source file it references directly, one hop) mentions a changed file by:

  - its res:// path,
  - its `class_name`,
  - its autoload name (project.godot [autoload]).

The hop never runs through an autoload or a hub, a file more than HUB_LIMIT scenes already
refer to (GameManager, Unit, ...: a change behind them would select every scene). A change to
the hub itself still selects all of its scenes. A .tres is matched by path, so a balance file reaches the tests
through the scene that embeds it (tower.tres -> tower.tscn -> the tests that spawn a Tower).

Docs, task notes and imported assets select nothing. project.godot selects every scene.
A change to a test scene or test helper selects that scene. Anything under balance/ also
selects balance_data_test (it validates every balance file).

The multiplayer smoke test is needed only when network code changed: a changed .gd with
an @rpc, anything under server/, or the bot client.

    python tools/test/select_tests.py                 # uncommitted changes vs HEAD
    python tools/test/select_tests.py --base main     # everything since main
    python tools/test/select_tests.py --json          # machine-readable (integration_test.ps1)
    python tools/test/select_tests.py src/shop/shop_catalog.gd   # explicit files

Selection is a heuristic for the development loop, never a replacement for the full run
before a merge (integration_test.cmd without -Quick).
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

IGNORED_SUFFIXES = {".md", ".uid", ".import", ".png", ".svg", ".jpg", ".ogg", ".wav", ".mp3", ".ttf", ".otf"}
IGNORED_TOP = {"docs", "tasks", "build", ".godot", "assets"}
SMOKE_PATHS = ("server/", "tests/bots/bot_client.gd", "scripts/test/smoke_test.ps1", "src/units/bot/")
QUIT_WITH_CODE = re.compile(r"get_tree\(\)\.quit\([^)]")
CLASS_NAME = re.compile(r"^class_name\s+(\w+)", re.M)
SOURCE_DIRS = ("autoloads", "game", "src", "ui", "server")
## A file referenced by more test scenes than this is a hub: no hop through it.
HUB_LIMIT = 8


def _read(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def automated_scenes(root: Path = ROOT) -> list[str]:
    """tests/**/*_test.tscn whose script ends with get_tree().quit(<code>) (same rule as the runner)."""
    scenes = []
    for scene in sorted((root / "tests").rglob("*_test.tscn")):
        script = scene.with_suffix(".gd")
        if script.is_file() and QUIT_WITH_CODE.search(_read(script)):
            scenes.append(scene.relative_to(root).as_posix())
    return scenes


def autoloads(root: Path = ROOT) -> dict[str, str]:
    """res-relative path -> autoload name."""
    text = _read(root / "project.godot")
    section = text.split("[autoload]", 1)[1].split("\n[", 1)[0] if "[autoload]" in text else ""
    return {path: name for name, path in re.findall(r'^(\w+)="\*?res://([^"]+)"', section, re.M)}


def keys_for(rel: str, root: Path = ROOT, loads: dict[str, str] | None = None) -> list[re.Pattern]:
    """Patterns that mean "this text refers to the file `rel`"."""
    loads = autoloads(root) if loads is None else loads
    words: list[str] = []
    path = root / rel
    if rel.endswith(".gd"):
        words += CLASS_NAME.findall(_read(path))
    if rel in loads:
        words.append(loads[rel])
    patterns = [re.compile(re.escape("res://" + rel))]
    patterns += [re.compile(r"\b%s\b" % re.escape(w)) for w in words]
    return patterns


def relevant(rel: str) -> bool:
    p = Path(rel)
    if not p.parts or p.parts[0] in IGNORED_TOP or p.suffix in IGNORED_SUFFIXES:
        return False
    return p.name != "README.md"


def _source_files(root: Path) -> list[str]:
    files = []
    for top in SOURCE_DIRS:
        for f in (root / top).rglob("*"):
            if f.suffix in (".gd", ".tscn") and f.is_file():
                files.append(f.relative_to(root).as_posix())
    return files


def select(changed: list[str], root: Path = ROOT) -> dict:
    scenes = automated_scenes(root)
    loads = autoloads(root)
    changed = sorted({c.replace("\\", "/") for c in changed})
    considered = [c for c in changed if relevant(c)]
    selected: dict[str, str] = {}
    uncovered: list[str] = []

    if "project.godot" in considered:
        return {"changed": changed, "scenes": scenes, "reasons": {s: "project.godot" for s in scenes},
                "smoke": True, "uncovered": []}

    scene_text = {s: _read(root / s) + _read(root / s.replace(".tscn", ".gd")) for s in scenes}
    sources = _source_files(root)
    source_text: dict[str, str] = {}

    for rel in considered:
        direct = keys_for(rel, root, loads)
        # One hop: source files that use `rel` count as changed too (a widget inside a panel).
        users = []
        for src in sources:
            if src == rel or src in loads:
                continue
            if src not in source_text:
                source_text[src] = _read(root / src)
            if any(p.search(source_text[src]) for p in direct):
                users.append(src)
        hop = []
        for user in users:
            keys = keys_for(user, root, loads)
            # A hub (Unit, Building, ...) is seen by most scenes: hopping through it selects all.
            if sum(1 for text in scene_text.values() if any(p.search(text) for p in keys)) <= HUB_LIMIT:
                hop += keys
        hit = False
        for scene, text in scene_text.items():
            own = rel in (scene, scene.replace(".tscn", ".gd"))
            if own or any(p.search(text) for p in direct):
                selected.setdefault(scene, rel)
                hit = True
            elif any(p.search(text) for p in hop):
                selected.setdefault(scene, rel + " (via a file that uses it)")
                hit = True
        if rel.startswith("balance/"):
            data = "tests/balance/balance_data_test.tscn"
            if data in scene_text:
                selected.setdefault(data, rel)
                hit = True
        if not hit and rel.endswith(".gd") and not rel.startswith(("tools/", "tests/")):
            uncovered.append(rel)

    smoke = any(
        c.startswith(SMOKE_PATHS) or (c.endswith(".gd") and "@rpc" in _read(root / c))
        for c in considered
    )
    ordered = [s for s in scenes if s in selected]
    return {"changed": changed, "scenes": ordered, "reasons": {s: selected[s] for s in ordered},
            "smoke": smoke, "uncovered": uncovered}


def changed_files(base: str, root: Path = ROOT) -> list[str]:
    def git(*args: str) -> list[str]:
        out = subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=root,
                             capture_output=True, text=True, check=True).stdout
        return [line.strip() for line in out.splitlines() if line.strip()]
    diff = git("diff", "--name-only", "--relative", base, "--", ".")
    untracked = git("ls-files", "--others", "--exclude-standard", "--", ".")
    return diff + untracked


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("files", nargs="*", help="changed files relative to the game root (default: from git)")
    parser.add_argument("--base", default="HEAD", help="git ref to diff against (default: HEAD = uncommitted)")
    parser.add_argument("--json", action="store_true", help="print JSON for integration_test.ps1")
    args = parser.parse_args(argv)
    files = args.files or changed_files(args.base)
    result = select(files)
    if args.json:
        print(json.dumps(result))
        return 0
    print(f"{len(result['changed'])} changed file(s), {len(result['scenes'])} test scene(s) selected:")
    for scene in result["scenes"]:
        print(f"  {scene}   <- {result['reasons'][scene]}")
    print(f"multiplayer smoke test: {'needed' if result['smoke'] else 'not needed'}")
    for rel in result["uncovered"]:
        print(f"  no test refers to {rel} - consider adding one", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
