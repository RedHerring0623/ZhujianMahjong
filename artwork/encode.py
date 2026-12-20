"""Mix the original short musical cues and package the Blender frames for Godot."""

import argparse
import math
import shutil
import subprocess
import wave
from pathlib import Path

import numpy as np
from film_specs import FPS, SHORTS, cover_frame, frame_count

HERE = Path(__file__).resolve().parent
SAMPLE_RATE = 48000
DURATION = 4.25
MELODIES = {
    "lotus": [74, 81, 83, 86, 90, 93, 95, 98, 102],
    "winds": [67, 74, 79, 86],
    "dragons": [62, 69, 74, 76, 81, 83],
    "koi": [74, 78, 81, 83, 81, 86, 90],
    "pillars": [50, 57, 62, 69],
    "bamboo": [78, 81, 90, 86, 95],
    "orphans": [62, 66, 69, 71, 74, 78, 81, 83, 86, 90, 93, 95, 98],
}


def mix(name, destination):
    rate = SAMPLE_RATE
    time = np.arange(round(DURATION * rate)) / rate
    stereo = np.zeros((len(time), 2))

    def add(start, sound, pan=0.0):
        i = round(start * rate)
        n = min(len(time) - i, len(sound))
        stereo[i : i + n] += sound[:n, None] * np.sqrt([1 - pan, 1 + pan])

    def bell(at, midi, amplitude=0.20, pan=0, decay=1.05):
        freq = 440 * 2 ** ((midi - 69) / 12)
        partials = [(1, 1), (2.005, 0.56), (2.998, 0.17), (4.227, 0.15), (5.459, 0.09)]
        tone = sum(
            level
            * np.sin(2 * math.pi * freq * mult * time)
            * np.exp(-time * mult / decay)
            for mult, level in partials
            if freq * mult < 0.45 * rate
        )
        add(at, amplitude * tone * (1 - np.exp(-time * 143)), pan)

    # A low, pitched stroke and softly filtered air bridge the cut out of the table.
    rng = np.random.default_rng(73)
    for pan in [-0.8, 0.8]:
        wind = np.convolve(rng.standard_normal(len(time)), np.hanning(160) / 80, "same")
        add(0, wind * 0.21 * np.sin(math.pi * time / DURATION) ** 1.4, pan)
    start = 0.59 if name == "lotus" else 0.25
    if name == "lotus":
        drip = np.sin(2 * math.pi * (470 * time + 4560 * time**2))
        add(start, 0.31 * drip * (1 - np.exp(-time * 1200)) * np.exp(-time * 20))
    if name == "koi":
        # Seven answering pairs, panned to the two sides of the pond.
        for j, midi in enumerate(MELODIES[name]):
            base = 0.27 + j * 0.41
            for octave, pan in [(0, -0.50), (12, 0.50)]:
                freq = 440 * 2 ** ((midi + octave - 81) / 12)
                string = sum(
                    np.sin(2 * math.pi * freq * h * time) * np.exp(-time * h * 4.7) / h
                    for h in range(1, 7)
                )
                add(
                    base + octave * 0.01, 0.13 * string * (1 - np.exp(-time * 330)), pan
                )
    if name == "bamboo":
        # A breathy, gently bent flute above the rustle of leaves.
        for j, (at, midi) in enumerate(
            [(0.34, 74), (0.96, 78), (1.39, 81), (1.96, 83), (2.46, 81)]
        ):
            freq = 440 * 2 ** ((midi - 69) / 12)
            phase = 2 * math.pi * freq * (
                time - 0.0018 * (1 - np.exp(-38 * time))
            ) + 0.34 * np.sin(time * 31)
            flute = np.sin(phase) + 0.16 * np.sin(phase * 2) + 0.06 * np.sin(phase * 3)
            breath = rng.standard_normal(len(time)) * 0.042
            env = (1 - np.exp(-time * 15)) * np.exp(-(4.6 if j < 4 else 1.8) * time)
            add(at, 0.17 * (flute + breath) * env, 0.16)
    if name == "dragons":
        # Gong-like chords as the three seals turn toward the camera.
        for j, pan in enumerate([0, -0.62, 0.62]):
            base = 0.76 + 0.43 * j
            bell(base, [45, 48, 52][j], 0.31, pan, 1.7)
            frequencies = [119, 184, 292, 406, 520, 646]
            gong = sum(
                np.sin(2 * math.pi * f * time) * np.exp(-(1.5 + f / 300) * time)
                for f in frequencies
            )
            add(base, gong * (1 - np.exp(-time * 32)) * 0.042, pan)
    if name == "pillars":
        # Four bronze drum strokes travel left to right with the pillars.
        for j in range(4):
            hit = (7 + j * 12) / 24
            air = np.convolve(
                rng.standard_normal(len(time)), np.hanning(31) / 15, "same"
            )
            drum = np.sin(2 * math.pi * (72 * time + 1.65 * (1 - np.exp(-time * 42))))
            wavelet = (
                (0.34 * drum + air * 0.57)
                * (1 - np.exp(-time * 102))
                * np.exp(-4.8 * time)
            )
            add(hit, wavelet, j * 0.42 - 0.63)
    for at in [start, 2.33]:
        bass = np.sin(2 * math.pi * (55 * time + 3 * (1 - np.exp(-time * 18))))
        add(at, 0.36 * bass * np.exp(-3.8 * time) * (1 - np.exp(-time * 67)))
    bell(start, 50, 0.26, 0.1, 2.25)
    bell(1.32, 57, 0.16, -0.2, 2.8)
    notes = MELODIES[name]
    for j, note in enumerate(notes):
        at = start + 0.12 + 2.04 * j / (len(notes) - 1)
        if name == "pillars":
            at = (11 + 12 * j) / 24
        bell(at, note, 0.205 * (0.87**j), 0.52 * math.sin(j * 2.12))
    bell(2.39, 62, 0.22, 0.18, 1.76)
    bell(2.43, 69, 0.15, -0.16, 1.63)
    # Short stereo reflections, with no hard cut when the video ends.
    for delay in [0.083, 0.137, 0.202, 0.277]:
        d = round(rate * delay)
        stereo[d:] += stereo[:-d, ::-1] * 0.13
    stereo *= np.minimum(1, (DURATION - time) / 0.44)[:, None]
    write_audio(destination, stereo)


