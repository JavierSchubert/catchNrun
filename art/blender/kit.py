"""Model kit for CatchNRun: shapes, materials, rig, animation and glTF export.

1 Blender unit = 1 build cell (64 px in the 2D game). Z is up, models face -Y.
A Model is a list of rigid parts. Every part belongs to one bone and one tier; the parts of a
tier become one mesh, all meshes share one armature. Units and buildings get their own painted
images (paint.py): worn edges, dirt in the seams, scratches. Terrain uses tileable images.
"""
import math
import random
from pathlib import Path

import bpy  # first: it provides bmesh and mathutils
import bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

FPS = 30
TEXTURE_DIR = Path(__file__).parent / "textures"
TAU = math.tau

# name: (base colour sRGB, metallic, roughness, emission colour, emission strength)
MATERIALS = {
    "gold": ("#EDB542", 0.55, 0.36, None, 0),
    "gold_dark": ("#B5802A", 0.55, 0.44, None, 0),
    "ceramic": ("#E6E1D5", 0.05, 0.45, None, 0),
    "tech": ("#2B303B", 0.45, 0.5, None, 0),
    "tech_light": ("#4A5262", 0.45, 0.45, None, 0),
    "basalt": ("#4A464C", 0.0, 0.85, None, 0),
    "basalt_light": ("#6A6368", 0.0, 0.85, None, 0),
    "basalt_dark": ("#2A272C", 0.0, 0.9, None, 0),
    "rim": ("#7A5F56", 0.0, 0.75, None, 0),
    "rail": ("#B27C4E", 0.15, 0.6, None, 0),
    "tread": ("#5C5452", 0.0, 0.8, None, 0),
    "crystal": ("#2FA9C4", 0.0, 0.22, "#0A7F9C", 0.3),
    "obsidian": ("#1B171E", 0.2, 0.22, None, 0),
    "cloth": ("#6E4A35", 0.0, 0.8, None, 0),
    "heat": ("#5A3428", 0.0, 0.75, "#FF5A10", 0.2),
    "lava": ("#2A0A02", 0.0, 0.6, "#FF6A0C", 0.95),
    "energy": ("#1FC4F0", 0.0, 0.25, "#0A8FE0", 0.42),
    "energy_core": ("#C8F6FF", 0.0, 0.2, "#7FE6FF", 1.3),
    "energy_heal": ("#35E693", 0.0, 0.25, "#0FBF66", 0.42),
    "energy_research": ("#9A6BFF", 0.0, 0.25, "#6A2CF0", 0.5),
    "energy_shop": ("#FFB637", 0.0, 0.25, "#F08A08", 0.42),
}
# Skins swap material parameters only: same meshes, rigs and animations.
SKINS = {
    "crimson": {
        "gold": ("#343B45", 0.7, 0.38, None, 0),
        "gold_dark": ("#1D222A", 0.7, 0.45, None, 0),
        "ceramic": ("#7D1926", 0.3, 0.4, None, 0),
        "tech": ("#12151A", 0.45, 0.5, None, 0),
        "tech_light": ("#262C35", 0.45, 0.45, None, 0),
        "energy": ("#FF3D50", 0.0, 0.25, "#E00820", 0.5),
        "energy_core": ("#FF9BAB", 0.0, 0.2, "#FF4A60", 1.3),
    },
}
# Materials with a tileable image (made by textures.py): name -> (file stem, metres per tile)
TEXTURED = {"ground": ("ground", 10.0), "slate": ("slate", 8.0), "magma": ("magma", 6.0), "lava": ("magma", 2.5), "crystal": ("vein", 1.2), "obsidian": ("vein", 1.6),
            **{k: ("rock", 2.6) for k in ("basalt", "basalt_light", "basalt_dark", "rim", "rail", "tread", "heat")}}
