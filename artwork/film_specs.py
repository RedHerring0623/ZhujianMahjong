"""Frame counts shared by the Blender projects, offline render and Theora export."""

FPS = 24
SHORTS = ("teacups", "twins", "seal", "passes", "banners", "lanterns", "fans", "grove")


def frame_count(name):
    return 54 if name in SHORTS else 102


def cover_frame(name):
    return 46 if name in SHORTS else 87
