"""Offline WP-22 checks — shared StatUpgradeCard for level-up + shop (no Godot).

Run:  python tools/test/test_wp22_cards.py
  or: python -m pytest tools/test/test_wp22_cards.py -q
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CARD_GD = "ui/hud/widgets/stat_upgrade_card.gd"
CARD_TSCN = "ui/hud/widgets/stat_upgrade_card.tscn"
RARITY_NAMES = ("Basic", "Advanced", "Rare", "Legendary")


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _load_steps_ok(tscn: str) -> bool:
    header = re.search(r"load_steps=(\d+)", tscn)
    count = tscn.count("[ext_resource ") + tscn.count("[sub_resource ") + 1
    return header is None or int(header.group(1)) == count


def _unique_nodes(tscn: str) -> set[str]:
    names = set()
    for block in tscn.split("[node ")[1:]:
        name = re.match(r'name="([^"]+)"', block)
        if name and "unique_name_in_owner = true" in block.split("\n[")[0]:
            names.add(name.group(1))
    return names


def test_card_widget_exists() -> None:
    gd = _read(CARD_GD)
    assert "class_name StatUpgradeCard" in gd
    assert "extends Button" in gd, "card emits Button.pressed"
    for api in (
        "func set_stat(stat: int, value: float, is_percent: bool)",
        "func set_value_range(value_range: Vector2)",
        "func set_accent(color: Color, glow: bool = false)",
        "func set_cost(cost: float, affordable: bool)",
        "func set_level(level: int)",
        "func set_placeholder(message: String)",
    ):
        assert api in gd, api
    assert "StatIcons.format_amount" in gd
    assert "StatIcons.format_range" in gd
    assert "StatIcons.display_name" in gd
    assert "AFFORD_COLOR if _affordable else UNAFFORD_COLOR" in gd


def test_card_scene_layout() -> None:
    tscn = _read(CARD_TSCN)
    assert _load_steps_ok(tscn)
    assert 'path="res://ui/hud/widgets/stat_upgrade_card.gd"' in tscn
    assert "custom_minimum_size = Vector2(200, 260)" in tscn
    order = ["Icon", "NameLabel", "BonusLabel", "RangeLabel", "Footer"]
    positions = [tscn.index(f'[node name="{name}"') for name in order]
    assert positions == sorted(positions), "icon, name, bonus, range, footer from top to bottom"
    # Every %Name the script reaches is unique_name_in_owner in the scene.
    referenced = set(re.findall(r"%([A-Za-z]+)", _read(CARD_GD)))
    referenced.discard("d")  # "%d" format strings
    missing = referenced - _unique_nodes(tscn)
    assert not missing, f"missing unique_name_in_owner: {missing}"
    # Big bonus line, readable fonts.
    sizes = {
        name: int(re.search(r"font_size = (\d+)", tscn.split(f'[node name="{name}"')[1].split("[node")[0]).group(1))
        for name in ("NameLabel", "BonusLabel", "RangeLabel", "LevelLabel")
    }
    assert all(size >= 16 for size in sizes.values()), sizes
    assert sizes["BonusLabel"] >= 28, sizes


def test_no_rarity_text_in_card() -> None:
    for rel in (CARD_GD, CARD_TSCN):
        text = _read(rel)
        for rarity in RARITY_NAMES:
            assert rarity not in text, f"{rel} mentions {rarity}"
    panel = _read("ui/hud/hunter_upgrade_panel.gd")
    assert "rarity_name" not in panel, "level-up panel never prints rarity names"
    ## WP-32: the card colour is the skill colour (former rarity palette), never text.
    assert "HunterSkills.COLORS[index]" in panel, "skills are told apart by colour"


def test_shared_format_helper() -> None:
    icons = _read("src/stats/stat_icons.gd")
    assert "static func format_bonus(stat: int, value: float, is_percent: bool) -> String:" in icons
    assert "static func format_amount(stat: int, value: float, is_percent: bool) -> String:" in icons
    assert "static func format_range(stat: int, value_range: Vector2, is_percent: bool) -> String:" in icons
    shop = _read("src/shop/shop_catalog.gd")
    body = shop.split("static func format_bonus")[1].split("static func ")[0]
    assert "StatIcons.format_bonus(" in body and "short_number" not in body


def test_upgrade_panel_uses_skill_cards() -> None:
    """WP-32: one compact card per skill Q / W / E / R in the same 548x200 popup."""
    tscn = _read("ui/hud/hunter_upgrade_panel.tscn")
    assert _load_steps_ok(tscn)
    assert 'path="res://ui/hud/widgets/stat_upgrade_card.tscn"' in tscn
    for name in ("ChoiceOne", "ChoiceTwo", "ChoiceThree", "ChoiceFour"):
        block = tscn.split(f'[node name="{name}"')[1].split("[node")[0]
        assert 'instance=ExtResource("3_card")' in block, name
        assert "unique_name_in_owner = true" in block, name
        ## Compact cards so the popup matches the 200 px selection panel height.
        assert "custom_minimum_size = Vector2(124, 146)" in block, name
        assert "compact = true" in block, name
    assert "custom_minimum_size = Vector2(548, 200)" in tscn
    gd = _read("ui/hud/hunter_upgrade_panel.gd")
    assert "_choice_buttons[index].pressed.connect(_on_choice_pressed.bind(index))" in gd
    assert "hunter.request_skill_rank_up(index)" in gd
    assert "card.disabled = status != HunterSkills.Status.OK" in gd
    assert "card.set_entry(" in gd


def test_shop_panel_uses_card() -> None:
    ## WP-41: the shop is a slim left dock; its entries are UpgradeRows (same setter API as
    ## StatUpgradeCard: set_entry / set_cost / set_level / set_custom_tooltip).
    gd = _read("ui/hud/item_shop_panel/item_shop_panel.gd")
    assert 'preload("res://ui/hud/widgets/upgrade_row.gd")' in gd
    body = gd.split("func _make_buy_card")[1].split("\nfunc ")[0]
    assert "UpgradeRowScript.new()" in body
    assert "ShopCatalog.cost_for(entry, level)" in body
    assert "card.set_cost(cost, affordable)" in body
    assert "card.set_level(level)" in body
    ## WP-32 H-15: a card is also disabled at the item's top level ("Max").
    assert "card.disabled = maxed or not affordable" in body
    assert "ShopCatalog.is_max_level(entry, level)" in body
    assert "ShopCatalog.level_of(inventory" in gd
    assert "ShopCatalog.refund_for(" in gd, "sell cards show the real refund"
    tscn = _read("ui/hud/item_shop_panel/item_shop_panel.tscn")
    ## Left dock (HudDock): 16..376 px wide, below the status line, above the match timer.
    assert "offset_left = 16.0" in tscn and "offset_right = 376.0" in tscn
    assert "offset_top = 136.0" in tscn and "offset_bottom = -222.0" in tscn
    assert 'name="Dim"' not in tscn, "no full-screen dim: the world stays clickable"


def test_hud_layout_grown() -> None:
    hud = _read("game/match/hud.gd")
    assert "const UPGRADE_SIZE := Vector2(548.0, 200.0)" in hud
    tscn = _read("game/match/hud.tscn")
    block = tscn.split('[node name="HunterUpgradePanel"')[1].split("[node")[0]
    assert "offset_left = 1292.0" in block and "offset_top = -216.0" in block


def test_ui_kit_has_card() -> None:
    kit = _read("ui/widgets/ui_kit/ui_kit.tscn")
    assert _load_steps_ok(kit)
    assert 'path="res://ui/hud/widgets/stat_upgrade_card.tscn"' in kit
    assert '[node name="StatUpgradeCard"' in kit


def test_headless_card_test_exists() -> None:
    test = _read("tests/hud/stat_upgrade_card_test.gd")
    assert "PASS: stat upgrade card" in test
    assert "_check_no_rarity_text" in test
    assert (ROOT / "tests/hud/stat_upgrade_card_test.tscn").is_file()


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
