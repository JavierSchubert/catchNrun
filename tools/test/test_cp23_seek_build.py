"""Offline CP-23 checks — Seek skill, build hotkeys, multi-select, mine cap (no Godot).

Run:  python -m pytest tools/test/test_cp23_seek_build.py -q
  or: python tools/test/test_cp23_seek_build.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from godot_resource import resource_values  # noqa: E402


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_skill_def_has_self_cooldown_duration() -> None:
    src = _read("src/skills/skill_def.gd")
    assert "SELF" in src
    assert "cooldown" in src
    assert "duration" in src


def test_seek_def_balance() -> None:
    seek = resource_values("balance/skills/seek.tres")
    assert seek["id"] == '"seek"'
    ## WP-32: Seek is ranked (Q); rank 1 = 6 s / 40 s cooldown, rank 5 = 10 s / 24 s.
    ## WP-43: it reveals a clicked area; value = radius 250 … 350 px.
    assert seek["max_rank"] == "5"
    assert seek["cooldown_per_rank"] == "PackedFloat64Array(40, 36, 32, 28, 24)"
    assert seek["duration_per_rank"] == "PackedFloat64Array(6, 7, 8, 9, 10)"
    assert seek["role"] == "0"  # HUNTER
    assert seek["target"] == "2"  # SkillDef.Target.POINT
    assert seek["value_per_rank"] == "PackedFloat64Array(250, 275, 300, 325, 350)"
    skill = _read("src/skills/seek_skill.gd")
    assert "class_name SeekSkill" in skill
    assert "can_cast" in skill
    assert "radius_at" in skill
    assert "gather_target_positions" not in skill  # WP-43: no more Runner positions


def test_unit_seek_rpc_and_hotkey() -> None:
    unit = _read("src/units/unit/unit.gd")
    assert "func request_seek" in unit
    assert "_server_cast_seek" in unit
    assert "_rpc_seek_started" in unit
    assert "_rpc_seek_targets" not in unit  # WP-43: no arrows, only the reveal
    assert "func _submit_seek(target: Vector2)" in unit
    ## WP-32: Q is Seek's cast key in HunterSkills.CAST_KEYS (Q / W / E / R), read by the unit.
    assert "HunterSkills.CAST_KEYS" in unit
    assert "const CAST_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R]" in _read("src/skills/hunter_skills.gd")
    assert "SeekPresentation" in unit


def test_seek_presentation_and_minimap_reveal() -> None:
    pres = _read("src/skills/seek_presentation.gd")
    assert "class_name SeekPresentation" in pres
    assert "func begin" in pres
    assert "caster_peer_id" in pres
    assert "reveal_visible_for_local_peer" in pres
    assert "func cast_at" in pres
    dots = _read("ui/hud/minimap/minimap_dots.gd")
    assert "_draw_seek_arrows" not in dots
    assert "_draw_seek_reveal" in dots
    assert "reveal_visible_for_local_peer" in dots
    vision = _read("src/vision/vision_system.gd")
    assert "SeekPresentation.reveal_visible_for_local_peer()" in vision


def test_hunter_skill_bar_wired() -> None:
    ## WP-32: the Seek button became slot Q of the Hunter skill bar Q / W / E / R.
    bar = _read("ui/hud/hunter_skill_bar.gd")
    assert "class_name HunterSkillBar" in bar
    assert "request_skill" in bar
    assert "SkillIcons" in bar
    assert "can_cast_skill" in bar
    slot = _read("ui/hud/widgets/skill_slot_button.gd")
    assert "class_name SkillSlotButton" in slot
    assert "func sweep_polygon" in slot
    assert "_draw_pips" in slot
    icons = _read("src/skills/skill_icons.gd")
    assert "class_name SkillIcons" in icons
    assert "skill_seek.png" in icons
    hud = _read("game/match/hud.tscn")
    assert "hunter_skill_bar.tscn" in hud
    assert "HunterSkillBar" in hud
    assert not (ROOT / "ui/hud/hunter_seek_panel.gd").exists()


def test_hunter_standard_regen() -> None:
    tres = _read("balance/units/hunter.tres")  # health_regeneration lives in a sub_resource
    assert re.search(r"health_regeneration = [1-9]", tres), "the Hunter regenerates (docs/stats.README.md)"
    assert float(resource_values("balance/units/hunter.tres")["regen_delay_after_damage"]) > 0.0
    role = _read("src/units/role_config.gd")
    assert "regen_delay_after_damage" in role
    unit = _read("src/units/unit/unit.gd")
    assert "_since_damage" in unit
    assert "_on_health_changed_for_regen" in unit


def test_build_hotkeys_and_destroy_d() -> None:
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert "KEY_W" in panel
    assert "KEY_T" in panel
    assert "KEY_C" in panel
    assert "KEY_D" in panel
    assert "_handle_build_hotkey" in panel
    assert "_handle_manage_hotkey" in panel
    assert "_request_destroy_confirm" in panel
    assert "_managed_buildings" in panel
    cam = _read("game/camera/match_camera.gd")
    # Since 2026-11-28 C never moves the camera, so no context check is needed.
    assert "KEY_C" not in cam


def test_multi_select_double_click() -> None:
    sel = _read("src/selection/selection_manager.gd")
    assert "selected_group" in sel
    assert "_own_buildings_of_kind" in sel
    assert "double_click" in sel
    assert "selected_buildings" in sel


def test_one_crystal_mine_cap() -> None:
    cm = _read("src/construction/construction_manager.gd")
    assert "owns_crystal_mine" in cm
    assert 'building_key == "crystal_mine"' in cm
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert ".is_capped(" in panel


def test_hunter_damage_crystals_wired() -> None:
    unit = _read("src/units/unit/unit.gd")
    ## Both melee paths pay through _award_hunter_crystals (Plunder multiplier, WP-32).
    assert "_award_hunter_crystals(applied)" in unit
    ## A structure pays what it is worth, not its late HP (BuildingDef.toughness).
    assert "_award_hunter_crystals(worth)" in unit
    assert "GameManager.award_damage_crystals" in unit
    gm = _read("autoloads/game_manager.gd")
    assert "func award_damage_crystals" in gm
    econ = resource_values("balance/rules/economy.tres")
    ## WP-32 H-14: the Hunter earns Crystals per point of damage; the rate is tuning.
    assert float(econ["hunter_crystals_per_damage"]) > 0.0


def test_docs_and_checkpoint() -> None:
    controls = _read("docs/controls.README.md")
    assert "Hunter Seek" in controls
    assert "W` | Arm" in controls or "W`" in controls
    construction = _read("docs/construction.README.md")
    assert "one Crystal Mine" in construction or "One Crystal Mine" in construction
    minimap = _read("docs/minimap.README.md")
    assert "Seek" in minimap
    cp = _read("tasks/checkpoints.README.md")
    assert "CP-23" in cp


def main() -> int:
    tests = [
        test_skill_def_has_self_cooldown_duration,
        test_seek_def_balance,
        test_unit_seek_rpc_and_hotkey,
        test_seek_presentation_and_minimap_reveal,
        test_hunter_skill_bar_wired,
        test_hunter_standard_regen,
        test_build_hotkeys_and_destroy_d,
        test_multi_select_double_click,
        test_one_crystal_mine_cap,
        test_hunter_damage_crystals_wired,
        test_docs_and_checkpoint,
    ]
    failed = 0
    for test in tests:
        try:
            test()
            print(f"PASS: {test.__name__}")
        except AssertionError as exc:
            failed += 1
            print(f"FAIL: {test.__name__}: {exc}")
        except Exception as exc:  # noqa: BLE001
            failed += 1
            print(f"ERROR: {test.__name__}: {exc}")
    if failed:
        print(f"{failed} failed")
        return 1
    print(f"All {len(tests)} passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
