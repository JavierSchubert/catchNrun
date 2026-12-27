"""Offline WP-24 checks — Heal Tower (no Godot required).

Kind appended (never inserted), def / scene / preload wiring, host pulse `_tick_heal` via
`Building.repair`, WP-33 R-4 (one target per pulse, +15 % heal per level, plain upgrade —
the HealPath picks are gone), UI kind matches, docs, plus a Python mirror of the pulse rules
fed from the real `balance/buildings/heal_tower.tres`.

Run:  python -m pytest tools/test/test_wp24_heal_tower.py -q
  or: python tools/test/test_wp24_heal_tower.py
"""

from __future__ import annotations

import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from godot_resource import resource_values  # noqa: E402


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _tres_values(rel: str) -> dict[str, str]:
    text = _read(rel)
    body = text[text.index("[resource]"):]
    return dict(re.findall(r"^(\w+) = (.+)$", body, re.M))


def _def_values(rel: str) -> dict[str, str]:
    """Values Godot loads (script defaults + .tres); see tools/test/godot_resource.py."""
    return resource_values(rel)

def _func_body(source: str, name: str) -> str:
    start = source.index(f"func {name}(")
    nxt = source.find("\nfunc ", start + 1)
    return source[start: nxt if nxt != -1 else len(source)]


def _check_scene_format(rel: str) -> None:
    text = _read(rel)
    header = re.match(r"\[gd_(?:scene|resource) (?:type=\"\w+\" )?(?:script_class=\"\w+\" )?(?:load_steps=(\d+) )?format=3", text)
    assert header is not None, f"{rel}: bad header"
    ext = re.findall(r'^\[ext_resource [^\]]*id="([^"]+)"', text, re.M)
    sub = re.findall(r'^\[sub_resource [^\]]*id="([^"]+)"', text, re.M)
    if header.group(1) is not None:
        assert int(header.group(1)) == len(ext) + len(sub) + 1, f"{rel}: load_steps mismatch"
    assert len(set(ext)) == len(ext), f"{rel}: duplicate ext id"
    for path in re.findall(r'^\[ext_resource [^\]]*path="res://([^"]+)"', text, re.M):
        assert (ROOT / path).is_file(), f"{rel}: missing {path}"
    for ref in re.findall(r'ExtResource\("([^"]+)"\)', text):
        assert ref in ext, f"{rel}: unknown ExtResource {ref}"


def test_kind_is_append_only() -> None:
    src = _read("src/buildings/building_def.gd")
    enum = re.search(r"enum Kind \{([^}]*)\}", src).group(1)
    assert [k.strip() for k in enum.split(",")] == ["WALL", "TOWER", "CRYSTAL_MINE", "HEAL_TOWER", "RESEARCH_CENTER",
        "CRYSTAL_EXTRACTOR", "COLLECTOR_HUB"]
    ## The stored ints of the existing defs must not move.
    assert "kind" not in _tres_values("balance/buildings/wall.tres")  # default 0 = WALL
    assert _tres_values("balance/buildings/tower.tres")["kind"] == "1"
    assert _tres_values("balance/buildings/crystal_mine.tres")["kind"] == "2"
    assert _tres_values("balance/buildings/heal_tower.tres")["kind"] == "3"


def test_def_fields_and_helper() -> None:
    src = _read("src/buildings/building_def.gd")
    for field in ("heal_radius", "heal_amount", "heal_interval", "heal_amount_growth"):
        assert re.search(rf"@export var {field} := ", src), field
    ## The old continuous per-level model and the WP-24 picks are gone (WP-33 R-4).
    for gone in ("heal_per_second", "heal_amount_per_pick", "heal_frequency_per_pick",
                 "heal_amount_for_picks", "heal_interval_for_picks", "heal_extra_target_levels"):
        assert gone not in src, gone
    assert "heal_amount * pow(heal_amount_growth, maxi(level, 1) - 1)" in _func_body(src, "heal_amount_for_level")


def test_pick_enums_are_gone() -> None:
    """WP-33 R-3 / R-4: neither Towers nor Heal Towers have stat picks any more."""
    src = _read("src/buildings/building_def.gd")
    assert "enum TowerPath" not in src and "enum HealPath" not in src
    building = _read("src/buildings/building.gd")
    for gone in ("tower_picks", "heal_picks", "queue_heal_pick", "is_valid_upgrade_pick", "upgrade_requires_pick"):
        assert gone not in building, gone
    tscn = _read("src/buildings/building.tscn")
    assert 'NodePath(".:heal_picks")' not in tscn and 'NodePath(".:tower_picks")' not in tscn


