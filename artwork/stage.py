"""Shared set, lighting, camera effects and animation helpers for Blender."""

import random
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
from studio import area, camera, line, link, material, solid
from tiles import outline, tile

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


def backdrop(distance=45.0, width=61, height=18, offset=-2.0, power=0.52, name="night"):
    mat = emissive("Moonlit mountains", WHITE, power)
    tree = mat.node_tree
    image = tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(HERE / f"{name}.webp"))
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

    def mahjong(self, face, parent=None):
        # Reuse the live table's porcelain body and its exact face artwork.
        if not hasattr(self, "master"):
            self.master = tile()
            self.master.hide_render = True
            for part in self.master.children:
                part.hide_render = True
            self.atlas = bpy.data.images.load(
                str(HERE.parent / "client/assets/tiles/hongkong.png")
            )
        data = self.master.data.copy()
        obj = link(f"Tile {face}", data, parent=parent)
        for part in self.master.children:
            link(part.name, part.data, parent=obj)
        line("Gold pinstripe", list(outline(0.166, 0.5)), self.brass, 0.014, obj, True)
        mat = data.materials[0].copy()
        data.materials.append(mat)
        tree = mat.node_tree
        nodes = tree.nodes
        pigment = nodes.new("ShaderNodeTexImage")
        pigment.image = self.atlas
        paint = nodes.new("ShaderNodeMixRGB")
        enamel = nodes.get("Principled BSDF")
        paint.inputs[1].default_value = enamel.inputs["Base Color"].default_value
        tree.links.new(pigment.outputs["Alpha"], paint.inputs[0])
        tree.links.new(pigment.outputs["Color"], paint.inputs[2])
        tree.links.new(paint.outputs[0], enamel.inputs["Base Color"])
        uv = data.uv_layers.new()
        for poly in data.polygons:
            if poly.center.z < 0.485:
                continue
            poly.material_index = len(data.materials) - 1
            for idx in poly.loop_indices:
                x, y, _ = data.vertices[data.loops[idx].vertex_index].co
                uv.data[idx].uv = (
                    (face % 9 + 0.5 + 0.5 * x) / 9,
                    (4.5 - face // 9 + y / 2.8) / 5,
                )
        return obj


def lathe(name, profile, mat, parent, n=96):
    """Revolve a sequence of (height, radius) pairs around the local Z axis."""
    verts = [
        (r * cos(tau * i / n), r * sin(tau * i / n), h)
        for h, r in profile
        for i in range(n)
    ]
    faces = []
    for j in range(len(profile) - 1):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))])
    obj = solid(name, verts, faces, mat, parent)
    for p in obj.data.polygons[-2:]:
        p.use_smooth = False
    return obj
