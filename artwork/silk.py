"""Wind pennants and lantern racks. Cloth, fittings and pendants move separately."""

from math import cos, exp, pi, sin, tau

from inscriptions import STROKES, inscription
from stage import backdrop, ball, disc, ease, emissive, lake, lathe, sphere_data
from studio import area, line, link, look_at, material, solid


def tassel(stage, parent, pos, size, yarn, beat):
    pendant = link("Tassel", location=pos, parent=parent)
    pendant.scale = (size,) * 3
    lathe("Gilt ferrule", [(-.45, .14), (-.42, .164), (-.33, .16), (-.22, .085),
          (-.18, .087), (-.14, .14), (-.04, .12), (.02, .029)], stage.brass, pendant)
    ball(stage.pearl, (0, 0, -.084), .143, pendant)
    lathe("Silk knot", [(-.62, .136), (-.57, .175), (-.45, .143)], yarn, pendant)
    for i in range(32):
        a = tau*i/32
        r = .141 + .026*sin(5*a)
        length = 1.24 + .078*sin(17*a)
        coords = [((r+.064*t)*cos(a)+.106*t*t, (r+.033*t)*sin(a), -.55-length*t)
                  for t in [j/7 for j in range(8)]]
        line("Thread", coords, stage.brass if i%7 == 1 else yarn, .021, pendant)
    disc((0, 0, -.60), .16, stage.brass, .024, pendant)

    def swing(f):
        t = f-beat
        pendant.rotation_euler.y = -.114 - .145*sin(t*.19) - .27*sin(t*.37)*exp(-.087*abs(t))
        pendant.rotation_euler.x = .077*cos(t*.17)

    stage.actors.append(swing)
    return pendant


def hanger(stage, root, length, paint):
    line("Hanger", [(-length, 0, 0), (length, 0, 0)], paint, .079, root)
    for s in [-1, 1]:
        for dx in [.17, .225]:
            disc((s*(length-dx), 0, 0), .085, stage.brass, .012, root).rotation_euler.y = pi/2
        ball(stage.pearl, (s*length, 0, 0), .105, root)
        line("Cord", [(s*length*.8, 0, 0), (0, 0, .66), (0, 0, 4)], stage.brass, .021, root)
    disc((0, 0, .73), .109, stage.brass, .037, root).rotation_euler.x = pi/2


def pennant(stage, root, i, silk):
    cols, rows = 17, 25
    coords = [(x/(cols-1), z/(rows-1)) for z in range(rows) for x in range(cols)]
    quads = [(j, j+cols, j+cols+1, j+1) for j in range(cols*(rows-1)) if j%cols != cols-1]
    cloth = solid("Silk wave", [(u, 0, -v) for u, v in coords], quads, silk, root)
    curves = []

    def stitch(points, pigment, width, closed=False):
        curve = line("Flutter", [(0, 0, 0)]*len(points), pigment, width, root, closed)
        curves.append((curve, points, width))

    for distance in [.046, .081]:
        points = [(distance, t/32) for t in range(32)]
        points += [(distance+(1-2*distance)*t/20, .966) for t in range(20)]
        points += [(1-distance, 1-t/32) for t in range(1, 33)]
        stitch(points, stage.brass, .016)
    for r in [.334, .38]:
        stitch([(.5+r*cos(a), .44+r*.53*sin(a)) for a in [tau*j/64 for j in range(64)]],
               stage.brass, .016, True)
    for stroke in STROKES["東南西"[i]]:
        coords_ink = []
        for a, b in zip(stroke, stroke[1:]):
            for k in range(9):
                x, y = [a[d]+(b[d]-a[d])*k/8 for d in range(2)]
                coords_ink.append((.5+(x-5)*.054, .44+(y-5)*.029))
        stitch(coords_ink, stage.sunlight, .038)
    for j in [0, 1]:
        v = .127 + j*.601
        for p in [-1, 0, 1]:
            u = .5 + p*.124
            stitch([(u-.051, v), (u, v-.025), (u+.051, v), (u, v+.025)], stage.brass, .021, True)
    ends = [tassel(stage, root, (0, 0, 0), .275, silk, 10+6*i+j) for j in range(3)]

    def ripple(f):
        t = f-10-6*i
        drop = .147 + .853*ease(-11, 1, t) + .052*exp(-.15*abs(t))*sin(t*.69)

        def pos(u, v, front=0):
            w = f*.193 - 5.5*v + 2.4*u + i*.88
            sag = max(0, v-.74)*(.61-.88*abs(2*u-1))
            return ((u-.5)*1.88 + v**1.58*(.26+.184*sin(w-.77)),
                    v*(.284*sin(w)+.131*cos(9*u-2*v-f*.1))-front,
                    -drop*(3.41*v+sag) + v*.107*sin(w+1.4))

        for vertex, uv in zip(cloth.data.vertices, coords):
            vertex.co = pos(*uv)
        cloth.data.update()
        for curve, path, width in curves:
            if width == .038:
                curve.hide_render = t < -7
                curve.data.bevel_depth = width * ease(-8, -2, t)
            for point, uv in zip(curve.data.splines[0].points, path):
                point.co = (*pos(*uv, .031), 1)
        for j, end in enumerate(ends):
            end.location = pos(.06+j*.44, .99)

    stage.actors.append(ripple)