def test_heal_tower_upgrade_is_plain() -> None:
    src = _read("src/buildings/building.gd")
    assert "def.heal_amount_for_level(level)" in _func_body(src, "current_heal_amount")
    assert "def.heal_interval" in _func_body(src, "current_heal_interval")
    cm = _read("src/construction/construction_manager.gd")
    upgrade = _func_body(cm, "_server_upgrade")
    assert "pick" not in upgrade
    assert upgrade.index("can_upgrade()") < upgrade.index("GameManager.try_spend(") < upgrade.index("begin_upgrade()")


def test_heal_tower_def_values() -> None:
    _check_scene_format("balance/buildings/heal_tower.tres")
    v = _def_values("balance/buildings/heal_tower.tres")
    assert v["id"] == '"heal_tower"'
    assert v["footprint"] == "Vector2i(2, 2)"
    ## The numbers are tuning (sandbox / .tres); the check only keeps them usable.
    assert float(v["base_cost"]) > 0.0
    assert float(v["cost_growth"]) >= 1.0, "a level never gets cheaper"
    assert int(v["max_level"]) >= 1
    assert float(v["heal_radius"]) > 0.0
    assert float(v["heal_amount"]) > 0.0
    assert float(v["heal_interval"]) > 0.0
    assert float(v["heal_amount_growth"]) >= 1.0, "heal never shrinks per level"
    assert "heal_per_second" not in v and "heal_amount_per_pick" not in v
    assert float(v["base_hp"]) > 0.0, "HealthComponent.setup(0.0) trap"


def test_heal_tower_scene() -> None:
    _check_scene_format("src/buildings/heal_tower.tscn")
    text = _read("src/buildings/heal_tower.tscn")
    assert 'path="res://src/buildings/building.tscn"' in text
    assert 'path="res://balance/buildings/heal_tower.tres"' in text
    assert re.search(r'\[node name="HealTower" instance=ExtResource\("1_building"\)\]', text)


def test_construction_manager_wiring() -> None:
    cm = _read("src/construction/construction_manager.gd")
    assert 'const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")' in cm
    assert 'const HEAL_TOWER_DEF: BuildingDef = preload("res://balance/buildings/heal_tower.tres")' in cm
    assert '"heal_tower":\n\t\t\treturn HEAL_TOWER_SCENE' in _func_body(cm, "scene_for")
    assert '"heal_tower":\n\t\t\treturn HEAL_TOWER_DEF' in _func_body(cm, "def_for")


def test_building_icons() -> None:
    icons = _read("src/buildings/building_icons.gd")
    assert "BuildingDef.Kind.HEAL_TOWER:\n\t\t\treturn \"heal_tower\"" in _func_body(icons, "key_for_kind")
    pictures = _read("ui/widgets/model_pictures.gd")
    block = pictures[pictures.index('"heal_tower": ['):]
    paths = re.findall(r'preload\("res://([^"]+)"\)', block[: block.index("]")])
    assert paths
    for path in paths:
        assert (ROOT / path).is_file(), path


def test_tick_heal_host_only_via_repair() -> None:
    src = _read("src/buildings/building.gd")
    active = _func_body(src, "_tick_active")
    assert "BuildingDef.Kind.HEAL_TOWER:\n\t\t\t_tick_heal(delta)" in active
    ## _tick_active is only reached from server_tick, which _physics_process gates on the host.
    assert src.count("_tick_active(delta)") == 2
    assert "_tick_active(delta)" in _func_body(src, "server_tick")
    physics = _func_body(src, "_physics_process")
    assert "if _is_net_server():\n\t\tserver_tick(delta)" in physics
    heal = _func_body(src, "_tick_heal")
    assert "current_heal_interval()" in heal and "current_heal_amount()" in heal
    assert "while _heal_pulse_timer >= interval" in heal
    pulse = _func_body(src, "_heal_pulse")
    assert ".repair(amount * structure.toughness())" in pulse
    assert "heal_per_second" not in src and "_flush_heal_numbers" not in src
    targets = _func_body(src, "heal_targets")
    for snippet in (
        "owner_peer_id != owner_peer_id",
        "State.UNDER_CONSTRUCTION",
        "is_damaged()",
        "def.heal_radius",
        "structure.def == null",
        "structure == self",
    ):
        assert snippet in targets, snippet
    assert "Kind.WALL" not in targets, "every own structure is healed, not only Walls"
    assert "FloatingNumber.Kind.REGEN" in pulse and "healed >= 1.0" in pulse
    ## The shield is touched only through the Shield Restore research (WP-27): the pulse refills
    ## it by BaseResearchEffects.shield_restore_share, and only then a dented shield is a target.
    assert "shield" not in heal
    assert "BaseResearchEffects.shield_restore_share(owner_peer_id)" in pulse
    assert "if shield_share > 0.0" in pulse
    assert "BaseResearchEffects.shield_restore_share(owner_peer_id) > 0.0" in targets


