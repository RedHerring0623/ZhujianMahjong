"""Bake the procedural film shots to native, self-contained Blender projects.

blender -b --factory-startup --python-exit-code 1 -P artwork/bake.py -- lotus koi
"""

import argparse
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from encode import mix
from films import SCENES
from film_specs import FPS, SHORTS, cover_frame, frame_count
from stage import Stage
from studio import setup
from tiles import atlas

DEST = HERE.parent / "build" / "films" / "edit"


def curve(owner, path, component, values, step=False):
    """Leave constant channels free for editing. Keep both ends of each hold."""
    changes = np.flatnonzero(np.diff(values))
    if not len(changes):
        return
    indices = np.unique(np.concatenate((changes, changes + 1)))
    animation = owner.animation_data_create()
    if not animation.action:
        animation.action = bpy.data.actions.new(owner.name)
    track = animation.action.fcurve_ensure_for_datablock(owner, path, index=component)
    points = track.keyframe_points
    points.add(len(indices))
    points.foreach_set("co", np.column_stack((indices + 1, values[indices])).astype(np.float32).ravel())
    for point in points:
        point.interpolation = "CONSTANT" if step else "LINEAR"
    track.update_autoflags(owner)
    track.update()


def properties(scene):
    for ob in scene.objects:
        yield ob, "location", 3
        yield ob, "rotation_euler", 3
        yield ob, "scale", 3
        yield ob, "hide_render", 1
    for light in bpy.data.lights:
        yield light, "energy", 1
    for cam in bpy.data.cameras:
        yield cam, "lens", 1
        yield cam, "dof.focus_distance", 1
        yield cam, "dof.aperture_fstop", 1
    for path in bpy.data.curves:
        yield path, "bevel_depth", 1
        if path.name.startswith(("Gilt ribbon", "Flutter")):
            for p in path.splines[0].points:
                yield path, p.path_from_id("co"), 4
    for material in bpy.data.materials:
        tree = material.node_tree
        if not tree:
            continue
        for node in tree.nodes:
            for socket in node.inputs:
                if socket.name in ("W", "Strength") and socket.type == "VALUE":
                    yield tree, socket.path_from_id("default_value"), 1


def shape_keys(obj, shapes):
    # Absolute shape keys preserve travelling waves in fins and silk.
    # The mesh is never replaced, so the materials and scale colours stay editable.
    obj.data.vertices.foreach_set("co", shapes[0])
    moments = []
    for frame, shape in enumerate(shapes, 1):
        key = obj.shape_key_add(name=f"Pose {frame:03d}", from_mix=False)
        obj.data.shape_keys.use_relative = False
        key.interpolation = "KEY_LINEAR"
        key.data.foreach_set("co", shape)
        moments.append(key.frame)
    curve(obj.data.shape_keys, "eval_time", 0, np.array(moments, dtype=np.float32))


