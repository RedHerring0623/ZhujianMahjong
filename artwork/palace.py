"""四杠 · The four pillars of the sea."""

from math import cos, pi, sin, tau

from mathutils import Vector
from stage import backdrop, ball, disc, ease, lake, lathe
from studio import area, line, link, look_at, material


def marble():
    jade = material("Nephrite", (0.023, 0.19, 0.131), metal=0.28, rough=0.27, coat=0.38)
    tree = jade.node_tree
    nodes = tree.nodes
    stone = nodes.new("ShaderNodeTexNoise")
    stone.inputs["Scale"].default_value = 4.4
    stone.inputs["Detail"].default_value = 6
    stone.inputs["Distortion"].default_value = 1.1
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.23
    ramp.color_ramp.elements[0].color = (0.002, 0.022, 0.025, 1)
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = (0.083, 0.46, 0.36, 1)
    ramp.color_ramp.elements.new(0.47).color = (0.008, 0.115, 0.098, 1)
    tree.links.new(stone.outputs[0], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], nodes.get("Principled BSDF").inputs[0])
    return jade


def column(stage, jade, x, y, at, scale):
    root = link("Pillar", location=(x, y, 0))
    root.scale = (1, 1, scale)
    brass = stage.brass
    lathe(
        "Jade core",
        [
            (-0.33, 0.67),
            (0.13, 0.67),
            (0.20, 0.72),
            (0.32, 0.72),
            (0.43, 0.51),
            (0.52, 0.47),
            (2.77, 0.47),
            (2.94, 0.53),
            (3.03, 0.68),
            (3.09, 0.68),
            (3.23, 0.42),
            (3.27, 0.37),
            (3.28, 0.31),
        ],
        jade,
        root,
    )
    for z, r, w in [
        (0.16, 0.71, 0.055),
        (0.31, 0.72, 0.026),
        (0.44, 0.54, 0.05),
        (0.58, 0.50, 0.053),
        (2.79, 0.51, 0.075),
        (2.91, 0.55, 0.044),
        (3.04, 0.68, 0.049),
        (3.2, 0.51, 0.041),
    ]:
        disc((0, 0, z), r, brass, w, root)
    for z, r in [(0.23, 0.73), (0.51, 0.51), (2.86, 0.55), (2.999, 0.67), (3.12, 0.65)]:
        disc((0, 0, z), r, stage.sunlight, 0.009, root)
    # Four carved compartments per column echo the four tiles in each kong.
    for row in range(4):
        low = 0.63 + row * 0.525
        disc((0, 0, low), 0.478, brass, 0.017, root)
        for j in range(6):
            a = j * tau / 6 + row * 0.13
            v = Vector((cos(a), sin(a), 0))
            side = Vector((-sin(a), cos(a), 0))
            p = v * 0.472 + Vector((0, 0, low + 0.265))
            line(
                "Inlay",
                [
                    p + Vector((0, 0, 0.21)),
                    p + side * 0.146,
                    p - Vector((0, 0, 0.21)),
                    p - side * 0.146,
                ],
                brass,
                0.021,
                root,
                True,
            )
            ball(stage.pearl, p, 0.043, root)
    for j in range(12):
        a = j * tau / 12
        v = Vector((cos(a), sin(a), 0))
        side = Vector((-sin(a), cos(a), 0))
        p = Vector((0, 0, 3.19))
        line(
            "Crown",
            [
                p + v * 0.5 - side * 0.11,
                p + v * 0.56 + Vector((0, 0, 0.29)),
                p + v * 0.5 + side * 0.11,
            ],
            brass,
            0.027,
            root,
        )
    # An ascending double helix and a pair of counter-rotating rings.
    for j in range(2):

        def ribbon(t, j=j):
            a = (2.35 * t + 0.5 * j) * tau + x
            r = 1.29 - 0.65 * t
            return (x + r * sin(a), y + r * cos(a), 0.06 + 3.42 * scale * t)

        stage.trail(
            ribbon,
            stage.sunlight if not j else stage.moon,
            at,
            at + 42,
            0.026 - j * 0.011,
            0.30,
        )
    sphere = ball(stage.pearl, (0, 0, 3.50), 0.21, root)
    rings = [
        disc((0, 0, 3.50), 0.305 + i * 0.12, stage.sunlight, 0.009, root)
        for i in range(2)
    ]
    stage.ripples(x, y, at, 0.90)
    stage.ripples(x, y, at + 12, 0.63)

    # Droplets follow ballistic arcs from the foot of the surfacing column.
    drops = []
    for _ in range(84):
        a = stage.rng.uniform(0, tau)
        drops.append(
            (
                ball(stage.spark, (x, y, 0), 0.014),
                Vector((cos(a), sin(a), 0)),
                stage.rng.uniform(0.5, 1.2),
                stage.rng.uniform(0.1, 1.4),
                stage.rng.uniform(0, 7),
            )
        )

    def shoot(f):
        t = ease(at, at + 21, f)
        root.location.z = (
            -4.33 * scale * (1 - t) + 0.21 * sin(t * pi) + 0.028 * sin(f * 0.087 + x)
        )
        root.rotation_euler.z = x + 0.91 * t + 0.005 * f
        sphere.scale = (
            0.12 + 0.104 * ease(at + 20, at + 35, f) + 0.015 * cos(f * 0.26 + x),
        ) * 3
        for i, ring in enumerate(rings):
            ring.rotation_euler = (
                pi * 0.20 * (1 if i else -1),
                0.19 * cos(0.11 * f),
                x + i * pi / 3 + 0.062 * f,
            )
        for p, d, speed, height, delta in drops:
            age = (f - at - 5 - delta) / 24
            z = height * age * 5 - 6 * age**2
            p.hide_render = z <= 0
            if not p.hide_render:
                p.location = Vector((x, y, z)) + d * (0.51 + age * speed)

    stage.actors.append(shoot)


def pillars(stage):
    sky = backdrop(42, 81, 28, -3.0, 0.60, "storm")
    sky_power = sky.data.materials[0].node_tree.nodes.get("Emission").inputs[1]
    wave = lake()
    stage.lights()
    area(
        "Sea", (-1, -5, 4.8), 320, (0.22, 0.95, 1), 7.1, (0, 0, 1.4)
    ).visible_glossy = False
    blue = area("Lightning", (1, 2, 8), 1000, (0.24, 0.61, 1), 7.8)
    blue.visible_glossy = False
    jade = marble()
    for x, y, at, s in [
        (-3.53, 0.64, 2, 0.93),
        (-1.21, -0.41, 14, 1.09),
        (1.21, -0.41, 26, 1.09),
        (3.53, 0.64, 38, 0.93),
    ]:
        column(stage, jade, x, y, at, s)
    stage.dust(n=430, start=29)

    def animate(f):
        k = ease(0, 71, f)
        wave.default_value = f * 0.023
        flash = sum(max(0, 1 - abs(f - c) / 3.0) ** 2 for c in (7, 19, 31, 43))
        sky_power.default_value = 0.64 + 0.67 * flash
        blue.data.energy = 1024 + 1750 * flash
        stage.cam.location = (
            -2.8 + 3.44 * ease(3, 96, f),
            -6.9 - 5.56 * k,
            0.81 + 1.36 * k,
        )
        stage.cam.data.lens = 37 - 1.08 * k
        look_at(
            stage.cam,
            (
                -2.7 * (1 - ease(-4, 52, f)),
                0,
                0.65 + 1.15 * ease(0, 31, f) - 0.97 * ease(39, 82, f),
            ),
        )

    stage.actors.append(animate)
