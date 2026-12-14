"""Small shared Blender helpers. Run from Blender's embedded Python."""

import bpy
from mathutils import Vector


def setup(width, height, samples, backdrop=(0.14, 0.18, 0.20), transparent=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = transparent
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.cycles.samples = samples
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            devices = prefs.get_devices_for_type(kind)
            if any(device.type == kind for device in devices):
                prefs.compute_device_type = kind
                for device in devices:
                    device.use = device.type == kind
                scene.cycles.device = "GPU"
                print("Cycles device", kind)
                break
        except (TypeError, ValueError):
            continue
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.color = backdrop
    return scene


def link(name, data=None, location=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = location
    return obj


def look_at(obj, target):
    obj.rotation_euler = (
        (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()
    )


def area(name, location, energy, color, size, target=(0, 0, 0), ratio=1):
    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.shape = "RECTANGLE"
    light.size = size
    light.size_y = size * ratio
    light.color = color
    lamp = link(name, light, location)
    look_at(lamp, target)
    return lamp


def camera(scene, position, target=(0, 0, 0), ortho=None, lens=48):
    cam = link("Camera", bpy.data.cameras.new("Camera"), position)
    look_at(cam, target)
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    cam.data.lens = lens
    scene.camera = cam
    return cam


def material(name, color, metal=0, rough=0.3, emission=0, coat=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    for key, value in {
        "Base Color": (*color, 1),
        "Metallic": metal,
        "Roughness": rough,
        "Coat Weight": coat,
        "Coat Roughness": 0.18,
        "Emission Color": (*color, 1),
        "Emission Strength": emission,
    }.items():
        shader.inputs[key].default_value = value
    return mat


def solid(name, vertices, faces, mat=None, parent=None, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    if mat:
        mesh.materials.append(mat)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    return link(name, mesh, parent=parent)


def line(name, coords, mat, width=0.01, parent=None, closed=False, radii=None):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = width
    curve.bevel_resolution = 2
    curve.use_fill_caps = True
    path = curve.splines.new("POLY")
    path.points.add(len(coords) - 1)
    path.use_cyclic_u = closed
    for i, co in enumerate(coords):
        path.points[i].co = (*co, 1)
        if radii is not None:
            path.points[i].radius = radii[i]
    curve.materials.append(mat)
    return link(name, curve, parent=parent)
