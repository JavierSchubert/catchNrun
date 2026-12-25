"""Preview pictures of built models (Cycles, CPU)."""
import math

import bpy
from mathutils import Vector

import kit


def _shade_with_vertex_colours():
    for mat in bpy.data.materials:
        if not mat.node_tree or "AO" in mat.node_tree.nodes:
            continue
        nt = mat.node_tree
        p = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if p is None or not any(ob.data.color_attributes for ob in bpy.data.objects if ob.type == "MESH"):
            continue
        col = nt.nodes.new("ShaderNodeVertexColor")
        col.name, col.layer_name = "AO", "Color"
        mix = nt.nodes.new("ShaderNodeVectorMath")
        mix.operation = "MULTIPLY"
        mix.inputs[1].default_value = p.inputs["Base Color"].default_value[:3]
        if p.inputs["Base Color"].is_linked:
            nt.links.new(p.inputs["Base Color"].links[0].from_socket, mix.inputs[1])
        nt.links.new(col.outputs[0], mix.inputs[0])
        nt.links.new(mix.outputs[0], p.inputs["Base Color"])


def stage(ground=True, floor=0.0):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.view_settings.view_transform = "Khronos PBR Neutral"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    grad = nt.nodes.new("ShaderNodeTexGradient")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, math.radians(90), 0)
    ramp.color_ramp.elements[0].color = (0.75, 0.85, 1.0, 1)
    ramp.color_ramp.elements[1].color = (0.03, 0.035, 0.05, 1)
    nt.links.new(tc.outputs["Generated"], mp.inputs[0])
    nt.links.new(mp.outputs[0], grad.inputs[0])
    nt.links.new(grad.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.7
    for name, energy, rot, colour in (("key", 4.2, (48, 0, 35), (1, 0.93, 0.82)), ("rim", 2.2, (-55, 0, 25), (0.55, 0.75, 1))):
        l = bpy.data.lights.new(name, "SUN")
        l.energy, l.color, l.angle = energy, colour, 0.12
        o = bpy.data.objects.new(name, l)
        o.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(o)
    if ground:
        me = bpy.data.meshes.new("floor")
        me.from_pydata([(-60, -60, floor), (60, -60, floor), (60, 60, floor), (-60, 60, floor)], [], [[0, 1, 2, 3]])
        m = bpy.data.materials.new("floor")
        m.use_nodes = True
        p = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        p.inputs["Base Color"].default_value = (0.012, 0.014, 0.02, 1)
        p.inputs["Roughness"].default_value = 1.0
        p.inputs["Specular IOR Level"].default_value = 0.1
        me.materials.append(m)
        sc.collection.objects.link(bpy.data.objects.new("floor", me))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam


def shoot(path, target, dist, yaw=35, pitch=28, size=(640, 640), lens=70, samples=24):
    _shade_with_vertex_colours()
    sc = bpy.context.scene
    cam = sc.camera
    cam.data.lens = lens
    y, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))
    cam.location = Vector(target) + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.cycles.samples = samples
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
