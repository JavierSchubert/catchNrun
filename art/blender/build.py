"""Builds every model: python build.py [names...] -> ../models/<group>/<name>.glb + ../models/manifest.json

Needs the Blender Python module (pip install bpy==5.3.1). Run textures.py first when textures/ is empty.
Each model is built in its own process, so a rebuild of everything uses all cores but one.
"""
import importlib
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "models"
GROUPS = {"hunters": "units", "runners": "units", "buildings": "buildings", "terrain": "terrain"}


def build_one(module, func):
    import kit
    kit.clear()
    m = getattr(importlib.import_module(module), func)().build()
    path = OUT / GROUPS[module] / f"{m.name}.glb"
    path.parent.mkdir(parents=True, exist_ok=True)
    m.export(path)
    v = [c for p in m.parts for c in p[3]]
    print("RESULT" + json.dumps({"name": m.name, "file": f"{GROUPS[module]}/{m.name}.glb", "triangles": m.tris, "bones": len(m.bones) if m.rig else 0,
                                 "size": [round(max(c[i] for c in v) - min(c[i] for c in v), 2) for i in range(3)],
                                 "animations": [{"name": a[0], "seconds": a[1], "loop": a[2]} for a in m.anims]}), flush=True)


def main(only):
    import kit
    jobs = [(mod, f.__name__) for mod in GROUPS for f in importlib.import_module(mod).ALL if not only or f.__name__ in only]

    def run(job):
        r = subprocess.run([sys.executable, __file__, "--one", *job], capture_output=True, text=True)
        line = next((s for s in r.stdout.splitlines() if s.startswith("RESULT")), None)
        if r.returncode or not line:
            print("FAILED", job, r.stderr[-1500:], flush=True)
            return None
        info = json.loads(line[6:])
        print(f"{info['name']:22} {sum(info['triangles'].values()):7} triangles  {len(info['animations'])} animations", flush=True)
        return info
    with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) - 1)) as pool:
        done = list(pool.map(run, jobs))
    path = OUT / "manifest.json"
    old = {m["name"]: m for m in json.loads(path.read_text())["models"]} if only and path.exists() else {}
    old.update({m["name"]: m for m in done if m})
    skins = {s: {k: {"color": v[0], "metallic": v[1], "roughness": v[2], "emission": v[3], "strength": v[4]} for k, v in mats.items()}
             for s, mats in {"original": {k: kit.MATERIALS[k] for k in kit.SKINS["crimson"]}, **kit.SKINS}.items()}
    path.write_text(json.dumps({"skins": skins, "models": list(old.values())}, indent=1) + "\n")
    return 1 if None in done else 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--one"]:
        build_one(*sys.argv[2:4])
    else:
        sys.exit(main(sys.argv[1:]))
