"""Offline checks for tools/test/select_tests.py (the -Quick test selection). No Godot needed.

Builds a tiny fake project in a temp folder, so the rules are pinned independently of the
real game: direct references, one hop, no hop through autoloads or hubs, balance files,
docs, interactive scenes, project.godot and the smoke-test decision.

Run:  python tools/test/test_select_tests.py
"""

from __future__ import annotations

import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import select_tests  # noqa: E402

AUTOMATED = 'func _ready():\n\tget_tree().quit(0)\n'


def _project(files: dict[str, str]) -> Path:
    root = Path(tempfile.mkdtemp(prefix="select_tests_"))
    base = {
        "project.godot": '[autoload]\n\nGameManager="*res://autoloads/game_manager.gd"\n\n[display]\n',
        "autoloads/game_manager.gd": "extends Node\nvar economy := EconomyConfig.new()\n@rpc func sync(): pass\n",
        "src/economy/economy_config.gd": "class_name EconomyConfig\nextends Resource\n",
        "src/shop/shop_catalog.gd": "class_name ShopCatalog\n",
        "ui/hud/shop_panel.gd": "class_name ShopPanel\nvar c := ShopCatalog\n",
        "src/units/unit.gd": "class_name Unit\nvar c := ShopCatalog\n",
        "balance/buildings/tower.tres": '[ext_resource type="Script" path="res://src/economy/economy_config.gd"]\n',
        "src/buildings/tower.tscn": '[ext_resource path="res://balance/buildings/tower.tres"]\n',
        "tests/shop/shop_test.gd": "var s := ShopCatalog\n" + AUTOMATED,
        "tests/hud/panel_test.gd": "var p := ShopPanel\n" + AUTOMATED,
        "tests/towers/tower_test.gd": 'const T := preload("res://src/buildings/tower.tscn")\n' + AUTOMATED,
        "tests/balance/balance_data_test.gd": AUTOMATED,
        "tests/session/session_test.gd": "GameManager.sync()\n" + AUTOMATED,
        "tests/play/grid_test.gd": "func _ready():\n\tpass  # interactive, quits on Esc\n",
    }
    # Nine scenes that use Unit make it a hub (HUB_LIMIT = 8).
    for i in range(select_tests.HUB_LIMIT + 1):
        base[f"tests/units/unit{i}_test.gd"] = "var u: Unit\n" + AUTOMATED
    base.update(files)
    for rel, text in base.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        if rel.startswith("tests/") and rel.endswith(".gd"):
            path.with_suffix(".tscn").write_text(f'[ext_resource path="res://{rel}"]\n', encoding="utf-8")
    return root


def _scenes(root: Path, *changed: str) -> set[str]:
    return set(select_tests.select(list(changed), root)["scenes"])


def test_direct_class_reference_selects_the_scene():
    root = _project({})
    assert "tests/shop/shop_test.tscn" in _scenes(root, "src/shop/shop_catalog.gd")


def test_one_hop_reaches_a_panel_test():
    root = _project({})
    assert "tests/hud/panel_test.tscn" in _scenes(root, "src/shop/shop_catalog.gd"), \
        "ShopCatalog -> ShopPanel -> panel_test"


def test_no_hop_through_a_hub():
    root = _project({})
    selected = _scenes(root, "src/shop/shop_catalog.gd")
    assert not any("unit" in s for s in selected), f"Unit is a hub, got {sorted(selected)}"
    assert len(_scenes(root, "src/units/unit.gd")) >= select_tests.HUB_LIMIT + 1, \
        "a change to the hub itself selects all of its scenes"


def test_no_hop_through_an_autoload():
    root = _project({})
    selected = _scenes(root, "src/economy/economy_config.gd")
    assert "tests/session/session_test.tscn" not in selected, \
        "EconomyConfig is used by GameManager, which must not pull in every GameManager test"


def test_balance_file_reaches_tests_through_its_scene():
    root = _project({})
    selected = _scenes(root, "balance/buildings/tower.tres")
    assert "tests/towers/tower_test.tscn" in selected, "tower.tres -> tower.tscn -> tower_test"
    assert "tests/balance/balance_data_test.tscn" in selected, "balance/ always runs the data test"


def test_docs_and_assets_select_nothing():
    root = _project({})
    result = select_tests.select(["docs/economy.README.md", "assets/icon.png", "tasks/x.md"], root)
    assert result["scenes"] == [] and not result["smoke"]


def test_interactive_scenes_never_run():
    root = _project({})
    assert "tests/play/grid_test.tscn" not in select_tests.automated_scenes(root)


def test_project_godot_selects_everything():
    root = _project({})
    result = select_tests.select(["project.godot"], root)
    assert set(result["scenes"]) == set(select_tests.automated_scenes(root)) and result["smoke"]


def test_smoke_only_for_network_code():
    root = _project({})
    assert select_tests.select(["autoloads/game_manager.gd"], root)["smoke"], "@rpc code needs the smoke test"
    assert not select_tests.select(["src/shop/shop_catalog.gd"], root)["smoke"]


def test_changed_test_selects_itself():
    root = _project({})
    assert _scenes(root, "tests/shop/shop_test.gd") == {"tests/shop/shop_test.tscn"}


def test_uncovered_script_is_reported():
    root = _project({"src/lonely.gd": "class_name Lonely\n"})
    assert select_tests.select(["src/lonely.gd"], root)["uncovered"] == ["src/lonely.gd"]


def main() -> int:
    tests = [v for k, v in globals().items() if k.startswith("test_") and callable(v)]
    failed = 0
    for test in tests:
        try:
            test()
            print(f"PASS  {test.__name__}")
        except AssertionError as exc:
            failed += 1
            print(f"FAIL  {test.__name__}: {exc}")
        except Exception as exc:  # noqa: BLE001
            failed += 1
            print(f"ERROR {test.__name__}: {exc!r}")
    print(f"\n{len(tests) - failed}/{len(tests)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
