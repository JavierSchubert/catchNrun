"""Offline WP-27 checks — Research Center building, research flow wiring, research panel, Tower
specialization buttons (no Godot). Behaviour is covered by tests/research/research_center_test.

Run:  python tools/test/test_wp27_research_ui.py
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_research_center_is_buildable_once() -> None:
    cm = _read("src/construction/construction_manager.gd")
    assert '"research_center":' in cm
    assert "research_center.tscn" in cm and "research_center.tres" in cm
    assert "func owns_research_center" in cm
    assert "func is_capped" in cm
    assert 'building_key == "research_center"' in cm
    scene = _read("src/buildings/research_center.tscn")
    assert "res://balance/buildings/research_center.tres" in scene


def test_research_requests_are_host_checked() -> None:
    cm = _read("src/construction/construction_manager.gd")
    for name in ("func request_start_research", "func _rpc_request_start_research", "func _server_start_research",
                 "func request_cancel_research", "func _rpc_request_cancel_research", "func _server_cancel_research",
                 "func _own_lab"):
        assert name in cm, name
    own_lab = cm.split("func _own_lab")[1].split("\nfunc ")[0]
    assert "_can_build(peer_id)" in own_lab and "owner_peer_id != peer_id" in own_lab


def test_research_lab_component() -> None:
    lab = _read("src/research/research_lab.gd")
    assert "class_name ResearchLab" in lab
    for name in ("func start_status", "func server_start", "func server_tick", "func server_cancel",
                 "func server_on_removed", "func progress", "try_spend_crystals", "set_research_level",
                 "research_cancel_refund"):
        assert name in lab, name
    building = _read("src/buildings/building.gd")
    assert "ResearchLab.new(self)" in building
    assert "_research_lab.server_tick(delta)" in building
    assert building.count("_research_lab.server_on_removed()") == 2, "destroy + demolish refund"
    tscn = _read("src/buildings/building.tscn")
    for prop in ("research_id", "research_left", "research_total"):
        assert f'NodePath(".:{prop}")' in tscn, prop


def test_building_panel_keys() -> None:
    panel = _read("ui/hud/building_panel/building_panel.gd")
    assert 'KEY_R: "research_center"' in panel
    assert "KEY_R: BuildingDef.Kind.RESEARCH_CENTER" in panel
    assert "RESEARCH_PANEL_HOTKEY := KEY_E" in panel
    assert "SPEC_HOTKEYS" in panel and "request_specialize" in panel
    assert "Building.can_specialize" in panel
    tscn = _read("ui/hud/building_panel/building_panel.tscn")
    for node in ("ResearchCenterButton", "ResearchButton", "SpecSection", "SpecGrid", "SpecFocusButton",
                 "SpecFrostButton", "SpecWoundButton", "SpecWardenButton"):
        assert f'name="{node}"' in tscn, node


def test_research_panel_wired() -> None:
    panel = _read("ui/hud/research_panel/research_panel.gd")
    assert "class_name ResearchPanel" in panel
    assert 'GROUP := "research_ui"' in panel
    assert "ResearchCatalog.in_tab" in panel and "ResearchCatalog.status_text" in panel
    assert "request_start_research" in panel and "request_cancel_research" in panel
    assert "KEY_ESCAPE" in panel and "MOUSE_BUTTON_RIGHT" in panel
    hud = _read("game/match/hud.tscn")
    assert "research_panel.tscn" in hud and 'name="ResearchPanel"' in hud


def test_docs() -> None:
    research = _read("docs/research.README.md")
    ## The effect packages filled the Effects section: Tower, Base and Character.
    assert "## 6. Effects" in research
    for section in ("### Tower", "### Base", "### Character"):
        assert section in research, section
    assert "ResearchLab" in research
    controls = _read("docs/controls.README.md")
    assert "Research Center" in controls
    construction = _read("docs/construction.README.md")
    assert "Research Center" in construction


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
