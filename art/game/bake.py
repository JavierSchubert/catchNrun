"""Transfers the look of a detailed model onto its reduced shape (called by build.mjs).

  python bake.py WORK DETAILED.glb SIZE [COLOR.jpg]

WORK/low.json holds the reduced meshes. Written next to it: uv.json (image position per triangle corner)
and color.png, normal.png, surface.png (red = self-lit, green = roughness, blue = metal).
COLOR.jpg replaces the colours of the detailed model (second skin).
"""
import json
import sys
from pathlib import Path

import bpy  # first: it brings bmesh and mathutils
import bmesh
import numpy as np
from mathutils import Vector

REACH = 0.035  # how far the two shapes may be apart, in cells
work, detailed, size = Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])


def widen_cracks(ob, by=0.014):
    """The lava cracks are thinner than one pixel of the small image. They are the only glowing parts with loose edges."""
    glow = [i for i, m in enumerate(ob.data.materials) if m.name.split(".")[0].endswith("_glow")]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=list({v for f in bm.faces if f.material_index in glow for v in f.verts}), dist=1e-5)
    todo = {v for e in bm.edges if e.is_boundary and e.link_faces[0].material_index in glow for v in e.verts}
    # a point of the strip lies on its border: away from its neighbours is outwards
    move = {v: (v.co - sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges)).normalized() * by for v in todo}
    for v, d in move.items():
        v.co += d + v.normal * 0.012
    bm.to_mesh(ob.data)
    bm.free()


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 1

bpy.ops.import_scene.gltf(filepath=detailed)
for ob in list(scene.objects):  # rest pose: that is how the reduced shape was made
    ob.animation_data_clear()
    if ob.type == "MESH":
        ob.modifiers.clear()
high = {int(o.name.split("_tier")[1][0]): o for o in scene.objects if o.type == "MESH" and "_tier" in o.name}
if "/buildings/" in detailed:
    for ob in high.values():
        widen_cracks(ob)
if len(sys.argv) > 4:
    colour = bpy.data.images.load(sys.argv[4])
    for m in bpy.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.outputs[0].links and n.outputs[0].links[0].to_socket.name in ("Base Color", "Emission Color"):
                n.image = colour


def select(*objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[-1]


low = {}
for tier, mesh in json.loads((work / "low.json").read_text()).items():
    p = np.array(mesh["position"], np.float32).reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
    n = np.array(mesh["normal"], np.float32).reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
    index = np.array(mesh["index"])
    # points at the same place become one, or every face would be its own island in the image
    _, first, same = np.unique(np.round(p, 5), axis=0, return_index=True, return_inverse=True)
    me = bpy.data.meshes.new("low")
    me.from_pydata(p[first].tolist(), [], same.reshape(-1)[index].reshape(-1, 3).tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.normals_split_custom_set(n[index].tolist())
    me.uv_layers.new(name="UVMap")
    low[int(tier)] = ob = bpy.data.objects.new("low", me)
    scene.collection.objects.link(ob)

# one image layout for all tiers
select(*low.values())
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.25, island_margin=2 / size, area_weight=0.6, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
uv = {}
for tier, ob in low.items():
    data = np.empty(len(ob.data.loops) * 2, np.float32)
    ob.data.uv_layers[0].data.foreach_get("uv", data)
    data[1::2] = 1 - data[1::2]
    uv[tier] = [round(float(v), 5) for v in data]
(work / "uv.json").write_text(json.dumps(uv))


def show(kind):
    """Lets the detailed model shine in the value to transfer."""
    for m in bpy.data.materials:
        if not m.node_tree or m.name.startswith("target"):
            continue
        t, glow = m.node_tree, m.name.split(".")[0].endswith("_glow")
        out = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL")
        bsdf = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
        if kind == "normal":
            t.links.new(bsdf.outputs[0], out.inputs[0])
            continue
        e = t.nodes.get("show") or t.nodes.new("ShaderNodeEmission")
        e.name = "show"
        for link in list(e.inputs[0].links):
            t.links.remove(link)
        if kind == "surface" and glow:
            e.inputs[0].default_value = (1, 0.25, 0, 1)
        elif kind == "surface":
            c = t.nodes.new("ShaderNodeCombineColor")
            for key, to in (("Roughness", 1), ("Metallic", 2)):
                s = bsdf.inputs[key]
                if s.links:
                    t.links.new(s.links[0].from_socket, c.inputs[to])
                else:
                    c.inputs[to].default_value = s.default_value
            t.links.new(c.outputs[0], e.inputs[0])
        else:
            t.links.new(bsdf.inputs["Emission Color" if glow else "Base Color"].links[0].from_socket, e.inputs[0])
        t.links.new(e.outputs[0], out.inputs[0])


big = size * 2  # painted at double size, then averaged: smooth edges
for kind in ("color", "surface", "normal"):
    show(kind)
    total = np.zeros((big, big, 4), np.float32)
    for tier, ob in low.items():
        im = bpy.data.images.new(f"{kind}{tier}", big, big, alpha=True, float_buffer=True, is_data=kind != "color")
        im.generated_color = (0, 0, 0, 0)
        target = bpy.data.materials.new("target")
        target.use_nodes = True
        node = target.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = im
        target.node_tree.nodes.active = node
        ob.data.materials.clear()
        ob.data.materials.append(target)
        for o in scene.objects:
            o.hide_render = o not in (ob, high[tier])
        select(high[tier], ob)
        bpy.ops.object.bake(type="NORMAL" if kind == "normal" else "EMIT", use_selected_to_active=True, cage_extrusion=REACH, max_ray_distance=REACH * 2.5,
                            margin=8, margin_type="EXTEND", use_clear=True, normal_space="TANGENT")
        px = np.empty(big * big * 4, np.float32)
        im.pixels.foreach_get(px)
        px = px.reshape(big, big, 4)
        free = (total[..., 3] == 0) & (px[..., 3] > 0)
        total[free] = px[free]
    if kind == "normal":
        total[total[..., 3] == 0] = (0.5, 0.5, 1, 1)
    small = total.reshape(size, 2, size, 2, 4).mean((1, 3))
    if kind == "color":  # linear -> sRGB
        c = np.clip(small[..., :3], 0, 1)
        small[..., :3] = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
    (work / f"{kind}.raw").write_bytes((np.clip(small[::-1, :, :3], 0, 1) * 255 + 0.5).astype(np.uint8).tobytes())
