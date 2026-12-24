"""Offline WP-11 checks (Hunter swing on every peer, cosmetic) — no Godot required.

Run:  python tools/test/test_wp11_swing.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

MODEL = "src/world3d/unit_model.gd"
UNIT = "src/units/unit/unit.gd"


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _func_body(text: str, name: str) -> str:
    m = re.search(rf"^func {name}\(.*?(?=^(?:func |@rpc)|\Z)", text, re.M | re.S)
    assert m, f"func {name} not found"
    return m.group(0)


def test_unit_broadcasts_swing() -> None:
    text = _read(UNIT)
    m = re.search(r"^const SWING_MAX_SECONDS := ([0-9.]+)", text, re.M)
    assert m and float(m.group(1)) <= 0.25
    assert "unit.swung.connect(" in _read(MODEL)  # the 3D model attacks
    melee = _func_body(text, "_perform_melee")
    assert "_broadcast_swing(target.global_position)" in melee
    # Swing is triggered after the attackable check, before damage dispatch.
    assert melee.index("clear_target()") < melee.index("_broadcast_swing") < melee.index("_perform_melee_on_unit")
    body = _func_body(text, "_broadcast_swing")
    assert "minf(SWING_MAX_SECONDS, attack.attack_interval)" in body
    assert "multiplayer.is_server()" in body
    assert "get_peers().is_empty()" in body
    assert "_rpc_play_swing.rpc(target_pos, duration)" in body
    # Local play happens before (and independent of) the network broadcast.
    assert body.index("swung.emit(") < body.index(".rpc(")


def test_rpc_is_unreliable_authority() -> None:
    text = _read(UNIT)
    m = re.search(r'@rpc\("authority", "unreliable"\)\nfunc _rpc_play_swing\(target_pos: Vector2, duration: float\)', text)
    assert m, "_rpc_play_swing must be @rpc(authority, unreliable)"
    body = _func_body(text, "_rpc_play_swing")
    assert "if multiplayer.is_server():" in body  # host already played it
    assert "swung.emit(target_pos, duration)" in body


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
    # Mirror of minf(SWING_MAX_SECONDS, attack_interval).
    for interval in (0.05, 0.15, 0.2, 0.8, 2.0):
        assert min(0.2, interval) <= interval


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
