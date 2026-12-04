"""Offline wiring checks for the sandbox (docs/sandbox.README.md) — no Godot needed.

GDScript only reports an unknown `SomeClass.member` when the project is parsed, so a typo in
a cross-class call stays invisible until Godot runs. This script does that one job statically:
for every sandbox class it collects what the file really declares and then checks every
`Class.member` reference in the repository against it. It also checks the res:// paths in the
new scripts and scenes, the scenario table, and the overrides TrainingDummy makes on Building.

It cannot replace running the test scenes — it knows nothing about types, control flow or the
engine API. It catches the class of mistake that would otherwise only surface as a parse error.

Run:  python tools/test/test_sandbox_wiring.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Sandbox classes whose members are fully known from their own file.
SANDBOX_CLASSES = {
    "SandboxScenarios": "src/sandbox/sandbox_scenarios.gd",
    "SandboxDummyField": "src/sandbox/dummy_field.gd",
    "SandboxBalanceCatalog": "src/sandbox/balance_catalog.gd",
    "SandboxBalanceTuner": "src/sandbox/balance_tuner.gd",
    "TrainingDummy": "src/sandbox/training_dummy.gd",
    "SandboxBalanceLayout": "src/sandbox/balance_layout.gd",
    "SandboxValueSection": "ui/sandbox/value_section.gd",
    "SandboxValuesPane": "ui/sandbox/values_pane.gd",
    "SandboxInspectView": "ui/sandbox/inspect_view.gd",
    "SandboxAllValuesView": "ui/sandbox/all_values_view.gd",
    "SandboxScenarioPicker": "ui/sandbox/scenario_picker.gd",
    "GodModeStyle": "ui/sandbox/god_mode_style.gd",
    "GodModeFold": "ui/sandbox/god_mode_fold.gd",
}
# A reference may resolve to a member of the base class (TrainingDummy extends Building,
# SandboxValueSection extends GodModeFold).
BASE_OF = {
    "TrainingDummy": "src/buildings/building.gd",
    "SandboxValueSection": "ui/sandbox/god_mode_fold.gd",
}

NEW_SCENES = [
    "src/sandbox/training_dummy.tscn",
    "tests/sandbox/sandbox_scenario_test.tscn",
    "tests/sandbox/balance_tuner_test.tscn",
    "tests/sandbox/training_dummy_test.tscn",
    "tests/sandbox/balance_layout_test.tscn",
    "tests/sandbox/balance_live_test.tscn",
]

# Methods this work added to existing classes; the sandbox is dead without them.
ADDED_MEMBERS = {
    "src/buildings/building.gd": ["debug_refresh_from_def"],
    "src/units/unit/unit.gd": ["debug_refresh_from_config"],
    "src/combat/damage.gd": ["invalidate_cache"],
}

# Members every Object/Resource/Node offers; not declared in any .gd file.
ENGINE_MEMBERS = {
    "new",
    "instantiate",
    "get",
    "set",
    "call",
    "has_method",
    "duplicate",
    "resource_path",
    "get_instance_id",
    "free",
    "queue_free",
}

_failures: list[str] = []
_passed = 0


def check(condition: bool, message: str) -> bool:
    global _passed
    if condition:
        _passed += 1
    else:
        _failures.append(message)
    return condition


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def gd_files() -> list[Path]:
    return sorted(
        p
        for p in ROOT.rglob("*.gd")
        if ".godot" not in p.parts and "build" not in p.parts
    )


def declared_members(rel: str) -> set[str]:
    """Every name a GDScript file declares at class scope."""
    text = read(rel)
    names: set[str] = set()
    patterns = [
        r"^(?:static\s+)?func\s+(\w+)",
        r"^const\s+(\w+)",
        r"^(?:static\s+)?var\s+(\w+)",
        r"^@export(?:_\w+)?(?:\([^)]*\))?\s+var\s+(\w+)",
        r"^signal\s+(\w+)",
        r"^enum\s+(\w+)",
        r"^@onready\s+var\s+(\w+)",
    ]
    for pattern in patterns:
        names.update(re.findall(pattern, text, re.M))
    return names


# --- the checks --------------------------------------------------------------------


def test_sandbox_files_exist() -> None:
    for rel in list(SANDBOX_CLASSES.values()) + NEW_SCENES:
        check((ROOT / rel).exists(), f"{rel} exists")
    for rel, members in ADDED_MEMBERS.items():
        names = declared_members(rel)
        for member in members:
            check(member in names, f"{rel} declares {member}()")


def test_class_names_match_their_files() -> None:
    for class_name, rel in SANDBOX_CLASSES.items():
        text = read(rel)
        check(
            re.search(rf"^class_name\s+{class_name}\b", text, re.M) is not None,
            f"{rel} declares class_name {class_name}",
        )


def test_every_sandbox_reference_resolves() -> None:
    """The core check: `SandboxX.member` anywhere in the repo must really exist."""
    known: dict[str, set[str]] = {}
    for class_name, rel in SANDBOX_CLASSES.items():
        members = declared_members(rel) | ENGINE_MEMBERS
        if class_name in BASE_OF:
            members |= declared_members(BASE_OF[class_name])
        known[class_name] = members

    pattern = re.compile(r"\b(" + "|".join(SANDBOX_CLASSES) + r")\.(\w+)")
    seen = 0
    for path in gd_files():
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()
        for line_number, line in enumerate(text.splitlines(), start=1):
            code = line.split("#", 1)[0]
            for class_name, member in pattern.findall(code):
                # `class_name SandboxX` itself is a declaration, not a reference.
                if code.strip().startswith("class_name"):
                    continue
                seen += 1
                check(
                    member in known[class_name],
                    f"{rel}:{line_number}: {class_name}.{member} does not exist",
                )
    check(seen > 30, f"the check actually saw sandbox references (found {seen})")


def test_private_helper_calls_resolve() -> None:
    """A call to `_helper()` that is not declared anywhere is a parse error in GDScript.

    Only underscore-prefixed names are checked: they are the file's own helpers, so the engine
    API cannot explain a miss. The handful of engine virtuals are listed instead of guessed.
    """
    engine_virtuals = {
        "_ready",
        "_init",
        "_process",
        "_physics_process",
        "_enter_tree",
        "_exit_tree",
        "_unhandled_input",
        "_input",
        "_draw",
        "_validate_property",
        "_notification",
        "_to_string",
    }
    # Helpers a sandbox class inherits rather than declares.
    bases = {name: [rel] for name, rel in BASE_OF.items()}
    seen = 0
    for class_name, rel in SANDBOX_CLASSES.items():
        text = read(rel)
        available = declared_members(rel) | engine_virtuals
        for base in bases.get(class_name, []):
            available |= declared_members(base)
        for line_number, line in enumerate(text.splitlines(), start=1):
            code = line.split("#", 1)[0]
            # Bare calls only: `_helper(` but not `something._helper(` or `func _helper(`.
            for match in re.finditer(r"(?<![\w.])(_\w+)\s*\(", code):
                name = match.group(1)
                if re.match(rf"^\s*(static\s+)?func\s+{name}\b", code):
                    continue
                seen += 1
                check(
                    name in available,
                    f"{rel}:{line_number}: {name}() is called but never declared",
                )
    check(seen > 40, f"the check actually saw private calls (found {seen})")


def test_res_paths_resolve() -> None:
    """A preload of a missing path is a parse error; a scene's ext_resource likewise."""
    targets = list(SANDBOX_CLASSES.values()) + NEW_SCENES + [
        "game/sandbox/sandbox_panel.gd",
        "game/match/sandbox_controls.gd",
        "game/match/match.gd",
        "ui/lobby/lobby.gd",
        "tests/sandbox/sandbox_scenario_test.gd",
        "tests/sandbox/balance_tuner_test.gd",
        "tests/sandbox/training_dummy_test.gd",
    ]
    seen = 0
    for rel in targets:
        for line in read(rel).splitlines():
            # Comments name paths in prose ("under res://balance/, grouped by ..."), which is
            # not a reference the engine has to resolve.
            code = line.split("#", 1)[0] if rel.endswith(".gd") else line
            for ref in re.findall(r'res://([^"\'\s]+)', code):
                seen += 1
                check((ROOT / ref).exists(), f"{rel} references res://{ref}, which is missing")
    check(seen > 10, f"the check actually saw res:// paths (found {seen})")


