"""Offline 3D cutscene renderer for the 88-fan hands.

blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- lotus
For a contact sheet pass --frames 1,22,42,72,102 --width 800 --samples 6.
"""

import argparse
import random
import sys
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from studio import area, camera, line, link, look_at, material, setup, solid

LENGTH = 102
FPS = 24
GOLD = (1.0, 0.46, 0.068)
WHITE = (1.0, 0.79, 0.41)
ICE = (0.14, 0.78, 0.92)


def ease(lo, hi, frame):
    x = min(1.0, max(0.0, (frame - lo) / (hi - lo)))
    return x * x * (3 - 2 * x)


def emissive(name, color, power):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    light = tree.nodes.new("ShaderNodeEmission")
    light.inputs[0].default_value = (*color, 1)
    light.inputs[1].default_value = power
    tree.links.new(
        light.outputs[0], tree.nodes.new("ShaderNodeOutputMaterial").inputs[0]
    )
    # Sparkles are small and numerous. They remain visible in reflections but
    # do not participate in direct-light importance sampling.
    mat.cycles.emission_sampling = "NONE"
    return mat


def glare(scene):
    tree = bpy.data.node_groups.new("Bloom", "CompositorNodeTree")
    tree.interface.new_socket(
        name="Image", in_out="OUTPUT", socket_type="NodeSocketColor"
    )
    scene.compositing_node_group = tree
    source = tree.nodes.new("CompositorNodeRLayers")
    source.scene = scene
    glow = tree.nodes.new("CompositorNodeGlare")
    glow.inputs["Type"].default_value = "Fog Glow"
    glow.inputs["Quality"].default_value = "High"
    glow.inputs["Size"].default_value = 0.78
    glow.inputs["Threshold"].default_value = 1.25
    glow.inputs["Strength"].default_value = 1.55
    output = tree.nodes.new("NodeGroupOutput")
    tree.links.new(source.outputs["Image"], glow.inputs["Image"])
    tree.links.new(glow.outputs["Image"], output.inputs[0])


def sphere_data(name, mat, detail=2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail)
    obj = bpy.context.object
    obj.data.name = name
    data = obj.data
    data.materials.append(mat)
    for p in data.polygons:
        p.use_smooth = True
    bpy.data.objects.remove(obj, do_unlink=True)
    return data


def ball(data, pos, size, parent=None):
    obj = link(data.name, data, pos, parent)
    obj.scale = (size,) * 3
    obj.visible_shadow = False
    return obj


def disc(coords, radius, mat, width, parent=None, start=0.0, end=tau, n=120):
    points = [
        (
            radius * cos(start + (end - start) * i / n),
            radius * sin(start + (end - start) * i / n),
            0,
        )
        for i in range(n + 1)
    ]
    obj = line("Gold leaf", points, mat, width, parent)
    obj.location = coords
    return obj


