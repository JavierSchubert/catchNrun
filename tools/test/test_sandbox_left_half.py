"""Offline checks — god-mode (sandbox / debug) chrome lives in the left half (no Godot).

Run:  python tools/test/test_sandbox_left_half.py

Mirrors game/sandbox/sandbox_layout.gd (shared by sandbox_panel.gd and SandboxControls) and the
HUD layout in game/match/hud.gd, then checks at 1280x720, 1600x900 and 1920x1080 that every
sandbox panel (expanded footprint and minimized) is fully in the left half, that the panels do
not overlap each other, and that none overlaps the HUD panels, the Settings gear or its audio
overlay. Window sizes go through the project's stretch settings (project.godot), because the
layout is in logical viewport pixels.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

LAYOUT = "game/sandbox/sandbox_layout.gd"
PANEL = "game/sandbox/sandbox_panel.gd"
CONTROLS = "game/match/sandbox_controls.gd"
HUD = "game/match/hud.gd"
SETTINGS = "ui/widgets/settings_menu/settings_menu.gd"
SETTINGS_TSCN = "ui/widgets/settings_menu/settings_menu.tscn"

WINDOWS = ((1280, 720), (1600, 900), (1920, 1080))
## The audio overlay's real min height in Godot (tscn says 130; headless check measured 139).
OVERLAY_MEASURED_HEIGHT = 139.0
## HUD status: up to 4 lines (phase, unit, controls, winner) at font 15 -> 24 px per line.
STATUS_LINE_HEIGHT = 24.0

Rect = tuple[float, float, float, float]  # left, top, right, bottom


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def _num(text: str, name: str) -> float:
    m = re.search(rf"^const {name} := (-?[0-9.]+)", text, re.M)
    assert m, f"const {name} not found"
    return float(m.group(1))


def _vec(text: str, name: str) -> tuple[float, float]:
    m = re.search(rf"^const {name} := Vector2\((-?[0-9.]+),\s*(-?[0-9.]+)\)", text, re.M)
    assert m, f"const {name} not found"
    return float(m.group(1)), float(m.group(2))


def _layout() -> dict[str, float]:
    text = _read(LAYOUT)
    c: dict[str, float] = {}
    for name in (
        "GAP COLUMN_A_LEFT COLUMN_WIDTH COLUMN_A_TOP COLUMN_B_TOP DOCK_WIDTH STATS_WIDTH "
        "ACTION_BAR_HEIGHT LOG_HEIGHT TESTS_HEIGHT STATS_HEIGHT CONTROLS_HEIGHT STACK_SEPARATION "
        "COLLAPSED_WIDTH"
    ).split():
        c[name] = _num(text, name)
    ## Derived consts (mirrors of the GDScript expressions in sandbox_layout.gd).
    c["COLUMN_B_LEFT"] = c["COLUMN_A_LEFT"] + c["COLUMN_WIDTH"] + c["GAP"]
    c["TESTS_TOP"] = (
        c["COLUMN_A_TOP"] + c["ACTION_BAR_HEIGHT"] + c["STACK_SEPARATION"] + c["LOG_HEIGHT"] + c["GAP"]
    )
    c["CONTROLS_TOP"] = c["COLUMN_B_TOP"] + c["STATS_HEIGHT"] + c["GAP"]
    assert "const COLUMN_B_LEFT := COLUMN_A_LEFT + COLUMN_WIDTH + GAP" in text
    assert "const TESTS_TOP := COLUMN_A_TOP + ACTION_BAR_HEIGHT + STACK_SEPARATION + LOG_HEIGHT + GAP" in text
    assert "const CONTROLS_TOP := COLUMN_B_TOP + STATS_HEIGHT + GAP" in text
    c["COLLAPSED_HEIGHT"] = _num(_read(PANEL), "COLLAPSED_HEIGHT")
    return c


def _logical(window: tuple[int, int]) -> tuple[float, float]:
    project = _read("project.godot")
    bw = float(re.search(r"window/size/viewport_width=(\d+)", project).group(1))
    bh = float(re.search(r"window/size/viewport_height=(\d+)", project).group(1))
    mode_m = re.search(r'window/stretch/mode="(\w+)"', project)
    aspect_m = re.search(r'window/stretch/aspect="(\w+)"', project)
    mode = mode_m.group(1) if mode_m else "disabled"
    aspect = aspect_m.group(1) if aspect_m else "keep"
    w, h = float(window[0]), float(window[1])
    if mode == "disabled" or aspect == "ignore":
        return (w, h) if mode == "disabled" else (bw, bh)
    if aspect == "keep":
        return bw, bh
    if aspect in ("expand", "keep_width", "keep_height"):
        scale = min(w / bw, h / bh)
        return max(bw, w / scale), max(bh, h / scale)
    return bw, bh


def _anchored(view: tuple[float, float], anchors: tuple[float, float, float, float], offs: Rect) -> Rect:
    w, h = view
    return (
        anchors[0] * w + offs[0],
        anchors[1] * h + offs[1],
        anchors[2] * w + offs[2],
        anchors[3] * h + offs[3],
    )


def sandbox_rects(view: tuple[float, float], collapsed: bool) -> dict[str, Rect]:
    """Mirror of SandboxLayout.slot_rect + the collapse rules in sandbox_panel._set_collapsed."""
    c = _layout()
    cw, ch = c["COLLAPSED_WIDTH"], c["COLLAPSED_HEIGHT"]
    top_left = (0.0, 0.0, 0.0, 0.0)

    a_left = c["COLUMN_A_LEFT"]
    bar_w = cw if collapsed else c["COLUMN_WIDTH"]
    bar_h = ch if collapsed else c["ACTION_BAR_HEIGHT"]
    log_h = ch if collapsed else c["LOG_HEIGHT"]
    bar_top = c["COLUMN_A_TOP"]
    log_top = bar_top + bar_h + c["STACK_SEPARATION"]
    tests_h = ch if collapsed else c["TESTS_HEIGHT"]
    stats_h = ch if collapsed else c["STATS_HEIGHT"]
    b_left = c["COLUMN_B_LEFT"]
    return {
        "ActionBar": _anchored(view, top_left, (a_left, bar_top, a_left + bar_w, bar_top + bar_h)),
        "GameLog": _anchored(view, top_left, (a_left, log_top, a_left + bar_w, log_top + log_h)),
        "Tests": _anchored(
            view, top_left, (a_left, c["TESTS_TOP"], a_left + c["COLUMN_WIDTH"], c["TESTS_TOP"] + tests_h)
        ),
        "Stats": _anchored(
            view, top_left, (b_left, c["COLUMN_B_TOP"], b_left + c["STATS_WIDTH"], c["COLUMN_B_TOP"] + stats_h)
        ),
        ## Not collapsible.
        "SandboxControls": _anchored(
            view,
            top_left,
            (b_left, c["CONTROLS_TOP"], b_left + c["DOCK_WIDTH"], c["CONTROLS_TOP"] + c["CONTROLS_HEIGHT"]),
        ),
    }


def hud_rects(view: tuple[float, float], role: str) -> dict[str, Rect]:
    """Mirror of hud.gd _layout_chrome / _layout_status plus the settings gear + audio overlay."""
    hud = _read(HUD)
    margin, gap = _num(hud, "MARGIN"), _num(hud, "GAP")
    mini_w, mini_h = _vec(hud, "MINIMAP_SIZE")
    timer_w, timer_h = _vec(hud, "TIMER_SIZE")
    sel_max_w, sel_h = _vec(hud, "SELECTION_SIZE")
    build_w, build_h = _vec(hud, "BUILDING_SIZE")
    up_w, up_h = _vec(hud, "UPGRADE_SIZE")
    status_top = _num(hud, "STATUS_TOP")
    clearance = _num(hud, "RESOURCE_CLEARANCE")
    w, h = view
    runner, hunter = role == "runner", role == "hunter"

    bottom = h - margin
    left_bound = margin + mini_w + gap
    right_bound = w - margin - ((build_w + gap) if runner else 0.0)
    middle = max(right_bound - left_bound, 0.0)
    sel_w = max(0.0, min(sel_max_w, middle))
    cluster_left = left_bound + max((middle - sel_w) * 0.5, 0.0)
    right_clear = clearance
    if runner:
        right_clear = max(right_clear, build_w + margin + gap)
    if hunter:
        right_clear = max(right_clear, up_w + margin + gap)
    ## Observers never get the winner line in practice; role states use all 4 lines.
    status_lines = 3 if role == "none" else 4
    rects: dict[str, Rect] = {
        "Status": (clearance, status_top, w - right_clear, status_top + status_lines * STATUS_LINE_HEIGHT),
        "ResourceBar": (w * 0.5 - clearance * 0.5, 16.0, w * 0.5 + clearance * 0.5, 64.0),
        "Minimap": (margin, bottom - mini_h, margin + mini_w, bottom),
        "MatchTimer": (margin, bottom - mini_h - gap - timer_h, margin + timer_w, bottom - mini_h - gap),
        "Selection": (cluster_left, bottom - sel_h, cluster_left + sel_w, bottom),
    }
    if runner:
        rects["BuildingPanel"] = (w - margin - build_w, bottom - build_h, w - margin, bottom)
    if hunter:
        up_bottom = bottom - sel_h - gap
        rects["HunterUpgradePanel"] = (w - margin - up_w, up_bottom - up_h, w - margin, up_bottom)

    settings = _read(SETTINGS)
    gear = (
        w + _num(settings, "DOCK_OFFSET_LEFT"),
        _num(settings, "DOCK_OFFSET_TOP"),
        w + _num(settings, "DOCK_OFFSET_RIGHT"),
        _num(settings, "DOCK_OFFSET_BOTTOM"),
    )
    rects["SettingsGear"] = gear
    tscn = _read(SETTINGS_TSCN)
    block = tscn[tscn.index('[node name="audio_overlay"') :]
    ol = float(re.search(r"offset_left = (-?[0-9.]+)", block).group(1))
    ot = float(re.search(r"offset_top = (-?[0-9.]+)", block).group(1))
    orr = float(re.search(r"offset_right = (-?[0-9.]+)", block).group(1))
    ob = float(re.search(r"offset_bottom = (-?[0-9.]+)", block).group(1))
    ow, oh = orr - ol, max(ob - ot, OVERLAY_MEASURED_HEIGHT)
    screen_margin = _num(settings, "OVERLAY_SCREEN_MARGIN")
    ox = gear[0] - ow - _num(settings, "OVERLAY_GAP")
    ox = min(max(ox, screen_margin), max(screen_margin, w - screen_margin - ow))
    oy = min(max(gear[1], screen_margin), max(screen_margin, h - screen_margin - oh))
    rects["AudioOverlay"] = (ox, oy, ox + ow, oy + oh)
    return rects


def _overlaps(a: Rect, b: Rect) -> bool:
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def _fmt(r: Rect) -> str:
    return f"x {r[0]:.0f}..{r[2]:.0f} y {r[1]:.0f}..{r[3]:.0f}"


# --- source wiring -----------------------------------------------------------


def test_panels_use_shared_layout() -> None:
    panel = _read(PANEL)
    assert 'const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")' in panel
    for slot in ("STACK", "TESTS", "STATS"):
        assert f"SandboxLayout.apply(" in panel and f"SandboxLayout.Slot.{slot})" in panel, slot
    ## No absolute preset positions left in the debug panel.
    assert "PRESET_TOP_LEFT" not in panel
    assert "PRESET_TOP_RIGHT" not in panel
    assert "offset_top = 12.0" not in panel
    controls = _read(CONTROLS)
    assert 'preload("res://game/sandbox/sandbox_layout.gd")' in controls
    assert "SandboxLayout.apply(self, SandboxLayout.Slot.CONTROLS)" in controls
    assert "PRESET_TOP_RIGHT" not in controls


def test_layout_is_top_left_anchored() -> None:
    text = _read(LAYOUT)
    assert "DOCK_RESERVED_RIGHT" not in text
    body = text[text.index("static func slot_rect") : text.index("static func apply")]
    assert "1.0" not in body and "0.5" not in body  # every slot anchored to the left edge
    assert not re.search(r"^class_name", text, re.M)  # preloaded; no global-class cache refresh


def test_footprints_cover_measured_min_sizes() -> None:
    """Footprint consts carry the min size measured in Godot as `# [N]`; never smaller."""
    text = _read(LAYOUT)
    found = re.findall(r"^const (\w+_HEIGHT) := ([0-9.]+) # \[([0-9]+)", text, re.M)
    assert len(found) == 5, found
    for name, value, measured in found:
        assert float(value) >= float(measured), f"{name} {value} < measured {measured}"


def test_hud_status_not_offset_for_sandbox() -> None:
    hud = _read(HUD)
    body = hud[hud.index("func _layout_status") :]
    body = body[: body.index("\nfunc ")]
    assert "sandbox" not in body.lower()
    assert "PRESET_TOP_WIDE" in body


# --- geometry ----------------------------------------------------------------


def test_left_half_and_no_overlap() -> None:
    for window in WINDOWS:
        view = _logical(window)
        half = view[0] * 0.5
        for collapsed in (True, False):
            gods = sandbox_rects(view, collapsed)
            state = "collapsed" if collapsed else "expanded"
            for name, r in gods.items():
                assert r[2] <= half, f"{window} {state} {name} right of center: {_fmt(r)}"
                assert r[0] >= 0.0, f"{window} {state} {name} off the left edge"
                assert r[2] <= view[0] and r[1] >= 0.0 and r[3] <= view[1], f"{window} {name} off screen"
            names = list(gods)
            for i, a in enumerate(names):
                for b in names[i + 1 :]:
                    assert not _overlaps(gods[a], gods[b]), f"{window} {state}: {a} overlaps {b}"
            for role in ("none", "runner", "hunter"):
                huds = hud_rects(view, role)
                for g, gr in gods.items():
                    for hname, hr in huds.items():
                        assert not _overlaps(gr, hr), (
                            f"{window} {state} {role}: {g} {_fmt(gr)} overlaps {hname} {_fmt(hr)}"
                        )


def test_stats_clear_of_sandbox_controls() -> None:
    for window in WINDOWS:
        view = _logical(window)
        for collapsed in (True, False):
            r = sandbox_rects(view, collapsed)
            assert not _overlaps(r["Stats"], r["SandboxControls"])
            assert not _overlaps(r["Tests"], r["SandboxControls"])


def test_columns_keep_headroom() -> None:
    """Column A ends above the match timer, column B well above the selection strip."""
    for window in WINDOWS:
        view = _logical(window)
        r = sandbox_rects(view, False)
        timer = hud_rects(view, "runner")["MatchTimer"]
        assert r["Tests"][3] + 12.0 <= timer[1], (window, r["Tests"], timer)
        status = hud_rects(view, "runner")["Status"]
        assert r["GameLog"][2] <= status[0], (window, "column A must stay left of the HUD status")


def _report() -> None:
    for window in ((1920, 1080), (1280, 720)):
        view = _logical(window)
        scale = min(window[0] / view[0], window[1] / view[1])
        print(f"  window {window[0]}x{window[1]} -> logical {view[0]:.0f}x{view[1]:.0f} (scale {scale:.3f})")
        for collapsed in (False, True):
            for name, r in sandbox_rects(view, collapsed).items():
                phys = tuple(v * scale for v in r)
                print(
                    f"    {'min' if collapsed else 'exp'} {name:<16} logical {_fmt(r):<28} px {_fmt(phys)}"
                )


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
            print(f"ERROR {test.__name__}: {exc!r}")
    if "-v" in sys.argv:
        _report()
    print(f"\n{len(tests) - failed}/{len(tests)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
