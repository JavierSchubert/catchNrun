# 3D conversion plan

State 2026-12-24: steps 1 to 4 done, speed check on a real graphics card open. Models: `art/README.md`.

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

Each step ends playable, with a `-Quick` run and a web export.

1. **Game models.** Done: `assets/models`, loaded by `src/world3d/model_view.gd` (one surface per tier,
   animations by name). Hunter 10,000 triangles, Runner 6,500, structure 5,500, shop 7,000, wall 1,600,
   map 48,700. Imported size 23 MB (goal 25). A full match (8 units, 60 structures) draws 550,000
   triangles with 300 draw calls at normal zoom, 720,000 / 380 at far zoom, shadows included.
   Speed check: `tests/world3d/match_benchmark_playground.tscn`. **Open:** its result on a real
   graphics card in the browser (goal: 60 fps, at least 30 on weak notebooks).
2. **World and camera.** Done: `src/world3d/match_view_3d.gd`, the only view since step 6. The 2D world is drawn into a picture that the ground shader puts on the
   3D ground, so fog, build grid, ghost, rings and markers already follow ramps and plateaus. All mouse reads go through `WorldView`
   (ground height included), `MatchCamera` steers the 3D camera. Tests: `tests/world3d/world3d_test`.
3. **Units and structures.** Done: `src/world3d/entity_models.gd` keeps one model per unit, structure, shop
   and last-known structure; `unit_model.gd` / `structure_model.gd` only read the 2D nodes. No new
   network data: attack follows `Unit.swung`, tower fire `Building.fired`, everything else is
   derived (speed, health, skill timers, level, `progress_ratio`). Clicks, hover and cursor use
   `WorldView.touched`: the visible model first, then the ground. Done early from step 4, because the
   models would have covered them: names, bars and status icons above the models, last-known
   structures as dark models, structures darkened by the fog, Phase and status tint, an outline in
   team colour where something covers a unit.
4. **Overlays and effects.** Done; matches now start in 3D. `shot_model.gd`: Tower shots fly from the gun to
   the body and flash there, darkened by the fog. `FloatingNumber.show_at`: damage numbers rise above the
   model. `unit_effects.gd`: Sprint streak, Breaker glow, Frenzy edge and ring, Plunder crystals, Phase
   edge and see-through. `hologram.gdshader`: the structure under the cursor before it is placed. Rings,
   build grid, waypoints and the Seek circle stay on the ground on purpose. Structure models are
   loaded at match start, so the first one does not stop the game.
5. **HUD pictures.** Done: 30 still pictures in `assets/pictures` (0.8 MB), taken from the game models by
   `tests/world3d/hud_pictures_playground.tscn`; the HUD and the lobby load no 3D models. `ui/widgets/model_pictures.gd`
   hands them out: portraits by look, structure icons by level (same parts as the model), shop, minimap.
   Sizes and layout are unchanged.
   Damage numbers rise beside a unit's health bar instead of over it.
6. **Finish.** Done: the 2D view, its switch, art and art tools are gone; a match without a screen
   (server, bots, headless tests) simply runs without `MatchView3D`. The map scene holds shapes only.
   `ViewQuality`: Auto / High / Medium / Low in the settings menu (edge smoothing, shadows, 3D resolution); Auto
   steps down below 40 fps. Unused UI pictures moved to `art/ui`, large ones are imported smaller. Web game
   data 96.7 -> 45.9 MB, of it 18 MB music and 23 MB models. Lobby figures 32 -> 56 px.
   **Open:** the frame rate on a real graphics card (step 1).

## Risks

- **Web performance:** see step 1. Fallback: `ViewQuality` (step 6). Next ones if needed:
  distance levels, smaller textures.
- **Hidden units:** tall structures can cover units behind them; every visible unit shows its outline through them (step 3).
- **Names:** "Archon" and the Protoss-like look should change before a public release.
