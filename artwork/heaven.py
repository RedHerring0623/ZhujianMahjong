"""大四喜 and 十三幺 · A celestial compass and an armillary sphere."""

from math import cos, pi, sin, tau

from mathutils import Vector
from stage import backdrop, ball, disc, ease, lathe
from studio import area, line, link, look_at, material


def compass(stage):
    jade = material("Dark jade", (0.006, 0.08, 0.063), metal=0.38, coat=0.6)
    brass = stage.brass
    root = link("Feng shui dial")
    lathe(
        "Celadon",
        [
            (-0.51, 4.24),
            (-0.4, 4.39),
            (-0.3, 4.52),
            (-0.11, 4.58),
            (-0.04, 4.56),
            (0, 4.48),
            (0, 4.38),
        ],
        jade,
        root,
        160,
    )
    for z, r, w in [(-0.41, 4.38, 0.045), (-0.25, 4.56, 0.039), (-0.06, 4.55, 0.069)]:
        disc((0, 0, z), r, brass, w, root, n=200)
    for r in [1.23, 1.4, 2.8, 2.95, 3.21, 3.84, 4.05, 4.39]:
        disc((0, 0, 0.024), r, brass, 0.032, root, n=192)
    for r in [1.32, 2.88, 3.94, 4.38]:
        disc((0, 0, 0.047), r, stage.sunlight, 0.008, root, n=192)
    # The pivot of each ring is independent. The 8 trigrams sit between the
    # inner and outer gold rims. Keep the three broken/solid bars legible.
    pivot = link("Trigrams", parent=root)
    for j in range(8):
        a = tau * j / 8
        v = Vector((sin(a), cos(a), 0))
        tangent = Vector((cos(a), -sin(a), 0))
        for k in range(3):
            mid = v * (1.77 + 0.34 * k) + Vector((0, 0, 0.06))
            segments = (
                [(-0.41, -0.08), (0.08, 0.41)]
                if (0, 1, 5, 3, 7, 6, 2, 4)[j] & (1 << k)
                else [(-0.41, 0.41)]
            )
            for low, high in segments:
                line(
                    "I Ching",
                    [mid + low * tangent, mid + high * tangent],
                    brass,
                    0.091,
                    pivot,
                )
        p = (j + 0.5) * tau / 8
        pos = (3.50 * sin(p), 3.50 * cos(p), 0.052)
        disc(pos, 0.23, brass, 0.045, pivot, n=42)
        ball(stage.pearl, pos, 0.138, pivot)
        line(
            "Spear",
            [
                v * 3.27,
                v * 3.77 - tangent * 0.265,
                v * 4.18,
                v * 3.77 + tangent * 0.265,
            ],
            stage.sunlight,
            0.026,
            pivot,
            True,
        )
    for j in range(96):
        a = j * tau / 96
        v = Vector((sin(a), cos(a), 0))
        line("Tick", [v * (4.09 if j % 4 == 0 else 4.16), v * 4.31], brass, 0.031, root)

    def animate(f):
        root.rotation_euler.z = 1.64 * ease(-15, 68, f) + f * 0.001
        pivot.rotation_euler.z = -2.85 * ease(0, 74, f) - f * 0.003

    stage.actors.append(animate)


def winds(stage):
    backdrop(42, 84, 42, -24, 0.59, "dawn")
    compass(stage)
    stage.lights()
    area(
        "Skylight", (1, -6, 4.4), 480, (1.0, 0.90, 0.77), 5.3, target=(0, 0, 1.9)
    ).visible_glossy = False
    stage.dust(n=580, start=6)
    pieces = [stage.mahjong(i + 27) for i in range(4)]
    marks = []
    for i in range(4):
        pivot = link("Wind rose")
        pivot.rotation_euler.x = pi / 2
        marks.append(pivot)
        for r in [1.21, 1.25]:
            disc((0, 0, 0), r, stage.sunlight, 0.007, pivot)
        for j in range(12):
            a = j * tau / 12
            ball(stage.spark, (1.245 * cos(a), 1.245 * sin(a), 0.01), 0.018, pivot)
        for j in range(2):

            def gust(t, i=i, j=j):
                angle = 1.5 * tau * t - 0.91 * i + 0.09 * j
                radius = 4.38 - 2.2 * t + 0.22 * sin(t * pi * 6)
                return (
                    radius * cos(angle),
                    radius * sin(angle),
                    0.14 + t * (3.7 + 0.22 * sin(i)) + 0.10 * j,
                )

            stage.trail(
                gust,
                stage.sunlight if j == 0 else stage.glint,
                2 + 7 * i,
                63 + 9 * i,
                0.02 - j * 0.013,
                0.31,
            )

    def animate(f):
        for i, (piece, ring) in enumerate(zip(pieces, marks)):
            side = i - 1.5
            time = f - 6 * i
            spread = ease(-10, 45, f)
            x = side * (1.53 + 0.42 * spread)
            y = 1.58 * (1 - spread) * (i - 1.5) + 0.24 * side**2
            up = ease(3, 36, time)
            z = (
                0.65
                + (1.55 - 0.15 * side**2) * up
                + 0.45 * sin(up * pi)
                + 0.046 * sin(f * 0.106 + i)
            )
            piece.location = (x, y, z)
            piece.scale = (0.705,) * 3
            piece.rotation_euler = (
                pi * (1 - 0.51 * up),
                0.035 * side * up,
                0.34 * (1 - spread) - side * 0.113 * up,
            )
            ring.location = (x * 1.035, y + 0.62, z)
            ring.scale = (max(0.001, ease(33, 57, time)),) * 3
            ring.rotation_euler.z = -0.14 * side
            ring.rotation_euler.y = 0.008 * f * (-1 if i % 2 else 1)
        travel = ease(2, 80, f)
        stage.cam.location = (
            -2.15 + 2.39 * ease(-6, 92, f),
            -7.88 - 3.18 * travel,
            3.18 - 0.39 * travel + 0.25 * sin(f * 0.052),
        )
        stage.cam.data.lens = 42 - 2.5 * travel
        look_at(
            stage.cam, (-1.10 * (1 - ease(-3, 55, f)), 0, 0.98 + 0.23 * ease(0, 39, f))
        )

    stage.actors.append(animate)