MATERIALS.update({
    "ground": ("#FFFFFF", 0.0, 0.9, None, 0),
    "slate": ("#FFFFFF", 0.0, 0.85, None, 0),
    "magma": ("#FFFFFF", 0.0, 0.6, "#FFFFFF", 0.7),
})
# Materials whose large faces are cut into framed panels: name -> width of the frame
PANELS = {"gold": 0.024, "gold_dark": 0.02, "ceramic": 0.022, "tech": 0.02, "tech_light": 0.016}
GLOW = {k for k in MATERIALS if k.startswith("energy") or k in ("lava", "magma")}


def lin(hex_colour):
    c = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


def material(name, skin=None):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    base, metal, rough, emit, strength = SKINS.get(skin, {}).get(name, MATERIALS[name])
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    p = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value = (*lin(base), 1)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if emit:
        p.inputs["Emission Color"].default_value = (*lin(emit), 1)
        p.inputs["Emission Strength"].default_value = strength
    if name in TEXTURED:
        nt, stem = mat.node_tree, TEXTURED[name][0]
        for suffix, socket in (("", "Base Color"), ("_n", "Normal")):
            path = TEXTURE_DIR / f"{stem}{suffix}.jpg"
            if not path.exists():
                continue
            img = nt.nodes.new("ShaderNodeTexImage")
            img.image = bpy.data.images.load(str(path), check_existing=True)
            if suffix:
                img.image.colorspace_settings.name = "Non-Color"
                nm = nt.nodes.new("ShaderNodeNormalMap")
                nt.links.new(img.outputs[0], nm.inputs["Color"])
                nt.links.new(nm.outputs[0], p.inputs[socket])
            else:
                tint = nt.nodes.new("ShaderNodeMix")
                tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
                tint.inputs[0].default_value = 1.0
                nt.links.new(img.outputs[0], tint.inputs[6])
                tint.inputs[7].default_value = (*lin(base), 1)
                nt.links.new(tint.outputs[2], p.inputs[socket])
                if emit:
                    nt.links.new(img.outputs[0], p.inputs["Emission Color"])
    return mat


# --- shapes: each returns (vertices, faces) ---------------------------------------------------

class Shape(tuple):
    """(vertices, faces) with hints: ridges get edge light, fields (groups of faces) become sunk panels."""
    ridges = ()
    fields = ()


def prism(poly, depth, axis="y", top=1.0):
    """Extrudes a 2D outline, centred on the axis. axis y: outline is (x, z); z: (x, y); x: (y, z).
    top scales the far end (taper)."""
    n = len(poly)
    v = []
    cx = sum(p[0] for p in poly) / n
    cy = sum(p[1] for p in poly) / n
    for s, k in ((-0.5, 1.0), (0.5, top)):
        for a, b in poly:
            a, b, d = cx + (a - cx) * k, cy + (b - cy) * k, s * depth
            v.append({"y": (a, -d, b), "z": (a, b, d), "x": (d, a, b)}[axis])
    f = [list(range(n)), list(range(n, 2 * n))]
    f += [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
    return v, f


def box(sx, sy, sz, top=(1, 1), shift=(0, 0)):
    """Box standing on z = 0; top scales and shifts the upper face."""
    v = []
    for z, kx, ky, ox, oy in ((0, 1, 1, 0, 0), (sz, top[0], top[1], shift[0], shift[1])):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append((x * sx / 2 * kx + ox, y * sy / 2 * ky + oy, z))
    return v, [[3, 2, 1, 0], [4, 5, 6, 7]] + [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)]


def lathe(profile, segs=24, a0=0.0, a1=360.0, phase=0.0):
    """Revolves (radius, z) points around Z. A closed profile (first == last) gives a ring.
    Up to 8 segments means a deliberately angular body; more is a round one and gets extra segments."""
    if segs > 8 or abs(a1 - a0) < 359.9:
        segs = max(segs * 2, math.ceil(abs(a1 - a0) / 7.5)) if segs != 1 else 1
    full = abs(a1 - a0) >= 359.9
    cols = segs if full else segs + 1
    v, f = [], []
    for i in range(cols):
        a = math.radians(a0 + phase + (a1 - a0) * i / segs)
        v += [(r * math.cos(a), r * math.sin(a), z) for r, z in profile]
    n = len(profile)
    for i in range(segs):
        j = (i + 1) % cols
        f += [[i * n + k, j * n + k, j * n + k + 1, i * n + k + 1] for k in range(n - 1)]
    if not full:
        f += [list(range(n))[::-1], [segs * n + k for k in range(n)]]
    return v, f