def test_training_dummy_overrides_match_building() -> None:
    """An override with a different signature silently stops overriding."""
    dummy = read(SANDBOX_CLASSES["TrainingDummy"])
    building = read(BASE_OF["TrainingDummy"])

    def signatures(text: str) -> dict[str, str]:
        return {
            name: args.strip()
            for name, args in re.findall(r"^func\s+(\w+)\(([^)]*)\)", text, re.M)
        }

    dummy_funcs = signatures(dummy)
    building_funcs = signatures(building)
    overrides = sorted(set(dummy_funcs) & set(building_funcs))
    check(
        {"apply_damage", "server_tick", "_on_died", "is_attackable"} <= set(overrides),
        f"the dummy overrides the methods it relies on (got {overrides})",
    )
    for name in overrides:
        check(
            dummy_funcs[name] == building_funcs[name],
            f"TrainingDummy.{name}({dummy_funcs[name]}) must match "
            f"Building.{name}({building_funcs[name]})",
        )
    # Every override must chain to the parent, except the two that replace it on purpose.
    for name in overrides:
        body = dummy.split(f"func {name}(")[1].split("\nfunc ")[0]
        if name in {"_on_died", "invested_crystals", "can_upgrade"}:
            continue
        check("super(" in body, f"TrainingDummy.{name} calls super()")


