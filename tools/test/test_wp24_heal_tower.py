"""Offline WP-24 checks — Heal Tower (no Godot required).

Kind appended (never inserted), def / scene / preload wiring, host pulse `_tick_heal` via
`Building.repair`, HealPath picks (AMOUNT / FREQUENCY, host-validated like tower picks),
UI kind matches, docs, plus a Python mirror of the pulse rules fed from the real
`balance/buildings/heal_tower.tres`.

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
    assert [k.strip() for k in enum.split(",")] == ["WALL", "TOWER", "CRYSTAL_MINE", "HEAL_TOWER"]
    ## The stored ints of the existing defs must not move.
    assert "kind" not in _tres_values("balance/buildings/wall.tres")  # default 0 = WALL
    assert _tres_values("balance/buildings/tower.tres")["kind"] == "1"
    assert _tres_values("balance/buildings/crystal_mine.tres")["kind"] == "2"
    assert _tres_values("balance/buildings/heal_tower.tres")["kind"] == "3"


def test_def_fields_and_helper() -> None:
    src = _read("src/buildings/building_def.gd")
    for field in ("heal_radius", "heal_amount", "heal_interval", "heal_amount_per_pick", "heal_frequency_per_pick"):
        assert re.search(rf"@export var {field} := ", src), field
    ## The old continuous per-level model is gone.
    for gone in ("heal_per_second", "heal_growth"):
        assert gone not in src, gone
    assert "heal_amount * (1.0 + heal_amount_per_pick * maxi(amount_picks, 0))" in _func_body(src, "heal_amount_for_picks")
    assert "heal_interval / (1.0 + heal_frequency_per_pick * maxi(frequency_picks, 0))" in _func_body(src, "heal_interval_for_picks")


def test_heal_path_enum_is_separate_and_tower_path_untouched() -> None:
    src = _read("src/buildings/building_def.gd")
    tower = re.search(r"enum TowerPath \{([^}]*)\}", src).group(1)
    assert [k.strip() for k in tower.split(",")] == ["RANGED_DAMAGE", "ATTACK_SPEED", "CRIT", "ATTACK_RANGE"]
    heal = re.search(r"enum HealPath \{([^}]*)\}", src).group(1)
    assert [k.strip() for k in heal.split(",")] == ["AMOUNT", "FREQUENCY"]


def test_heal_picks_replicated_and_host_validated() -> None:
    src = _read("src/buildings/building.gd")
    assert "var heal_picks := PackedInt32Array([0, 0])" in src
    for fn in ("queue_heal_pick", "pending_heal_pick", "heal_pick_count", "is_valid_heal_pick", "current_heal_amount", "current_heal_interval"):
        assert f"func {fn}(" in src, fn
    complete = _func_body(src, "_complete_construction")
    assert "heal_picks[_pending_pick] += 1" in complete
    tscn = _read("src/buildings/building.tscn")
    assert 'NodePath(".:heal_picks")' in tscn
    cm = _read("src/construction/construction_manager.gd")
    upgrade = _func_body(cm, "_server_upgrade")
    assert "upgrade_requires_pick()" in upgrade and "is_valid_upgrade_pick(pick)" in upgrade
    ## Validation happens before the spend; the pick is queued only after it.
    assert upgrade.index("is_valid_upgrade_pick") < upgrade.index("try_spend_crystals") < upgrade.index("queue_upgrade_pick")


def test_heal_tower_def_values() -> None:
    _check_scene_format("balance/buildings/heal_tower.tres")
    v = _def_values("balance/buildings/heal_tower.tres")
    assert v["id"] == '"heal_tower"'
    assert v["footprint"] == "Vector2i(2, 2)"
    assert float(v["base_cost"]) == 30.0
    assert float(v["cost_growth"]) == 1.8
    assert int(v["max_level"]) == 20
    assert float(v["heal_radius"]) == 220.0
    assert float(v["heal_amount"]) == 6.0
    assert float(v["heal_interval"]) == 1.0
    assert float(v["heal_amount_per_pick"]) == 0.2
    assert float(v["heal_frequency_per_pick"]) == 0.2
    assert "heal_per_second" not in v and "heal_growth" not in v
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
    assert '"heal_tower": [' in icons
    assert "BuildingDef.Kind.HEAL_TOWER:\n\t\t\treturn \"heal_tower\"" in _func_body(icons, "key_for_kind")
    block = icons[icons.index('"heal_tower": ['):]
    block = block[: block.index("],")]
    for path in re.findall(r'preload\("res://([^"]+)"\)', block):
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
    assert ".repair(amount)" in pulse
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
    ## Never writes the shield.
    assert "shield" not in heal and "shield" not in pulse and "shield" not in targets


def test_pulse_heals_limited_targets() -> None:
    """One wall per pulse (most damaged first); more from heal_extra_target_levels."""
    src = _read("src/buildings/building.gd")
    assert "for structure in heal_pulse_targets():" in _func_body(src, "_heal_pulse")
    pulse = _func_body(src, "heal_pulse_targets")
    assert "heal_target_count()" in pulse and "sort_custom" in pulse
    v = _tres_values("balance/buildings/heal_tower.tres")
    assert v["heal_extra_target_levels"] == "PackedInt32Array(10, 18)"


def test_ui_and_vision_kind_matches() -> None:
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert '"heal_tower"' in panel and "KEY_H" in panel
    assert "BuildingDef.Kind.HEAL_TOWER:\n\t\t\treturn \"heal_tower\"" in _func_body(panel, "_build_key_for_kind")
    for fn in ("_bind_building_stat_rows", "_upgrade_hotkey_label"):
        assert "BuildingDef.Kind.HEAL_TOWER" in _func_body(panel, fn), fn
    ## Heal Tower upgrades are picks only: own pick grid, no plain Upgrade button, no H upgrade.
    area = _func_body(panel, "_refresh_upgrade_area")
    assert "var is_heal_tower := def.kind == BuildingDef.Kind.HEAL_TOWER" in area
    assert "_upgrade_button.visible = not is_tower and not is_heal_tower" in area
    assert "_heal_pick_grid.visible = is_heal_tower" in area
    assert 'HEAL_PICK_NAMES := ["Amount", "Frequency"]' in panel
    assert "heal_per_second" not in panel
    rows = _func_body(panel, "_bind_building_stat_rows")
    assert "current_heal_amount()" in rows and "current_heal_interval()" in rows
    assert "HealTargetsText.radius_and_targets(building)" in rows, "radius row also shows the target count"
    shared = _read("src/buildings/heal_targets_text.gd")
    assert "def.heal_radius" in shared and "heal_target_count()" in shared and "next_heal_target_level" in shared
    sel = _read("ui/hud/selection_panel/selection_panel.gd")
    body = _func_body(sel, "_bind_building_stat_values")
    assert "BuildingDef.Kind.HEAL_TOWER" in body
    assert "current_heal_amount()" in body and "current_heal_interval()" in body
    assert "HealTargetsText.radius_and_targets(building)" in body
    assert "heal_per_second" not in sel
    layer = _read("src/vision/last_known_building_layer.gd")
    assert "BuildingDef.Kind.HEAL_TOWER: Color(" in layer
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
    amount_step = float(v["heal_amount_per_pick"])
    frequency_step = float(v["heal_frequency_per_pick"])

    def amount_for(picks: int) -> float:
        return amount * (1.0 + amount_step * max(picks, 0))

    def interval_for(picks: int) -> float:
        return interval / (1.0 + frequency_step * max(picks, 0))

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
    ## Lv 1 keeps the old 6 HP/s.
    assert math.isclose(amount_for(0) / interval_for(0), 6.0)
    assert math.isclose(amount_for(1), 7.2)
    assert math.isclose(interval_for(1), 1.0 / 1.2)
    assert math.isclose(amount_for(3), 6.0 * 1.6), "picks sum, never compound"
    assert pulses(5.0, 1.0 / 60.0, interval_for(0)) == 5
    assert pulses(5.05, 1.0 / 60.0, interval_for(1)) == 6
    ## A Lv 1 wall (250 HP) refills from half in a reasonable time at Lv 1.
    assert 5.0 <= 125.0 / (amount_for(0) / interval_for(0)) <= 60.0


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
        "_test_amount_pick",
        "_test_frequency_pick",
        "_test_upgrade_requires_a_heal_pick",
    ):
        assert f"func {name}" in gd, name
    assert 'print("PASS: heal tower")' in gd and "get_tree().quit(" in gd
    ps1 = _read("scripts/test/heal_tower_test.ps1")
    assert "res://tests/construction/heal_tower_test.tscn" in ps1


def test_docs() -> None:
    construction = _read("docs/construction.README.md")
    assert "### 5.1. Heal Tower" in construction
    assert "heal_radius" in construction and "repair()" in construction
    assert "HealPath" in construction and "heal_interval" in construction
    assert "heal_per_second" not in construction
    economy = _read("docs/economy.README.md")
    assert "| Heal Tower | 30 | ×1.8 | 20 |" in economy
    assert "heal_per_second" not in economy and "heal_growth" not in economy
    controls = _read("docs/controls.README.md")
    assert "`[1] Amount`" in controls and "`[2] Frequency`" in controls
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