def win_chime():
    """One short brush swish and a string chord as the winning tile turns."""
    time = np.arange(round(SAMPLE_RATE * 1.65)) / SAMPLE_RATE
    rng = np.random.default_rng(316)
    rush = np.convolve(rng.standard_normal(len(time)), np.hanning(26) / 13, "same")
    rush *= 0.5 * np.exp(-(((time - 0.21) / 0.098) ** 2))
    pan = 0.75 * np.tanh((time - 0.19) * 11)
    stereo = np.column_stack((rush * (1 - pan), rush * (1 + pan)))
    for start, midi, width, volume in [
        (0.03, 50, -0.4, 0.16),
        (0.17, 62, -0.2, 0.12),
        (0.28, 69, 0.12, 0.10),
        (0.36, 74, 0.43, 0.24),
    ]:
        t = np.maximum(0, time - start)
        phase = 2 * math.pi * 440 * 2 ** ((midi - 69) / 12) * t
        tone = sum(
            np.sin(phase * h) * np.exp(-t * h * 3.6) / h for h in [1, 2, 3, 4, 6]
        )
        tone *= volume * (1 - np.exp(-168 * t))
        stereo += tone[:, None] * np.sqrt([1 - width, 1 + width])
    stereo *= np.minimum(1, (1.65 - time) / 0.25)[:, None]
    write_audio(HERE.parent / "client/assets/audio/win.wav", stereo)


