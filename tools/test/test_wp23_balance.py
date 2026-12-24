"""Offline WP-23 checks — defense formula + shop price scaling (no Godot).

Run:  python tools/test/test_wp23_balance.py
  or: python -m pytest tools/test/test_wp23_balance.py -q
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


def _func_body(text: str, name: str) -> str:
    return text.split(f"func {name}")[1].split("\nfunc ")[0].split("\nstatic func ")[0]


def _godot_round(value: float) -> float:
    """roundf() in Godot rounds half away from zero (Python's round() is banker's)."""
    return math.floor(value + 0.5) if value >= 0.0 else -math.floor(-value + 0.5)


# --- mirrors of the GDScript rules -------------------------------------------------


def _defense_constant() -> float:
    return float(resource_values("balance/rules/combat.tres")["defense_constant"])


def apply_defense(raw: float, defense: float, k: float) -> float:
    if raw <= 0.0:
        return 0.0
    if defense <= 0.0:
        return raw
    return raw * k / (k + defense)


def _shop_items() -> list[dict]:
    """Hunter shop items, read from balance/shop/hunter_shop.tres in catalog order."""
    catalog = _read("balance/shop/hunter_shop.tres")
    items = []
    for rel in re.findall(r'path="res://(balance/shop/items/[a-z_]+\.tres)"', catalog):
        # resource_values: a sandbox / editor save drops values equal to the script default.
        values = resource_values(rel)
        item_id = re.fullmatch(r'"([a-z_]+)"', values.get("id", ""))
        costs = re.fullmatch(r"PackedFloat64Array\(([0-9., ]+)\)", values.get("level_costs", ""))
        max_level = re.fullmatch(r"[0-9]+", values.get("max_level", ""))
        assert item_id and costs and max_level, f"shop entry parses: {rel}"
        items.append(
            {
                "id": item_id.group(1),
                "level_costs": [float(v) for v in costs.group(1).split(",")],
                "max_level": int(max_level.group(0)),
            }
        )
    return items


def cost_for(entry: dict, level: int) -> float:
    """ShopCatalog.cost_for for an item with a level_costs table."""
    table = entry["level_costs"]
    return table[min(max(level, 0), len(table) - 1)]


def legacy_cost_for(cost: float, growth: float, level: int) -> float:
    """ShopCatalog.cost_for fallback for an item without a table (WP-23)."""
    return _godot_round(cost * growth ** max(level, 0))


def refund_for(entry: dict, level: int) -> float:
    return 0.0 if level <= 0 else cost_for(entry, level - 1)


# --- A: defense ----------------------------------------------------------------------


def test_combat_config_resource() -> None:
    gd = _read("src/combat/combat_config.gd")
    assert "class_name CombatConfig" in gd
    assert "extends Resource" in gd
    assert "@export var defense_constant := 100.0" in gd
    tres = _read("balance/rules/combat.tres")
    assert 'script_class="CombatConfig"' in tres
    assert 'path="res://src/combat/combat_config.gd"' in tres
    assert _defense_constant() == 100.0


def test_damage_uses_diminishing_returns() -> None:
    damage = _read("src/combat/damage.gd")
    assert "defense * 0.25" not in damage, "flat defense subtraction removed"
    assert "raw * k / (k + defense)" in damage
    assert 'CONFIG_PATH := "res://balance/rules/combat.tres"' in damage
    assert "DEFAULT_DEFENSE_CONSTANT := 100.0" in damage
    resolve = _func_body(damage, "_resolve(")
    assert "apply_defense(raw, defense)" in resolve
    # Negative defense never amplifies.
    apply_body = _func_body(damage, "apply_defense(")
    assert "if defense <= 0.0:" in apply_body
    assert "return raw" in apply_body


def test_defense_curve_values() -> None:
    k = _defense_constant()
    assert apply_defense(25.0, 100.0, k) == 12.5
    assert apply_defense(25.0, 300.0, k) == 6.25
    assert apply_defense(25.0, -40.0, k) == 25.0
    assert apply_defense(12.0, 10_000.0, k) > 0.0, "damage never reaches 0"
    # The old rule made a Hunter immune to a 12-damage tower shot at 48 defense.
    assert max(0.0, 12.0 - 48.0 * 0.25) == 0.0
    assert apply_defense(12.0, 48.0, k) > 8.0


def test_structure_melee_routes_through_combat_damage() -> None:
    damage = _read("src/combat/damage.gd")
    assert "static func resolve_melee_vs_structure(attacker_stats: StatSheet)" in damage
    assert "static func roll_lifesteal(attacker_stats: StatSheet)" in damage
    helper = _func_body(damage, "resolve_melee_vs_structure(")
    assert "apply_defense(raw, 0.0)" in helper
    assert "CRITICAL_DAMAGE_MULTIPLIER" in helper
    unit = _read("src/units/unit/unit.gd")
    body = _func_body(unit, "_perform_melee_on_building(")
    assert "CombatDamage.resolve_melee_vs_structure(stats)" in body
    assert "CombatDamage.roll_lifesteal(stats) if applied > 0.0" in body
    assert "CRITICAL_CHANCE" not in body, "no hand-rolled crit left in unit.gd"


def test_tests_updated() -> None:
    tower = _read("tests/combat/tower_projectile_test.gd")
    assert "* 0.25" not in tower
    assert "100.0 / (100.0 + defense)" in tower
    melee = _read("tests/combat/melee_damage_test.gd")
    assert "_test_defense_diminishing_returns" in melee
    assert "_test_structure_melee" in melee


def test_selection_panel_shows_reduction() -> None:
    panel = _read("ui/hud/selection_panel/selection_panel.gd")
    assert "CombatDamage.defense_reduction" in panel


# --- B: shop scaling -----------------------------------------------------------------


def test_shop_catalog_api() -> None:
    catalog = _read("src/shop/shop_catalog.gd")
    assert "static func level_of(inventory: PackedStringArray, item_id: String) -> int:" in catalog
    assert "static func cost_for(entry: Dictionary, level: int) -> float:" in catalog
    assert "static func refund_for(entry: Dictionary, level: int) -> float:" in catalog
    assert "DEFAULT_COST_GROWTH := 1.35" in catalog
    assert "roundf(base * pow(cost_growth_of(entry)" in catalog, "formula fallback kept"
    assert "static func is_max_level(entry: Dictionary, level: int) -> bool:" in catalog
    ## WP-32 H-15 / H-23: six items, 3 levels each with rising prices (the prices are tuning).
    items = _shop_items()
    assert len(items) == 6
    for item in items:
        assert item["max_level"] == 3, item
        costs = item["level_costs"]
        assert len(costs) == item["max_level"] and all(c > 0 for c in costs), item
        assert costs == sorted(costs) and len(set(costs)) == len(costs), f"prices rise: {item}"


def test_cost_curve() -> None:
    for item in _shop_items():
        prices = [cost_for(item, lvl) for lvl in range(item["max_level"])]
        assert prices == sorted(prices) and len(set(prices)) == len(prices), item["id"]
    # The fallback formula (items without a table) still matches the WP-23 curve.
    assert [legacy_cost_for(35.0, 1.35, lvl) for lvl in range(5)] == [35, 47, 64, 86, 116]


def test_buy_sell_neutral() -> None:
    """Buy every level, sell them back one by one: Crystals return to the start value."""
    for item in _shop_items():
        crystals = 10_000.0
        inventory: list[str] = []
        for _ in range(item["max_level"]):
            crystals -= cost_for(item, inventory.count(item["id"]))
            inventory.append(str(item["id"]))
        while inventory:
            crystals += refund_for(item, inventory.count(item["id"]))
            inventory.remove(str(item["id"]))
        assert crystals == 10_000.0, item["id"]
        # A single buy -> sell at any level is neutral too.
        for level in range(item["max_level"]):
            assert refund_for(item, level + 1) == cost_for(item, level)


def test_unit_charges_scaled_cost() -> None:
    unit = _read("src/units/unit/unit.gd")
    buy = _func_body(unit, "_server_shop_buy(")
    assert "ShopCatalog.cost_for(entry, ShopCatalog.level_of(shop_inventory, item_id))" in buy
    assert "ShopCatalog.is_max_level(entry" in buy, "the host enforces the level cap"
    assert buy.index("is_max_level") < buy.index("try_spend_crystals"), "cap checked before charging"
    assert "try_spend_crystals(peer_id, cost)" in buy
    assert 'entry.get("cost"' not in buy
    sell = _func_body(unit, "_server_shop_sell(")
    # Refund is computed from the level *before* the copy is removed.
    refund_at = sell.index("ShopCatalog.refund_for(entry, ShopCatalog.level_of(shop_inventory, item_id))")
    remove_at = sell.index("shop_inventory.remove_at(inventory_index)\n\t_rebuild")
    assert refund_at < remove_at
    assert "grant_crystals(peer_id, refund)" in sell


def test_docs_updated() -> None:
    stats = _read("docs/stats.README.md")
    assert "raw * K / (K + max(defense, 0))" in stats
    assert "balance/rules/combat.tres" in stats
    economy = _read("docs/economy.README.md")
    assert "cost_for(entry, level) = round(cost * cost_growth^level)" in economy
    assert "refund_for" in economy
    assert "full Crystal refund" not in economy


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
