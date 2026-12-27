"""Offline checks — god-mode (sandbox / debug) chrome sits flush left (no Godot).

Run:  python tools/test/test_sandbox_left_half.py

Mirrors game/sandbox/sandbox_layout.tscn (the one GodMode slot used by sandbox_panel.gd's
tabbed panel; SandboxControls dock into its Sandbox tab) and the HUD layout in game/match/hud.gd.
At 1280x720, 1600x900 and 1920x1080 it checks that every panel starts at the same left edge,
that the default (minimized) column stays in the left half, above the match timer and clear of
every HUD panel, the Settings gear and its audio overlay, and that expanded panels keep that
left edge and stay left of the HUD status band. Window sizes go through the project's stretch
settings (project.godot), because the layout is in logical viewport pixels.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

LAYOUT = "game/sandbox/sandbox_layout.gd"
LAYOUT_TSCN = "game/sandbox/sandbox_layout.tscn"
PANEL = "game/sandbox/sandbox_panel.gd"
CONTROLS = "game/match/sandbox_controls.gd"
HUD = "game/match/hud.gd"
SETTINGS = "ui/widgets/settings_menu/settings_menu.gd"
SETTINGS_TSCN = "ui/widgets/settings_menu/settings_menu.tscn"

WINDOWS = ((1280, 720), (1600, 900), (1920, 1080))
## The settings overlay's real min height in Godot (tscn says 130; headless check measured 180).
OVERLAY_MEASURED_HEIGHT = 180.0
## HUD status: up to 4 lines (phase, unit, controls, winner) at font 15 -> 24 px per line.
STATUS_LINE_HEIGHT = 24.0
## Slot node name in sandbox_layout.tscn -> panels it holds (top to bottom). Since the god-mode
## chrome became one tabbed panel there is exactly one slot and one panel; SandboxControls dock
## into its Sandbox tab. Its heights are fixed constants (COLLAPSED_HEIGHT / EXPANDED_HEIGHT).
SLOT_PANELS = {
    "GodMode": ("GodMode",),
}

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


def _tscn_nodes(text: str) -> list[tuple[str, str, dict[str, str]]]:
    """(name, parent, properties) per [node] block of a .tscn."""
    nodes = []
    for block in re.split(r"^(?=\[node )", text, flags=re.M):
        m = re.match(r'\[node name="([^"]+)"(?: type="[^"]+")?(?: parent="([^"]*)")?', block)
        if not m:
            continue
        props = dict(re.findall(r"^([\w/]+) = (.+)$", block, re.M))
        nodes.append((m.group(1), m.group(2) or "", props))
    return nodes


def _column() -> dict:
    """LeftColumn position / separation and its slot order from sandbox_layout.tscn."""
    nodes = _tscn_nodes(_read(LAYOUT_TSCN))
    column = next(p for n, parent, p in nodes if n == "LeftColumn" and parent == ".")
    slots = [n for n, parent, _p in nodes if parent == "LeftColumn"]
    return {
        "left": float(column.get("offset_left", "0")),
        "top": float(column.get("offset_top", "0")),
        "anchors": tuple(float(column.get(k, "0")) for k in ("anchor_left", "anchor_top", "anchor_right", "anchor_bottom")),
        "separation": float(column.get("theme_override_constants/separation", "4")),
        "slots": slots,
    }


def _layout() -> dict[str, float]:
    c = {"COLUMN_WIDTH": _num(_read(LAYOUT), "COLUMN_WIDTH")}
    panel = _read(PANEL)
    c["COLLAPSED_HEIGHT"] = _num(panel, "COLLAPSED_HEIGHT")
    c["EXPANDED_HEIGHT"] = _num(panel, "EXPANDED_HEIGHT")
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
    """Mirror of the LeftColumn VBox flow + sandbox_panel._set_collapsed (fixed heights)."""
    c = _layout()
    col = _column()
    w, h = view
    left = col["anchors"][0] * w + col["left"]
    y = col["anchors"][1] * h + col["top"]
    rects: dict[str, Rect] = {}
    for i, slot in enumerate(col["slots"]):
        if i > 0:
            y += col["separation"]
        for name in SLOT_PANELS[slot]:
            height = c["COLLAPSED_HEIGHT"] if collapsed else c["EXPANDED_HEIGHT"]
            rects[name] = (left, y, left + c["COLUMN_WIDTH"], y + height)
            y += height
    return rects


def hud_rects(view: tuple[float, float], role: str) -> dict[str, Rect]:
    """Mirror of hud.gd _layout_chrome / _layout_status plus the settings gear + audio overlay."""
    hud = _read(HUD)
    margin, gap = _num(hud, "MARGIN"), _num(hud, "GAP")
    mini_w, mini_h = _vec(hud, "MINIMAP_SIZE")
    timer_w, timer_h = _vec(hud, "TIMER_SIZE")
    sel_max_w, sel_h = _vec(hud, "SELECTION_SIZE")
    build_w, build_h = _vec(hud, "BUILDING_SIZE")
    up_w, up_h = _vec(hud, "UPGRADE_SIZE")
    inv_w, inv_h = _vec(hud, "INVENTORY_SIZE")
    status_top = _num(hud, "STATUS_TOP")
    clearance = _num(hud, "RESOURCE_CLEARANCE")
    status_left = _num(hud, "STATUS_LEFT")
    w, h = view
    runner, hunter = role == "runner", role == "hunter"

    bottom = h - margin
    left_bound = margin + mini_w + gap
    right_bound = w - margin - ((build_w + gap) if runner else 0.0)
    middle = max(right_bound - left_bound, 0.0)
    sel_w = max(0.0, min(sel_max_w, middle))
    ## Centred on the screen, pushed inwards only if it would hit the minimap / building panel.
    cluster_left = min(max((w - sel_w) * 0.5, left_bound), max(right_bound - sel_w, left_bound))
    ## The level-up popup sits in the bottom band now; the status line only clears the
    ## building panel.
    right_clear = clearance
    if runner:
        right_clear = max(right_clear, build_w + margin + gap)
    ## Observers never get the winner line in practice; role states use all 4 lines.
    status_lines = 3 if role == "none" else 4
    rects: dict[str, Rect] = {
        "Status": (status_left, status_top, w - right_clear, status_top + status_lines * STATUS_LINE_HEIGHT),
        "ResourceBar": (w * 0.5 - clearance * 0.5, 16.0, w * 0.5 + clearance * 0.5, 64.0),
        "Minimap": (margin, bottom - mini_h, margin + mini_w, bottom),
        "MatchTimer": (margin, bottom - mini_h - gap - timer_h, margin + timer_w, bottom - mini_h - gap),
        "Selection": (cluster_left, bottom - sel_h, cluster_left + sel_w, bottom),
    }
    if runner:
        rects["BuildingPanel"] = (w - margin - build_w, bottom - build_h, w - margin, bottom)
    if hunter:
        inv_left, inv_bottom = cluster_left - gap - inv_w, bottom
        if inv_left < left_bound:
            inv_left, inv_bottom = cluster_left, bottom - sel_h - gap
        rects["HunterInventoryPanel"] = (inv_left, inv_bottom - inv_h, inv_left + inv_w, inv_bottom)
        up_left = cluster_left + sel_w + gap
        if up_left + up_w <= w - margin:
            rects["HunterUpgradePanel"] = (up_left, bottom - up_h, up_left + up_w, bottom)
        else:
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


def test_panels_use_layout_scene() -> None:
    layout = _read(LAYOUT)
    assert 'preload("res://game/sandbox/sandbox_layout.tscn")' in layout
    assert not re.search(r"^class_name", layout, re.M)  # preloaded; no global-class cache refresh
    panel = _read(PANEL)
    assert 'const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")' in panel
    assert "SandboxLayout.instantiate()" in panel
    assert "SandboxLayout.place(_panel, _layout, SandboxLayout.Slot.GOD_MODE)" in panel
    ## No hard-coded positions left in the debug panel.
    assert "PRESET_TOP_LEFT" not in panel and "PRESET_TOP_RIGHT" not in panel
    assert "offset_top = " not in panel
    controls = _read(CONTROLS)
    assert 'preload("res://game/sandbox/sandbox_layout.gd")' in controls
    ## SandboxControls join the god-mode panel's Sandbox tab, never a second floating panel.
    assert "SandboxLayout.SANDBOX_PAGE_GROUP" in controls
    assert "SandboxLayout.place(self, layout, SandboxLayout.Slot.GOD_MODE)" in controls
    assert "PRESET_TOP_RIGHT" not in controls


def test_one_panel_fixed_size() -> None:
    """Tabs switch pages inside a fixed-size panel, so nothing can grow over the HUD."""
    panel = _read(PANEL)
    body = panel[panel.index("func _apply_size") :]
    body = body[: body.index("\nfunc ")]
    assert "COLLAPSED_HEIGHT if _collapsed else EXPANDED_HEIGHT" in body
    ## One outer panel; the tab strip and the Game tab's fold cards (GodModeFold) live inside it.
    assert panel.count("_panel = PanelContainer.new()") == 1, "the god-mode chrome must be one panel"
    assert panel.count("PanelContainer.new()") == 2, "only the panel and the tab strip"


def test_scene_has_every_slot_in_left_column() -> None:
    col = _column()
    assert sorted(col["slots"]) == sorted(SLOT_PANELS), col["slots"]
    assert col["anchors"] == (0.0, 0.0, 0.0, 0.0), "column must be anchored top-left"
    names = [n for n, _parent, _p in _tscn_nodes(_read(LAYOUT_TSCN))]
    for slot in SLOT_PANELS:
        assert names.count(slot) == 1, slot


def test_column_flush_with_hud_left_margin() -> None:
    """The column's left edge lines up with the minimap / match timer (hud.gd MARGIN)."""
    assert _column()["left"] == _num(_read(HUD), "MARGIN")


