"""Offline WP-20 checks (HUD quick fixes) — no Godot required.

Run:  python tools/test/test_wp20_hud.py

A — sandbox chrome (Tests / Stats / SandboxControls) stays left of the Settings gear
    (shared SandboxLayout; left-half check in test_sandbox_left_half.py).
B — audio overlay opens to the gear's left, top-aligned, clamped.
C — `F` tap centers / hold follows in MatchCamera.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

SETTINGS = "ui/widgets/settings_menu/settings_menu.gd"
SANDBOX_PANEL = "game/sandbox/sandbox_panel.gd"
SANDBOX_CONTROLS = "game/match/sandbox_controls.gd"
CAMERA = "game/camera/match_camera.gd"


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _const(text: str, name: str) -> float:
    m = re.search(rf"^const {name} := (-?[0-9.]+)\s*$", text, re.M)
    assert m, f"const {name} not found"
    return float(m.group(1))


def _settings_consts() -> dict[str, float]:
    text = _read(SETTINGS)
    consts = {
        n: _const(text, n)
        for n in ("DOCK_OFFSET_LEFT", "DOCK_OFFSET_TOP", "DOCK_OFFSET_RIGHT", "DOCK_OFFSET_BOTTOM", "DOCK_GAP")
    }
    assert re.search(r"^const DOCK_RESERVED_RIGHT := DOCK_OFFSET_LEFT - DOCK_GAP\s*$", text, re.M)
    consts["DOCK_RESERVED_RIGHT"] = consts["DOCK_OFFSET_LEFT"] - consts["DOCK_GAP"]
    return consts


def _rects_overlap(a: tuple[float, float, float, float], b: tuple[float, float, float, float]) -> bool:
    """Rects as (left, top, right, bottom) offsets from the top-right anchor."""
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


# --- A ---------------------------------------------------------------------


def test_dock_constants_match_spec() -> None:
    c = _settings_consts()
    assert (c["DOCK_OFFSET_LEFT"], c["DOCK_OFFSET_TOP"], c["DOCK_OFFSET_RIGHT"], c["DOCK_OFFSET_BOTTOM"]) == (
        -88.0,
        12.0,
        -16.0,
        92.0,
    )
    assert c["DOCK_RESERVED_RIGHT"] == -100.0


def test_dock_uses_constants() -> None:
    text = _read(SETTINGS)
    for side in ("left", "top", "right", "bottom"):
        assert f"_button_dock.offset_{side} = DOCK_OFFSET_{side.upper()}" in text, side
    assert "_button_dock.offset_left = -88.0" not in text


def _func_body(text: str, name: str) -> str:
    m = re.search(rf"^func {name}\(.*?(?=^func |\Z)", text, re.M | re.S)
    assert m, f"func {name} not found"
    return m.group(0)


def _gear_rect() -> tuple[float, float, float, float]:
    c = _settings_consts()
    return (c["DOCK_OFFSET_LEFT"], c["DOCK_OFFSET_TOP"], c["DOCK_OFFSET_RIGHT"], c["DOCK_OFFSET_BOTTOM"])


def _layout_rects() -> dict[str, tuple[float, float, float, float]]:
    """Sandbox chrome rects as offsets from the top-right corner at 1920x1080 (shared
    SandboxLayout, game/sandbox/sandbox_layout.gd; full check in test_sandbox_left_half.py)."""
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import test_sandbox_left_half as right_half  # noqa: PLC0415

    w, h = 1920.0, 1080.0
    rects = right_half.sandbox_rects((w, h), collapsed=False)
    rects.update({f"{k}_min": v for k, v in right_half.sandbox_rects((w, h), collapsed=True).items()})
    return {k: (r[0] - w, r[1], r[2] - w, r[3]) for k, r in rects.items()}


def test_tests_and_stats_panels_clear_of_gear() -> None:
    text = _read(SANDBOX_PANEL)
    for func, slot in (("_build_tests_panel", "TESTS"), ("_build_stats_panel", "STATS")):
        body = _func_body(text, func)
        assert "offset_right = -16.0" not in body, func
        assert f"SandboxLayout.place(panel, _layout, SandboxLayout.Slot.{slot})" in body, func
    ## Since the god-mode chrome moved to the LEFT half, nothing of it is near the gear.
    for name, rect in _layout_rects().items():
        assert not _rects_overlap(rect, _gear_rect()), f"{name} overlaps gear: {rect}"
        assert rect[2] <= _settings_consts()["DOCK_RESERVED_RIGHT"], f"{name} right of reserve: {rect}"


def test_collapse_keeps_right_edge() -> None:
    # Slotted panels fold through their min size; free-floating ones (a slot moved out of the
    # column) restore their stored offsets and only shrink toward their anchor corner.
    text = _read(SANDBOX_PANEL)
    body = _func_body(text, "_set_collapsed")
    assert 'panel.offset_right = entry["right"]' in body
    assert "_register_collapsible(panel, toggle, hidden)" in _func_body(text, "_build_tests_panel")
    assert "_register_collapsible(panel, toggle, hidden)" in _func_body(text, "_build_stats_panel")


def test_sandbox_controls_clear_of_gear() -> None:
    text = _read(SANDBOX_CONTROLS)
    assert "offset_right = -16.0" not in _func_body(text, "_ready")
    assert "SandboxLayout.place(self, layout, SandboxLayout.Slot.CONTROLS)" in _func_body(text, "_dock")
    rect = _layout_rects()["SandboxControls"]
    assert not _rects_overlap(rect, _gear_rect()), rect
    assert not _rects_overlap(rect, _layout_rects()["Stats"]), rect


# --- B ---------------------------------------------------------------------


def test_overlay_left_of_gear_top_aligned_clamped() -> None:
    text = _read(SETTINGS)
    body = _func_body(text, "_place_overlay")
    assert "var overlay_x := btn_rect.position.x - overlay_size.x - OVERLAY_GAP" in body
    assert "var overlay_y := btn_rect.position.y" in body
    assert "overlay_x = clampf(overlay_x" in body
    assert "overlay_y = clampf(overlay_y" in body
    assert _const(text, "OVERLAY_GAP") == 8.0
    # Outside-click close unchanged.
    inp = _func_body(text, "_input")
    assert "audio_overlay.get_global_rect().has_point(mouse)" in inp
    assert "settings.get_global_rect().has_point(mouse)" in inp


def _place(screen: tuple[float, float], btn: tuple[float, float], size: tuple[float, float]) -> tuple[float, float]:
    margin, gap = 16.0, 8.0
    x = btn[0] - size[0] - gap
    y = btn[1]
    x = min(max(x, margin), max(margin, screen[0] - margin - size[0]))
    y = min(max(y, margin), max(margin, screen[1] - margin - size[1]))
    return x, y


def test_overlay_math_mirror() -> None:
    # 1280x720, gear at x = 1280-88 = 1192, y = 12.
    x, y = _place((1280.0, 720.0), (1192.0, 12.0), (300.0, 160.0))
    assert (x, y) == (884.0, 16.0)  # top clamped to margin
    assert x + 300.0 <= 1192.0  # fully left of the gear
    # Tiny screen: clamp into the left margin.
    x, _ = _place((320.0, 240.0), (232.0, 12.0), (300.0, 160.0))
    assert x == 16.0


# --- C ---------------------------------------------------------------------


def test_f_key_wiring() -> None:
    text = _read(CAMERA)
    unhandled = _func_body(text, "_unhandled_input")
    assert "physical_keycode == KEY_F" in unhandled
    assert "_snap_to_local_unit()" in unhandled
    assert "_f_following = true" in unhandled
    assert "_text_input_focused()" in unhandled
    assert "_local_unit() == null" in unhandled
    # C is no longer a camera key (Crystal Mine hotkey only).
    assert "KEY_C" not in text
    assert "_runner_build_mode_active" not in text


def test_f_hold_follow() -> None:
    text = _read(CAMERA)
    follow = _func_body(text, "_update_follow")
    assert "Input.is_physical_key_pressed(KEY_F)" in follow
    assert "_snap_to_local_unit()" in follow
    assert "_local_unit() == null" in follow
    proc = _func_body(text, "_process")
    assert proc.index("_update_follow()") < proc.index("_edge_direction()")
    inp = _func_body(text, "_input")
    assert "if _f_following:" in inp
    focus = _func_body(text, "_text_input_focused")
    assert "LineEdit" in focus and "TextEdit" in focus


def test_f_not_bound_elsewhere() -> None:
    hits = []
    for path in ROOT.rglob("*.gd"):
        if ".godot" in path.parts:
            continue
        if re.search(r"\bKEY_F\b", path.read_text(encoding="utf-8", errors="ignore")):
            hits.append(path.relative_to(ROOT).as_posix())
    assert hits == [CAMERA], hits


def test_docs_updated() -> None:
    controls = _read("docs/controls.README.md")
    assert "Hold" in controls and "`F`" in controls
    assert "| `F` |" in controls
    ui = _read("docs/ui_audio.README.md")
    assert "DOCK_RESERVED_RIGHT" in ui
    assert "LEFT of the gear" in ui
    readme = _read("README.md")
    assert "`F` hold follows" in readme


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
    print(f"PASS: all {len(tests)} WP-20 offline checks")
    return 0


if __name__ == "__main__":
    sys.exit(main())
