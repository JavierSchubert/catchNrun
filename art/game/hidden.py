"""Finds triangles nobody can ever see: inside other parts or on the underside (called by build.mjs).

  python hidden.py IN.json OUT.json [ground]

IN: position, index, bone (one per point); test = how many triangles to look at, the rest only hides them.
OUT: list with 1 = visible for every triangle looked at.
Only parts on the same bone hide each other, because the others move. "ground": the model never
tips over, so nothing is seen from below.
"""
import json
import math
import sys

import bpy  # noqa: F401  (makes mathutils available)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

mesh = json.load(open(sys.argv[1]))
points = np.array(mesh["position"]).reshape(-1, 3)
faces = np.array(mesh["index"]).reshape(-1, 3)
bone = np.array(mesh["bone"])[faces[:, 0]]
rays = []
for i in range(48):  # evenly spread directions, y is up
    y = 1 - 2 * (i + 0.5) / 48
    a, r = i * 2.39996, math.sqrt(1 - y * y)
    if len(sys.argv) < 4 or y > 0.15:
        rays.append(Vector((math.cos(a) * r, y, math.sin(a) * r)))
rays = rays[::5] + rays[1::5] + rays[2::5] + rays[3::5] + rays[4::5]  # neighbours late: a hit comes sooner
test = mesh["test"]
visible = np.zeros(test, int)
for b in np.unique(bone):
    mine = np.flatnonzero(bone == b)
    tree = BVHTree.FromPolygons(points.tolist(), faces[mine].tolist())
    mine = mine[mine < test]
    corners = points[faces[mine]]
    middle = corners.mean(1)
    spots = np.concatenate([middle[:, None], corners * 0.85 + middle[:, None] * 0.15], 1)
    for f, four in zip(mine, spots):
        visible[f] = any(tree.ray_cast(Vector(s) + d * 1e-3, d)[0] is None for s in four for d in rays)
json.dump(visible.tolist(), open(sys.argv[2], "w"))
