# 3D art of CatchNRun

Sources and models for the move to 3D. Godot ignores this folder (`.gdignore`) until the game uses it.

| Path | What |
| --- | --- |
| `blender/*.py` | The models as scripts: `hunters`, `runners`, `buildings`, `terrain`; `kit` (shapes, rig, animation, export), `paint` (painted images), `textures` (tileable stone, lava) |
| `models/v2/` | Current models: `units`, `buildings`, `terrain` as `.glb`, `*_crimson.jpg` = colours of the second skin, `manifest.json` = sizes, triangles, animations |
| `models/v1/` | First iteration (flat colours), only kept for comparison. Its scripts: `git show 5121dfd:art/blender/...` |
| `moodboard/` | Builds the self-contained comparison page |

## Conventions

- 1 unit = 1 build cell (64 px in the 2D game). Models stand on 0 and face -Y in Blender (+Z in Godot).
- Upgrade levels are separate meshes `<model>_tier1` ... `_tier4`: show all up to the current level.
- Every unit and building has two materials: `<model>` and `<model>_glow` (self-lit parts). Skins swap the colour image of both.
- `caldera_map` is generated from `assets/maps/volcano_map` (same plateaus, ramps, lava): rebuild it after map changes.

## Rebuild

```bash
python -m venv venv && venv/bin/pip install bpy==5.3.1 pillow
venv/bin/python art/blender/textures.py          # only after changes to the tileable images
venv/bin/python art/blender/build.py             # everything, or: build.py tower guardian
cd art/moodboard && npm install && node build.mjs && node thumbs.mjs && node build.mjs && node check.mjs
```
