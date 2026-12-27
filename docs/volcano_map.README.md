# Volcano map

The default match arena ("Caldera" in the lobby) since WP-38 (2026-12-02). All maps, choosing one and adding one: `maps.README.md`. This file describes the Volcano map and the rules every map follows: a lava lowland with four plateaus. Runners climb a plateau over its ramp and seal the ramp with Walls. Once the gate is built, the Hunter cannot follow, but the Runners can still get out through a one-cell door.

## 1. Files

| What | Where |
| --- | --- |
| Map scene + script (`ArenaMap`) | `assets/maps/volcano_map/volcano_map.tscn`, `src/maps/arena_map.gd` (shared by all maps): shapes only (placed parts, map border, generated cliffs, markers). What the rules, bots and servers use |
| Parts (building blocks) | `assets/maps/volcano_map/parts/`: `plateau_1…4.tscn` (plateau with its ramp), `lava_pool_1…4.tscn`, `lava_spire.tscn` (stone) |
| What players see | the 3D model `assets/models/map/caldera_map.glb` with its surroundings, built from the shapes by `art/blender/terrain.py` (`art/README.md`), shown by `MatchView3D` |
| Composed map reader (Python) | `tools/map_scene.py`: the map scene + its parts in map coordinates, used by all map tools |
| Bounds (single source of truth) | `MapCatalog` (size), read through `PlateauMap.world_bounds()` |
| Derived terrain generator | `tools/map_terrain.py` (cliff rim / band / rails + ramp gates) |
| Overlay check (shapes over the minimap picture) | `tools/map_overlay.py` → `build/reports/map_overlay_volcano.png` |
| Test | `tests/maps/arena_maps_test.tscn` |

## 2. Coordinates

- The scene is authored in its own coordinates, **0..4608 × 0..3072**.
- **Widened ×1.2 on 2026-12-06** (was 3840×2560): the parts kept their size and moved apart. Plateaus moved by whole build cells (≈ ×1.2), so their gates still fit the grid; the lava pools at the west / east / north edge stayed on their edge; spire, spawns, shop and loot moved with the centre.
- The match places it at **(−2304, −1536)** (`MapCatalog.create`), so world (0, 0) is the map centre and `PlateauMap.world_bounds() = Rect2(−2304, −1536, 4608, 3072)`.
- Camera, minimap, build grid, vision / fog and the unit clamp all read those bounds.
- The build grid (**64 px** cells, `ConstructionManager.CELL_SIZE`; 48 before the rescale) starts at the map's top-left corner, so a build cell `(x, y)` covers map-local `[64x, 64x + 64) × [64y, 64y + 64)`.
- Every `ArenaMap` getter returns **world** positions.

## 3. Parts: plateaus, lava, stones

The map is **composed of parts** (decision 2026-12-06). Each part is its own scene, authored around its own (0, 0). The map places it with the instance's **position and scale** (never rotate it: the map tools do not support that).

| Layer | Node | Part scene | Contents |
| --- | --- | --- | --- |
| Lava | `Lava/LavaPool1…4` | `lava_pool_1…4.tscn` | `Body` (StaticBody2D, obstacle layer) |
| Stones | `Props/LavaSpire` | `lava_spire.tscn` | `Body` |
| Plateaus | `Plateaus/Plateau1…4` | `plateau_1…4.tscn` | `Top` (Area2D data: the walkable top) + `Ramp` (Area2D data: the stairs); gate metadata on the instance |
| Obstacles | `Obstacles/North…East`, `Cliff/Band/RailN` | (map) | map border + **generated** cliffs in map space |

**Move or resize a part:**

1. In the Godot editor, open `volcano_map.tscn` (the editor draws the collision shapes) and move or scale a part instance (`Plateaus/Plateau2`, `Lava/LavaPool3`, …). Its data areas and lava / stone bodies move with it.
2. After moving or scaling a **plateau** (or a lava pool / stone near a ramp), run `python tools/map_terrain.py`. It rebuilds the cliff rim, band and rails around the plateaus where they stand now and picks new ramp gates. `tests/maps/arena_maps_test` fails ("outline edge(s) without a cliff rim") until you do.
3. Rebuild the 3D map and take the minimap picture again (`art/README.md`), otherwise players see the old place. `world3d_test` fails while the picture's plateaus do not match.
4. Check `python tools/map_overlay.py` and run the map test (reachability, gates, spawns).

