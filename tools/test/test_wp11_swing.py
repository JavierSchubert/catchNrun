"""Offline WP-11 checks (Hunter sword swing, cosmetic) — no Godot required.

Run:  python tools/test/test_wp11_swing.py
"""

from __future__ import annotations

import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

HUNTER_SCENE = "src/units/hunter/hunter.tscn"
WEAPON_SCRIPT = "src/units/hunter/hunter_weapon.gd"
UNIT = "src/units/unit/unit.gd"
SWORD = "assets/sprites/items/melee/Weapon_sword.png"


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _func_body(text: str, name: str) -> str:
    m = re.search(rf"^func {name}\(.*?(?=^(?:func |@rpc)|\Z)", text, re.M | re.S)
    assert m, f"func {name} not found"
    return m.group(0)


def test_sword_asset_200x100() -> None:
    data = (ROOT / SWORD).read_bytes()[:24]
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    assert struct.unpack(">II", data[16:24]) == (200, 100)


def test_hunter_scene_has_weapon() -> None:
    text = _read(HUNTER_SCENE)
    ext = len(re.findall(r"^\[ext_resource ", text, re.M))
    sub = len(re.findall(r"^\[sub_resource ", text, re.M))
    m = re.search(r"^\[gd_scene load_steps=(\d+)", text, re.M)
    assert m and int(m.group(1)) == ext + sub + 1, (m and m.group(1), ext, sub)
    assert 'path="res://src/units/unit/unit.tscn"' in text
    assert f'path="res://{WEAPON_SCRIPT}"' in text
    assert f'path="res://{SWORD}"' in text
    assert '[node name="WeaponPivot" type="Node2D" parent="."]' in text
    assert '[node name="Sword" type="Sprite2D" parent="WeaponPivot"]' in text
    # Every ExtResource id used is declared.
    declared = set(re.findall(r'^\[ext_resource [^\]]*id="([^"]+)"', text, re.M))
    used = set(re.findall(r'ExtResource\("([^"]+)"\)', text))
    assert used <= declared, used - declared
    # Scaled down so the 200 px blade fits the ~36 px Hunter sprite (150 px * 0.24).
    scale = re.search(r'parent="WeaponPivot"\]\n(?:.*\n)*?scale = Vector2\(([0-9.]+), ([0-9.]+)\)', text)
    assert scale and 0.1 <= float(scale.group(1)) <= 0.3


def test_runner_scene_untouched() -> None:
    for rel in ("src/units/unit/unit.tscn", "src/units/runner/runner.tscn"):
        path = ROOT / rel
        if path.exists():
            assert "WeaponPivot" not in path.read_text(encoding="utf-8"), rel


def test_weapon_script() -> None:
    text = _read(WEAPON_SCRIPT)
    assert "extends Node2D" in text
    assert "func play_swing(target_global: Vector2, duration: float)" in text
    assert "create_tween()" in text
    m = re.search(r"^const SWING_MAX_SECONDS := ([0-9.]+)", text, re.M)
    assert m and float(m.group(1)) <= 0.25
    body = _func_body(text, "play_swing")
    assert "clampf(duration, 0.01, SWING_MAX_SECONDS)" in body
    # The two tween legs share the clamped total (0.7 + 0.3).
    assert "total * 0.7" in body and "total * 0.3" in body


def test_unit_broadcasts_swing() -> None:
    text = _read(UNIT)
    assert 'const WEAPON_NODE := ^"WeaponPivot"' in text
    melee = _func_body(text, "_perform_melee")
    assert "_broadcast_swing(target.global_position)" in melee
    # Swing is triggered after the attackable check, before damage dispatch.
    assert melee.index("clear_target()") < melee.index("_broadcast_swing") < melee.index("_perform_melee_on_unit")
    body = _func_body(text, "_broadcast_swing")
    assert "minf(HUNTER_WEAPON_SCRIPT.SWING_MAX_SECONDS, attack.attack_interval)" in body
    assert 'has_method("play_swing")' in body
    assert "multiplayer.is_server()" in body
    assert "get_peers().is_empty()" in body
    assert "_rpc_play_swing.rpc(target_pos, duration)" in body
    # Local play happens before (and independent of) the network broadcast.
    assert body.index('call("play_swing"') < body.index(".rpc(")


def test_rpc_is_unreliable_authority() -> None:
    text = _read(UNIT)
    m = re.search(r'@rpc\("authority", "unreliable"\)\nfunc _rpc_play_swing\(target_pos: Vector2, duration: float\)', text)
    assert m, "_rpc_play_swing must be @rpc(authority, unreliable)"
    body = _func_body(text, "_rpc_play_swing")
    assert "if multiplayer.is_server():" in body  # host already played it


def test_damage_path_unchanged_by_swing() -> None:
    text = _read(UNIT)
    # Swing code never touches cooldown / damage.
    for name in ("_broadcast_swing", "_rpc_play_swing"):
        body = _func_body(text, name)
        assert "mark_swung" not in body
        assert "take_damage" not in body and "apply_damage" not in body
    assert "attack.mark_swung()" in _func_body(text, "_perform_melee_on_unit")
    assert "attack.mark_swung()" in _func_body(text, "_perform_melee_on_building")


def test_swing_never_exceeds_interval() -> None:
    # Mirror of minf(SWING_MAX, attack_interval) then clampf(.., 0.01, SWING_MAX).
    for interval in (0.05, 0.15, 0.2, 0.8, 2.0):
        duration = min(0.2, interval)
        total = min(max(duration, 0.01), 0.2)
        assert total <= interval + 1e-9 or interval < 0.01


def test_docs() -> None:
    text = _read("docs/gameplay.README.md")
    assert "WP-11" in text and "_rpc_play_swing" in text and "cosmetic" in text.lower()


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
    print(f"PASS: all {len(tests)} WP-11 offline checks")
    return 0


if __name__ == "__main__":
    sys.exit(main())
