# Volcano map

The default match arena since WP-38 (2026-12-02): a lava lowland with four plateaus. Runners climb a plateau over its ramp and seal the ramp with Walls. Once the gate is built, the Hunter cannot follow, but the Runners can still get out through a one-cell door.

## 1. Files

| What | Where |
| --- | --- |
| Map scene + script (`VolcanoMap`) | `assets/maps/volcano_map/volcano_map.{tscn,gd}`: ground + placed parts + border / generated cliffs + markers |
| Parts (building blocks) | `assets/maps/volcano_map/parts/`: `plateau_1…4.tscn` (plateau with its ramp), `lava_pool_1…4.tscn`, `lava_spire.tscn` (stone), `lava.gdshader` |
| Surroundings | painted border `assets/sprites/maps/volcano_map/cliff_border_overlay.png` → `python tools/volcano_map_border.py` → `border/{north,south,west,east}.png` + the `Border` node; the abyss `assets/maps/volcano_map/map_edge.{gd,gdshader}` (`MapEdge`) |
| Art | `assets/sprites/maps/volcano_map/ground.png` (3840×2560, shown ×1.2) and `parts/<part>.png` (+ `<part>_heat.png` for lava), **generated**: never paint over them |
| Art source + generator | `assets/sprites/maps/volcano_map/map_painted.png` (the original 1536×1024 painting; import "skip", never shipped) → `python tools/volcano_map_art.py` (~2 min, deterministic) |
| Composed map reader (Python) | `tools/volcano_map_scene.py`: the map scene + its parts in map coordinates, used by all map tools |
| Bounds (single source of truth) | `src/maps/plateau_map.gd` (`PlateauMap.WORLD_BOUNDS`, `MAP_ORIGIN`); `Unit.MAP_BOUNDS` reads it |
| Derived terrain generator | `tools/volcano_map_terrain.py` (cliff rim / band / rails + ramp gates) |
| Overlay check (shapes over the art) | `tools/volcano_map_overlay.py` → `build/reports/volcano_map_overlay.png` |
| Test | `tests/maps/volcano_map_test.tscn` |

## 2. Coordinates

- The scene is authored in its own coordinates, **0..4608 × 0..3072** (`Ground` = `ground.png`, `scale ×1.2`, `centered = false`, linear filter with mipmaps). The parts' art is shown ×1.25.
- **Widened ×1.2 on 2026-12-06** (was 3840×2560): the parts kept their size and moved apart. Plateaus moved by whole build cells (≈ ×1.2), so their gates still fit the grid; the lava pools at the west / east / north edge stayed on their edge; spire, spawns, shop and loot moved with the centre.
- `match.tscn` instances it at **`PlateauMap.MAP_ORIGIN` = (−2304, −1536)**, so world (0, 0) is the map centre and `Unit.MAP_BOUNDS = Rect2(−2304, −1536, 4608, 3072)`.
- Camera, minimap, build grid, vision / fog and the unit clamp all read those bounds.
- The build grid (**64 px** cells, `ConstructionManager.CELL_SIZE`; 48 before the rescale) starts at the map's top-left corner, so a build cell `(x, y)` covers map-local `[64x, 64x + 64) × [64y, 64y + 64)`.
- Every `VolcanoMap` getter returns **world** positions.

## 3. Parts: ground, plateaus, lava, stones

The map is **composed of parts** (decision 2026-12-06). Each part is its own scene, authored around its own (0, 0). The map places it with the instance's **position and scale** (never rotate it: the cliff faces look south and the light comes from above).

| Layer (draw order) | Node | Part scene | Contents |
| --- | --- | --- | --- |
| Ground | `Ground` | (sprite) | the plain lowland everywhere, also where plateaus and lava stand now (repainted under them) |
| Lava | `Lava/LavaPool1…4` | `lava_pool_1…4.tscn` | `Art` (with `lava.gdshader`) + `Body` (StaticBody2D, obstacle layer) |
| Stones | `Props/LavaSpire` | `lava_spire.tscn` | `Art` (glows like lava) + `Body` |
| Plateaus | `Plateaus/Plateau1…4` | `plateau_1…4.tscn` | `Art` + `Top` (Area2D data: the walkable top) + `Ramp` (Area2D data: the stairs); gate metadata on the instance |
| Abyss | `Edge` (z −11) | `MapEdge` | the animated abyss outside the map (see below) |
| Border | `Border` (z −8) | (sprites) | the painted map border: rim stones and the south wall (see below) |
| Obstacles | `Obstacles/North…East`, `Cliff/Band/RailN` | (map) | map border + **generated** cliffs in map space |

**Move or resize a part:**

1. In the Godot editor, open `volcano_map.tscn` and move or scale a part instance (`Plateaus/Plateau2`, `Lava/LavaPool3`, …). A part's art, data areas and lava / stone bodies move with it.
2. After moving or scaling a **plateau** (or a lava pool / stone near a ramp), run `python tools/volcano_map_terrain.py`. It rebuilds the cliff rim, band and rails around the plateaus where they stand now and picks new ramp gates. `tests/maps/volcano_map_test` fails ("outline edge(s) without a cliff rim") until you do.
3. Check `python tools/volcano_map_overlay.py` and run the map test (reachability, gates, spawns).

