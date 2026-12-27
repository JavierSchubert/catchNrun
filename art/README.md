# 3D art of CatchNRun

Sources and detailed models. Godot ignores this folder (`.gdignore`); the game loads the
reduced models in `assets/models`, built by `game/`.

| Path | What |
| --- | --- |
| `blender/*.py` | The models as scripts: `hunters`, `runners`, `buildings`, `terrain`; `kit` (shapes, rig, animation, export), `paint` (painted images), `textures` (tileable stone, lava) |
| `models/v3/` | Newest models, closest to the concept art. The game shows its hunters, buildings and terrain. `units`, `buildings`, `terrain` as `.glb`, `*_crimson.jpg` = colours of the second skin, `manifest.json` = sizes, triangles, animations |
| `models/v2/` | The game shows its runners (chosen over the v3 ones). Their scripts: `git show 887409c:art/blender/...`; their tileable images: `blender/textures` (v3 has `blender/textures_v3`) |
| `models/v1/` | First iteration (flat colours), only kept for comparison. Its scripts: `git show 5121dfd:art/blender/...` |
| `game/` | Makes `assets/models` from `models/` (which version per type: `VERSION` in `build.mjs`): about 1/7 of the triangles, the look baked into 512 px images (`build.mjs`, `hidden.py`, `bake.py`). Triangle budgets, image size and the shipped skin per type are at the top of `build.mjs`. `skins.py` adds the colours of the second skin of every unit (`_color_dark`, `_color_light`); run it after `build.mjs` |
| `ui/` | UI pictures and icon variants the game does not use at the moment |
| `moodboard/` | Builds the self-contained page that shows the concept and two versions side by side (`node build.mjs v2 v3`; `v1` works too) |

## Conventions

- 1 unit = 1 build cell (64 px in the game rules). Models stand on 0 and face -Y in Blender (+Z in Godot).
- Upgrade levels are separate meshes `<model>_tier1` ... `_tier4`: show all up to the current level.
- Every unit and building has two materials: `<model>` and `<model>_glow` (self-lit parts). Skins swap the colour image of both.
- `caldera_map`, `winter_map` and `oasis_map` are generated from `assets/maps/*_map` (same plateaus, ramps, pools, props) with the looks in `THEMES` (`blender/terrain.py`): rebuild them after map changes (`docs/maps.README.md`).
- The detailed `winter_map` and `oasis_map` (46 MB) are not in the repository: `build.py winter_map oasis_map` makes them, `game/build.mjs` reduces them.

## Rebuild

```bash
python -m venv venv && venv/bin/pip install bpy==5.3.1 pillow
venv/bin/python art/blender/textures.py          # only after changes to the tileable images
venv/bin/python art/blender/build.py             # everything, or: build.py tower guardian
cd art/game && npm install && PYTHON=../../venv/bin/python node build.mjs   # game models; or: build.mjs tower wall
godot --path . res://tests/world3d/hud_pictures_playground.tscn   # HUD pictures in assets/pictures (needs a display)
cd art/moodboard && npm install && node build.mjs && node thumbs.mjs && node build.mjs && node check.mjs
```
