"""Structural check over every .gd file in the project (offline, no Godot).

Catches what makes a file fail to parse at all: unbalanced brackets, unterminated strings, a
function declaration without ':', an indented block no statement opened. See
gdscript_structure.py for what it deliberately does not know.

Run:  python tools/test/test_gdscript_structure.py
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gdscript_structure import check_file, gd_files  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def main() -> int:
    files = gd_files(ROOT)
    if not files:
        print("FAIL  no .gd files found — is the project root right?")
        return 1
    failures = 0
    for path in files:
        problems = check_file(path)
        for problem in problems:
            failures += 1
            print(f"FAIL  {path.relative_to(ROOT).as_posix()}: {problem}")
    if failures:
        print(f"\n{failures} structural problem(s) in {len(files)} files")
        return 1
    print(f"PASS  {len(files)} GDScript files are structurally sound")
    return 0


if __name__ == "__main__":
    sys.exit(main())