Keep `Plateau1…N` in order: plateau *i* is vision level *i*, and its ramp is ramp *i*. The lava pools at the west, east and north edges are cut at the edge (the painting ends there), so they only look right touching an edge; the rim stones cover the cut.

**Minimap:** in 3D a picture of the 3D map (`assets/pictures/minimap.webp`); after moving a part, rebuild the 3D map and take the picture again (`art/README.md`), `world3d_test` checks that the plateaus match. In the 2D view the map draws itself small at match start (`VolcanoMap.preview_image`: ground + parts where they stand). A moved part shows up there without baking anything.

**Lava animation** (`parts/lava.gdshader`, on every lava pool and the spire): the painted lava stays and its hot parts (the `heat` mask, built by the art tool) pulse in sequences. Slow heat waves roll south-east across the pool (`wave_period` 3.2 s), and every lava cell (`cell_size` ~26 texture px) flares on its own beat (`cell_period` 2.4 s), so the cells light up one after another. The dark rock stays as painted. It runs per client in the shader (no frames, no network) and works in the web build (GL Compatibility). Tune the strength per pool in the material (`glow`, `dim`, `hot_color`).

**Surroundings** (2026-12-06): the map does not end in the empty grey background.
- **Border** (painted, `cliff_border_overlay.png`): a frame of rim stones around the whole map, with a massive stone wall below the south edge. Its rim stones run along `MAP_RECT` in the source, (158, 58)–(3978, 2603) px, which `tools/volcano_map_border.py` lays onto the map edge (×1.2067).
  - The frame is ~80 % transparent, so the tool cuts it into four strips (`border/north|south|west|east.png`, lossy WebP with mipmaps) and writes the `Border` node (offset, scale, one Sprite2D per strip).
  - The source's import is "skip", so it never ships.
  - **To change the border,** replace the source and rerun the tool. If the rim stones move in the new painting, adjust `MAP_RECT`.
- **Abyss** (`Edge`, `map_edge.gd` + `map_edge.gdshader`): dark depth with lava glowing far below, drifting smoke and rising embers, under the border.
  - `MapEdge` builds four strips around `PlateauMap.SIZE` reaching `margin` (3000) outward, more than the camera can show past an edge at its furthest zoom.
  - Tune it in the `Edge` material: `glow_strength`, `shadow_depth`, colours.
- **Purely visual,** per client. The border bodies in `Obstacles/` keep units in.

### Art pipeline (2026-12-06)

`tools/volcano_map_art.py` builds all map art from the painting:

- **Props removed:** the 13 rock piles and the 3 corner spires had no collision, so units walked through what read as obstacles. They come back as separate stone parts. The centre lava spire is the `LavaSpire` part.
- **Cut:** every part is cut where its `metadata/art_origin` says it sat in the painting, with a soft edge:
  - plateaus: top + ramp + the cliff face below + the shadow at its foot;
  - lava pools: the painted lava (found by colour near the collision shape) + pit walls + glow;
  - the spire: with its glowing cracks.
- **Ground:** everything under the parts is repainted as lowland, filled in pieces from clean ground elsewhere and Poisson-blended. Glowing spots are never used as a source.
- **×2 resolution plus detail** that holds up when zoomed in: grain, scorch / ash patches, hairline cracks and fine gravel on the ground, grain and light cracks on the plateau tops.
- **Import:** lossy WebP 0.85 with mipmaps for ground and parts; the heat masks are lossless.
- **Ground size:** `GROUND_SIZE` 3840×2560, shown ×1.2 over the 4608×3072 map. The ground is the painting stretched ×1.2 (plain lowland, so it does not show), then detailed at full resolution.
- **Changing the art:** to repaint, replace `map_painted.png` and rerun the tool, never the generated PNGs. A part's cut follows its polygons and `art_origin` (where it is in the painting), not where it stands on the map.

### Nodes in detail

| Node | Type | Meaning |
| --- | --- | --- |
| `Obstacles/Cliff1…4` | StaticBody2D, layer `obstacle` (2) | **generated**: 16 px rim along each plateau outline, open at the ramp mouth |
| `Obstacles/Band1…4` | StaticBody2D, layer 2 | **generated**: 80 px band outside the rim and 80 px straight down under the south-facing rim (the visible cliff face), ramp kept clear |
| `Obstacles/Rail1…4` | StaticBody2D, layer 2 | **generated**: the ramp's side rails, so a ramp is only entered from its bottom |
| `Lava/LavaPoolN/Body`, `Props/LavaSpire/Body` | StaticBody2D, layer 2 | lava pools and the lava spire (part of the part, moves with it) |
| `Obstacles/North/South/West/East` | StaticBody2D, layer 2 | map border |
| `Plateaus/PlateauN/Top` | Area2D, layer 0 (data) | walkable plateau top (`plateau_at`, `plateau_point`) |
| `Plateaus/PlateauN/Ramp` | Area2D, layer 0 (data) | the stairs; `PlateauN` metadata `gate_cells`, `gate_axis`, `gate_door` (generated) |
| `Spawns/Player1…4`, `Spawns/Hunter` | Marker2D | Runner spawns (more players share them in a small ring) and the Hunter spawn |
| `ShopSpot` | Marker2D | Item Shop centre, south of the lava spire |
| `Loot` | Marker2D | reserved for resource deposits (WP-29) |

