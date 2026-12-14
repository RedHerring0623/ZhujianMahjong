"""绿一色 · Through a grove of bamboo into a clearing on the water."""

from math import cos, pi, sin, tau

from stage import backdrop, ease, emissive, lake, lathe
from studio import area, line, link, look_at, material, solid


def lance(mat):
    """A small curled leaf, creased down the midrib."""
    points = []
    cells = []
    for i in range(13):
        t = i / 12
        width = 0.135 * max(0.001, sin(pi * t)) ** 0.75
        for side in [-1, 0, 1]:
            points.append(
                (
                    t,
                    width * side + 0.03 * sin(t * pi),
                    0.17 * sin(pi * t) - 0.24 * t**2 + width * abs(side) * 0.48,
                )
            )
        if i:
            for j in range(2):
                a = 3 * i + j
                cells.append((a - 3, a, a + 1, a - 2))
    obj = solid("Bamboo leaf", points, cells, mat)
    obj.hide_render = True
    return obj.data


def bamboo(stage):
    backdrop(42, 71, 30, -6.1, 0.58, "grove")
    wave = lake()
    area("Daylight", (-3, -5, 7.8), 930, (0.82, 1.0, 0.82), 7).visible_glossy = False
    area(
        "Through the canopy", (4, 5, 6), 1650, (0.78, 1, 0.24), 4.5
    ).visible_glossy = False
    area(
        "Water bounce", (0, -3, 0.23), 132, (0.28, 0.83, 0.61), 5, (0, 0, 1.9)
    ).visible_glossy = False
    mint = emissive("Celadon glow", (0.4, 1, 0.27), 4)
    stage.sunlight = mint
    stage.dust(n=670, start=-12)
    plants = link("Canopy")
    rng = stage.rng
    stalks = [
        material("Bamboo", rgb, rough=0.33, coat=0.12)
        for rgb in [(0.029, 0.126, 0.015), (0.041, 0.26, 0.051), (0.07, 0.19, 0.018)]
    ]
    joint = material("Node", (0.24, 0.45, 0.087), metal=0.17)
    leaves = [
        lance(material("Foliage", rgb, rough=0.29, emission=0.11))
        for rgb in [(0.095, 0.33, 0.012), (0.27, 0.54, 0.026), (0.007, 0.118, 0.012)]
    ]
    branches = []

    def tree(x, y, w, tilt):
        plant = link("Culm", location=(x, y, 0), parent=plants)
        plant.rotation_euler = (rng.uniform(-0.13, 0.13), tilt, 0)
        profile = [(-1, w)]
        separation = rng.uniform(1.05, 1.91)
        for j in range(5):
            h = 0.44 + j * separation
            profile.extend(
                [
                    (h - 0.1, w),
                    (h, w * 1.13),
                    (h + 0.06, w * 1.12),
                    (h + 0.17, w * 0.98),
                ]
            )
            lathe(
                "Joint",
                [(h, w * 1.13), (h + 0.027, w * 1.18), (h + 0.054, w * 1.13)],
                joint,
                plant,
                n=24,
            )
            if j == 0:
                continue
            cluster = link("Sprig", location=(0, 0, h), parent=plant)
            cluster.rotation_euler.z = rng.uniform(0, tau)
            if -5 < y < 1 and h < 3.1:
                # Keep low foreground fronds outside the row of legible faces.
                cluster.rotation_euler.z = (0 if x > 0 else pi) + 0.22 * sin(
                    cluster.rotation_euler.z
                )
            branches.append((cluster, rng.random() * tau))
            for sign in [-1, 1]:
                line(
                    "Twig",
                    [(0, 0, 0), (0.52, 0.15 * sign, 0.27), (1.36, 0.59 * sign, 0.43)],
                    stalks[0],
                    0.023,
                    cluster,
                    radii=[1.1, 0.68, 0.03],
                )
                for n in range(7):
                    t = 0.24 + n * 0.123
                    leaf = link(
                        "Leaf",
                        rng.choice(leaves),
                        (t * 1.36, sign * (t * 0.59 - 0.08), t * 0.52),
                        cluster,
                    )
                    leaf.rotation_euler = (
                        rng.uniform(-1.4, 1.4),
                        rng.uniform(-0.34, 0.68),
                        sign * rng.uniform(-0.62, 1.48),
                    )
                    leaf.scale = (rng.uniform(0.35, 0.86),) * 3
        lathe("Stalk", profile, rng.choice(stalks), plant, n=26)

    for s in (-1, 1):
        for _ in range(12):
            tree(
                s * rng.uniform(4.62, 9.7),
                rng.uniform(-0.75, 11),
                rng.uniform(0.055, 0.175),
                rng.uniform(-0.22, 0.22),
            )
        for x, y in [
            (4.19, -0.1),
            (4.63, -1.88),
            (3.84, -3.4),
            (3.68, -6),
            (1.74, -9.9),
            (1.33, -11.8),
        ]:
            tree(s * x, y, rng.uniform(0.085, 0.192), -s * rng.uniform(0.02, 0.13))
    tree(-1.08, -11.41, 0.09, -0.14)
    floating = []
    for _ in range(98):
        leaf = link("Falling leaf", rng.choice(leaves))
        leaf.scale = (rng.uniform(0.13, 0.49),) * 3
        floating.append(
            (
                leaf,
                rng.uniform(-9, 7),
                rng.uniform(-6, 4),
                rng.uniform(0, 9),
                rng.uniform(0.04, 0.11),
                rng.random() * tau,
            )
        )

    pieces = [stage.mahjong(face) for face in [19, 20, 21, 23, 25, 32]]
    for i in range(6):
        stage.ripples((i - 2.5) * 1.394, 0.055 * (i - 2.5) ** 2, 17 + i * 5, 0.47)
    for j in range(4):

        def wind(t, j=j):
            a = t * tau + 0.10 * j
            return (
                -5.1 + t * 10.2,
                1.67 * sin(a),
                1.53 + 0.98 * cos(1.7 * a) + 0.051 * j,
            )

        stage.trail(
            wind,
            mint if j % 2 == 0 else stage.glint,
            10 + j * 6,
            64 + j * 7,
            0.008 + j * 0.001,
            0.29,
        )
    stage.cam.data.dof.use_dof = True

    def breeze(f):
        approach = ease(-8, 68, f)
        stage.cam.location = (
            -0.62 + 1.39 * sin(pi * approach) + 0.75 * approach,
            -13.97 + 5.71 * approach,
            1.12 + 1.28 * approach,
        )
        stage.cam.data.lens = 31.0 - 0.92 * approach + 0.042 * max(0, f - 69)
        look_at(stage.cam, (0, 0, 1.13 - 0.47 * approach))
        wave.default_value = f * 0.008
        stage.cam.data.dof.focus_distance = 2.3 + 5.97 * ease(0, 30, f)
        stage.cam.data.dof.aperture_fstop = 1.1 + 2.1 * approach
        for branch, phase in branches:
            branch.rotation_euler.y = 0.12 * sin(phase + f * 0.048)
        for leaf, x, y, z, s, phase in floating:
            t = f * s
            leaf.location = (
                x + 0.85 * t + sin(t * 1.7 + phase),
                y + 0.37 * cos(t),
                z - 0.65 * t + 0.30 * sin(t + phase),
            )
            leaf.rotation_euler = (
                t * 1.37 + phase,
                -0.45 + 0.6 * sin(t + phase),
                t + phase,
            )
        for i, tile in enumerate(pieces):
            x = i - 2.5
            t = ease(12 + i * 5, 44 + i * 5, f)
            tile.location = (
                x * 1.394,
                0.055 * x * x,
                -0.83
                + (2.71 - 0.061 * x * x) * t
                + 0.39 * sin(t * pi)
                + 0.061 * sin(0.114 * f + i),
            )
            tile.rotation_euler = (
                pi / 2 - 0.065 * t,
                -0.013 * x,
                pi * (1 - t) - 0.10 * x,
            )
            tile.scale = (0.55,) * 3

    stage.actors.append(breeze)
