# 3D conversion plan

State 2026-12-24: steps 1 and 2 done, speed check on a real graphics card open. Models: `art/README.md`.

## Principle

Rules, network, navigation, vision and collision stay 2D and unchanged. Only the presentation
becomes 3D. 64 px = 1 unit, `(x, y)` px -> `(x / 64, height, y / 64)`. The server and headless tests
never load 3D.

Checked in a throwaway prototype (Godot 4.7.2, GL Compatibility):

- All 34 models and their animations load.
- Existing 2D drawings (rings, grid, fog) rendered into a texture lie correctly on the 3D ground,
  below the units (step 2: also on ramps and plateaus).
- Screen -> ground -> 2D position is exact with a perspective camera (step 2: also on ramps and plateaus).
- Map, one Hunter and one Runner already draw about 990,000 primitives per frame (shadow passes
  included), so step 1 is required. Frame rate on a real GPU is not measured yet.

## Decisions (user)

| Topic | Recommendation | Status |
| --- | --- | --- |
| Camera | perspective, 58 degrees, no rotation, zoom as today | decided 2026-12-24 |
| Colours | Hunter Crimson Obsidian, Runners and structures gold (today everything would be gold) | decided 2026-12-24 |
| Variants | `sprite_index` 0-4 -> the five Hunter / Runner models, picked in the lobby as today | decided 2026-12-24 |
| HUD | keep the layout, only replace portraits, build icons and the minimap picture | decided 2026-12-24 |

## Steps

Each step ends playable, with a `-Quick` run and a web export. `--view=3d` / F4 switches between
2D and 3D until step 6.

1. **Game models.** Done: `assets/models`, loaded by `src/world3d/model_view.gd` (one surface per tier,
   animations by name). Hunter 10,000 triangles, Runner 6,500, structure 5,500, shop 7,000, wall 1,600,
   map 48,700. Imported size 23 MB (goal 25). A full match (8 units, 60 structures) draws 550,000
   triangles with 300 draw calls at normal zoom, 720,000 / 380 at far zoom, shadows included.
   Speed check: `tests/world3d/match_benchmark_playground.tscn`. **Open:** its result on a real
   graphics card in the browser (goal: 60 fps, at least 30 on weak notebooks).
2. **World and camera.** Done: `src/world3d/match_view_3d.gd`, switched with `--view=3d` or F4 (2D stays the
   default until step 4). The 2D world is drawn into a picture that the ground shader puts on the
   3D ground, so fog, build grid, ghost, rings and markers already follow ramps and plateaus. Units
   and structures are flat pictures in it until step 3. All mouse reads go through `WorldView`
   (ground height included), `MatchCamera` steers both views. Tests: `tests/world3d/world3d_test`.
3. **Units and structures.** Model views follow the 2D nodes: facing, animations (walk, attack, hit,
   death, cast, dodge, build), level -> tier, build progress, visibility from Vision. Clicks also hit
   the visible model, not only the footprint. The sword is replaced by the Hunter's arm blades.
4. **Overlays and effects.** (Ground overlays: done in step 2.) Fog on the models; health
   bars, names and damage numbers above the models; projectiles, skill effects, last-known
   structures.
5. **HUD pictures.** Portraits, build icons and minimap rendered from the models.
6. **Finish.** Remove the 2D art and the switch, tune quality and download size, update docs, full test run.

## Risks

- **Web performance:** see step 1. Fallbacks: fewer shadows,
  distance levels, smaller textures.
- **Hidden units:** tall structures can cover units behind them; own units get an outline there.
- **Tests:** 39 scenes with 305 tests check mostly rules. Four of them mention sprites or structure art
  (`hunter_skills`, `tower_research`, `lobby_and_selection`, `volcano_map`) and may need changes.
- **Names:** "Archon" and the Protoss-like look should change before a public release.