def test_pulse_heals_one_target() -> None:
    """WP-33 R-4: one structure per pulse at every level (focus first, else the nearest)."""
    src = _read("src/buildings/building.gd")
    assert "for structure in heal_pulse_targets():" in _func_body(src, "_heal_pulse")
    pulse = _func_body(src, "heal_pulse_targets")
    assert "heal_target_count()" in pulse and "sort_custom" in pulse
    assert "return 1" in _func_body(src, "heal_target_count")
    v = _tres_values("balance/buildings/heal_tower.tres")
    assert "heal_extra_target_levels" not in v


def test_ui_and_vision_kind_matches() -> None:
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert '"heal_tower"' in panel and "KEY_H" in panel
    assert "BuildingDef.Kind.HEAL_TOWER:\n\t\t\treturn \"heal_tower\"" in _func_body(panel, "_build_key_for_kind")
    ## The upgrade key comes from UPGRADE_HOTKEYS (checked below); the tooltip names the kind.
    for fn in ("_bind_building_stat_rows", "_upgrade_tooltip_for", "_upgrade_delta_text"):
        assert "BuildingDef.Kind.HEAL_TOWER" in _func_body(panel, fn), fn
    ## WP-33 R-6: the Heal Tower has the plain Upgrade button with its build key H.
    area = _func_body(panel, "_refresh_upgrade_area")
    assert "_upgrade_button.visible = true" in area
    assert "_heal_pick_grid" not in panel and "HEAL_PICK_NAMES" not in panel
    assert "KEY_H: BuildingDef.Kind.HEAL_TOWER" in panel
    assert "heal_per_second" not in panel
    rows = _func_body(panel, "_bind_building_stat_rows")
    assert "current_heal_amount()" in rows and "current_heal_interval()" in rows
    assert "HealTargetsText.radius_and_targets(building)" in rows, "radius row also shows the target count"
    shared = _read("src/buildings/heal_targets_text.gd")
    assert "def.heal_radius" in shared and "heal_target_count()" in shared
    assert "next_heal_target_level" not in shared
    sel = _read("ui/hud/selection_panel/selection_panel.gd")
    body = _func_body(sel, "_bind_building_stat_values")
    assert "BuildingDef.Kind.HEAL_TOWER" in body
    assert "current_heal_amount()" in body and "current_heal_interval()" in body
    assert "HealTargetsText.radius_and_targets(building)" in body
    assert "heal_per_second" not in sel
    ## Live, remembered and previewed structures are all built from this list.
    assert 'BuildingDef.Kind.HEAL_TOWER: &"heal_tower"' in _read("src/world3d/structure_model.gd")
    ## Every file that has a CRYSTAL_MINE match arm also handles HEAL_TOWER.
    for path in list((ROOT / "src").rglob("*.gd")) + list((ROOT / "ui").rglob("*.gd")):
        text = path.read_text(encoding="utf-8")
        if re.search(r"^\s*BuildingDef\.Kind\.CRYSTAL_MINE:", text, re.M):
            assert "BuildingDef.Kind.HEAL_TOWER" in text, f"{path.relative_to(ROOT)} misses HEAL_TOWER"


def _heal_targets(tower: dict, walls: list[dict], radius: float) -> list[dict]:
    out = []
    for wall in walls:
        ## Every own structure kind is healed (never the Heal Tower itself).
        if wall.get("self") or wall["owner"] != tower["owner"]:
            continue
        if wall["state"] == "under_construction" or wall["hp"] >= wall["max"] - 0.01:
            continue
        if math.dist(tower["pos"], wall["pos"]) > radius:
            continue
        out.append(wall)
    return out


