"""Paints the images of a model: measures its surface with Cycles (occlusion, edges, scratches,
position), then mixes hand-painted looking colours from it with numpy.

Result per model: two materials (`<model>`, `<model>_glow`) that share one image set in one UV layout.
A skin only replaces the colour image, see RAMPS.
"""
import math
import os
import tempfile
import time
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

from kit import SPILL, SPILL_REACH

# colour ramps from deep shadow to edge light
RAMPS = {
    "original": {
        "gold": ("#150B05", "#583614", "#AF772A", "#E8B553", "#FFF1C2"),
        "gold_dark": ("#0E0704", "#36210D", "#734A1B", "#AD7A30", "#F0CB84"),
        "ceramic": ("#23262F", "#5F6775", "#AAB1BA", "#E3E4E2", "#FFFFFF"),
        "tech": ("#050609", "#0E1118", "#1E232E", "#3A4252", "#8592A8"),
        "tech_light": ("#0B0E14", "#1E242F", "#3A4353", "#5F6B7F", "#A9B6CA"),
        "energy": ("#083A9C", "#0A84E0", "#1FCBF7", "#A0F4FF", "#FFFFFF"),
        "energy_deep": ("#04103A", "#082B84", "#0E57CC", "#2C97F0", "#9FE0FF"),
        "energy_core": ("#1C9BEF", "#62DCFF", "#B4F6FF", "#F0FFFF", "#FFFFFF"),
    },
    "crimson": {
        "gold": ("#050608", "#14181E", "#2E343D", "#5B6470", "#C3CCD8"),
        "gold_dark": ("#040507", "#0E1116", "#1F242B", "#3F4650", "#8F98A5"),
        "ceramic": ("#1B0508", "#420C14", "#7D1926", "#B0303F", "#FFA0A8"),
        "tech": ("#030405", "#0A0C10", "#171B21", "#2C323B", "#69727F"),
        "tech_light": ("#050608", "#10141A", "#262C35", "#414954", "#7F8996"),
        "energy": ("#5A0010", "#C00822", "#FF2A44", "#FF8A94", "#FFF0F0"),
        "energy_deep": ("#1E0006", "#560010", "#A00A20", "#E03044", "#FFB0B8"),
        "energy_core": ("#FF2A44", "#FF6A78", "#FFB0B8", "#FFECEC", "#FFFFFF"),
    },
}
SHARED = {
    "energy_heal": ("#04502F", "#0A9A55", "#25DB87", "#93FFC6", "#F2FFF8"),
    "energy_research": ("#2D0E86", "#5A2AE0", "#9A6CFF", "#D3BEFF", "#FBF7FF"),
    "energy_shop": ("#8A3A00", "#E07A04", "#FFB52A", "#FFE08A", "#FFFBE8"),
    "basalt": ("#0E0C10", "#252127", "#443F46", "#6A646B", "#A39CA3"),
    "basalt_light": ("#131015", "#322D33", "#595259", "#827B81", "#BAB3B8"),
    "basalt_dark": ("#070608", "#161317", "#2A262B", "#48434A", "#7D767D"),
    "cloth": ("#1A0D08", "#3A2115", "#6B432C", "#946748", "#CFA57F"),
    "lava": ("#8E1400", "#E03A00", "#FF7A0C", "#FFC23A", "#FFF3B0"),
    "heat": ("#1C0D0A", "#50231A", "#94452A", "#E0702E", "#FFC070"),
    "obsidian": ("#050407", "#110E14", "#241F2B", "#4A4358", "#B7AECB"),
    "crystal": ("#04384A", "#0A7391", "#1FB0CB", "#7FE9F2", "#F0FFFF"),
}
VERBOSE = bool(os.environ.get("VERBOSE"))
STONE = {"basalt", "basalt_light", "basalt_dark", "heat"}
METAL = {"gold", "gold_dark", "tech", "tech_light"}


def srgb(colour):
    return np.array([int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)])


class Nodes:
    """Small helper: n("ShaderNodeX", input=value or node output)."""

    def __init__(self, tree):
        self.tree = tree

    def __call__(self, kind, props=None, out=0, **inputs):
        node = self.tree.nodes.new(kind)
        for k, v in (props or {}).items():
            setattr(node, k, v)
        for k, v in inputs.items():
            key = int(k[1:]) if k[0] == "i" and k[1:].isdigit() else k.replace("_", " ")
            if isinstance(v, bpy.types.NodeSocket):
                self.tree.links.new(v, node.inputs[key])
            else:
                node.inputs[key].default_value = v
        return node.outputs[out]

    def math(self, op, a, b=0.0, clamp=False):
        return self("ShaderNodeMath", {"operation": op, "use_clamp": clamp}, i0=a, i1=b)