def north_pair(stage, parent, yarn):
    for s in [-1, 1]:
        seal = link("Northern wind", parent=parent)
        cord = line("Silk cord", [(0, 0, 0), (0, 0, -1)], stage.brass, .022, parent)
        cord.location.x = s*.548
        medallion = link("Roundel", location=(0, 0, -.21), parent=seal)
        medallion.rotation_euler.x = pi/2
        lathe("Knot", [(-.04, .465), (0, .49), (.06, .46)], yarn, medallion)
        for r in [.408, .465]:
            disc((0, 0, .067), r, stage.brass, .023, medallion)
        inscription("北", medallion, (0, 0, .08), .637, stage.sunlight)
        tassel(stage, seal, (0, 0, -.72), 1.02, yarn, 32+s)

        def unfurl(f, seal=seal, cord=cord, s=s):
            t = f-31-2*s
            seal.location = (.548*s, 0, -1.01*ease(-11, 0, t)-.12*exp(-.091*abs(t))*sin(t*.47))
            cord.scale.z = max(.001, -seal.location.z)
            seal.rotation_euler.z = .123*sin(.13*t+s)
            seal.scale = (max(.001, ease(-12, -2, t)),)*3

        stage.actors.append(unfurl)


def banners(stage):
    backdrop(33, 66, 26, -2.3, .84, "storm")
    water = lake()
    stage.lights()
    shade = material("Lacquer", (.076, .009, .005), metal=.21, coat=.62)
    colours = [(.108, .017, .017), (.026, .16, .125), (.022, .048, .156), (.61, .048, .012)]
    for i, colour in enumerate(colours):
        root = link("Wind", location=((i-1.5)*2.64-.12, 0, 4.59 + .18*sin(pi*i/3)))
        hanger(stage, root, 1.116, shade)
        silk = material("Brocade", colour, metal=.16, rough=.40, coat=.13)
        if i < 3:
            pennant(stage, root, i, silk)
        else:
            north_pair(stage, root, silk)
        stage.ripples(root.location.x, 0, 10+i*7)
    stage.dust(407)
    area("Golden light", (-3, -6, 5), 645, (1, .81, .62), 5, (0, 0, 2), .36)

    def track(f):
        t = ease(-9, 43, f)
        water.default_value = f*.012
        stage.cam.location = (-1.96*(1-t), -10.68-1.69*t, 1.9+1.8*t)
        look_at(stage.cam, (-1.04*(1-t), 0, 3.21-.69*t))

    stage.actors.append(track)