def menu_cues():
    """An opening phrase, the seal on paper and a brighter jade accent."""
    folder = HERE.parent / "client/assets/audio"
    rng = np.random.default_rng(718)
    for name, duration, notes in [
        ("title", 2.25, [(0.04, 55, -0.48), (0.24, 62, -0.14), (0.55, 69, 0.25)]),
        ("choice", 0.37, [(0.01, 76, -0.18), (0.088, 83, 0.24)]),
    ]:
        time = np.arange(round(SAMPLE_RATE * duration)) / SAMPLE_RATE
        voice = np.zeros((len(time), 2))
        title = name == "title"
        for start, note, pan in notes:
            t = np.maximum(time - start, 0)
            phase = math.tau * 440 * 2 ** ((note - 69) / 12) * t
            tone = sum(
                level * np.sin(phase * h) * np.exp(-t * h * (2.6 if title else 10))
                for h, level in [(1, 1), (2.004, 0.54), (3.01, 0.29), (5.02, 0.12)]
            )
            tone *= 1 - np.exp(-t * 240)
            voice += tone[:, None] * np.sqrt([1 - pan, 1 + pan])
        noise = rng.standard_normal(len(time))
        brush = np.convolve(noise, np.hanning(28) / 14, "same")
        centre = 0.36 if title else 0.16
        brush *= 0.76 * np.exp(-(((time - centre) / (centre * 0.6)) ** 2))
        pan = 0.74 * np.tanh((time - centre) * 8)
        voice += np.column_stack((brush * (1 - pan), brush * (1 + pan)))
        if title:
            t = np.maximum(0, time - 0.79)
            stamp = np.sin(math.tau * (153 * t + 1.9 * (1 - np.exp(-90 * t))))
            stamp += noise * (t > 0) * np.exp(-t * 330) * 0.34
            voice += (1.07 * stamp * np.exp(-t * 42))[:, None]
        voice *= np.minimum(1, (duration - time) / (duration / 5))[:, None]
        write_audio(folder / (name + ".wav"), voice)


def drum_cue():
    """A single short stroke with a skin attack and a resonant wooden shell."""
    t = np.arange(round(SAMPLE_RATE * 0.52)) / SAMPLE_RATE
    noise = np.random.default_rng(502).standard_normal(len(t))
    attack = np.convolve(noise, np.hanning(12) / 6, "same") * np.exp(-115 * t)
    phase = math.tau * (113 * t + 1.32 * (1 - np.exp(-56 * t)))
    body = sum(
        level * np.sin(partial * phase) * np.exp(-decay * t)
        for partial, level, decay in [(1, 1, 11), (1.59, 0.51, 14), (2.14, 0.34, 21), (3.6, 0.18, 30)]
    )
    stroke = (body + 1.1 * attack) * (1 - np.exp(-t * 1600))
    stroke *= np.minimum(1, (0.52 - t) / 0.09)
    write_audio(HERE.parent / "client/assets/audio/drum.wav", np.column_stack((stroke, stroke)))


def tile_slide():
    """Felt friction as a tile leaves the hand. The table times the impact separately."""
    t = np.arange(round(SAMPLE_RATE * 0.32)) / SAMPLE_RATE
    noise = np.random.default_rng(419).standard_normal(len(t))

    def smooth(width):
        window = np.hanning(width)
        return np.convolve(noise, window / window.sum(), "same")

    # A brief rough edge gives way to a softer swish as the tile lifts.
    felt = smooth(26)
    grain = (smooth(9) - felt) * np.exp(-t * 25)
    slide = ((felt - smooth(94)) + 0.54 * grain) * (1 - np.exp(-t * 320))
    slide *= np.exp(-t * 9) * np.minimum(1, (0.32 - t) / 0.08)
    write_audio(HERE.parent / "client/assets/audio/tile_slide.wav", np.column_stack((slide, slide)))