def test_dummy_scene_keeps_its_script_override() -> None:
    """training_dummy.tscn inherits building.tscn AND replaces the root script.

    No other scene in this project does that — wall/tower/mine inherit building.tscn but only
    override `def`, because Building covers every kind via `def.kind`. A Godot editor re-save
    that dropped the `script =` line would turn every dummy into an ordinary Wall, which is
    exactly the kind of silent regression worth a check.
    """
    text = read("src/sandbox/training_dummy.tscn")
    root = [line for line in text.splitlines() if line.startswith("[node ")]
    check(len(root) == 1, f"training_dummy.tscn has one node (the inherited root), got {len(root)}")
    check("instance=ExtResource" in root[0], "the dummy root inherits building.tscn")
    body = text.split(root[0], 1)[1]
    check(
        re.search(r"^script = ExtResource", body, re.M) is not None,
        "the dummy root still overrides the script — without it a dummy is a plain Wall",
    )
    check(
        "src/buildings/building.tscn" in text and "src/sandbox/training_dummy.gd" in text,
        "the dummy scene references both building.tscn and training_dummy.gd",
    )
    # The code path that would break must say so rather than fail obscurely.
    check(
        "push_error" in read("src/sandbox/dummy_field.gd"),
        "dummy_field.gd reports a lost script override instead of placing silent Walls",
    )


def test_scenario_table_is_complete() -> None:
    text = read(SANDBOX_CLASSES["SandboxScenarios"])
    defs = text.split("const DEFS")[1].split("\nstatic func")[0]
    ids = re.findall(r'"id":\s*(\w+)', defs)
    check(len(ids) >= 3, f"at least three scenarios are defined (got {len(ids)})")
    check(len(set(ids)) == len(ids), "no scenario id constant is used twice")
    for key in ("id", "title", "summary", "active", "prepares", "head_start", "crystals", "dummies"):
        count = len(re.findall(rf'"{key}":', defs))
        check(count == len(ids), f'every scenario sets "{key}" ({count} of {len(ids)})')
    for constant in ("FREE", "HUNTER_DUMMY", "EARLY_GAME"):
        check(constant in ids, f"{constant} is listed in DEFS")
        check(
            re.search(rf"^const\s+{constant}\s*:=", text, re.M) is not None,
            f"{constant} is declared as a const",
        )


def test_test_scenes_are_automated() -> None:
    """The runner skips a test scene whose script never calls get_tree().quit(<code>)."""
    for scene in NEW_SCENES:
        if not scene.startswith("tests/"):
            continue
        script = scene.replace(".tscn", ".gd")
        check((ROOT / script).exists(), f"{scene} has a script next to it")
        check(
            re.search(r"get_tree\(\)\.quit\([^)]", read(script)) is not None,
            f"{script} quits with an exit code, so the runner treats it as automated",
        )
        check(
            f'path="res://{script}"' in read(scene),
            f"{scene} points at {script}",
        )


def test_docs_mention_the_sandbox() -> None:
    check((ROOT / "docs/sandbox.README.md").exists(), "docs/sandbox.README.md exists")
    readme = read("README.md")
    check("sandbox.README.md" in readme, "README lists docs/sandbox.README.md")
    doc = read("docs/sandbox.README.md")
    for topic in ("hunter_dummy", "early_game", "F2", "balance_catalog.gd"):
        check(topic in doc, f"the sandbox doc covers {topic}")


def main() -> int:
    tests = [value for name, value in sorted(globals().items()) if name.startswith("test_")]
    for test in tests:
        before = len(_failures)
        test()
        status = "PASS" if len(_failures) == before else "FAIL"
        print(f"{status}  {test.__name__}")
    print()
    if _failures:
        print(f"{len(_failures)} failure(s):")
        for failure in _failures:
            print(f"FAIL  {failure}")
        return 1
    print(f"{_passed}/{_passed} checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