Keep `Plateau1…N` in order: plateau *i* is vision level *i*, and its ramp is ramp *i*. The lava pools at the west, east and north edges are cut at the edge, so they only look right touching an edge.

**Minimap:** a picture of the 3D map (`assets/pictures/minimap_volcano.webp`, `MapCatalog.picture`).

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
| `Deposits/Deposit*` | Marker2D | places for mineral deposits (`economy.README.md` §2.3); free lowland |

Units collide with `obstacle | building`, and `PlacementValidator` rejects footprints on `obstacle`, so nothing walks or builds on cliffs, bands, rails, lava or the spire (Runners jump over cliffs, bands and rails, `controls.README.md` §4.1). **Building is allowed everywhere else**, in the lowland and on the plateaus (decision 2026-12-02).

To change a plateau's shape, edit its `Top` / `Ramp` polygons in the part scene (a ramp's mouth edge must use two plateau vertices), then run `python tools/map_terrain.py` (idempotent, ~5 s), rebuild the 3D map and look at the overlay. The tool refuses a ramp whose open stairs are too narrow for the Hunter or whose gate would not work. Ramp 4 was re-traced on 2026-12-02: the delivered polygon covered only the upper half of the stairs.

## 4. Body sizes and the base door

Rescaled on 2026-12-02 (user decision: a ramp should be sealed with 2–3 Walls, the figures bigger relative to the map).

| | Value |
| --- | --- |
| Build cell / Wall | **64 px** (1×1); Towers / Mines 128 px, Item Shop 192 px |
| Runner body radius | **22** (`balance/units/runner.tres` `body_radius`), 44 px wide |
| Hunter body radius | **40** (`balance/units/hunter.tres`), 80 px wide; melee range **100** (keeps the old 38 px gap between bodies) |
| Name / health bar | their height above the ground follows `body_radius / 16` (`Unit._apply_body_size`) |

**The gate:**
- Each ramp has a generated gate of **2 Walls** (`ArenaMap.gate_cells`): a row on ramp 1, 4-connected staircases on the diagonal ramps 2–4 (consecutive cells share an edge).
- A gate line never fills the ramp completely. At its ends less than one cell (< 64 px) stays free: too narrow for the Hunter (80 px), wide enough for a Runner (44 px) on some ramps.

**What `tools/map_terrain.py` checks geometrically for every ramp:**
- The open ramp lets the Hunter through.
- The full gate stops him.
- Runners can still get out: either through the end gap of the full gate (ramp 4), or through the **door** `ArenaMap.gate_door`. That is the one gate cell to leave free (ramps 1–3), so a **single Wall in the right spot** already keeps the Hunter out.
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

`tests/maps/arena_maps_test` loads every map of the catalog on real Godot physics and checks:

- Every obstacle body is on the `obstacle` layer.
- Moving / scaling a part moves its data and body.
- The generated cliff rim lies on every plateau outline (else: run `tools/map_terrain.py`).
- The shop spot and all spawns are free lowland, even for the Hunter's body.
- Every gate cell is placeable for a Wall.
- Reachability, as a flood fill from the shop over circle-shaped bodies (step 8 px):
  - open map → both bodies reach every plateau
  - all gates built → the Hunter reaches no plateau (Runners may pass the end gaps)
  - gates built with their `gate_door` left free → the Runner reaches every plateau, the Hunter none
  - only the three Wall places across each ramp top built → nobody passes; the middle one left free → only the Runner (`construction.README.md` §2.2)

## 7. Camera

Mouse wheel zooms between **0.5×** (far out: a whole plateau with its surroundings) and **1.5×**, 10 % per notch, eased, towards the cursor (the world point under the mouse stays put). Wheel over UI lists never zooms (`game/camera/match_camera.gd`, `tests/camera/camera_zoom_test`).

## 8. Open

- **Pathfinding** (WP-26): `NavigationMap` leads every unit over the ramps and through doors its body fits through, and Runners also straight over the cliffs (closing a ramp keeps out the Hunter, not another Runner); `arena_maps_test` compares it with the flood fill for open, walled and half-open ramps.
- **No high-ground vision:** plateaus do not change vision ranges.
- **Hunter sanctuary** around the shop (WP-39).