def test_python_mirror_of_heal_rules() -> None:
    v = _def_values("balance/buildings/heal_tower.tres")
    radius = float(v["heal_radius"])
    amount = float(v["heal_amount"])
    interval = float(v["heal_interval"])
    growth = float(v["heal_amount_growth"])

    def amount_for(level: int) -> float:
        return amount * growth ** (max(level, 1) - 1)

    def pulses(seconds: float, step: float, pulse_interval: float) -> int:
        timer, count = 0.0, 0
        t = 0.0
        while t < seconds - 1e-9:
            timer += step
            t += step
            while timer >= pulse_interval:
                timer -= pulse_interval
                count += 1
        return count

    tower = {"owner": 1, "pos": (0.0, 0.0)}
    walls = [
        {"name": "own", "kind": "wall", "owner": 1, "state": "idle", "hp": 150.0, "max": 250.0, "pos": (120.0, 0.0)},
        {"name": "foreign", "kind": "wall", "owner": 2, "state": "idle", "hp": 150.0, "max": 250.0, "pos": (60.0, 0.0)},
        {"name": "far", "kind": "wall", "owner": 1, "state": "idle", "hp": 150.0, "max": 250.0, "pos": (radius + 40.0, 0.0)},
        {"name": "building", "kind": "wall", "owner": 1, "state": "under_construction", "hp": 150.0, "max": 250.0, "pos": (60.0, 0.0)},
        {"name": "full", "kind": "wall", "owner": 1, "state": "idle", "hp": 250.0, "max": 250.0, "pos": (60.0, 0.0)},
        {"name": "tower", "kind": "tower", "owner": 1, "state": "idle", "hp": 100.0, "max": 300.0, "pos": (60.0, 0.0)},
        {"name": "upgrading", "kind": "wall", "owner": 1, "state": "upgrading", "hp": 150.0, "max": 250.0, "pos": (0.0, 60.0)},
    ]
    names = [w["name"] for w in _heal_targets(tower, walls, radius)]
    assert names == ["own", "tower", "upgrading"], names
    ## Lv 1 keeps the old 6 HP/s; each level x1.2, compounding (rebalance 2026-12-02).
    assert math.isclose(amount_for(1) / interval, 6.0)
    assert math.isclose(amount_for(2), 7.2)
    assert math.isclose(amount_for(3), 6.0 * 1.2 ** 2), "the level growth compounds"
    assert pulses(5.0, 1.0 / 60.0, interval) == 5
    ## A Lv 1 wall (250 HP) refills from half in a reasonable time at Lv 1.
    assert 5.0 <= 125.0 / (amount_for(1) / interval) <= 60.0


def test_tests_and_runner_exist() -> None:
    _check_scene_format("tests/construction/heal_tower_test.tscn")
    gd = _read("tests/construction/heal_tower_test.gd")
    for name in (
        "_test_heals_damaged_own_wall_in_range",
        "_test_ignores_foreign_wall",
        "_test_ignores_out_of_range_wall",
        "_test_never_restores_the_shield",
        "_test_ignores_wall_under_construction",
        "_test_pulse_timing",
        "_test_heal_grows_per_level",
        "_test_upgrade_is_plain",
        "_test_always_one_target",
    ):
        assert f"func {name}" in gd, name
    assert 'print("PASS: heal tower")' in gd and "get_tree().quit(" in gd
    assert (ROOT / "tests/construction/heal_tower_test.tscn").is_file()


def test_docs() -> None:
    construction = _read("docs/construction.README.md")
    assert "### 5.1. Heal Tower" in construction
    assert "heal_radius" in construction and "repair()" in construction
    assert "heal_amount_growth" in construction and "heal_interval" in construction
    assert "HealPath" not in construction and "heal_per_second" not in construction
    economy = _read("docs/economy.README.md")
    assert "| Heal Tower | 300 | ×1.35 | 12 |" in economy
    assert "heal_per_second" not in economy
    controls = _read("docs/controls.README.md")
    assert "`[1] Amount`" not in controls and "`[2] Frequency`" not in controls
    assert "`[H] Upgrade`" in controls
    assert "`[U] Upgrade`" not in controls


def main() -> int:
    tests = [v for k, v in globals().items() if k.startswith("test_") and callable(v)]
    failed = 0
    for fn in tests:
        try:
            fn()
            print(f"PASS: {fn.__name__}")
        except Exception as exc:  # noqa: BLE001
            failed += 1
            print(f"FAIL: {fn.__name__}: {exc!r}")
    if failed:
        print(f"{failed} failed")
        return 1
    print(f"PASS: all {len(tests)} WP-24 offline checks")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