def backdrop(distance=45.0, width=61, height=18, offset=-2.0, power=0.52):
    mat = emissive("Moonlit mountains", WHITE, power)
    tree = mat.node_tree
    image = tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(HERE / "night.webp"))
    tree.links.new(image.outputs["Color"], tree.nodes.get("Emission").inputs["Color"])
    obj = solid(
        "Sky",
        [
            (x * width, distance, offset + z * height)
            for x, z in [(-0.5, 0), (0.5, 0), (0.5, 1), (-0.5, 1)]
        ],
        [(0, 1, 2, 3)],
        mat,
    )
    uv = obj.data.uv_layers.new()
    for loop, xy in zip(uv.data, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        loop.uv = xy
    obj.visible_shadow = False
    return obj


def lake():
    water = material(
        "Ink lake", (0.008, 0.09, 0.105), metal=0.74, rough=0.15, coat=0.16
    )
    tree = water.node_tree
    pos = tree.nodes.new("ShaderNodeTexCoord")
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.noise_dimensions = "4D"
    tree.links.new(pos.outputs["Object"], noise.inputs["Vector"])
    noise.inputs["Scale"].default_value = 4
    noise.inputs["Detail"].default_value = 3
    noise.inputs["Roughness"].default_value = 0.44
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.28
    bump.inputs["Distance"].default_value = 0.029
    tree.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(
        bump.outputs["Normal"], tree.nodes.get("Principled BSDF").inputs["Normal"]
    )
    solid(
        "Water",
        [(-35, -15, 0), (35, -15, 0), (35, 44, 0), (-35, 44, 0)],
        [(0, 1, 2, 3)],
        water,
    )
    return noise.inputs["W"]


class Stage:
    def __init__(self, scene):
        self.scene = scene
        self.cam = camera(scene, (0, -10, 2), (0, 0, 0.7), lens=38)
        self.rng = random.Random(7783)
        self.actors = []
        self.sunlight = emissive("Incandescent", GOLD, 6.5)
        self.glint = emissive("Foil", WHITE, 13)
        self.spark = sphere_data("Firefly", self.glint, 1)
        self.brass = material(
            "Brass", (1, 0.49, 0.105), metal=0.78, rough=0.21, emission=0.115
        )
        self.pearl = sphere_data("Orb", self.sunlight, 3)
        self.moon = emissive("Moon", ICE, 3.8)
        self.teal = material(
            "Celadon", (0.012, 0.37, 0.30), metal=0.28, rough=0.23, coat=0.55
        )
        self.root = link("Stage")
        glare(scene)

    def animate(self, frame):
        for actor in self.actors:
            actor(frame)

    def lights(self):
        area("Moonlight", (-4, -3, 8), 740, (0.60, 0.84, 1), 5)
        area("Cinnabar", (3, 4, 4), 1180, (1, 0.44, 0.16), 6, ratio=0.21)
        area("Turquoise", (-7, 3, 2.5), 460, (0.18, 0.80, 1), 4, ratio=0.32)
        for obj in self.scene.objects:
            if obj.type == "LIGHT":
                obj.visible_glossy = False

    def lanterns(self, n=200):
        # Floating votive lights fade towards the far shore.
        rng = self.rng
        shade = emissive("Mulberry", (1, 0.26, 0.025), 3.6)
        nodes = shade.node_tree.nodes
        coords = nodes.new("ShaderNodeTexCoord")
        z = nodes.new("ShaderNodeSeparateXYZ")
        ramp = nodes.new("ShaderNodeValToRGB")
        for i, (t, c) in enumerate(
            [
                (0, (0.68, 0.028, 0.003)),
                (1, (0.49, 0.020, 0.003)),
                (0.29, (1.0, 0.61, 0.04)),
                (0.65, (1.0, 0.24, 0.009)),
            ]
        ):
            element = (
                ramp.color_ramp.elements.new(t)
                if i > 1
                else ramp.color_ramp.elements[i]
            )
            element.color = (*c, 1)
        wires = shade.node_tree.links
        wires.new(coords.outputs[0], z.inputs[0])
        wires.new(z.outputs[2], ramp.inputs[0])
        wires.new(ramp.outputs[0], nodes.get("Emission").inputs[0])
        pts = []
        faces = []
        for j, (level, r) in enumerate([(0, 0.7), (0.14, 1), (1.8, 1.19), (2, 1.06)]):
            for i in range(8):
                a = i * tau / 8
                pts.append((r * cos(a), r * sin(a), level))
                if j:
                    b = 8 * (j - 1)
                    a, b = b + i, b + (i + 1) % 8
                    faces.append((a, b, b + 8, a + 8))
        lantern = solid("Silk lantern", pts, faces, shade, smooth=False)
        lantern.hide_render = True
        lights = []
        for i in range(n):
            y = rng.uniform(6, 36)
            x = rng.uniform(-0.53, 0.53) * (11 + y)
            if abs(x) < 1.8:
                continue
            z = rng.uniform(0.07, 10.0)
            obj = link("Offering", lantern.data, (x, y, 0))
            obj.visible_shadow = False
            obj.rotation_euler = (
                rng.uniform(-0.16, 0.14),
                rng.uniform(-0.19, 0.14),
                rng.random(),
            )
            lights.append((obj, z, rng.uniform(0.035, 0.135), rng.uniform(17, 59)))

        def animate(f):
            for obj, z, size, at in lights:
                t = ease(at, at + 20, f)
                obj.scale = (max(size * t, 0.0001),) * 3
                obj.location.z = 0.04 + z * max(0, f - at) / 58

        self.actors.append(animate)

    def trail(self, point, color, at, until, thickness, length=0.25):
        n = 55
        path = line(
            "Gilt ribbon",
            [(0, 0, 0)] * (n + 1),
            color,
            thickness,
            radii=[max(0.001, sin(pi * i / n) ** 0.80) for i in range(n + 1)],
        )
        tip = ball(self.spark, (0, 0, 0), 0.032)

        def animate(f):
            t = max(0, min(1, (f - at) / (until - at)))
            path.hide_render = tip.hide_render = t <= 0 or t >= 1
            if path.hide_render:
                return
            x = t * (1 + length)
            for i, p in enumerate(path.data.splines[0].points):
                p.co = (*point(max(0, min(1, x - length + i / n * length))), 1)
            tip.location = point(min(1, x))
            tip.scale = (thickness * 2.5 * sin(t * pi),) * 3

        self.actors.append(animate)

    def dust(self, n=480, z=0, start=0):
        rng = self.rng
        points = []
        for i in range(n):
            coords = (
                rng.uniform(-10, 10),
                rng.uniform(-6, 10),
                rng.uniform(0, 5.6) + z,
            )
            obj = ball(self.spark, coords, 0.01)
            points.append(
                (obj, Vector(coords), rng.uniform(0.003, 0.022), rng.random() * tau)
            )

        def float_up(f):
            k = ease(start, start + 32, f)
            for obj, base, radius, phase in points:
                obj.location = base + Vector(
                    (
                        0.27 * sin(f * 0.041 + phase),
                        0.09 * cos(f * 0.039 + phase),
                        f * 0.006,
                    )
                )
                obj.scale = (
                    max(0.00005, radius * k * (0.54 + 0.46 * sin(f * 0.106 + phase))),
                ) * 3

        self.actors.append(float_up)

    def ripples(self, x, y, at, size=1):
        rings = [disc((x, y, 0.018), 1, self.sunlight, 0.01) for _ in range(3)]

        def animate(f):
            for i, ring in enumerate(rings):
                age = max(0, f - at - i * 3)
                r = max(0.006, size * (age * 0.11) ** 0.82)
                ring.hide_render = age <= 0 or age >= 32
                ring.scale = (r, r, r)
                ring.data.bevel_depth = max(
                    0.000001,
                    0.005 * size / r * ease(0, 4, age) * (1 - ease(9, 32, age)),
                )

        self.actors.append(animate)

    def halo(self, center, radius, at, color=None):
        ink = color or self.sunlight
        pivot = link("Aureole", location=center)
        pivot.rotation_euler.x = pi / 2
        wheel = link("Celestial gear", parent=pivot)
        for r in [0.81, 0.96, 1.02]:
            disc((0, 0, 0), r, ink, 0.002, wheel)
        for i in range(16):
            a = i * tau / 16
            disc((0, 0, 0), 1.06, ink, 0.004, wheel, a, a + 0.21, n=24)
            v = Vector((cos(a), sin(a), 0))
            side = Vector((-sin(a), cos(a), 0))
            line(
                "Lozenge",
                [v * 0.86, v * 0.95 + side * 0.05, v * 1.1, v * 0.95 - side * 0.05],
                ink,
                0.002,
                wheel,
                True,
            )
            ball(self.spark, v * 0.95, 0.012, wheel)
        for i in range(8):
            a = i * tau / 8
            disc((0.42 * cos(a), 0.42 * sin(a), 0), 0.405, ink, 0.0016, wheel)

        def animate(f):
            pivot.scale = (max(0.0001, radius * ease(at, at + 34, f)),) * 3
            wheel.rotation_euler.z = f * 0.005 + 0.5 * ease(at, at + 37, f)

        self.actors.append(animate)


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


SCENES = {"lotus": lotus}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("name", choices=SCENES)
    parser.add_argument("--frames")
    parser.add_argument("--width", type=int, default=1440)
    parser.add_argument("--samples", type=int, default=20)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    folder = HERE.parent / "build" / "films" / args.name
    if args.frames:
        folder = folder / "proof"
    folder.mkdir(parents=True, exist_ok=True)
    scene = setup(args.width, args.width * 5 // 8, args.samples, (0.014, 0.027, 0.049))
    scene.render.fps = FPS
    scene.render.use_persistent_data = True
    scene.cycles.denoising_use_gpu = True
    stage = Stage(scene)
    SCENES[args.name](stage)
    frames = map(int, args.frames.split(",")) if args.frames else range(1, LENGTH + 1)
    for f in frames:
        print(f"{args.name} frame {f}", flush=True)
        stage.animate(f)
        scene.render.filepath = str(folder / f"{f:03d}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
