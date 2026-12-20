"""Split the recorded discard calls into the 34 public tile faces of each voice."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
FRAME = RATE // 100  # 10 ms
PCM = ["-f", "f32le", "-ar", str(RATE), "-ac", "1"]


def ffmpeg(*args, data=None):
    return subprocess.run(
        ["ffmpeg", "-nostdin", "-hide_banner", "-nostats", *args],
        input=data, capture_output=True, check=True,
    )


def words(samples):
    # Only split long gaps between names. Leave the unvoiced consonants of
    # 四、西、七 etc. intact and fade the quiet edges, never the join of two syllables.
    frames = samples[:len(samples) // FRAME * FRAME].reshape(-1, FRAME)
    power = np.mean(frames ** 2, axis=1)
    voiced = np.flatnonzero(power > 10 ** (-43 / 10))
    for run in np.split(voiced, np.flatnonzero(np.diff(voiced) > 40) + 1):
        if len(run) < 5:
            continue
        start = max(0, run[0] - 8) * FRAME
        end = (run[-1] + 11) * FRAME
        yield samples[start:end].copy()


def save_call(samples, output):
    samples[:FRAME] *= np.linspace(0, 1, FRAME)
    samples[-FRAME:] *= np.linspace(1, 0, FRAME)
    # The same word should sit a little below a meld. Use a fixed gain per
    # word, not a compressor. Pad only the loudness meter for short clips.
    stats = ffmpeg(*PCM, "-i", "-", "-af", "apad=pad_dur=0.3,ebur128=peak=true:framelog=verbose",
                   "-f", "null", "-", data=samples.tobytes()).stderr.decode(errors="replace")
    loudness = float(re.search(r"I:\s+([-\d.]+) LUFS", stats)[1])
    peak = float(re.search(r"Peak:\s+([-\d.]+) dBFS", stats)[1])
    gain = min(-23 - loudness, -3.5 - peak)
    ffmpeg(*PCM, "-i", "-", "-af", f"volume={gain:.1f}dB", "-c:a", "libmp3lame",
           "-q:a", "1", output, data=samples.tobytes())


def prepare(prefix, source, output):
    # A mislabeled or incomplete recording must not shift all later names.
    pattern = re.compile(rf"{prefix}_?P(\d\d)(?:-{prefix}_?P(\d\d))?\.mp3")
    clips = {}
    for path in sorted(source.iterdir()):
        match = pattern.fullmatch(path.name)
        if not match:
            continue
        first = int(match[1])
        last = int(match[2] or match[1])
        if not 1 <= first <= last <= 34:
            raise ValueError(f"{path.name}: invalid range")
        decoded = ffmpeg("-i", path, *PCM, "-").stdout
        parts = list(words(np.frombuffer(decoded, dtype="<f4")))
        if len(parts) != last - first + 1:
            raise ValueError(f"{path.name}: found {len(parts)} calls, expected {last - first + 1}")
        for index, samples in enumerate(parts, first):
            if index in clips:
                raise ValueError(f"{path.name}: duplicate P{index:02}")
            clips[index] = samples
    missing = sorted(set(range(1, 35)) - clips.keys())
    if missing:
        raise ValueError(f"{prefix}: missing {missing}")
    target = output / prefix
    target.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target) as staging:
        for index, samples in clips.items():
            # Keep the untouched batch recordings as the source of truth for
            # numbering. A reviewed individual pickup replaces only that face.
            name = f"{prefix}P{index:02}"
            pickup = source / "edits" / f"{name}.wav"
            if pickup.is_file():
                decoded = ffmpeg("-i", pickup, *PCM, "-").stdout
                samples = np.frombuffer(decoded, dtype="<f4").copy()
                if len(samples) < RATE // 3 or not np.any(np.abs(samples) > 0.01):
                    raise ValueError(f"{pickup.name}: short or silent replacement")
            save_call(samples, Path(staging) / f"{name}.mp3")
        for path in Path(staging).glob("*.mp3"):
            path.replace(target / path.name)
    print(f"{prefix}: {len(clips)} calls -> {target}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prefix", nargs="+", help="e.g. QL XM TY YS AM")
    parser.add_argument("--source", type=Path, default=ROOT / "audio")
    parser.add_argument("--output", type=Path, default=ROOT / "client/assets/audio/characters")
    args = parser.parse_args()
    for name in args.prefix:
        if not re.fullmatch("[A-Z]+", name):
            parser.error("use the upper-case letters of the role prefix")
        prepare(name, args.source, args.output)
