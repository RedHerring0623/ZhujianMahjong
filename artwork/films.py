"""Offline 3D cutscene renderer for the 88-fan hands.

blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- lotus
For a contact sheet pass --frames 1,22,42,72,102 --width 800 --samples 6.
"""

import argparse
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from bamboo import bamboo
from dragons import dragons
from heaven import orphans, winds
from koi import garden
from lotus import lotus
from palace import pillars
from stage import Stage
from studio import setup

LENGTH = 102
FPS = 24
SCENES = {
    "lotus": lotus,
    "winds": winds,
    "orphans": orphans,
    "pillars": pillars,
    "dragons": dragons,
    "bamboo": bamboo,
    "koi": garden,
}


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
