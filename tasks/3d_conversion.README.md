# 3D conversion plan

State 2026-12-24: planned, not started. Models: `art/README.md`.

## Principle

Rules, network, navigation, vision and collision stay 2D and unchanged. Only the presentation
becomes 3D. 64 px = 1 unit, `(x, y)` px -> `(x / 64, height, y / 64)`. The server and headless tests
never load 3D.

Checked in a throwaway prototype (Godot 4.7.2, GL Compatibility):

- All 34 models and their animations load.
- Existing 2D drawings (rings, grid, fog) rendered into a texture lie correctly on the 3D ground,
  below the units. Checked on flat ground only, not on ramps and plateaus.
- Screen -> ground -> 2D position is exact with a perspective camera (flat ground).
- Map, one Hunter and one Runner already draw about 990,000 primitives per frame (shadow passes
  included), so step 1 is required. Frame rate on a real GPU is not measured yet.

## Decisions (user)

| Topic | Recommendation | Status |
| --- | --- | --- |
| Camera | perspective, 58 degrees, no rotation, zoom as today | open |
| Colours | Hunter Crimson Obsidian, Runners and structures gold (today everything would be gold) | open |
| Variants | `sprite_index` 0-4 -> the five Hunter / Runner models, picked in the lobby as today | open |
| HUD | keep the layout, only replace portraits, build icons and the minimap picture | open |

## Steps

Each step ends playable, with a `-Quick` run and a web export. A launch option switches between
2D and 3D until step 6.

1. **Game models.** Reduced versions of v2: units about 10k triangles, structures about 5k, walls
   about 1.5k, map about 40k; normal maps keep the detail; textures 512-1024. Goal: at most 25 MB
   for all models. Measure a full match (8 players, 60 structures) in the browser.
2. **World and camera.** 3D view in `match.tscn`: map, light, camera, ground height (plateaus, ramps),
   one shared function each for screen -> world and world -> screen. Replace the mouse reads in
   selection, construction, skills, cursor and HUD. `MatchCamera` keeps its controls and bounds.
3. **Units and structures.** Model views follow the 2D nodes: facing, animations (walk, attack, hit,
   death, cast, dodge, build), level -> tier, build progress, visibility from Vision. Clicks also hit
   the visible model, not only the footprint. The sword is replaced by the Hunter's arm blades.
4. **Overlays and effects.** Fog, build grid, ghost, rings and move markers on the ground; health
   bars, names and damage numbers above the models; projectiles, skill effects, last-known
   structures.
5. **HUD pictures.** Portraits, build icons and minimap rendered from the models.
6. **Finish.** Remove the 2D art and the switch, tune quality and download size, update docs, full test run.

## Risks

- **Web performance:** measured in step 1, before gameplay code changes. Fallbacks: fewer shadows,
  distance levels, smaller textures.
- **Hidden units:** tall structures can cover units behind them; own units get an outline there.
- **Plateaus:** the picture moves up with height, so every click has to use the ground height.
- **Tests:** 39 scenes with 305 tests check mostly rules. Four of them mention sprites or structure art
  (`hunter_skills`, `tower_research`, `lobby_and_selection`, `volcano_map`) and may need changes.
- **Names:** "Archon" and the Protoss-like look should change before a public release.
