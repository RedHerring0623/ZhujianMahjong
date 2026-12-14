"""九莲宝灯 · A fallen star lights nine lotus blossoms on the lake."""

from math import cos, pi, sin, tau

import bpy
from mathutils import Vector
from stage import (
    backdrop,
    ball,
    ease,
    lake,
    sphere_data,
)
from studio import area, line, link, look_at, material, solid


def petals(stage):
    # A scooped two-dimensional surface with tapered tip, curled lips and fine veins.
    def point(t, u):
        width = 0.54 * max(0.001, sin(pi * t)) ** 0.80
        return (
            1.65 * t,
            width * u,
            0.31 * t * t + 0.17 * u * u * sin(pi * t) - 0.09 * sin(t * pi),
        )

    mat = material(
        "Glazed lotus",
        (0.96, 0.51, 0.22),
        metal=0.20,
        rough=0.30,
        coat=0.33,
        emission=0.23,
    )
    nodes = mat.node_tree.nodes
    coords = nodes.new("ShaderNodeTexCoord")
    parts = nodes.new("ShaderNodeSeparateXYZ")
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
    for i, (t, c) in enumerate(
        [
            (0, (1, 0.18, 0.008)),
            (0.43, (1, 0.36, 0.032)),
            (0.70, (1, 0.64, 0.15)),
            (1, (0.94, 0.12, 0.028)),
        ]
    ):
        elem = ramp.color_ramp.elements.new(t) if i else ramp.color_ramp.elements[0]
        elem.color = (*c, 1)
    links = mat.node_tree.links
    links.new(coords.outputs["Generated"], parts.inputs[0])
    links.new(parts.outputs[0], ramp.inputs[0])
    for key in ["Base Color", "Emission Color"]:
        links.new(ramp.outputs[0], nodes.get("Principled BSDF").inputs[key])
    steps, cross = 26, 12
    verts = [
        point(i / steps, 2 * j / cross - 1)
        for i in range(steps + 1)
        for j in range(cross + 1)
    ]
    faces = []
    for i in range(steps):
        for j in range(cross):
            a = i * (cross + 1) + j
            faces.append((a, a + cross + 1, a + cross + 2, a + 1))
    blade = solid("Petal", verts, faces, mat)
    for u in (-1, -0.57, 0, 0.57, 1):
        edge = abs(u) == 1
        line(
            "Thread",
            [point(i / steps, u) for i in range(steps + 1)],
            stage.sunlight if edge else stage.brass,
            0.005 if edge else 0.0035,
            blade,
        )
    return blade


def flower(stage, template, x, y, size, at, hero):
    root = link("Lamp", location=(x, y, 0))
    layers = []
    for j, (n, scale, angle) in enumerate(
        [(10, 1, 0.04), (8, 0.84, 0.38), (6, 0.65, 0.75)]
    ):
        for i in range(n):
            obj = link("Corolla", template.data, parent=root)
            for child in template.children:
                link(child.name, child.data, parent=obj)
            obj.rotation_euler.z = tau * (i + j * 0.50) / n + 0.4
            obj.scale = (scale, scale, scale)
            layers.append((obj, j, angle + 0.035 * sin(i * 5)))
    lamp_data = bpy.data.lights.new("Flame", "POINT")
    lamp_data.color = (1, 0.38, 0.06)
    lamp_data.shadow_soft_size = 0.24
    lamp = link("Lamp light", lamp_data, (0, 0, 0.78), root)
    center = ball(stage.pearl, (0, 0, 0.20), 0.24, root)
    center.scale.z = 0.13
    for i in range(25):
        a = i * tau / 25
        p = Vector((cos(a), sin(a), 0))
        top = p * 0.32 + Vector((0, 0, 0.38 + 0.06 * sin(i * 7)))
        line("Stamen", [p * 0.15, top], stage.brass, 0.011, root)
        ball(stage.spark, top, 0.031, root)
    light = ball(stage.flame, (0, 0, 0), 0.13, root)
    core = ball(stage.spark, (0, 0, 0), 0.09, root)
    stage.ripples(x, y, at, size)

    def animate(f):
        bloom = ease(at, at + 26, f)
        root.location.z = 0.052 + 0.023 * sin(f * 0.13 + x) - (1 - bloom) * 0.15
        root.scale = (size * max(0.0001, bloom),) * 3
        root.rotation_euler.z = 0.18 * sin(0.034 * f) + y
        for obj, j, angle in layers:
            progress = ease(at + 6 + 1.3 * j, at + 38 + 1.3 * j, f)
            obj.rotation_euler.y = -1.16 + (1.16 - angle) * progress
        flame = ease(at + 17, at + 44, f)
        lamp.data.energy = (65 if hero else 18) * flame
        light.location.z = 0.38 + flame * (1.05 + 0.085 * sin(f * 0.10 + x))
        light.scale = (0.098 * flame, 0.098 * flame, 0.24 * flame)
        light.rotation_euler.y = sin(f * 0.24 + x) * 0.11
        light.rotation_euler.z = sin(f * 0.21 + y) * 0.44
        core.location = light.location + Vector((0, -0.038, -0.055))
        core.scale = (0.064 * flame, 0.064 * flame, 0.123 * flame)

    stage.actors.append(animate)


