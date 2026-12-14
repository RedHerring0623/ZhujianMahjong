"""大三元 · Three lacquer and gilt dragon masks guard the palace."""

from math import cos, pi, sin, tau

from mathutils import Vector
from stage import backdrop, ball, disc, ease, emissive, sphere_data
from studio import area, line, link, look_at, material, solid


def mask(stage, root, paint, black, ivory, gilded):
    """Sculpt a mirrored festival mask in local coordinates, facing -Y."""
    cache = {}
    gold = stage.brass

    def gem(mat, x, y, z, rx, ry, rz, tilt=0):
        if mat not in cache:
            cache[mat] = sphere_data("Carved lacquer", mat, 3)
        obj = link("Carving", cache[mat], (x, y, z), root)
        obj.scale = (rx, ry, rz)
        obj.rotation_euler.y = tilt
        return obj

    def stroke(side, mat, points):
        # Catmull-Rom interpolation includes the stroke radius in the spline.
        pts = [Vector((x * side, y, z, r)) for x, y, z, r in points]
        pts = [pts[0], *pts, pts[-1]]
        samples = []
        for i in range(1, len(pts) - 2):
            a, b, c, d = pts[i - 1 : i + 3]
            for step in range(8):
                t = step / 8
                samples.append(
                    (
                        2 * b
                        + (-a + c) * t
                        + (2 * a - 5 * b + 4 * c - d) * t**2
                        + (-a + 3 * b - 3 * c + d) * t**3
                    )
                    * 0.5
                )
        samples.append(pts[-2])
        return line(
            "Carved sweep",
            [p.xyz for p in samples],
            mat,
            1,
            root,
            radii=[max(0.001, p.w) for p in samples],
        )

    gem(paint, 0, 0, 0, 0.63, 0.55, 0.57)
    gem(paint, 0, -0.40, -0.02, 0.26, 0.35, 0.33)
    gem(gold, 0, -0.50, 0.30, 0.085, 0.048, 0.134)
    gem(gilded, 0, -0.55, 0.30, 0.050, 0.033, 0.089)
    gem(paint, 0, -0.53, -0.405, 0.375, 0.46, 0.16)
    gem(black, 0, -0.55, -0.32, 0.38, 0.49, 0.115)
    gem(paint, 0, -0.73, -0.16, 0.35, 0.37, 0.17)
    gem(gold, 0, -0.985, -0.117, 0.30, 0.165, 0.124)
    eyes = []
    for s in (-1, 1):
        # Two antlers each with a brow tine, a raked ear and a tapered mane.
        stroke(
            s,
            gold,
            [
                (0.28, 0, 0.30, 0.122),
                (0.4, 0.073, 0.59, 0.092),
                (0.69, 0.20, 0.82, 0.066),
                (0.78, 0.35, 1.16, 0.001),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.51, 0.14, 0.68, 0.065),
                (0.52, 0.17, 0.85, 0.043),
                (0.57, 0.23, 1.04, 0.001),
            ],
        )
        stroke(
            s,
            paint,
            [
                (0.33, 0.085, 0.14, 0.165),
                (0.72, 0.05, 0.35, 0.15),
                (1.01, 0, 0.63, 0.005),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.5, -0.023, 0.23, 0.082),
                (0.75, -0.060, 0.38, 0.061),
                (0.94, -0.03, 0.55, 0.001),
            ],
        )
        for i in range(5):
            z = 0.12 - i * 0.14
            stroke(
                s,
                paint if i % 2 == 0 else gold,
                [
                    (0.43, 0.05, z, 0.172),
                    (0.72, 0.02, z - 0.023, 0.128),
                    (0.94, 0.12, z + 0.11, 0.085),
                    (1.19 - 0.086 * i, 0.18, z + 0.32, 0.001),
                ],
            )
        # Raised cheek, deep eye well and a carved gold eyebrow.
        gem(paint, 0.40 * s, -0.29, -0.14, 0.245, 0.187, 0.305, -s * 0.56)
        gem(gold, 0.337 * s, -0.452, 0.056, 0.235, 0.151, 0.185, -s * 0.34)
        gem(black, 0.327 * s, -0.493, 0.068, 0.203, 0.149, 0.165, -s * 0.34)
        eyes.append(
            gem(gilded, 0.317 * s, -0.547, 0.060, 0.15, 0.115, 0.119, -s * 0.34)
        )
        eyes.append(gem(black, 0.306 * s, -0.644, 0.062, 0.054, 0.030, 0.089))
        eyes.append(gem(stage.glint, 0.28 * s, -0.675, 0.102, 0.017, 0.013, 0.017))
        stroke(
            s,
            gold,
            [
                (0.074, -0.58, 0.072, 0.055),
                (0.24, -0.57, 0.17, 0.094),
                (0.44, -0.49, 0.268, 0.111),
                (0.68, -0.31, 0.276, 0.072),
                (0.82, -0.27, 0.41, 0.001),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.23, -0.45, -0.106, 0.063),
                (0.46, -0.445, -0.104, 0.047),
                (0.6, -0.4, 0, 0.002),
            ],
        )
        # Nostrils, fangs, whiskers and the goatee.
        gem(gold, 0.158 * s, -0.99, -0.105, 0.165, 0.125, 0.116, -0.3 * s)
        gem(black, 0.155 * s, -1.099, -0.085, 0.074, 0.046, 0.051, -0.25 * s)
        stroke(
            s,
            ivory,
            [
                (0.295, -0.866, -0.22, 0.07),
                (0.32, -0.946, -0.34, 0.043),
                (0.284, -0.989, -0.417, 0.002),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.20, -0.88, -0.175, 0.051),
                (0.52, -0.83, -0.18, 0.034),
                (0.825, -0.74, -0.295, 0.024),
                (1.16, -0.61, -0.25, 0.019),
                (1.34, -0.51, -0.073, 0.014),
                (1.24, -0.48, 0.055, 0.010),
                (1.11, -0.46, -0.02, 0.002),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.26, -0.53, -0.32, 0.117),
                (0.44, -0.39, -0.44, 0.096),
                (0.69, -0.19, -0.48, 0.042),
                (0.89, 0, -0.39, 0.001),
            ],
        )
        stroke(
            s,
            gold,
            [
                (0.085, -0.76, -0.47, 0.082),
                (0.106, -0.75, -0.61, 0.049),
                (0.186, -0.66, -0.755, 0.001),
            ],
        )
    return [(obj, obj.scale.copy()) for obj in eyes]