def ring(r, w, h, segs=24, a0=0.0, a1=360.0, z=0.0):
    p = [(r - w / 2, z - h / 2), (r + w / 2, z - h / 2), (r + w / 2, z + h / 2), (r - w / 2, z + h / 2)]
    return lathe(p + p[:1], segs, a0, a1)


def join(*shapes):
    v, f = [], []
    for sv, sf in shapes:
        f += [[i + len(v) for i in face] for face in sf]
        v += list(sv)
    return v, f


def spline(points, n):
    """Catmull-Rom through the points (any dimension), n samples."""
    pts = [Vector(p) for p in points]
    if len(pts) == 2:
        return [pts[0].lerp(pts[1], i / (n - 1)) for i in range(n)]
    ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out = []
    for i in range(n):
        u = i / (n - 1) * (len(pts) - 1)
        k = min(int(u), len(pts) - 2)
        t = u - k
        a, b, c, d = ext[k:k + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def sweep(points, n=8, sides=4, up=(0, 1, 0), phase=0.0):
    """Tapered limb / horn. points: (x, y, z, width, thickness); thickness runs along `up`.
    Four sides keep their sharp ridges but bulge between them (blade, horn); more sides are round."""
    n = n * 2 - 1 if n > 4 else n * 3 - 2
    # section: (corner number, way to the next corner); points close to a ridge keep its edge light thin
    steps, soft = {4: ((0, 0.1, 0.5, 0.9), 0.38), 6: ((0, 0.09, 0.5, 0.91), 0.3)}.get(sides, ((0, 0.5), 0.75))
    if sides > 4 and max(p[3] for p in points) < 0.06:
        sides, steps, soft, n = 6, (0,), 0, (n + 1) // 2 + 1  # cables and fingers
    section = []
    for q in range(sides):
        for u in steps:
            a, b, c = (TAU * (q + k + phase) / sides for k in (0, 1, u))
            section.append(tuple((1 - soft) * (g(a) * (1 - u) + g(b) * u) + soft * g(c) for g in (math.cos, math.sin)))
    corners, per = sides, len(steps)
    sides = len(section)
    pts = spline([Vector(p) for p in points], n)
    up = Vector(up)
    v, f = [], []
    for i, p in enumerate(pts):
        c = Vector(p[:3])
        d = Vector(pts[min(i + 1, n - 1)][:3]) - Vector(pts[max(i - 1, 0)][:3])
        side = d.cross(up).normalized()
        nrm = side.cross(d).normalized()
        w, t = max(p[3], 0.002) / 2, max(p[4], 0.002) / 2
        for cx, cy in section:
            v.append(tuple(c + side * cx * w + nrm * cy * t))
    for i in range(n - 1):
        for k in range(sides):
            f.append([i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k])
    f += [list(range(sides))[::-1], [(n - 1) * sides + k for k in range(sides)]]
    out = Shape((v, f))
    if corners in (4, 6) and per > 1:
        out.ridges = [i * sides + k for i in range(n) for k in range(0, sides, per)]
    if corners == 6 and per > 1 and n >= 9:
        out.fields = [[i * sides + q * per + k for i in range(2, n - 3) for k in range(1, per - 1)] for q in range(corners)]
    return out


def gem(r, up, down, sides=6, waist=0.0, squash=1.0):
    """Double pyramid; waist > 0 puts a straight prism between the points."""
    v = [(0, 0, waist + up), (0, 0, -down)]
    rows = [waist, 0.0] if waist else [0.0]
    for z in rows:
        v += [(r * math.cos(TAU * k / sides), r * squash * math.sin(TAU * k / sides), z) for k in range(sides)]
    f = []
    last = 2 + (len(rows) - 1) * sides
    for k in range(sides):
        j = (k + 1) % sides
        f.append([0, 2 + k, 2 + j])
        f.append([1, last + j, last + k])
        if waist:
            f.append([2 + k, last + k, last + j, 2 + j])
    return v, f


def hull(points):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({g for g in r["geom_unused"] + r["geom_interior"] if isinstance(g, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.22, verts=bm.verts, edges=bm.edges)
    bm.verts.index_update()
    out = [tuple(v.co) for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return out


def rock(rng, sx, sy, sz, n=16):
    """Faceted boulder on z = 0."""
    pts = []
    for _ in range(n):
        a, h = rng.uniform(0, TAU), rng.random()
        r = (1 - 0.45 * h ** 1.5) * rng.uniform(0.8, 1)
        pts.append((math.cos(a) * r * sx / 2, math.sin(a) * r * sy / 2, h * sz))
    pts += [(math.cos(a) * sx / 2.1, math.sin(a) * sy / 2.1, 0) for a in (0.4, 1.7, 2.9, 4.1, 5.4)]
    return hull(pts)


def spire(rng, r, h, sides=6, lean=(0, 0)):
    """Pointed basalt column on z = 0."""
    v = []
    a0 = rng.uniform(0, 1)
    for z, k in ((0, 1.0), (h * 0.62, rng.uniform(0.62, 0.75))):
        for i in range(sides):
            a = TAU * (i + a0) / sides
            q = k * rng.uniform(0.88, 1.08)
            v.append((r * q * math.cos(a) + lean[0] * z / h, r * q * math.sin(a) + lean[1] * z / h, z * rng.uniform(0.92, 1.08)))
    v.append((lean[0] + r * 0.12, lean[1], h))
    f = [list(range(sides))[::-1]]
    for i in range(sides):
        j = (i + 1) % sides
        f += [[i, j, sides + j, sides + i], [sides + i, sides + j, 2 * sides]]
    return v, f


# --- model ------------------------------------------------------------------------------------

class Model:
    def __init__(self, name, ground=True, rays=20, texture=2048):
        """texture: size of the painted image set; 0 keeps vertex colours and tileable images (terrain)."""
        self.texture = texture
        self.name = name
        self.rays = rays
        self.ground = ground
        self.parts = []  # (tier, bone, material, verts, faces, shades, edge weight per vertex)
        self.bones = {"root": ((0, 0, 0), None)}
        self.anims = []  # (name, seconds, loop, function)

    def bone(self, name, head, parent="root", mir=False):
        self.bones[name] = (tuple(head), parent)
        if mir:
            other = parent[:-2] + "_r" if parent.endswith("_l") else parent
            self.bones[name[:-2] + "_r"] = ((-head[0], head[1], head[2]), other)

    def add(self, shape, mat, bone="root", loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0, bevel=0.02,
            mir=False, tier=1, shade=0.8, jitter=0.0, seed=0, pivot=False, panel=True):
        """Places a shape. pivot: rotate around the shape's own centre instead of its origin. mir also adds it mirrored in X, on the _r bone when bone ends in _l."""
        if isinstance(scale, (int, float)):
            scale = (scale,) * 3
        m = Matrix.Translation(loc)
        m = m @ Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
        m = m @ Matrix.Rotation(math.radians(rot[0]), 4, "X") @ Matrix.Diagonal((*scale, 1))
        if pivot:
            c = Vector([(min(p[i] for p in shape[0]) + max(p[i] for p in shape[0])) / 2 for i in range(3)])
            m = Matrix.Translation(c) @ m @ Matrix.Translation(-c)
        bm = bmesh.new()
        vs = [bm.verts.new(m @ Vector(p)) for p in shape[0]]
        made = []
        for face in shape[1]:
            try:
                made.append(bm.faces.new([vs[i] for i in face]))
            except ValueError:
                made.append(None)
        ridges = {vs[i] for i in getattr(shape, "ridges", ())}
        fields = [[made[i] for i in g if made[i]] for g in getattr(shape, "fields", ())]
        if jitter:
            for v in bm.verts:
                v.co += noise.noise_vector(v.co * 3 + Vector((seed, 0, 0))) * jitter
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        lit, rims, floors = set(), set(), set()
        if bevel and mat not in GLOW and not ridges:
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.45]
            if edges:
                r = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2 if self.texture else 1, affect="EDGES", clamp_overlap=True)
                lit = set(r["faces"])
        if ridges:
            lit = set()  # swept shapes show their ridges instead of bevels
        if panel and mat in PANELS and self.texture:
            for g in fields:
                g = [f for f in g if f.is_valid]
                if sum(f.calc_area() for f in g) > 0.02:
                    r = bmesh.ops.inset_region(bm, faces=g, thickness=0.006, depth=-0.007, use_even_offset=True)
                    floors.update(v for f in r["faces"] for v in f.verts)
            # large flat faces become framed panels: raised rim, sunk field
            for f in [f for f in bm.faces if f not in lit]:
                size = f.calc_area()
                rim = min(PANELS[mat], 0.42 * size / max(f.calc_perimeter(), 1e-6))
                if size > 0.011 and rim > 0.007 and not ridges:
                    bmesh.ops.inset_individual(bm, faces=[f], thickness=rim, depth=0, use_even_offset=True)
                    rims.update(f.verts)
                    bmesh.ops.inset_individual(bm, faces=[f], thickness=rim * 0.35, depth=-rim * 0.45, use_even_offset=True)
                    floors.update(f.verts)
        bm.normal_update()
        bm.verts.index_update()
        lit = {f for f in lit if f.is_valid}
        edge = [1.0 if v.link_faces and all(f in lit for f in v.link_faces) else (0.3 if any(f in lit for f in v.link_faces) else 0.0) for v in bm.verts]
        for v in ridges:
            if v.is_valid:
                edge[v.index] = 1.0
        for v in rims:
            if v.is_valid:
                edge[v.index] = max(edge[v.index], 0.75)
        for v in floors:
            if v.is_valid:
                edge[v.index] = min(edge[v.index], -0.6)
        verts = [v.co.copy() for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        shades = [1.0 if f in lit else shade for f in bm.faces]
        bm.free()
        self.parts.append((tier, bone, mat, verts, faces, shades, edge))
        if mir:
            b = bone[:-2] + "_r" if bone.endswith("_l") else bone
            self.parts.append((tier, b, mat, [Vector((-v.x, v.y, v.z)) for v in verts], [f[::-1] for f in faces], shades, edge))

    def anim(self, name, seconds, loop=True):
        def wrap(fn):
            self.anims.append((name, seconds, loop, fn))
            return fn
        return wrap

    # --- building the Blender objects ---

    def _occlusion(self, reach=0.7):
        rays = self.rays
        verts, polys = [], []
        for _, _, mat, v, f, _, _ in self.parts:
            if mat in GLOW:
                continue
            polys += [[i + len(verts) for i in face] for face in f]
            verts += v
        if self.ground:
            polys.append([len(verts) + i for i in range(4)])
            verts += [Vector(p) for p in ((-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0))]
        tree = BVHTree.FromPolygons(verts, polys)
        rng = random.Random(1)
        dirs = []
        while len(dirs) < rays:
            d = Vector([rng.gauss(0, 1) for _ in range(3)]).normalized()
            dirs.append(d)

        def ao(p, n):
            open_ = 0.0
            for d in dirs:
                q = (d + n * 1.02).normalized()
                hit = tree.ray_cast(p + n * 0.012, q, reach)[3]
                open_ += 1.0 if hit is None else 0.75 * hit / reach
            return open_ / rays
        return ao

    def build(self, skin=None):
        ao = self._occlusion() if not self.texture else None
        static = len(self.bones) == 1 and not self.anims
        rig = None if static else self._armature()
        self._meshes(ao, rig, skin)
        if self.texture:
            import paint
            paint.paint(self, skin)
        for ob in self.meshes:
            ob.data.attributes.remove(ob.data.attributes["edge"])
        if rig:
            self._animate()
        return self

    def _armature(self):
        arm = bpy.data.armatures.new(self.name)
        rig = bpy.data.objects.new(self.name, arm)
        bpy.context.scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (head, _) in self.bones.items():
            b = arm.edit_bones.new(name)
            b.head = head
            b.tail = Vector(head) + Vector((0, 0, 0.15))
        for name, (_, parent) in self.bones.items():
            if parent:
                arm.edit_bones[name].parent = arm.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        return rig

    def _meshes(self, ao, rig, skin):
        self.rig, self.meshes, self.tris = rig, [], {}
        for tier in sorted({p[0] for p in self.parts}):
            parts = [p for p in self.parts if p[0] == tier]
            mats = sorted({p[2] for p in parts})
            verts, faces, cols, idx, edges, groups = [], [], [], [], [], {}
            for _, bone, mat, v, f, shades, edge in parts:
                edges += edge
                if not ao:
                    shades = []
                    idx += [mats.index(mat)] * len(f)
                    faces += [[i + len(verts) for i in face] for face in f]
                o = len(verts)
                groups.setdefault(bone, []).extend(range(o, o + len(v)))
                for face, sh in zip(f, shades):
                    n = Vector()
                    for k in range(len(face)):
                        a, b = v[face[k]], v[face[(k + 1) % len(face)]]
                        n += a.cross(b)
                    n = n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))
                    c = sum((v[i] for i in face), Vector()) / len(face)
                    for i in face:
                        if mat in GLOW:
                            cols.append(0.55 + 0.45 * (0.5 + 0.5 * n.dot(Vector((-0.55, -0.45, 0.7)))) ** 1.3)
                        else:
                            s = ao(v[i].lerp(c, 0.06), n)
                            grain = 1 + 0.10 * noise.noise(v[i] * 2.3) + 0.05 * noise.noise(v[i] * 9)
                            cols.append(min(1.0, (sh + 0.15 * max(0, edge[i])) * grain * (0.22 + 0.78 * min(1, s * 1.15))))
                    faces.append([i + o for i in face])
                    idx.append(mats.index(mat))
                verts += v
            me = bpy.data.meshes.new(f"{self.name}_tier{tier}")
            me.from_pydata(verts, [], faces)
            for m in mats:
                me.materials.append(material(m, skin))
            me.polygons.foreach_set("material_index", idx)
            me.polygons.foreach_set("use_smooth", [True] * len(faces))
            me.set_sharp_from_angle(angle=math.radians(38))
            at = me.attributes.new("edge", "FLOAT", "POINT")
            at.data.foreach_set("value", edges)
            if ao:
                if len(me.loops) != len(cols):
                    raise RuntimeError(f"{self.name}: lost faces while building")
                attr = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
                attr.data.foreach_set("color", [x for c in cols for x in (c, c, c, 1.0)])
                me.color_attributes.active_color = attr
            if TEXTURED.keys() & set(mats):
                uv = me.uv_layers.new(name="UVMap")
                for poly in me.polygons:
                    size = TEXTURED.get(mats[poly.material_index], ("", 8.0))[1]
                    n = poly.normal
                    for li in poly.loop_indices:
                        x, y, z = me.vertices[me.loops[li].vertex_index].co
                        a, b = (x, y) if abs(n.z) > 0.5 else ((x, z) if abs(n.y) > abs(n.x) else (y, z))
                        uv.data[li].uv = (a / size, b / size)
            me.update()
            ob = bpy.data.objects.new(f"{self.name}_tier{tier}", me)
            bpy.context.scene.collection.objects.link(ob)
            wn = ob.modifiers.new("Weighted", "WEIGHTED_NORMAL")
            wn.keep_sharp = True
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_apply(modifier="Weighted")
            if rig:
                for bone, ids in groups.items():
                    ob.vertex_groups.new(name=bone).add(ids, 1.0, "REPLACE")
                ob.modifiers.new("Rig", "ARMATURE").object = rig
                ob.parent = rig
            self.meshes.append(ob)
            self.tris[tier] = sum(len(f) - 2 for f in faces)

    def _animate(self):
        rig = self.rig
        if not self.anims:
            return
        rig.animation_data_create()
        for name, seconds, loop, fn in self.anims:
            act = bpy.data.actions.new(name)
            act.use_fake_user = True
            rig.animation_data.action = act
            frames = max(2, round(seconds * FPS))
            step = 1 if seconds <= 0.7 else 2
            ticks = sorted(set(range(0, frames, step)) | {frames})
            poses = [self.pose(fn, k / frames) for k in ticks]
            used = {b for p in poses for b in p}
            unknown = used - set(self.bones)
            if unknown:
                raise KeyError(f"{self.name}/{name}: unknown bones {unknown}")
            for k, p in zip(ticks, poses):
                for b in used:
                    self._key(b, p.get(b, {}), k)
        self.rest()

    @staticmethod
    def pose(fn, t):
        return fn(t)

    def _key(self, bone, p, frame=None):
        """p: rot (degrees, model axes X Y Z), loc, scale: all relative to the rest pose."""
        pb = self.rig.pose.bones[bone]
        pb.rotation_mode = "QUATERNION"
        m = pb.bone.matrix_local.to_3x3()
        r = p.get("rot", (0, 0, 0))
        w = Matrix.Rotation(math.radians(r[2]), 3, "Z") @ Matrix.Rotation(math.radians(r[1]), 3, "Y") @ Matrix.Rotation(math.radians(r[0]), 3, "X")
        q = (m.inverted() @ w @ m).to_quaternion()
        if q.dot(pb.rotation_quaternion) < 0:
            q.negate()
        pb.rotation_quaternion = q
        pb.location = m.inverted() @ Vector(p.get("loc", (0, 0, 0)))
        s = p.get("scale", 1.0)
        s = (s, s, s) if isinstance(s, (int, float)) else s
        pb.scale = (max(s[0], 0.001), max(s[2], 0.001), max(s[1], 0.001))
        if frame is not None:
            for path in ("rotation_quaternion", "location", "scale"):
                pb.keyframe_insert(path, frame=frame)

    def rest(self):
        if self.rig.animation_data:
            self.rig.animation_data.action = None
        for b in self.bones:
            self.rig.pose.bones[b].rotation_quaternion = (1, 0, 0, 0)
            self._key(b, {})

    def show(self, anim, t):
        """Poses the rig for a still picture."""
        self.rest()
        fn = next(a[3] for a in self.anims if a[0] == anim)
        for b, p in fn(t).items():
            self._key(b, p)

    def export(self, path):
        bpy.ops.object.select_all(action="DESELECT")
        for ob in [self.rig, *self.meshes] if self.rig else self.meshes:
            ob.select_set(True)
        bpy.context.scene.render.fps = FPS
        # painted models are one file; terrain pieces share the images in <folder>/textures
        shared = dict(export_format="GLTF_SEPARATE", export_texture_dir="textures") if not self.texture else dict(export_format="GLB")
        bpy.ops.export_scene.gltf(
            filepath=str(path), **shared, use_selection=True, export_yup=True,
            export_animations=bool(self.anims), export_animation_mode="ACTIONS", export_force_sampling=True,
            export_vertex_color="NONE" if self.texture else "ACTIVE", export_all_vertex_colors=False, export_skins=True,
            export_optimize_animation_size=True, export_extras=False, export_texcoords=any(o.data.uv_layers for o in self.meshes),
            export_image_format="AUTO", export_jpeg_quality=88)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --- easing helpers for animations ------------------------------------------------------------

def sin(t, cycles=1, phase=0.0):
    return math.sin(TAU * (t * cycles + phase))


def smooth(a, b, t):
    if a == b:
        return float(t >= a)
    x = min(1, max(0, (t - a) / (b - a)))
    return x * x * (3 - 2 * x)


def pulse(a, b, c, d, t):
    return smooth(a, b, t) * (1 - smooth(c, d, t))


def keys(t, *points):
    """Smooth interpolation through (time, value) with number or tuple values."""
    if t <= points[0][0]:
        return points[0][1]
    for (ta, va), (tb, vb) in zip(points, points[1:]):
        if t <= tb:
            k = smooth(ta, tb, t)
            if isinstance(va, tuple):
                return tuple(x + (y - x) * k for x, y in zip(va, vb))
            return va + (vb - va) * k
    return points[-1][1]