def lotus(stage):
    backdrop()
    stage.lights()
    wave = lake()
    stage.dust(start=17)
    stage.lanterns(180)
    stage.flame = sphere_data("Candle", stage.sunlight, 3)
    for v in stage.flame.vertices:
        co = v.co
        co.x = co.x * (1 - 0.78 * co.z) + 0.41 * co.z * co.z
        co.y *= 1 - 0.78 * co.z
        co.z *= 1 + 0.46 * co.z
    drops = []
    for i in range(36):
        a = i * 2.4
        r = 0.022 + 0.001 * i
        mote = ball(stage.spark, (0, 0, 0), 0.01)
        drops.append((mote, a, r))

    def tail(f):
        for i, (mote, a, r) in enumerate(drops):
            age = f - i * 0.21
            mote.location = (
                cos(a + age * 0.28) * r,
                sin(a + age * 0.28) * r,
                1.04 * (1 - (age / 16) ** 2) + 0.19 + i * 0.012,
            )
            mote.scale = (0.006, 0.006, 0.012)
            mote.hide_render = age > 16

    stage.actors.append(tail)
    drop_mat = material(
        "Liquid gold",
        (1.0, 0.43, 0.028),
        metal=0.78,
        rough=0.12,
        coat=0.7,
        emission=0.57,
    )
    drop = ball(sphere_data("Tear", drop_mat, 4), (0, 0, 0), 0.16)
    for v in drop.data.vertices:
        v.co.x *= 1 - 0.38 * v.co.z
        v.co.y *= 1 - 0.38 * v.co.z
    rim = area("Key", (-1.5, -3.4, 2.4), 105, (1, 0.87, 0.56), 1.25, ratio=0.4)
    rim.data.shape = "DISK"
    for i in range(6):

        def helix(t, i=i):
            a = i * tau / 6 + t * tau * 1.22
            radius = 0.21 + 2.67 * sin(t * pi) ** 0.84
            return (cos(a) * radius, sin(a) * radius + 0.5, t * 3.1)

        stage.trail(helix, stage.sunlight, 16 + i, 74 + i, 0.009, 0.35)
    spray = []
    for i in range(112):
        a = stage.rng.random() * tau
        v = stage.rng.uniform(0.036, 0.13)
        dz = stage.rng.uniform(0.04, 0.18)
        spray.append((ball(stage.spark, (0, 0, 0), 0.01), (cos(a) * v, sin(a) * v, dz)))

    def scatter(f):
        age = max(0, f - 15)
        for obj, (dx, dy, dz) in spray:
            h = dz * age - 0.009 * age * age
            obj.hide_render = h <= 0
            obj.location = (dx * age, dy * age, h)
            obj.scale = (0.007, 0.007, 0.014)

    stage.actors.append(scatter)
    template = petals(stage)
    template.hide_render = True
    for child in template.children:
        child.hide_render = True
    flower(stage, template, 0, 0, 1.0, 16, True)
    for i, (x, y) in enumerate(
        [(2.56, -0.45), (4.58, 1.98), (4.38, 6.26), (2.77, 9.40)]
    ):
        for side in (-1, 1):
            flower(
                stage, template, x * side, y, 0.51 + i * 0.027, 28 + 6 * i + side, False
            )
    stage.halo((0, 1.1, 1.48), 1.20, 40)
    stage.cam.data.dof.use_dof = True

    def animate(f):
        approach = ease(1, 74, f)
        r = 3.25 + approach * 8.4 + 0.002 * f
        a = -0.15 + 0.205 * ease(0, 90, f)
        cam = stage.cam
        cam.location = (
            r * sin(a),
            -r * cos(a),
            0.91 + 1.23 * approach + 0.83 * ease(57, 102, f),
        )
        cam.data.lens = 44 - 5 * approach
        look_at(cam, (0, 0, 0.53 - 0.31 * ease(1, 17, f) + 0.27 * ease(19, 54, f)))
        cam.data.dof.focus_distance = cam.location.length
        cam.data.dof.aperture_fstop = 1.0 + 3.0 * approach
        wave.default_value = f * 0.009
        fall = max(0, 1 - f / 16)
        drop.scale = (0.092, 0.092, 0.12 + 0.055 * (1 - fall))
        drop.location.z = 1.04 * (1 - (1 - fall) ** 2) if f < 16 else -0.25
        rim.data.energy = 112 - 65 * approach

    stage.actors.append(animate)
