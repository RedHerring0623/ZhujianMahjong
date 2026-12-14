"""Render the playable tile turnaround. blender -b --factory-startup -P artwork/tiles.py"""

import sys
from math import cos, pi, radians, sin
from pathlib import Path

import bpy
from mathutils import Euler

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from studio import area, camera, line, link, material, setup, solid

# One 256 x 320 cell covers 2.56 x 3.20 units. See Art.turn_tile for the face projection.
NX, NY = 7, 5
PITCH = radians(-13)


def outline(inset, height):
    radius = max(0.04, 0.205 - inset * 0.5)
    for corner, (x, y) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        for j in range(11):
            a = (corner + j / 10) * pi / 2
            yield (
                (1.0 - inset - radius) * x + radius * cos(a),
                (1.4 - inset - radius) * y + radius * sin(a),
                height,
            )


def tile():
    ivory = material("Porcelain", (0.94, 0.86, 0.65), rough=0.32, coat=0.24)
    jade = material("Jade", (0.014, 0.235, 0.20), rough=0.23, coat=0.48)
    gold = material("Gold", (0.98, 0.60, 0.18), metal=0.61, rough=0.22, emission=0.15)
    rim = material("Deep green", (0.004, 0.135, 0.112), rough=0.24, coat=0.42)
    # Connect rounded profiles, assigning the seam and inlay to their own face strips.
    bands = [
        (-0.50, 0.25, 1),
        (-0.50, 0.16, 1),
        (-0.495, 0.13, 1),
        (-0.48, 0.09, 1),
        (-0.45, 0.045, 1),
        (-0.41, 0.017, 1),
        (-0.36, 0, 3),
        (-0.18, 0, 3),
        (-0.16, 0, 2),
        (-0.13, 0, 2),
        (-0.12, 0, 0),
        (0.32, 0, 0),
        (0.37, 0.006, 0),
        (0.415, 0.02, 0),
        (0.452, 0.045, 0),
        (0.48, 0.085, 0),
        (0.495, 0.13, 0),
        (0.5, 0.18, 0),
        (0.5, 0.24, 0),
    ]
    verts = [pt for z, gap, idx in bands for pt in outline(gap, z)]
    n = len(verts) // len(bands)
    faces = []
    for i in range(len(bands) - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))])
    body = solid("Ivory and jade", verts, faces, ivory)
    for mat in [jade, gold, rim]:
        body.data.materials.append(mat)
    for i, poly in enumerate(body.data.polygons):
        poly.material_index = bands[i // n][2]
    body.data.polygons[-2].material_index = 1
    # Gilded bamboo relief and the moon on the back, visible even on concealed kongs.
    line("Inlay", list(outline(0.19, -0.50)), gold, 0.018, body, True)
    line(
        "Moon",
        [(0.52 * cos(a * 0.06), 0.17 + 0.52 * sin(a * 0.06), -0.5) for a in range(91)],
        gold,
        0.022,
        body,
    )
    for i in range(4):
        x, y = -0.39 + 0.12 * i, -1.04 + 0.47 * i
        line(
            "Bamboo",
            [(x, y, -0.502), (x + 0.114, y + 0.44, -0.502)],
            gold,
            0.038,
            body,
            radii=[1.2, 0.81],
        )
        for v, h in [(0.49, 0.08), (0.34, -0.24), (-0.26, 0.25)]:
            ts = [j / 12 for j in range(13)]
            line(
                "Leaf",
                [
                    (x + 0.12 + t * v, y + 0.45 + t * h + sin(t * pi) * 0.07, -0.508)
                    for t in ts
                ],
                gold,
                0.048,
                body,
                radii=[sin(t * pi) for t in ts],
            )
    return body


def atlas():
    scene = setup(256 * NX, 320 * NY, 52, (0.34, 0.32, 0.29), transparent=True)
    camera(scene, (0, 0, 26), ortho=2.56 * NX)
    area("Paper sky", (-23, 37, 55), 111000, (1.0, 0.95, 0.85), 46)
    area("Jade rim", (55, 2, 36), 28500, (0.79, 0.93, 1.0), 38, ratio=0.19)
    area("Silk", (1, 51, 3), 30200, (1.0, 1.0, 1.0), 52, ratio=0.28)
    body = tile()
    pieces = list(body.children)
    for i in range(NX * NY):
        pos = ((i % NX - 3) * 2.56, (2 - i // NX) * 3.2, 0)
        obj = body if i == 0 else link("Turn", body.data)
        obj.location = pos
        obj.rotation_euler = Euler((PITCH, (1 - i / (NX * NY - 1)) * pi, 0), "YXZ")
        obj.visible_shadow = False
        if i:
            for child in pieces:
                link(child.name, child.data, parent=obj).visible_shadow = False
    return scene


def main():
    scene = atlas()
    scene.render.filepath = str(HERE.parent / "client/assets/tiles/jade.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