def animate(stage):
    length = stage.scene.frame_end
    channels = [
        (owner, path, np.empty((length, width), dtype=np.float32))
        for owner, path, width in properties(stage.scene)
    ]
    meshes = {
        obj: np.empty((length, len(obj.data.vertices) * 3), dtype=np.float32)
        for obj in stage.scene.objects
        if obj.name.startswith(("Koi", "Silk wave")) and obj.type == "MESH"
    }
    for i in range(length):
        stage.animate(i + 1)
        for owner, path, rows in channels:
            rows[i] = owner.path_resolve(path)
        for obj, shapes in meshes.items():
            obj.data.vertices.foreach_get("co", shapes[i])
    for owner, path, rows in channels:
        for component, values in enumerate(rows.T):
            curve(owner, path, component, values, path == "hide_render")
            if path == "hide_render":
                owner.hide_viewport = owner.hide_render
                curve(owner, "hide_viewport", 0, values, True)
    for obj, shapes in meshes.items():
        shape_keys(obj, shapes)
    # Compare actual evaluated Blender frames to the procedural renderer.
    changing = [(o, p, r) for o, p, r in channels if np.any(r != r[0])]
    for frame in sorted({1, length // 6, length * 2 // 5, length * 3 // 5, length * 6 // 7, length}):
        stage.scene.frame_set(frame)
        for owner, path, rows in changing:
            if (
                np.max(np.abs(np.asarray(owner.path_resolve(path)) - rows[frame - 1]))
                > 0.0001
            ):
                raise ValueError(f"Frame {frame}: {owner.name} {path}")
        depsgraph = bpy.context.evaluated_depsgraph_get()
        for obj, shapes in meshes.items():
            actual = np.empty_like(shapes[0])
            obj.evaluated_get(depsgraph).data.vertices.foreach_get("co", actual)
            np.testing.assert_allclose(actual, shapes[frame - 1], atol=1e-5)


def workspace(scene):
    """Open in camera view and keep dense effects separate in the Outliner."""
    groups = {}
    for label in ("01 镜头与灯光", "02 主体", "03 麻将牌", "04 场景", "05 光效与粒子"):
        group = bpy.data.collections.new(label)
        scene.collection.children.link(group)
        groups[label] = group
    for ob in list(scene.objects):
        root = ob
        while root.parent:
            root = root.parent
        if root.type in ("CAMERA", "LIGHT"):
            group = "01 镜头与灯光"
        elif root.name.startswith(("Tile ", "Ivory and jade", "Turn")):
            group = "03 麻将牌"
        elif root.name.startswith(("Water", "Sky", "Pond", "Bamboo")):
            group = "04 场景"
        elif root.name.startswith(("Firefly", "Gilt ribbon", "Offering", "Ring")):
            group = "05 光效与粒子"
        else:
            group = "02 主体"
        groups[group].objects.link(ob)
        scene.collection.objects.unlink(ob)
    for group in groups.values():
        if not group.objects:
            bpy.data.collections.remove(group)
    for mat in bpy.data.materials:
        if mat.node_tree:
            for node in mat.node_tree.nodes:
                if node.type in ("BSDF_PRINCIPLED", "EMISSION"):
                    mat.diffuse_color = node.inputs[0].default_value
                if node.type == "TEX_IMAGE":
                    mat.node_tree.nodes.active = node
    scene.camera.data.passepartout_alpha = 1.0
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            view = area.spaces.active
            view.region_3d.view_perspective = "CAMERA"
            view.region_3d.view_camera_zoom = 14
            view.overlay.show_overlays = False
            view.shading.color_type = "TEXTURE"


def film(name):
    scene = setup(1440, 900, 22, (0.014, 0.027, 0.049))
    scene.frame_start, scene.frame_end = 1, frame_count(name)
    scene.render.fps = FPS
    scene.render.filepath = f"//renders/{name}/###.png"
    stage = Stage(scene)
    SCENES[name](stage)
    animate(stage)
    if name not in SHORTS:
        audio = DEST / f"{name}.wav"
        mix(name, audio)
        scene.sequence_editor_create().strips.new_sound(name, str(audio), 1, 1)
        # The VSE is only for reference audio. F12 must render the actual camera.
        scene.render.use_sequencer = False
    for frame in [1, *range(FPS, scene.frame_end + 1, FPS)]:
        scene.timeline_markers.new(f"{frame:03d}", frame=frame)
    scene.frame_set(cover_frame(name))
    return scene


def bake(name):
    DEST.mkdir(parents=True, exist_ok=True)
    if name == "jade":
        scene = atlas()
        scene.frame_end = 1
        scene.render.filepath = "//renders/jade.png"
    else:
        scene = film(name)
    scene.name = name
    workspace(scene)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(DEST / f"{name}.blend"), compress=True)
    print(
        f"Baked {name}: {len(scene.objects)} objects, {len(bpy.data.actions)} actions",
        flush=True,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("scenes", choices=[*SCENES, "jade"], nargs="+")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    for item in args.scenes:
        bake(item)