def guardian(stage, index, pigment):
    side = index - 1
    x = side * 3.52
    foot = 0.19 if side == 0 else 0
    at = [12, 1, 22][index]
    paint = material("Cloisonne", pigment, metal=0.37, rough=0.25, coat=0.55)
    black = material("Obsidian", (0.005, 0.002, 0.01), coat=0.38)
    ivory = material("Ivory", (0.98, 0.89, 0.70), coat=0.21)
    fire = emissive("Fire", (1, 0.46, 0.055), 2.7)
    head = link("Dragon")
    eyes = mask(stage, head, paint, black, ivory, fire)
    tile = stage.mahjong(index + 31)
    # The bronze circle is solid, with glazed scales around the circumference.
    center = Vector((x, 0.28, 1.68 + foot))
    frame = link("Cloud gate", location=center)
    frame.rotation_euler.x = pi / 2
    disc((0, 0, 0), 1.34, paint, 0.155, frame)
    disc((0, 0, 0), 1.17, stage.brass, 0.032, frame)
    disc((0, 0, 0), 1.52, stage.brass, 0.027, frame)
    disc((0, 0, 0), 1.58, stage.sunlight, 0.005, frame)
    for i in range(44):
        a = i * tau / 44
        p = Vector((cos(a), sin(a), 0)) * 1.35
        side_axis = Vector((-sin(a), cos(a), 0))
        corners = [
            p * 0.89 + side_axis * 0.075 + Vector((0, 0, 0.110)),
            p + Vector((0, 0, 0.181)),
            p * 1.110 + side_axis * 0.075 + Vector((0, 0, 0.110)),
        ]
        line("Scale", corners, stage.brass, 0.021, frame)
        if i % 2 == 0:
            ball(stage.pearl, p * 1.17, 0.027, frame)
    for j in range(2):

        def stream(t, j=j):
            a = pi * (j + 0.5) + tau * t
            return (
                x + 1.51 * cos(a),
                -0.45 - 0.53 * sin(t * tau),
                center.z + 1.51 * sin(a),
            )

        stage.trail(
            stream, stage.glint if j else stage.sunlight, at + 4, at + 55, 0.021, 0.45
        )

    def rise(f):
        t = ease(at, at + 31, f)
        open_eye = ease(at + 4, at + 12, f)
        for eye, size in eyes:
            eye.scale.z = max(0.001, size.z * open_eye)
        head.location = (
            x,
            -0.12 - 0.31 * t,
            2.71 + foot + 0.32 * t + 0.053 * cos(f * 0.102 + index),
        )
        head.rotation_euler = (
            0.75 - 0.74 * t + 0.059 * sin(0.094 * f),
            0.016 * cos(f * 0.1),
            -side * (0.58 - 0.36 * t) + 0.048 * sin(f * 0.069),
        )
        frame.rotation_euler.y = side * 0.25 + 0.97 * t + 0.002 * f
        progress = ease(at + 1, at + 41, f)
        tile.location = (
            x,
            -0.6,
            0.31
            + foot
            + 1.06 * progress
            + 0.22 * sin(progress * pi)
            + 0.035 * sin(f * 0.153 + index),
        )
        tile.rotation_euler = (pi / 2, 0, pi * (1 - progress) - side * 0.157)
        tile.scale = (0.07 + 0.487 * progress,) * 3

    stage.actors.append(rise)


def dragons(stage):
    backdrop(32, 61, 36, -14.2, 0.77, "hall")
    stage.lights()
    stage.dust(650, 0, 0)
    obsidian = material(
        "Black lacquer", (0.11, 0.012, 0.008), metal=0.54, rough=0.20, coat=0.67
    )
    solid(
        "Floor",
        [(-25, -16, 0), (25, -16, 0), (25, 31, 0), (-25, 31, 0)],
        [(0, 1, 2, 3)],
        obsidian,
    )
    for i, color in enumerate(
        [(0.66, 0.022, 0.007), (0.007, 0.38, 0.205), (0.72, 0.80, 0.87)]
    ):
        guardian(stage, i, color)
    area(
        "Silk", (2, -5, 4.2), 432, (1, 0.87, 0.69), 4.6, (0, 0, 2.5)
    ).visible_glossy = False
    area(
        "Fire", (0, 3, 6), 1276, (1, 0.39, 0.042), 6.4, (0, 0, 2.8)
    ).visible_glossy = False

    def animate(f):
        t = ease(2, 72, f)
        stage.cam.location = (
            1.24 * (1 - t) - 0.35 * sin(0.05 * f),
            -5.78 - 7.53 * t,
            2.91 - 1.68 * t,
        )
        stage.cam.data.lens = 43 - 5.4 * t
        look_at(stage.cam, (0, 0, 2.90 - 2.05 * ease(12, 69, f)))

    stage.actors.append(animate)
