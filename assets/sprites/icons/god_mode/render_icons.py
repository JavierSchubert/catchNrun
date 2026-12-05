"""The god-mode line icons: their path data, and the SVG files rendered from it.

Every icon is one SVG path on a 24 x 24 grid, drawn as a 2 px white line with round ends.
Running this script writes ICONS as <name>.svg next to it:

    python assets/sprites/icons/god_mode/render_icons.py

The .svg files are what the game uses: scenes show them directly (tinted with modulate), and
GodModeStyle.icon() (ui/sandbox/god_mode_style.gd) reads them, swaps the white stroke for the
colour it needs and rasterises them crisply at any size. To add an icon, add a path here and
run the script (or drop any SVG of the same form into this folder). Keep the white stroke
`stroke="#ffffff"`: that is what GodModeStyle recolours.

Import them as DPITexture (Import dock: "Import As: DPITexture", importer "svg" in the
.svg.import file). A DPITexture keeps the SVG source, which GodModeStyle reads with
get_source() — also in exported builds, which do not ship the raw .svg files. A new icon gets
the default texture importer: switch it to DPITexture once.
"""

from __future__ import annotations

from pathlib import Path

HERE = Path(__file__).resolve().parent

TEMPLATE = (
    '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
    'fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="{d}"/></svg>\n'
)

## 24 x 24 stroke paths.
ICONS = {
	"sword": "M14.5 17.5 3 6V3h3l11.5 11.5 M13 19l6-6 M16 16l4 4 M19 21l2-2",
	"heart": "M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7Z",
	"shield": "M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z",
	"crystal": "M6 3h12l4 6-10 12L2 9z M2 9h20 M12 21 8 9l4-6 4 6-4 12",
	"clock": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M12 6v6l4 2",
	"zap": "M13 2 3 14h9l-1 8 10-12h-9l1-8z",
	"speed": "M4 12h13 M13 6l6 6-6 6 M4 7h5 M4 17h5",
	"target": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M12 18a6 6 0 1 0 0-12 6 6 0 0 0 0 12z M12 14a2 2 0 1 0 0-4 2 2 0 0 0 0 4z",
	"star": "M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21l1.2-6.8-5-4.9 6.9-1z",
	"plus": "M12 5v14 M5 12h14",
	"minus": "M5 12h14",
	"trend": "M22 7 13.5 15.5 8.5 10.5 2 17 M16 7h6v6",
	"eye": "M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
	"drop": "M12 2.7l5.7 5.6a8 8 0 1 1-11.3 0z",
	"body": "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M4 21a8 8 0 0 1 16 0",
	"tower": "M5 21h14 M7 21V9h10v12 M6 9V4h3v2h2V4h2v2h2V4h3v5 M10 21v-4h4v4",
	"wall": "M3 5h18v14H3z M3 12h18 M9 5v7 M15 12v7",
	"flask": "M9 3h6 M10 3v6L4 20h16L14 9V3",
	"users": "M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M2 21a7 7 0 0 1 14 0 M17 4a4 4 0 0 1 0 7 M22 21a7 7 0 0 0-4-6.3",
	"bot": "M12 8V4H8 M4 8h16v12H4z M2 14h2 M20 14h2 M15 13v2 M9 13v2",
	"monitor": "M3 4h18v12H3z M8 20h8 M12 16v4",
	"pad": "M6 12h4 M8 10v4 M15 13h.01 M18 11h.01 M17.3 5H6.7a4 4 0 0 0-4 3.6L2 15a3 3 0 0 0 5.2 2.1L9 15h6l1.8 2.1A3 3 0 0 0 22 15l-.7-6.4A4 4 0 0 0 17.3 5z",
	"crosshair": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M22 12h-4 M6 12H2 M12 6V2 M12 22v-4",
	"list": "M8 6h13 M8 12h13 M8 18h13 M3 6h.01 M3 12h.01 M3 18h.01",
	"log": "M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z M14 2v6h6 M16 13H8 M16 17H8",
	"toggle": "M8 6h8a6 6 0 0 1 0 12H8A6 6 0 0 1 8 6z M16 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
	"restart": "M3 12a9 9 0 1 0 3-6.7L3 8 M3 3v5h5",
	"exit": "M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4 M16 17l5-5-5-5 M21 12H9",
	"trash": "M3 6h18 M8 6V4h8v2 M19 6l-1 14H6L5 6",
	"level": "M7 11l5-5 5 5 M7 17l5-5 5 5",
	"search": "M11 19a8 8 0 1 0 0-16 8 8 0 0 0 0 16z M21 21l-4.35-4.35",
	"chevron_right": "M9 18l6-6-6-6",
	"chevron_down": "M6 9l6 6 6-6",
	"grid": "M3 3h7v7H3z M14 3h7v7h-7z M14 14h7v7h-7z M3 14h7v7H3z",
}


def main() -> None:
    for name, path in ICONS.items():
        (HERE / f"{name}.svg").write_text(TEMPLATE.format(d=path), encoding="utf-8")
    print(f"wrote {len(ICONS)} icons to {HERE}")


if __name__ == "__main__":
    main()