def armillary(stage, center):
    """A nest of independent meridians revolving around the pole star."""
    pivot = link("Celestial axis", location=center)
    core = ball(stage.pearl, (0, 0, 0), 0.125, pivot)
    rings = []
    for j, r in enumerate([0.29, 0.47, 0.70, 0.87]):
        ring = link("Meridian", parent=pivot)
        rings.append(ring)
        disc((0, 0, 0), r, stage.brass, 0.027, ring)
        disc((0, 0, 0), r + 0.027, stage.moon if j % 2 else stage.sunlight, 0.007, ring)
        for k in range(4):
            p = (r * cos(k * pi / 2), r * sin(k * pi / 2), 0)
            ball(stage.pearl, p, 0.044, ring)
            disc(p, 0.075, stage.brass, 0.014, ring, n=28)
        for k in range(32):
            a = (k + 0.5) * tau / 32
            v = Vector((cos(a), sin(a), 0))
            line(
                "Division",
                [v * r, v * (r + 0.06 + 0.03 * (k % 2))],
                stage.brass,
                0.011,
                ring,
            )

    def orbit(f):
        for i, ring in enumerate(rings):
            a = f * 0.034 + i * 2.46 + 0.43
            ring.rotation_euler = (pi / 2 + 0.85 * cos(a), a * 0.68, 1.27 * sin(a))
        core.scale = (0.103 + 0.041 * sin(0.16 * f) + 0.11 * ease(40, 64, f),) * 3

    stage.actors.append(orbit)


def orphans(stage):
    from bisect import bisect_right
    from itertools import pairwise

    backdrop(45, 80, 45, -23, 0.87, "stars")
    stage.lights()
    stage.dust(880, -1, -8)
    area(
        "Starlight", (-1, -5, 2.2), 476, (1, 0.97, 0.89), 4.3, (0, 0, 1.68)
    ).visible_glossy = False
    center = Vector((0, 0, 1.80))
    armillary(stage, center)
    faces = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]
    pieces = [stage.mahjong(i) for i in faces]
    # Space the orphans by arc length, not polar angle, so both ends of the
    # ellipse can fit upright pieces as they turn from back to front.
    path = [
        Vector((4.78 * sin(i * tau / 512), 0, 1.54 * cos(i * tau / 512)))
        for i in range(513)
    ]
    arc = [0.0]
    for a, b in pairwise(path):
        arc.append(arc[-1] + (b - a).length)

    def sample(t):
        length = (t % 1) * arc[-1]
        j = min(bisect_right(arc, length), len(arc) - 1)
        return path[j - 1].lerp(path[j], (length - arc[j - 1]) / (arc[j] - arc[j - 1]))

    track = link("Ecliptic", location=center + Vector((0, 0.19, 0)))
    for size, glow in [(0.91, stage.moon), (1, stage.sunlight), (1.06, stage.moon)]:
        line("Orbit", [v * size for v in path[:-1:4]], glow, 0.006, track, True)
    for i in range(78):
        p = sample(i / 78)
        ball(stage.spark, p, 0.024 if i % 6 == 0 else 0.012, track)
    constellations = []
    for i in range(13):
        a = sample(i / 13)
        b = sample((i + 5) / 13)
        ray = line("Chord", [a, b], stage.moon, 0.0045, track)
        constellations.append(ray)

        def shooting(t, i=i):
            a = tau * (i / 13 + t * 0.085)
            return center + Vector(
                (sin(a) * (0.07 + 7.3 * t), -1.3 * t, cos(a) * (0.07 + 4.8 * t))
            )

        stage.trail(shooting, stage.sunlight, 27 + i * 2, 53 + i * 2, 0.012, 0.28)

    def animate(f):
        travel = ease(0, 74, f)
        stage.cam.location = (
            0.32 * cos(0.061 * f),
            -3.8 - 9.0 * travel + 0.27 * ease(78, 102, f),
            1.43 - 0.79 * travel,
        )
        stage.cam.data.lens = 41.5 - 5.2 * travel
        look_at(stage.cam, (0, 0, 1.80 - 1.41 * ease(0, 65, f)))
        track.rotation_euler.y = 0.58 * (1 - travel)
        track.rotation_euler.x = -0.64 * (1 - travel)
        track.scale = (1 + 0.3 * (1 - travel),) * 3
        for i, piece in enumerate(pieces):
            turning = ease(7 + 3 * i, 32 + 3 * i, f)
            yz = sample(i / 13 + 0.34 * (1 - ease(-4, 82, f)))
            xy = track.rotation_euler.to_matrix() @ (yz * track.scale.x)
            piece.location = (
                center + xy + Vector((0, 0.11 * sin(0.094 * f + 1.8 * i), 0))
            )
            piece.rotation_euler = (
                pi / 2,
                0.09 * xy.x * (1 - travel),
                -xy.x * 0.050 + pi * (1 - turning),
            )
            piece.scale = (0.392 + 0.029 * sin(turning * pi),) * 3
            constellations[i].data.bevel_depth = max(
                0.00001, 0.004 * ease(48 + i, 67 + i, f)
            )

    stage.actors.append(animate)
