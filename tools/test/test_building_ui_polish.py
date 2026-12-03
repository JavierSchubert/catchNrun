"""Offline checks for building/manage UI polish (no Godot)."""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_menu_scenes_exist() -> None:
    for rel in (
        "ui/hud/menus/build_menu.tscn",
        "ui/hud/menus/manage_menu.tscn",
        "ui/hud/menus/selection_menu.tscn",
    ):
        assert (ROOT / rel).is_file(), rel


def test_building_panel_layout_polish() -> None:
    tscn = _read("ui/hud/building_panel/building_panel.tscn")
    assert 'name="StatsGrid"' in tscn
    assert "columns = 2" in tscn
    assert 'name="ActionsFooter"' in tscn
    assert 'name="FooterSpacer"' in tscn
    assert "DestroyButton" in tscn and "ActionsFooter" in tscn
    info = tscn.split('name="InfoLabel"')[1].split("[node")[0]
    assert "visible = false" in info
    gd = _read("ui/hud/building_panel/building_panel.gd")
    assert "_upgrade_delta_text" in gd
    assert 'Manage selected' not in gd
    assert "Select a structure to build" not in gd
    ## WP-21: captions are `[Hotkey] Name` via HotkeyActionButton; cost lives in its cost row.
    assert "hotkey_action_button.tscn" in tscn
    assert "set_cost(" in gd


def test_skill_bar_nested_in_selection() -> None:
    hud = _read("game/match/hud.gd")
    assert "_nest_skill_bar_into_selection" in hud
    sel = _read("ui/hud/selection_panel/selection_panel.tscn")
    assert 'name="SkillSlot"' in sel


def test_settings_dock_top() -> None:
    settings = _read("ui/widgets/settings_menu/settings_menu.tscn")
    dock = settings.split('[node name="ButtonDock"')[1].split("[node")[0]
    assert "offset_top = 12.0" in dock
    assert "offset_bottom = 92.0" in dock
    assert "anchor_top = 0.0" in dock
    assert "anchor_bottom = 0.0" in dock
    assert "anchors_preset = 1" in dock
    assert "anchor_top = 0.5" not in dock
    gd = _read("ui/widgets/settings_menu/settings_menu.gd")
    assert "_dock_top_right" in gd
    assert "PRESET_TOP_RIGHT" in gd


def test_mine_upgrade_delta_no_hp() -> None:
    gd = _read("ui/hud/building_panel/building_panel.gd")
    delta_fn = gd.split("func _upgrade_delta_text")[1].split("func ")[0]
    mine_branch = delta_fn.split("BuildingDef.Kind.CRYSTAL_MINE:")[1].split("_:")[0]
    assert "+%s / %ss" in mine_branch
    assert "HP" not in mine_branch
    assert "hp_for_level" not in mine_branch


def test_upgrade_button_keeps_height() -> None:
    gd = _read("ui/hud/building_panel/building_panel.gd")
    ## WP-21: fixed height comes from the widget's min_height; "Upgrading…" moves to the
    ## name + detail line instead of a two-line caption.
    assert '"Upgrading…"' in gd and '"to Lv %d"' in gd
    tscn = _read("ui/hud/building_panel/building_panel.tscn")
    upgrade = tscn.split('[node name="UpgradeButton"')[1].split("[node")[0]
    assert "custom_minimum_size = Vector2(0, 72)" in upgrade
    assert "min_height = 72.0" in upgrade


def test_seek_caster_only() -> None:
    seek = _read("src/skills/seek_presentation.gd")
    assert "caster_peer_id" in seek
    assert "reveal_visible_for_local_peer" in seek
    dots = _read("ui/hud/minimap/minimap_dots.gd")
    assert "reveal_visible_for_local_peer" in dots
    unit = _read("src/units/unit/unit.gd")
    assert "SeekPresentation.begin(duration, cooldown, peer_id, center, radius)" in unit


def test_match_timer_above_minimap() -> None:
    assert (ROOT / "ui/hud/match_timer/match_timer.tscn").is_file()
    assert (ROOT / "ui/hud/match_timer/match_timer.gd").is_file()
    gd = _read("ui/hud/match_timer/match_timer.gd")
    assert "match_elapsed_clock" in gd
    hud = _read("game/match/hud.gd")
    assert "TIMER_SIZE" in hud
    assert "_match_timer" in hud
    tscn = _read("game/match/hud.tscn")
    assert "match_timer.tscn" in tscn
    gm = _read("autoloads/game_manager.gd")
    assert "match_elapsed" in gm
    assert "match_elapsed_clock" in gm


def test_manage_upgrade_hotkeys_and_destroy_confirm() -> None:
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert "_handle_manage_hotkey" in panel
    ## WP-33 R-6: every kind upgrades with its build key (W / T / C / H); no stat picks.
    assert "_arm_tower_upgrade_hotkey" not in panel
    assert "_request_destroy_confirm" in panel
    assert "ConfirmationDialog" not in panel
    assert "_upgrade_hotkey_label" in panel
    hotkeys = panel.split("const UPGRADE_HOTKEYS")[1].split("}")[0]
    for line in ("KEY_W: BuildingDef.Kind.WALL", "KEY_T: BuildingDef.Kind.TOWER",
                 "KEY_C: BuildingDef.Kind.CRYSTAL_MINE", "KEY_H: BuildingDef.Kind.HEAL_TOWER"):
        assert line in hotkeys, line
    assert "KEY_U" not in panel
    assert "TOWER_PICK_HOTKEYS" not in panel and "HEAL_PICK_HOTKEYS" not in panel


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
            print(f"ERROR {test.__name__}: {exc}")
    print(f"\n{len(tests) - failed}/{len(tests)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