Units collide with `obstacle | building`, and `PlacementValidator` rejects footprints on `obstacle`, so nothing walks or builds on cliffs, bands, rails, lava or the spire. **Building is allowed everywhere else**, in the lowland and on the plateaus (decision 2026-12-02).

To change a plateau's shape, edit its `Top` / `Ramp` polygons in the part scene (traced over its art; a ramp's mouth edge must use two plateau vertices), then run `python tools/volcano_map_terrain.py` (idempotent, ~40 s) and look at the overlay. The tool refuses a ramp whose open stairs are too narrow for the Hunter or whose gate would not work. Ramp 4 was re-traced on 2026-12-02: the delivered polygon covered only the upper half of the stairs.

## 4. Body sizes and the base door

Rescaled on 2026-12-02 (user decision: a ramp should be sealed with 2–3 Walls, the figures bigger relative to the map).

| | Value |
| --- | --- |
| Build cell / Wall | **64 px** (1×1); Towers / Mines 128 px, Item Shop 192 px |
| Runner body radius | **22** (`balance/units/runner.tres` `body_radius`), 44 px wide |
| Hunter body radius | **40** (`balance/units/hunter.tres`), 80 px wide; melee range **100** (keeps the old 38 px gap between bodies) |
| Sprite / weapon / name / health bar | scale with `body_radius / 16` (`Unit._apply_body_size`) |

**The gate:**
- Each ramp has a generated gate of **2 Walls** (`VolcanoMap.gate_cells`): a row on ramp 1, 4-connected staircases on the diagonal ramps 2–4 (consecutive cells share an edge).
- A gate line never fills the ramp completely. At its ends less than one cell (< 64 px) stays free: too narrow for the Hunter (80 px), wide enough for a Runner (44 px) on some ramps.

**What `tools/volcano_map_terrain.py` checks geometrically for every ramp:**
- The open ramp lets the Hunter through.
- The full gate stops him.
- Runners can still get out: either through the end gap of the full gate (ramp 4), or through the **door** `VolcanoMap.gate_door`. That is the one gate cell to leave free (ramps 1–3), so a **single Wall in the right spot** already keeps the Hunter out.
- The check is a circle flood fill, with a 4 px margin on both body sizes.
- Not every free cell is a door: leaving out the middle of an L-shaped staircase only opens a corner point.

**Probed on real physics** (every single missing gate cell): the Hunter never got up. Forgetting one Wall is therefore not a security hole; he can still break Walls.

The cliff band keeps the Hunter away from the rim, so his melee never reaches structures standing on the plateau.

## 5. Spawns and shop

- Runners spawn on `Spawns/Player1…4`, the Hunter on `Spawns/Hunter` (`match.gd _position_for`).
- In the sandbox, the Runner takes the spawn furthest from the Hunter's (> 500 px, outside his acquisition range).
- The Item Shop stands on `ShopSpot`: the map centre is the lava spire.
- **Sanctuary** (WP-39): a 300 px circle around the shop, drawn as a faint cyan ring on the ground. The Hunter regenerates ×10 there while out of combat, and nothing can be built in it. 300 px stays clear of the plateau 4 cliff band (~270 px north of `ShopSpot`, the ring touches only the band, not the plateau top at ~335 px).

## 6. Tests

`tests/maps/volcano_map_test` loads the map on real Godot physics and checks:

- Every obstacle body is on the `obstacle` layer, and the ground covers exactly `Unit.MAP_BOUNDS`.
- Every part has its art. Moving / scaling a part moves its data and body. The minimap preview is composed from the parts.
- The abyss (`Edge`) reaches further than the camera can look past an edge and leaves the map free; the painted `Border` covers every map edge.
- The generated cliff rim lies on every plateau outline (else: run `tools/volcano_map_terrain.py`).
- The shop spot and all spawns are free lowland, even for the Hunter's body.
- Every gate cell is placeable for a Wall.
- Reachability, as a flood fill from the shop over circle-shaped bodies (step 8 px):
  - open map → both bodies reach every plateau
  - all gates built → the Hunter reaches no plateau (Runners may pass the end gaps)
  - gates built with their `gate_door` left free → the Runner reaches every plateau, the Hunter none

## 7. Camera

Mouse wheel zooms between **0.5×** (far out: a whole plateau with its surroundings) and **1.5×**, 10 % per notch, eased, towards the cursor (the world point under the mouse stays put). Wheel over UI lists never zooms (`game/camera/match_camera.gd`, `tests/camera/camera_zoom_test`).

## 8. Open

- **Pathfinding** (WP-26 + terrain addition): movement is still a straight line. A click from the lowland onto a plateau slides along the cliff band, and the Hunter bot does not find ramps yet.
- **No high-ground vision:** plateaus do not change vision ranges.
- **Hunter sanctuary** around the shop (WP-39).
