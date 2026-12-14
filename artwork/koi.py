"""连七对 · Seven pairs of koi weaving around a water lily."""

from math import cos, pi, sin, tau

import numpy as np
from lotus import flower, petals
from stage import ball, disc, ease, sphere_data
from studio import area, line, link, look_at, material, solid


def pond(stage):
    """Submerged dark stone, translucent moving glints and floating leaves."""
    corners = [(-25, -25, 0), (25, -25, 0), (25, 25, 0), (-25, 25, 0)]
    bed = material("Pond", (0.004, 0.051, 0.086), metal=0.26, rough=0.48)
    tree = bed.node_tree
    field = tree.nodes.new("ShaderNodeTexNoise")
    field.inputs["Scale"].default_value = 12
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.20
    ramp.color_ramp.elements[0].color = (0.001, 0.006, 0.025, 1)
    ramp.color_ramp.elements[1].position = 0.76
    ramp.color_ramp.elements[1].color = (0.004, 0.088, 0.111, 1)
    tree.links.new(field.outputs[0], ramp.inputs[0])
    # Fine rippling caustics break up the shadow of the moving school.
    coords = tree.nodes.new("ShaderNodeTexCoord")
    warp = tree.nodes.new("ShaderNodeTexNoise")
    warp.noise_dimensions = "4D"
    warp.inputs["Scale"].default_value = 19
    warp.inputs["Detail"].default_value = 2.4
    stage.actors.append(lambda f: setattr(warp.inputs["W"], "default_value", f * 0.013))
    mix = tree.nodes.new("ShaderNodeMixRGB")
    mix.inputs[0].default_value = 0.062
    tree.links.new(coords.outputs["Generated"], mix.inputs[1])
    tree.links.new(warp.outputs["Color"], mix.inputs[2])
    cells = tree.nodes.new("ShaderNodeTexVoronoi")
    cells.feature = "DISTANCE_TO_EDGE"
    cells.inputs["Scale"].default_value = 58
    tree.links.new(mix.outputs[0], cells.inputs[0])
    caustic = tree.nodes.new("ShaderNodeValToRGB")
    caustic.color_ramp.elements[0].color = (0.004, 0.067, 0.091, 1)
    caustic.color_ramp.elements[1].color = (0, 0, 0, 1)
    caustic.color_ramp.elements[1].position = 0.073
    tree.links.new(cells.outputs[0], caustic.inputs[0])
    tree.links.new(ramp.outputs[0], tree.nodes.get("Principled BSDF").inputs[0])
    tree.links.new(
        caustic.outputs[0], tree.nodes.get("Principled BSDF").inputs["Emission Color"]
    )
    tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 0.53
    solid("Pond bed", corners, [(0, 1, 2, 3)], bed).location.z = -0.71
    water = material("Water", (0.018, 0.29, 0.39), metal=0.68, rough=0.19, coat=0.52)
    tree = water.node_tree
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.noise_dimensions = "4D"
    noise.inputs["Scale"].default_value = 72
    noise.inputs["Roughness"].default_value = 0.44
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = 0.092
    bump.inputs["Strength"].default_value = 0.57
    tree.links.new(noise.outputs[0], bump.inputs["Height"])
    shader = tree.nodes.get("Principled BSDF")
    tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    mix = tree.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = 0.137
    tree.links.new(
        tree.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1]
    )
    tree.links.new(shader.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.get("Material Output").inputs["Surface"])
    cover = solid("Surface", corners, [(0, 1, 2, 3)], water)
    cover.visible_shadow = False
    stage.actors.append(
        lambda f: setattr(noise.inputs["W"], "default_value", f * 0.013)
    )
    green = material("Lily pads", (0.021, 0.149, 0.074), coat=0.25, metal=0.16)
    vein = material("Midrib", (0.11, 0.29, 0.058), metal=0.44)
    for x, y, scale in [
        (-5.94, 2.4, 0.86),
        (-5.75, 1.1, 0.58),
        (-4.65, 2.12, 0.58),
        (5.62, 1.47, 0.53),
        (6.37, 1.93, 0.92),
        (5.53, 2.81, 0.68),
        (-5.67, -2.55, 0.84),
        (5.09, -2.97, 0.70),
        (5.84, -2.14, 0.49),
    ]:
        verts = [(0, 0, 0)]
        cells = []
        pad = link("Floating leaf", location=(x, y, 0.025))
        pad.scale = (scale,) * 3
        pad.rotation_euler.z = stage.rng.random() * tau
        for j in range(73):
            a = j * (tau - 0.33) / 72
            p = (cos(a), sin(a), 0.044 + 0.036 * cos(a * 7))
            verts.append(p)
            if j:
                cells.append((0, j, j + 1))
            if j % 6 == 0:
                line("Rib", [(0, 0, 0), p], vein, 0.008, pad)
        solid("Lily leaf", verts, cells, green, pad)
        line("Hem", verts[1:], stage.brass, 0.005, pad)
    for i in range(230):
        p = (
            stage.rng.uniform(-7, 7),
            stage.rng.uniform(-5, 4),
            stage.rng.uniform(-0.6, -0.12),
        )
        ball(stage.spark, p, stage.rng.uniform(0.003, 0.013))