def lantern(stage, i, colours, metal, blue):
    root = link("Silk lamp", location=((-3.59, -.79, 1.72, 3.55)[i], .06, 5.46))
    body = link("Shade", location=(0, 0, -2.44 if i < 2 else -3.0), parent=root)
    size = 1.16 if i < 2 else .785
    body.scale = (size,)*3
    line("Silk cord", [(0, 0, 0), (0, 0, body.location.z)], stage.brass, .024, root)
    warm = emissive("Paper", colours[0], 1)
    tree = warm.node_tree
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    for j, (h, color) in enumerate([(0, colours[0]), (1, colours[0]), (.31, colours[1]),
                                   (.53, colours[2]), (.74, colours[1])]):
        pt = ramp.color_ramp.elements[j] if j < 2 else ramp.color_ramp.elements.new(h)
        pt.position = h
        pt.color = (*color, 1)
    axis = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(tree.nodes.new("ShaderNodeTexCoord").outputs["Generated"], axis.inputs[0])
    tree.links.new(axis.outputs["Z"], ramp.inputs[0])
    lamp = tree.nodes.get("Emission")
    tree.links.new(ramp.outputs[0], lamp.inputs[0])
    profile = [(-1.09*cos(t), .51+.442*sin(t)**.82) for t in [j*pi/32 for j in range(33)]]
    lathe("Silk globe", profile, warm, body)
    for j in range(24):
        a = tau*j/24
        line("Fine gold rib", [(cos(a)*r, sin(a)*r, z) for z, r in profile], metal, .009, body)
    for sign in [-1, 1]:
        cap = link("Gilded cap", parent=body)
        if sign == -1:
            cap.rotation_euler.x = pi
        lathe("Lacquer", [(1.014, .655), (1.068, .67), (1.135, .52), (1.212, .50), (1.236, .19)], metal, cap)
        for z, r in [(1.018, .672), (1.091, .64), (1.201, .509)]:
            disc((0, 0, z), r, stage.brass, .021, cap)
        for h, r in profile[-10:-7:2]:
            disc((0, 0, h), r, stage.brass, .015, cap)
        for j in range(24):
            a = tau*j/24
            ball(stage.pearl, (.538*cos(a), .538*sin(a), 1.157), .022, cap)
    emblem = link("Enamel", location=(0, -.898, 0), parent=body)
    emblem.rotation_euler.x = pi/2
    if i < 2:
        lathe("Silk window", [(-.088, .634), (.049, .632), (.08, .585)], warm, emblem)
        for r in [.59, .636]:
            disc((0, 0, .083), r, stage.brass, .014, emblem)
        ink = emissive("Lantern lettering", (1, .55, .084), 3.8)
        inscription("中發"[i], emblem, (0, 0, .096), .964 if i==0 else .83, ink)
    else:
        ivory = material("Pearl", (.75, .91, 1), rough=.34, coat=.21, emission=.24)
        lathe("White dragon", [(-.13, .79), (.067, .679)], ivory, emblem)
        for w, h in [(.39, .569), (.31, .482)]:
            line("Cobalt border", [(-w, h, .077), (w, h, .077), (w, -h, .077), (-w, -h, .077)],
                 blue, .038, emblem, True)
    beat = (7, 14, 23, 27)[i]
    tassel(stage, body, (0, 0, -1.22), .55, blue if i>1 else metal, beat)
    stage.ripples(root.location.x, 0, beat+4, .83)

    def glow(f):
        t = f-beat
        lamp.inputs["Strength"].default_value = .115+1.71*ease(-5, 2, t)+1.04*exp(-(t/3)**2)+.081*cos(t*.52)
        root.rotation_euler.y = .054*sin(f*.16+i*.44)+.085*exp(-.071*abs(t))*sin(.18*t)
        root.rotation_euler.x = .032*sin(t*.18)
        body.rotation_euler.z = .107*sin(.123*f+i)

    stage.actors.append(glow)


def lanterns(stage):
    backdrop(29, 70, 25, -1.1, .48, "night")
    water = lake()
    stage.lights()
    frame = material("Rosewood", (.076, .014, .005), coat=.52)
    blue = material("Cobalt", (.006, .035, .22), metal=.22, coat=.33)
    line("Crossbeam", [(-6, 0, 5.5), (6, 0, 5.5)], frame, .126)
    for i, colours in enumerate([
        ((.056, .002, .001), (.78, .021, .004), (1, .176, .012)),
        ((.001, .04, .01), (.016, .47, .137), (.25, .95, .33)),
        ((.016, .046, .16), (.38, .62, 1), (.93, 1, .96)),
        ((.016, .046, .16), (.38, .62, 1), (.93, 1, .96)),
    ]):
        lantern(stage, i, colours, frame, blue)
    stage.dust(360)
    area("Amber", (0, -5, 6), 289, (1, .84, .68), 3, (0, 0, 2), .4)

    def dolly(f):
        t = ease(-3, 47, f)
        water.default_value = f*.016
        stage.cam.location = (-3.1+3.16*t, -10.65-1.16*t, 1.3+t*2.74)
        look_at(stage.cam, (-.9*(1-t), 0, 3.03-.38*t))

    stage.actors.append(dolly)