def write_audio(destination, stereo):
    samples = (stereo * (10500 / np.max(abs(stereo)))).astype("<i2")
    with wave.open(str(destination), "wb") as file:
        file.setparams((2, 2, SAMPLE_RATE, len(samples), "NONE", ""))
        file.writeframes(samples.tobytes())


def destination(name):
    group = "shorts" if name in SHORTS else "limit"
    folder = HERE.parent / "client/assets/settlement" / group
    folder.mkdir(parents=True, exist_ok=True)
    return folder / name


def poster(name, ffmpeg, frames):
    """A lightweight gallery preview from the final camera composition."""
    dest = destination(name).with_suffix(".webp")
    subprocess.run(
        [
            ffmpeg,
            "-v",
            "error",
            "-y",
            "-i",
            str(frames / f"{cover_frame(name):03d}.png"),
            "-vf",
            "scale=360:224:flags=lanczos",
            "-c:v",
            "libwebp",
            "-quality",
            "93",
            str(dest),
        ],
        check=True,
    )


def encode(name, ffmpeg, frames):
    folder = HERE.parent / "build" / "films" / name
    folder.mkdir(parents=True, exist_ok=True)
    output = folder / (name + ".ogv")
    sound = folder / "score.wav"
    for i in range(1, frame_count(name) + 1):
        if not (frames / f"{i:03}.png").is_file():
            raise FileNotFoundError(f"{name}: missing frame {i}")
    if name not in SHORTS:
        mix(name, sound)
    subprocess.run(
        [
            ffmpeg,
            "-v",
            "error",
            "-y",
            "-framerate",
            str(FPS),
            "-start_number",
            "1",
            "-i",
            str(frames / "%03d.png"),
            *([] if name in SHORTS else ["-i", str(sound)]),
            "-t",
            str(frame_count(name) / FPS),
            "-pix_fmt",
            "yuv420p",
            "-c:v",
            "libtheora",
            "-q:v",
            "8",
            *(["-an"] if name in SHORTS else ["-c:a", "libvorbis", "-q:a", "4"]),
            str(output),
        ],
        check=True,
    )
    decoded = subprocess.run(
        [ffmpeg, "-v", "error", "-xerror", "-i", str(output), "-f", "null", "-"],
        stderr=subprocess.PIPE,
    )
    # Some libtheora errors (coefficient overflow) leave the exit code at 0.
    if decoded.returncode or decoded.stderr:
        raise ValueError(f"{name}: {decoded.stderr[:400].decode(errors='replace')}")
    shutil.copyfile(output, destination(name).with_suffix(".ogv"))
    poster(name, ffmpeg, frames)
    print(name, output.stat().st_size, "bytes")


def find_ffmpeg():
    executable = shutil.which("ffmpeg")
    if executable:
        return executable
    try:
        from imageio_ffmpeg import get_ffmpeg_exe
    except ImportError:
        raise SystemExit(
            "Install FFmpeg, pass --ffmpeg PATH or install imageio-ffmpeg."
        ) from None
    return get_ffmpeg_exe()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("name", choices=[*MELODIES, *SHORTS, "win", "menu", "drum", "tile_slide"])
    parser.add_argument("--ffmpeg")
    parser.add_argument(
        "--frames-dir",
        type=Path,
        help="Folder with 001.png through 054.png (64 fan) or 102.png (88 fan)",
    )
    parser.add_argument("--poster-only", action="store_true")
    opt = parser.parse_args()
    frames = opt.frames_dir or HERE.parent / "build" / "films" / opt.name
    if opt.name == "win":
        win_chime()
    elif opt.name == "menu":
        menu_cues()
    elif opt.name == "drum":
        drum_cue()
    elif opt.name == "tile_slide":
        tile_slide()
    elif opt.poster_only:
        poster(opt.name, opt.ffmpeg or find_ffmpeg(), frames)
    else:
        encode(opt.name, opt.ffmpeg or find_ffmpeg(), frames)
