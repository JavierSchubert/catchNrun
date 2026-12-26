"""Offline WP-21 checks — build panel rework (no Godot required).

HotkeyActionButton widget, `[Hotkey] Name` captions, inline destroy confirmation (no
ConfirmationDialog), direct tower picks 1-4, direct Heal Tower picks 1-2, W / C upgrade
keys (no U), 2x2 build grid with the Heal Tower slot,
AI art prompts, scene format sanity, docs.

Run:  python -m pytest tools/test/test_wp21_build_panel.py -q
  or: python tools/test/test_wp21_build_panel.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

WIDGET_GD = "ui/hud/widgets/hotkey_action_button.gd"
WIDGET_TSCN = "ui/hud/widgets/hotkey_action_button.tscn"
PANEL_GD = "ui/hud/building_panel/building_panel.gd"
PANEL_TSCN = "ui/hud/building_panel/building_panel.tscn"
PROMPTS = "assets/sprites/buttons/ai/PROMPTS.md"

EXPECTED_CAPTIONS = {
    "WallButton": "[W] Wall",
    "TowerButton": "[T] Tower",
    "MineButton": "[C] Mine",
    "HealTowerButton": "[H] Heal Tower",
    "UpgradeButton": "[W] Upgrade",
    "DestroyButton": "[D] Destroy",
    "YesButton": "[D] Yes",
    "NoButton": "[N] No",
}
## WP-33 R-6: the Tower / Heal Tower stat pick buttons are gone.
REMOVED_PICK_BUTTONS = (
    "PickDamageButton", "PickSpeedButton", "PickCritButton", "PickRangeButton",
    "PickHealAmountButton", "PickHealFrequencyButton",
)


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _nodes(tscn: str) -> list[dict]:
    """Split a .tscn into node blocks: header attrs + property lines."""
    blocks: list[dict] = []
    for match in re.finditer(r"^\[node (?P<head>[^\]]*)\]\n(?P<body>(?:(?!^\[).*\n?)*)", tscn, re.M):
        head = match.group("head")
        attrs = dict(re.findall(r'(\w+)=("[^"]*"|\S+)', head))
        attrs = {k: v.strip('"') for k, v in attrs.items()}
        props = {}
        for line in match.group("body").splitlines():
            if " = " in line:
                key, value = line.split(" = ", 1)
                props[key.strip()] = value.strip()
        blocks.append({"attrs": attrs, "props": props})
    return blocks


def _check_scene_format(rel: str) -> None:
    text = _read(rel)
    header = re.match(r"\[gd_scene load_steps=(\d+) format=3", text)
    ext = re.findall(r'^\[ext_resource [^\]]*id="([^"]+)"', text, re.M)
    sub = re.findall(r'^\[sub_resource [^\]]*id="([^"]+)"', text, re.M)
    if header is not None:
        assert int(header.group(1)) == len(ext) + len(sub) + 1, f"{rel}: load_steps mismatch"
    else:
        assert not ext and not sub, f"{rel}: resources but no load_steps"
    assert len(set(ext)) == len(ext), f"{rel}: duplicate ext_resource id"
    assert len(set(sub)) == len(sub), f"{rel}: duplicate sub_resource id"
    for path in re.findall(r'^\[ext_resource [^\]]*path="res://([^"]+)"', text, re.M):
        assert (ROOT / path).is_file(), f"{rel}: missing {path}"
    for ref in re.findall(r'ExtResource\("([^"]+)"\)', text):
        assert ref in ext, f"{rel}: unknown ExtResource {ref}"


def _unique_nodes(rel: str) -> set[str]:
    return {
        block["attrs"]["name"]
        for block in _nodes(_read(rel))
        if block["props"].get("unique_name_in_owner") == "true"
    }


def _onready_unique_refs(rel: str) -> set[str]:
    return set(re.findall(r"@onready\s+var\s+\w+[^=]*=\s*%([A-Za-z0-9_]+)", _read(rel)))


def test_widget_exists_and_shape() -> None:
    gd = _read(WIDGET_GD)
    assert "class_name HotkeyActionButton" in gd
    assert "extends Button" in gd
    for name in ("hotkey", "action_name", "detail_text", "icon_texture", "art_key"):
        assert f"@export var {name}" in gd, name
    ## Optional AI art slots are exported Texture2Ds.
    for name in ("art_icon", "frame_normal", "frame_hover", "frame_armed", "frame_disabled"):
        assert re.search(rf"@export var {name}: Texture2D", gd), name
    for style in ("button_normal_style", "button_hover_style", "button_accent_style", "button_accent_hover_style"):
        assert f"res://ui/styles/{style}.tres" in gd, style
        assert (ROOT / "ui" / "styles" / f"{style}.tres").is_file()
    assert "BuildingIcons.crystal_icon()" in gd
    assert "func format_caption" in gd and '"[%s] %s"' in gd
    assert "func set_cost" in gd and "func clear_cost" in gd
    ## States: normal / hover / disabled / armed (toggle pressed).
    for mode in ("DRAW_DISABLED", "DRAW_PRESSED", "DRAW_HOVER_PRESSED"):
        assert mode in gd
    for state in ('"normal"', '"hover"', '"pressed"', '"hover_pressed"', '"disabled"'):
        assert state in gd
    assert "FOCUS_NONE" in gd, "buttons must not steal Enter / Space from the hotkeys"
    assert "assets/sprites/buttons/ai/" in gd


def test_widget_scene() -> None:
    _check_scene_format(WIDGET_TSCN)
    tscn = _read(WIDGET_TSCN)
    assert 'type="Button"' in tscn
    assert "focus_mode = 0" in tscn
    uniques = _unique_nodes(WIDGET_TSCN)
    for name in ("TopIcon", "InlineIcon", "Caption", "Detail", "CostRow", "CostIcon", "CostLabel"):
        assert name in uniques, name
    ## Every label trims instead of growing: that is what stops horizontal overflow.
    for block in _nodes(tscn):
        if block["attrs"].get("name") in ("Caption", "Detail"):
            assert block["props"].get("text_overrun_behavior") == "3", block["attrs"]["name"]


def test_panel_scene_format_and_unique_names() -> None:
    _check_scene_format(PANEL_TSCN)
    uniques = _unique_nodes(PANEL_TSCN)
    for ref in _onready_unique_refs(PANEL_GD):
        assert ref in uniques, f"%{ref} needs unique_name_in_owner = true"


def test_panel_uses_widget_for_every_action() -> None:
    tscn = _read(PANEL_TSCN)
    assert 'path="res://ui/hud/widgets/hotkey_action_button.tscn"' in tscn
    ext_id = re.search(r'path="res://ui/hud/widgets/hotkey_action_button.tscn" id="([^"]+)"', tscn).group(1)
    blocks = {b["attrs"]["name"]: b for b in _nodes(tscn)}
    for name, caption in EXPECTED_CAPTIONS.items():
        block = blocks.get(name)
        assert block is not None, name
        assert block["attrs"].get("instance") == f'ExtResource("{ext_id}")', name
        hotkey = block["props"]["hotkey"].strip('"')
        action = block["props"]["action_name"].strip('"')
        assert f"[{hotkey}] {action}" == caption, f"{name}: [{hotkey}] {action} != {caption}"
    ## The script re-applies the same captions at _ready (configure()).
    gd = _read(PANEL_GD)
    for snippet in ('configure("W", "Upgrade")', 'configure("D", "Destroy")', 'configure("D", "Yes")', 'configure("N", "No")'):
        assert snippet in gd, snippet
    assert "PICK_NAMES" not in gd and "HEAL_PICK_NAMES" not in gd
    for name in REMOVED_PICK_BUTTONS:
        assert f'name="{name}"' not in tscn, name
    ## Old captions are gone.
    for old in ('"%s [%s]" % [short_name', '"Upgrade [%s]', '"Destroy [D]"', '"+%s%% Dmg"', '"Damage [1]"'):
        assert old not in gd and old not in tscn, old


def test_build_grid_two_by_two_with_heal_slot() -> None:
    tscn = _read(PANEL_TSCN)
    blocks = _nodes(tscn)
    grid = next(b for b in blocks if b["attrs"].get("name") == "Buttons")
    assert grid["props"].get("columns") == "2"
    children = [
        b["attrs"]["name"]
        for b in blocks
        if b["attrs"].get("parent") == "Margin/VBox/Content/BuildSection/Buttons"
    ]
    ## WP-27: the Research Center slot `[R] Research` follows the heal slot (third row).
    ## Below it the researched ones: Collector Hub, Crystal Extractor and the Extractor's tiers.
    assert children == ["WallButton", "TowerButton", "MineButton", "HealTowerButton", "ResearchCenterButton",
        "CollectorButton", "ExtractorButton", "TierGrid"], children
    ## WP-33 R-6: the UpgradeArea holds only the hint and the one Upgrade button.
    upgrade_children = [
        b["attrs"]["name"]
        for b in blocks
        if b["attrs"].get("parent", "").endswith("ActionsFooter/UpgradeArea")
    ]
    assert upgrade_children == ["UpgradeHint", "UpgradeButton"], upgrade_children
    ## Old separate cost rows / icon buttons are replaced by the widget.
    for old in ("WallCostLabel", "TowerCostLabel", "MineCostLabel", "UpgradeCostRow"):
        assert f'name="{old}"' not in tscn, old


def test_build_grid_fits_horizontally() -> None:
    """Estimate: longest caption at 18 px must fit one of the two grid columns."""
    panel = _read(PANEL_TSCN)
    width = float(re.search(r"custom_minimum_size = Vector2\((\d+)", panel).group(1))
    column = (width - 10 - 10 - 8) / 2  # margins 10 + 10, h_separation 8
    longest = max(EXPECTED_CAPTIONS.values(), key=len)
    estimate = len(longest) * 18 * 0.55 + 16 + 28  # glyphs + widget margins + style margins
    assert estimate <= column, f"{longest!r} ~{estimate:.0f}px > column {column:.0f}px"
    hud = _read("game/match/hud.gd")
    assert re.search(r"BUILDING_SIZE := Vector2\(\s*%d" % int(width), hud), "hud.gd BUILDING_SIZE matches the panel"


def test_inline_destroy_confirm() -> None:
    gd = _read(PANEL_GD)
    tscn = _read(PANEL_TSCN)
    for gone in ("ConfirmationDialog", "_ensure_destroy_dialog", "_destroy_dialog", "popup_centered"):
        assert gone not in gd, gone
    assert "Are you sure?" in tscn and "Are you sure?" in gd
    assert 'name="ConfirmRow"' in tscn
    assert "func _request_destroy_confirm" in gd
    assert "func _confirm_destroy" in gd
    assert "func _cancel_destroy_confirm" in gd
    assert "func is_destroy_confirm_open" in gd
    ## D / Enter confirm (D, D destroys), N / Esc cancel, swallowed in _input while open.
    input_fn = gd[gd.index("func _input("):gd.index("func _unhandled_input(")]
    assert "KEY_Y" not in _read("ui/hud/building_panel/building_panel.gd"), "Y no longer confirms"
    for key in ("KEY_D", "KEY_ENTER", "KEY_KP_ENTER", "KEY_N", "KEY_ESCAPE"):
        assert key in input_fn, key
    assert "set_input_as_handled" in input_fn
    ## Selection / mode change cancel.
    assert gd.count("_cancel_destroy_confirm()") >= 3
    assert "request_destroy" in gd


def test_runner_a_destroy_stays_instant() -> None:
    sel = _read("src/selection/selection_manager.gd")
    fn = sel[sel.index("func _request_destroy_building"):]
    fn = fn[: fn.index("\nfunc ", 1)]
    assert "request_destroy" in fn
    assert "confirm" not in fn.lower()


def test_plain_upgrade_for_every_kind() -> None:
    """WP-33 R-6: the stat picks are gone; every kind upgrades with its build key."""
    gd = _read(PANEL_GD)
    assert "_tower_upgrade_hotkey_pending" not in gd
    assert "_arm_tower_upgrade_hotkey" not in gd
    manage = gd[gd.index("func _handle_manage_hotkey"):gd.index("func _on_build_button_pressed")]
    assert "UPGRADE_HOTKEYS" in manage
    for old in ("TOWER_PICK_HOTKEYS", "HEAL_PICK_HOTKEYS", "BuildingDef.TowerPath", "BuildingDef.HealPath",
                "_on_pick_pressed", "_on_heal_pick_pressed"):
        assert old not in gd, old
    assert "KEY_U" not in gd
    ## Group selection: Upgrade loops over every managed structure, one plain request each.
    upgrade = gd[gd.index("func _on_upgrade_pressed"):gd.index("func _on_destroy_pressed")]
    assert "for building in _managed_buildings()" in upgrade
    assert "manager.request_upgrade(building.name)" in upgrade
    manager = _read("src/construction/construction_manager.gd")
    assert "func request_upgrade(building_name: String) -> void:" in manager


def test_contract_unchanged() -> None:
    gd = _read(PANEL_GD)
    assert "class_name BuildingPanel" in gd
    assert "func is_armed() -> bool:\n\treturn not _armed_key.is_empty()" in gd
    assert 'add_to_group("building_ui")' in gd
    assert "KEY_H" in gd and '"heal_tower"' in gd


def test_prompts_file() -> None:
    text = _read(PROMPTS)
    assert "256×96" in text and "128×128" in text
    assert "transparent" in text.lower()
    assert "crystal_assets_128" in text
    for frame in ("button_frame_normal.png", "button_frame_hover.png", "button_frame_armed.png", "button_frame_disabled.png"):
        assert frame in text, frame
        assert frame in _read(WIDGET_GD), frame
    for art_key in re.findall(r'art_key = "([^"]+)"', _read(PANEL_TSCN)):
        assert f"{art_key}_icon.png" in text, art_key


def test_headless_test_present() -> None:
    gd = _read("tests/hud/building_panel_wp21_test.gd")
    assert "is_destroy_confirm_open" in gd
    _check_scene_format("tests/hud/building_panel_wp21_test.tscn")


def test_docs() -> None:
    controls = _read("docs/controls.README.md")
    construction = _read("docs/construction.README.md")
    for text in (controls, construction):
        assert "[D] Yes" in text
        assert "Are you sure?" in text
        assert "HotkeyActionButton" in text
    assert "1`–`4" in controls or "1–4" in controls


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
    print(f"PASS: all {len(tests)} WP-21 offline checks")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