def test_hud_status_not_offset_for_sandbox() -> None:
    hud = _read(HUD)
    body = hud[hud.index("func _layout_status") :]
    body = body[: body.index("\nfunc ")]
    assert "sandbox" not in body.lower()
    assert "PRESET_TOP_WIDE" in body


# --- geometry ----------------------------------------------------------------


def test_all_panels_flush_left() -> None:
    for window in WINDOWS:
        view = _logical(window)
        for collapsed in (True, False):
            lefts = {r[0] for r in sandbox_rects(view, collapsed).values()}
            assert len(lefts) == 1, (window, collapsed, lefts)


def test_default_column_left_half_and_no_overlap() -> None:
    """Panels start minimized: that column must clear the whole HUD."""
    for window in WINDOWS:
        view = _logical(window)
        half = view[0] * 0.5
        gods = sandbox_rects(view, collapsed=True)
        for name, r in gods.items():
            assert r[2] <= half, f"{window} {name} right of center: {_fmt(r)}"
            assert r[0] >= 0.0 and r[1] >= 0.0 and r[3] <= view[1], f"{window} {name} off screen"
        names = list(gods)
        for i, a in enumerate(names):
            for b in names[i + 1 :]:
                assert not _overlaps(gods[a], gods[b]), f"{window}: {a} overlaps {b}"
        for role in ("none", "runner", "hunter"):
            huds = hud_rects(view, role)
            for g, gr in gods.items():
                for hname, hr in huds.items():
                    assert not _overlaps(gr, hr), f"{window} {role}: {g} {_fmt(gr)} overlaps {hname} {_fmt(hr)}"
        timer = hud_rects(view, "runner")["MatchTimer"]
        bottom = max(r[3] for r in gods.values())
        assert bottom + 12.0 <= timer[1], (window, bottom, timer)


def test_expanded_panels_stay_left_of_status() -> None:
    for window in WINDOWS:
        view = _logical(window)
        status = hud_rects(view, "runner")["Status"]
        for name, r in sandbox_rects(view, collapsed=False).items():
            assert r[2] <= status[0], (window, name, _fmt(r), "must stay left of the HUD status")


def test_expanded_panel_above_match_timer() -> None:
    """The open panel ends above the match timer / minimap in the bottom-left corner."""
    for window in WINDOWS:
        view = _logical(window)
        timer = hud_rects(view, "runner")["MatchTimer"]
        for name, r in sandbox_rects(view, collapsed=False).items():
            assert r[3] + 12.0 <= timer[1], (window, name, _fmt(r), "overlaps the match timer")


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