def course(rx, ry):
    angles = np.linspace(0, tau, 1025)
    distances = np.hypot(np.diff(rx * np.sin(angles)), np.diff(ry * np.cos(angles)))
    arc = np.concatenate(([0], np.cumsum(distances)))
    length = arc[-1]

    def sample(t):
        a = np.interp((t % 1) * length, arc, angles)
        return rx * np.sin(a), -ry * np.cos(a), a

    return length, sample


def koi(stage, index, mats):
    verts = []
    faces = []
    indices = []

    def patch(vert, nu, nv, style):
        start = len(verts)
        for i in range(nu + 1):
            for j in range(nv + 1):
                u, v = i / nu, j / nv
                verts.append(vert(u, v))
                if i and j:
                    a = start + i * (nv + 1) + j
                    faces.append((a - nv - 2, a - 1, a, a - nv - 1))
                    indices.append(style((i - 0.5) / nu, (j - 0.5) / nv))

    def body(t, v):
        a = v * tau
        r = max(0.0001, sin(pi * t)) ** 0.54 * (0.321 - 0.239 * t)
        return (-0.685 + 1.17 * t, r * cos(a), r * sin(a) * 1.06)

    def colors(t, v):
        spot = (
            cos(14 * t + 0.8 * cos(tau * v + index))
            + 0.34 * sin(7 * tau * v + index * 2)
            + 0.24 * cos(t * 39 + index)
        )
        k = ease(0.02, 0.44, spot)
        pigment = (
            mats[0]
            .node_tree.nodes.get("Principled BSDF")
            .inputs["Base Color"]
            .default_value
        )
        return tuple(
            (1 - k) * left + k * right
            for left, right in zip(pigment, (1.0, 0.88, 0.62, 1.0))
        )

    patch(body, 68, 48, lambda _t, _v: 0)
    patches = [colors(i / 68, j / 48) for i in range(69) for j in range(49)]
    # A curved gold gill plate and rows of minute overlapping scales.
    for side in (-1, 1):

        def gill(u, v, s=side):
            x, y, z = body(0.286 + 0.043 * sin(pi * u) + 0.009 * v, 0.25 + s * 0.23 * u)
            return (x, y * 1.012, z * 1.012)

        patch(gill, 15, 1, lambda _u, _v: 1)
    for i in range(8):
        for j in range(7):

            def scale(u, v, i=i, j=j):
                x, y, z = body(
                    0.352 + i * 0.051 + 0.023 * sin(pi * u) + 0.003 * v,
                    0.045 + (j + u + 0.5 * (i % 2)) * 0.052,
                )
                return (x, y * 1.009, z * 1.009)

            patch(scale, 6, 1, lambda _u, _v: 1)
    for s in [-1, 1]:
        # Two eyes set into the flanks, with a gilt rim and a reflected point.
        for x, offset, z, r, idx in [
            (-0.495, 0.154, 0.071, 0.042, 1),
            (-0.499, 0.164, 0.085, 0.032, 3),
            (-0.513, 0.176, 0.103, 0.012, 2),
        ]:

            def eye(u, v, s=s, x=x, offset=offset, z=z, r=r):
                return (
                    x + r * cos(pi * u),
                    s * offset + r * sin(pi * u) * cos(tau * v),
                    z + r * sin(pi * u) * sin(tau * v),
                )

            patch(eye, 9, 16, lambda _u, _v, idx=idx: idx)

        def fan(u, v, s=s):
            return (
                -0.37 + 0.36 * u + 0.14 * v * u,
                s * (0.12 + u * (0.17 + 0.09 * cos(v * pi)) + 0.038 * sin(u * pi)),
                -0.04 + 0.04 * sin(v * pi) - 0.087 * u * u,
            )

        patch(fan, 8, 14, lambda _u, v: 1 if v * 14 % 4 < 1 else 4)

        # Forked caudal fin with raised edges and a thin gold leading ray.
        def caudal(u, v, s=s):
            return (
                0.392 + u * (0.36 + 0.16 * v),
                s * (0.045 + 0.16 * u + 0.03 * sin(pi * u)) * v,
                0.05 * u + 0.098 * s * u * v + 0.026 * sin(pi * u),
            )

        patch(
            caudal,
            11,
            18,
            lambda u, v: 1 if (v > 0.9 or u > 0.94 or v * 18 % 5 < 1) else 4,
        )

    def dorsal(u, v):
        x, y, z = body(0.23 + u * 0.47, 0.25)
        return (x + v * 0.093, y + 0.015 * v, z + sin(pi * u) * v * 0.092)

    patch(dorsal, 12, 5, lambda _u, _v: 1)

    obj = solid("Koi", verts, faces)
    tint = obj.data.color_attributes.new(
        name="Scales", type="FLOAT_COLOR", domain="POINT"
    )
    for i, c in enumerate(patches):
        tint.data[i].color = c
    tree = mats[0].node_tree
    pigment = tree.nodes.new("ShaderNodeVertexColor")
    pigment.layer_name = tint.name
    for channel in ("Base Color", "Emission Color"):
        tree.links.new(
            pigment.outputs[0], tree.nodes.get("Principled BSDF").inputs[channel]
        )
    for m in mats:
        obj.data.materials.append(m)
    obj.data.polygons.foreach_set("material_index", np.asarray(indices, dtype=np.int32))
    outer = index % 2 == 0
    rx, ry = (4.73, 2.48) if outer else (3.78, 1.50)
    length, sample = course(rx, ry)
    xyz = np.asarray(verts) * (1.06 if outer else 0.90)
    x, y, z = xyz.T
    phase = 0.72 * index

    # Bend the entire mesh along the school’s path. A travelling body wave
    # grows into the caudal fin while the head remains almost still.
    def swim(f):
        angle = 0.27 * f + phase
        mid = (index // 2) / 7 + (f - 1) * 0.0025 + 0.004 * cos(f * 0.068 + phase)
        cx, cy, a = sample(mid - x / length)
        wave = 0.013 + 0.174 * np.maximum(0, x + 0.19) ** 2
        offset = y + wave * np.sin(angle - 5.3 * x)
        nx, ny = ry * np.sin(a), -rx * np.cos(a)
        norm = np.hypot(nx, ny)
        points = np.column_stack(
            (
                cx + offset * nx / norm,
                cy + offset * ny / norm,
                z - 0.241 + 0.011 * sin(phase + f * 0.08),
            )
        )
        obj.data.vertices.foreach_set(
            "co", np.asarray(points, dtype=np.float32).ravel()
        )
        obj.data.update()

    stage.actors.append(swim)


def garden(stage):
    pond(stage)
    area("Blue sky", (-5, 2, 9), 1230, (0.50, 0.87, 1), 9).visible_glossy = False
    area("Setting sun", (3, -1, 6), 730, (1, 0.79, 0.46), 5).visible_glossy = False
    area("Cyan", (0, -6, 3), 360, (0.37, 0.91, 1.0), 4.2)
    gold = material(
        "Gold leaf", (1, 0.42, 0.048), metal=0.46, rough=0.25, emission=0.21
    )
    cream = material(
        "Mother of pearl", (1, 0.90, 0.62), rough=0.23, coat=0.38, emission=0.08
    )
    black = material("Pupil", (0.003, 0.003, 0.007), coat=0.32)
    for i in range(14):
        color = (0.95, 0.067, 0.004) if i % 2 == 0 else (1, 0.515, 0.047)
        lacquer = material("Scales", color, metal=0.25, coat=0.53, emission=0.17)
        silk = material("Silk", color, metal=0.14, emission=0.28)
        koi(stage, i, [lacquer, gold, cream, black, silk])
    stage.flame = sphere_data("Flame", stage.sunlight, 3)
    template = petals(stage)
    template.hide_render = True
    for part in template.children:
        part.hide_render = True
    flower(stage, template, 0, 0, 0.46, 32, False)
    for k in range(7):
        t = tau * k / 7
        stage.ripples(3.26 * cos(t), 1.87 * sin(t), 2 + k * 8, 0.42)
    rings = []
    for i, (rx, ry) in enumerate([(5.42, 3.14), (5.34, 3.06)]):
        ring = disc((0, 0, -0.265), 1, stage.sunlight, 0.003, n=240)
        ring.scale = (rx, ry, 1)
        rings.append(ring)

    def animate(f):
        t = ease(2, 77, f)
        x = (1 - t) * (-0.30 + f * 0.066)
        stage.cam.location = (x - 0.84 * (1 - t), -4.4 - 5.45 * t, 2.1 + 11.06 * t)
        stage.cam.data.lens = 40.5 - 1.42 * t + 0.028 * max(0, f - 78)
        look_at(stage.cam, (x, -2.26 + 0.074 * t, 0))
        for i, r in enumerate(rings):
            r.data.bevel_depth = 0.0017 * ease(43 + i * 4, 70 + i * 4, f)

    stage.actors.append(animate)
