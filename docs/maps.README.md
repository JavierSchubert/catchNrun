# Match maps

| Map | id | Size | Made for | Look |
| --- | --- | --- | --- | --- |
| Caldera | `volcano` | 4608 × 3072 | 2-5 players | Lava lowland, 4 plateaus (`volcano_map.README.md`) |
| Winter Village | `winter` | 5760 × 3840 | 4-8 players | Snow, 8 plateaus, Christmas tree in the middle, frozen lakes; it snows and the mineral deposits are presents |
| Oasis | `oasis` | 5760 × 3840 | 4-8 players | Desert, 8 plateaus, pools, palms, an obelisk in the middle |

A lobby takes up to 8 players (1 Hunter, 7 Runners) on every map. "Made for" is only advice: the big maps have one plateau per Runner and seven Runner spawns.

`src/maps/map_catalog.gd` (`MapCatalog`) is the single list: name, size, 3D model, light, weather, presents. `MapCatalog.current` is the map of the running or next match. `PlateauMap.world_bounds()` gives its size to camera, minimap, build grid, vision and unit clamp. The middle of every map is world (0, 0).

## Choosing a map

- **Lobby:** the host clicks a card (`MapPicker`); everybody sees the choice. `GameManager.choose_map` accepts it only from the session host and only in the lobby, then the server sends it to all peers. Who joins later gets it on registering.
- **Sandbox:** the scenario picker shows the same cards.
- **Command line:** `-- --map=winter` for a host, a server or `--scene=sandbox`.

`game/match/match.gd` adds the map scene as node `Map` before the rest of the match is ready.

## What scales with the map

The number of deposits that hold Minerals at the same time is `mineral_deposit_count` × area of the map / area of Caldera, at most the number of `Deposits` markers.

## Adding a map

1. Describe the layout in `tools/new_map.py` (`LAYOUTS`) and run `python tools/new_map.py <id>`. It writes `assets/maps/<id>_map/` and turns every ramp a little until 2-3 Walls seal it. It overwrites the scene: after that, edit the map in Godot (`volcano_map.README.md` §3) and run `python tools/map_terrain.py <id>`.
2. Look at it with `python tools/map_overlay.py <id>` (`build/reports/map_overlay_<id>.png`).
3. Add its look to `THEMES` in `art/blender/terrain.py` and its size to `BUDGET` in `art/game/build.mjs`, then build the 3D map (`art/README.md`).
4. Add it to `MapCatalog.MAPS`.
5. Take its picture: `godot --path . res://tests/world3d/hud_pictures_playground.tscn -- --only=minimap_<id>` (needs a display).
6. `tests/maps/arena_maps_test` and `tests/world3d/world3d_test` check every map in the catalog.

Steps 3 and 5 are needed again whenever plateaus, pools or props move.