def surface(n, pos, kind):
    """Height of the small relief of a material class: 0 low .. 1 high."""
    if kind in STONE:
        warp = n("ShaderNodeTexNoise", out="Color", Vector=pos, Scale=3.5, Detail=3.0)
        p = n("ShaderNodeVectorMath", {"operation": "MULTIPLY_ADD"}, i0=warp, i1=(0.22, 0.22, 0.22), i2=pos)
        crack = n("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=p, Scale=3.6)
        crack = n("ShaderNodeMapRange", Value=crack, From_Min=0.0, From_Max=0.035)
        rough = n("ShaderNodeTexNoise", Vector=pos, Scale=11.0, Detail=6.0, Roughness=0.62)
        flat = n("ShaderNodeTexVoronoi", {"feature": "SMOOTH_F1"}, Vector=pos, Scale=7.0)
        h = n.math("ADD", n.math("MULTIPLY", rough, 0.55), n.math("MULTIPLY", flat, 0.3))
        return n.math("MULTIPLY", h, n.math("ADD", n.math("MULTIPLY", crack, 0.32), 0.68))
    if kind.startswith("energy") or kind in ("crystal", "obsidian"):
        warp = n("ShaderNodeTexNoise", out="Color", Vector=pos, Scale=5.0)
        p = n("ShaderNodeVectorMath", {"operation": "MULTIPLY_ADD"}, i0=warp, i1=(0.12, 0.12, 0.12), i2=pos)
        p = n("ShaderNodeVectorMath", {"operation": "MULTIPLY"}, i0=p, i1=(1.6, 1.6, 0.7))
        vein = n("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=p, Scale=7.0)
        return n("ShaderNodeMapRange", Value=vein, From_Min=0.0, From_Max=0.09)
    if kind == "lava":
        v = n("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=pos, Scale=5.0)
        return n("ShaderNodeMapRange", Value=v, From_Min=0.0, From_Max=0.2)
    if kind == "cloth":
        w = n("ShaderNodeTexWave", {"wave_type": "RINGS", "rings_direction": "Z"}, out="Color", Vector=pos, Scale=5.0, Distortion=2.0, Detail=3.0)
        return n("ShaderNodeSeparateColor", Color=w)
    # metal and ceramic: hammered waves plus hairline scratches in two directions
    dents = n("ShaderNodeTexNoise", Vector=pos, Scale=7.0, Detail=4.0, Roughness=0.6)
    h = n.math("MULTIPLY", dents, 0.7)
    for direction in ((60, 5, 9), (7, 48, 5)):
        p = n("ShaderNodeVectorMath", {"operation": "MULTIPLY"}, i0=pos, i1=direction)
        s = n("ShaderNodeTexNoise", Vector=p, Scale=1.0, Detail=2.0)
        s = n("ShaderNodeMapRange", Value=s, From_Min=0.27, From_Max=0.36)
        h = n.math("ADD", h, n.math("MULTIPLY", s, 0.15))
    return h


def _measure(model, mats, size):
    """Bakes the measurement passes; returns {pass: float array (size, size, 3)}."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 2
    sc.render.bake.use_clear = False
    sc.render.bake.margin = 6
    sc.render.bake.margin_type = "EXTEND"
    sc.render.bake.use_selected_to_active = False
    nodes = {}
    for i, name in enumerate(mats):
        mat = bpy.data.materials[name]
        t = mat.node_tree
        t.nodes.clear()
        n = Nodes(t)
        pos = n("ShaderNodeNewGeometry", out="Position")
        relief = surface(n, pos, name)
        glow = name.startswith("energy") or name == "lava"
        wide = n("ShaderNodeAmbientOcclusion", {"samples": 2}, out="AO", Distance=0.5)
        seam = n("ShaderNodeAmbientOcclusion", {"samples": 2}, out="AO", Distance=0.08)
        edge = n("ShaderNodeAttribute", {"attribute_name": "edge"}, out="Fac")
        nrm = n("ShaderNodeNewGeometry", out="Normal")
        nrm = n("ShaderNodeVectorMath", {"operation": "MULTIPLY_ADD"}, i0=nrm, i1=(0.5, 0.5, 0.5), i2=(0.5, 0.5, 0.5))
        blotch = n("ShaderNodeTexNoise", Vector=pos, Scale=1.9, Detail=3.0)
        fine = n("ShaderNodeTexNoise", Vector=pos, Scale=26.0, Detail=3.0, Roughness=0.7)
        passes = {
            "shade": n("ShaderNodeCombineXYZ", X=wide, Y=seam, Z=0.0),
            "normal": nrm,
            "extra": n("ShaderNodeCombineXYZ", X=blotch, Y=fine, Z=relief),
            "position": pos,
            "id": n("ShaderNodeCombineXYZ", X=(i + 1) / 32, Y=n.math("MULTIPLY_ADD", edge, 0.5), Z=0.0),
        }
        passes["id"].node.inputs[1].links[0].from_node.inputs[2].default_value = 0.5
        em = t.nodes.new("ShaderNodeEmission")
        out = t.nodes.new("ShaderNodeOutputMaterial")
        bump = n("ShaderNodeBump", Strength=0.0 if glow else (0.75 if name in STONE else 0.28), Distance=0.035 if name in STONE else 0.012, Height=relief)
        lit = t.nodes.new("ShaderNodeBsdfDiffuse")
        t.links.new(bump, lit.inputs["Normal"])
        img = t.nodes.new("ShaderNodeTexImage")
        t.nodes.active = img
        nodes[name] = (t, passes, em, out, lit, img)
    result, start = {}, time.time()
    for ob in model.meshes:
        ob.select_set(True)
    for step, samples in (("shade", 8), ("normal", 1), ("extra", 1), ("position", 1), ("id", 1), ("tangent", 2)):
        px = size // 2 if step in ("shade", "position") else size  # soft anyway: half the size, more samples
        image = bpy.data.images.new(step, px, px, float_buffer=True, is_data=True)
        for t, passes, em, out, lit, img in nodes.values():
            img.image = image
            if step == "tangent":
                t.links.new(lit.outputs[0], out.inputs[0])
            else:
                t.links.new(passes[step], em.inputs["Color"])
                t.links.new(em.outputs[0], out.inputs[0])
        sc.cycles.samples = samples
        sc.render.bake.margin = 3 if step == "shade" else 6
        for k, ob in enumerate(model.meshes):
            # later tiers must not darken the parts below them
            for other in model.meshes[k + 1:]:
                other.hide_render = True
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.bake(type="NORMAL" if step == "tangent" else "EMIT")
            for other in model.meshes[k + 1:]:
                other.hide_render = False
        if VERBOSE:
            print(f"  {step}: {time.time() - start:.1f} s", flush=True)
            start = time.time()
        a = np.empty(px * px * 4, np.float32)
        image.pixels.foreach_get(a)
        result[step] = a.reshape(px, px, 4)[..., :3]
        bpy.data.images.remove(image)
    ids = np.rint(result["id"][::2, ::2, 0] * 32).astype(int)
    glows = [i + 1 for i, name in enumerate(mats) if name.startswith("energy") or name in ("lava", "crystal")]
    result["spill"] = _spill(model, result["position"], ids, glows)
    return result


def _spill(model, pos, ids, glows):
    """Light that glowing parts throw on their surroundings, per texel, from the baked positions."""
    points = []
    for tier, _, mat, verts, faces, _, _ in model.parts:
        if mat not in SPILL:
            continue
        for f in faces:
            corners = [verts[i] for i in f]
            c = sum(corners, Vector()) / len(corners)
            for k, p in enumerate(corners):
                q = corners[(k + 1) % len(corners)]
                steps = max(1, min(12, int((q - p).length / 0.05)))
                points += [(p.lerp(q, i / steps).lerp(c, inner), SPILL[mat]) for i in range(steps) for inner in (0, 0.5)]
    out = np.zeros((*ids.shape, 3))
    if not points:
        return out
    tree = KDTree(len(points))
    for i, (p, _) in enumerate(points):
        tree.insert(p, i)
    tree.balance()
    colours = np.array([c for _, c in points])
    ys, xs = np.nonzero((ids > 0) & ~np.isin(ids, glows))
    find = tree.find
    near = [find(p)[1:] for p in pos[ys, xs].tolist()]
    index = np.array([n[0] for n in near])
    k = np.clip(1 - np.array([n[1] for n in near]) / SPILL_REACH, 0, 1) ** 2
    out[ys, xs] = colours[index] * k[:, None]
    return out


def _ramp(value, colours):
    stops = np.array([0.0, 0.25, 0.5, 0.75, 1.0])
    c = np.array([srgb(x) for x in colours])
    v = np.clip(value, 0, 1)
    return np.stack([np.interp(v, stops, c[:, k]) for k in range(3)], -1)


def _step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(passes, mats, skin="original"):
    """Colour image and (roughness, metal) image, both 0..1 with sRGB colours."""
    shade = passes["shade"]
    blur = sum(np.roll(shade, (dy, dx), (0, 1)) * w for dy, dx, w in ((0, 0, 4), (0, 1, 2), (0, -1, 2), (1, 0, 2), (-1, 0, 2), (1, 1, 1), (1, -1, 1), (-1, 1, 1), (-1, -1, 1))) / 16
    blur = blur.repeat(2, 0).repeat(2, 1)
    blur = (blur + np.roll(blur, 1, 0) + np.roll(blur, 1, 1) + np.roll(blur, (1, 1), (0, 1))) / 4
    wide, seam = blur[..., 0], blur[..., 1]
    n = passes["normal"] * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    blotch, fine, relief = (passes["extra"][..., i] for i in range(3))
    def wide_soft(a):  # half size -> full size
        a = a.repeat(2, 0).repeat(2, 1)
        return (a + np.roll(a, 1, 0) + np.roll(a, 1, 1) + np.roll(a, (1, 1), (0, 1))) / 4
    spill, height = wide_soft(passes["spill"]), passes["position"][..., 2].repeat(2, 0).repeat(2, 1)
    ids = np.rint(passes["id"][..., 0] * 32).astype(int)
    height = np.clip(height / max(np.percentile(height[ids > 0], 98), 0.1), 0, 1)
    edge = np.where(ids > 0, passes["id"][..., 1] * 2 - 1, 0)
    # painted light from the upper left front
    light = np.clip(0.5 + 0.5 * (n @ np.array([-0.28, -0.52, 0.81])), 0, 1)
    # both flanks get a fill light, or fins and shells would be dark from the side
    light = np.maximum(light, 0.30 + 0.26 * np.abs(n[..., 0]) + 0.22 * n[..., 2])
    light = np.clip(light, 0, 1)
    cavity = np.clip(wide, 0, 1) * np.clip(seam, 0, 1) ** 0.8
    convex = np.clip(edge, 0, 1)
    groove = np.clip(-edge, 0, 1)
    colour = np.full((*ids.shape, 3), 0.12)
    rough = np.full(ids.shape, 0.6)
    metal = np.zeros(ids.shape)
    ramps = {**SHARED, **RAMPS[skin]}
    for i, name in enumerate(mats):
        m = ids == i + 1
        if not m.any():
            continue
        cav, con, li, rel, blo, fin, gro = cavity[m], convex[m], light[m], relief[m], blotch[m], fine[m], groove[m]
        if name.startswith("energy") or name in ("lava", "crystal"):
            vein = 1 - rel
            v = 0.16 + 0.5 * li ** 1.7 + 0.12 * vein * (0.4 + blo) + 0.62 * con + 0.55 * (blo - 0.5)
            if name == "lava":
                v = 0.35 + 0.45 * vein + 0.5 * (blo - 0.4)
            colour[m] = _ramp(v, ramps[name])
            rough[m] = 0.22
            continue
        dirt = 1 - _step(cav, 0.12, 0.8)
        if name in STONE:
            v = 0.08 + 0.60 * li ** 1.4 + 0.62 * (rel - 0.4) + 0.34 * con * (0.4 + fin) - 0.36 * dirt + 0.35 * (blo - 0.5)
            rough[m] = 0.86 - 0.12 * con
        elif name == "cloth":
            v = 0.2 + 0.4 * li + 0.35 * (rel - 0.4) + 0.25 * con - 0.4 * dirt + 0.4 * (blo - 0.5)
            rough[m] = 0.85
        else:
            wear = con
            # planes turned up are bright, planes turned down almost black: polished, not clay
            v = 0.05 + 0.62 * _step(li, 0.2, 1.0) + 0.28 * (rel - 0.66) + 0.78 * con * (0.62 + 0.38 * li + 0.3 * (fin - 0.5)) - 0.46 * dirt - 0.30 * gro + 0.30 * (blo - 0.5) + 0.12 * (fin - 0.5) + 0.12 * (height[m] - 0.55)
            shiny = name in METAL
            metal[m] = (0.45 if name.startswith("gold") else 0.35) * (1 - 0.6 * dirt) if shiny else 0.05
            rough[m] = np.clip(0.43 + 0.30 * dirt - 0.16 * wear + 0.12 * (fin - 0.5) + 0.3 * (blo - 0.5), 0.2, 0.9)
        c = _ramp(v, ramps[name])
        glow = spill[m]
        if skin == "crimson":  # there the light is red
            glow = glow.max(-1, keepdims=True) * np.array([1.0, 0.08, 0.12])
        colour[m] = 1 - (1 - c) * (1 - np.clip(glow, 0, 1) * 0.55 * (0.35 + 0.65 * cav)[:, None])
    return colour, rough, metal


def _image(name, rgb, folder, data=False, quality=90, size=None):
    h, w = rgb.shape[:2]
    if size and size != h:
        k = h // size
        rgb = rgb[:size * k, :size * k].reshape(size, k, size, k, 3).mean((1, 3))
        h = w = size
    img = bpy.data.images.new(name, w, h, is_data=data)
    img.pixels.foreach_set(np.dstack([rgb, np.ones((h, w))]).astype(np.float32).ravel())
    path = Path(folder) / f"{name}.jpg"
    img.file_format = "JPEG"
    img.save(filepath=str(path), quality=quality)
    bpy.data.images.remove(img)
    out = bpy.data.images.load(str(path))
    out.name = name
    if data:
        out.colorspace_settings.name = "Non-Color"
    return out


def unwrap(model, size):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in model.meshes:
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="UVMap")
        ob.select_set(True)
    bpy.context.view_layer.objects.active = model.meshes[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=5 / size, margin_method="FRACTION", area_weight=0.3, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def paint(model, skin=None):
    size = int(os.environ.get("TEXTURE", model.texture))
    mats = sorted({p[2] for p in model.parts})
    unwrap(model, size)
    model.passes = _measure(model, mats, size)
    model.folder = tempfile.mkdtemp()
    tangent = _image(model.name + "_normal", model.passes["tangent"], model.folder, data=True, quality=86, size=size // 2)
    made = {}
    for s in [skin] if skin else ["original", "crimson"]:
        colour, rough, metal = mix(model.passes, mats, s)
        made[s] = _image(f"{model.name}_{s}", colour, model.folder)
    surface_img = _image(model.name + "_surface", np.dstack([np.ones_like(rough), rough, metal]), model.folder, data=True, size=size // 2)
    first = made[skin or "original"]
    model.images = made
    done = []
    for suffix in ("", "_glow"):
        mat = bpy.data.materials.new(model.name + suffix)
        mat.use_nodes = True
        t = mat.node_tree
        p = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
        n = Nodes(t)
        colour = n("ShaderNodeTexImage", {"image": first})
        if suffix:
            t.links.new(colour, p.inputs["Emission Color"])
            p.inputs["Base Color"].default_value = (0.02, 0.02, 0.02, 1)
            p.inputs["Emission Strength"].default_value = 1.0
            p.inputs["Roughness"].default_value = 0.25
        else:
            t.links.new(colour, p.inputs["Base Color"])
            t.links.new(n("ShaderNodeNormalMap", Color=n("ShaderNodeTexImage", {"image": tangent})), p.inputs["Normal"])
            sep = t.nodes.new("ShaderNodeSeparateColor")
            t.links.new(n("ShaderNodeTexImage", {"image": surface_img}), sep.inputs[0])
            t.links.new(sep.outputs["Green"], p.inputs["Roughness"])
            t.links.new(sep.outputs["Blue"], p.inputs["Metallic"])
        done.append(mat)
    for ob in model.meshes:
        me = ob.data
        names = [m.name for m in me.materials]
        glows = [int(x.startswith("energy") or x in ("lava", "crystal")) for x in names]
        idx = np.empty(len(me.polygons), np.int32)
        me.polygons.foreach_get("material_index", idx)
        me.materials.clear()
        used = sorted(set(glows))
        for g in used:
            me.materials.append(done[g])
        me.polygons.foreach_set("material_index", np.array([used.index(g) for g in glows], np.int32)[idx])
        me.update()
