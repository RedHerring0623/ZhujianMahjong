"""64 fan vignettes. Animate each object from the absolute 24 fps frame."""

from math import cos, exp, pi, sin, tau

from mathutils import Vector

from dragons import mask
from inscriptions import inscription
from silk import banners, lanterns
from stage import backdrop, ball, disc, ease, emissive, lake, lathe, sphere_data
from studio import area, line, link, look_at, material, solid


def box(name, pos, size, paint, parent=None, bevel=0.025):
    x, y, z = [s / 2 for s in size]
    vertices = [(a, b, h) for h in (-z, z) for a, b in [(-x, -y), (x, -y), (x, y), (-x, y)]]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7)] + [
        (i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)
    ]
    obj = solid(name, vertices, faces, paint, parent, False)
    obj.location = pos
    if bevel:
        rim = obj.modifiers.new("Soft edges", "BEVEL")
        rim.width = bevel
        rim.segments = 3
        rim.harden_normals = True
    return obj


def marbled(name, dark, pale, scale, gloss=0.42, metal=0.0):
    mat = material(name, pale, metal=metal, rough=gloss, coat=0.18)
    tree = mat.node_tree
    shader = tree.nodes.get("Principled BSDF")
    noise = tree.nodes.new("ShaderNodeTexNoise")
    vector = tree.nodes.new("ShaderNodeVectorMath")
    vector.operation = "MULTIPLY"
    vector.inputs[1].default_value = scale
    tree.links.new(tree.nodes.new("ShaderNodeTexCoord").outputs["Object"], vector.inputs[0])
    tree.links.new(vector.outputs[0], noise.inputs["Vector"])
    noise.inputs["Scale"].default_value = 1
    noise.inputs["Detail"].default_value = 5
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    for point, value, color in zip(ramp.color_ramp.elements, (0.31, 0.68), (dark, pale)):
        point.position = value
        point.color = (*color, 1)
    tree.links.new(noise.outputs["Fac"], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], shader.inputs["Base Color"])
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.18
    bump.inputs["Distance"].default_value = 0.017
    tree.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return mat


def porcelain(stage, index, glaze, porcelain_white, tea, indigo, steam):
    x = (index - 1.5) * 2.39
    y = 0.50 if index in (0, 3) else -0.49
    root = link("Gaiwan", location=(x, y, 0.048))
    gold = stage.brass
    lathe("Saucer", [(0, .67), (.05, .7), (.12, 1.0), (.22, 1.14), (.25, 1.14),
                     (.24, 1.09), (.15, .7), (.12, .42)], glaze, root)
    disc((0, 0, .243), 1.135, gold, .018, root)
    disc((0, 0, .206), .96, gold, .008, root)
    lathe("Glazed bowl", [(.115, .43), (.21, .43), (.26, .51), (.35, .60), (.54, .72),
                          (.8, .83), (.98, .96), (1.026, 1.02), (1.04, 1),
                          (.965, .88), (.77, .75), (.46, .60), (.31, .39)], glaze, root)
    lathe("Oolong", [(.73, .687), (.876, .84), (.879, .81)], tea, root)
    for j in range(3):
        a = j * 2.7 + index
        leaf = [(cos(a)*.39 + u*.33, sin(a)*.41 + .05*sin(pi*u), .883) for u in [k/9 for k in range(10)]]
        line("Tea leaf", leaf, indigo, .026, root, radii=[sin(pi*k/9) for k in range(10)])
    for z, r in ((1.035, 1.012), (.947, .939), (.24, .49)):
        disc((0, 0, z), r, gold, .012, root)
    lid = link("Tea lid", parent=root)
    lathe("Covered porcelain", [(-.013, .83), (.012, .938), (.047, .91),
                               (.15, .70), (.22, .46), (.243, .22), (.25, .04)], porcelain_white, lid)
    lathe("Jade handle", [(.22, .18), (.28, .148), (.405, .24), (.438, .245),
                          (.446, .19), (.34, .10)], glaze, lid)
    for z, r, width in ((.02, .93, .017), (.072, .868, .009), (.218, .475, .01),
                        (.247, .20, .018), (.44, .233, .018)):
        disc((0, 0, z), r, gold, width, lid)
    # Hand-painted chrysanthemum petals follow the slope of the lid.
    for j in range(24):
        a = tau * j / 24
        petal = []
        for k in range(17):
            t = k / 16
            r = .49 + sin(t * pi) * (.33 if j % 2 else .25)
            angle = a + .081 * sin(tau * t)
            petal.append((r * cos(angle), r * sin(angle), .225 - (r - .46) * (.295 + .31 * (r - .46))))
        line("Brush petal", petal, indigo if j % 2 else gold, .013, lid)
    vapours = []
    for j in range(3):
        pts = []
        for k in range(44):
            t = k / 43
            angle = j * tau / 3 + 4 * t
            r = .60 + .19 * sin(tau * t)
            pts.append((r * cos(angle) + .30 * t, r * sin(angle), 1 + 1.7 * t))
        vapours.append(line("Tea steam", pts, steam, .016, root, radii=[sin(pi*k/43)**1.3 for k in range(44)]))
    rings = [disc((0, 0, 0), 1, mat, .01, root) for mat in (stage.sunlight, indigo)]
    at = 16 + index * 7

    def close(f):
        k = ease(at - 13, at, f)
        age = max(0, f - at)
        bounce = .084 * abs(sin(age * 1.22)) * exp(-.44 * age)
        lid.location = (.34 * (1-k), .47 * (1-k), 1.015 + .955 * (1-k) + bounce)
        lid.rotation_euler = (.49 * (1-k) + bounce, .105 * cos(f * .17) * (1-k), -.36 + .67 * k)
        for j, mist in enumerate(vapours):
            mist.rotation_euler.z = f * .037 + j
            mist.data.bevel_depth = .036 * (1 - ease(at - 3, at + 4, f))
            mist.hide_render = f > at + 4
        for j, ring in enumerate(rings):
            flash = ease(0, 2, age)
            radius = .952 + (.125 + j*.037) * ease(0, 9, age)
            ring.scale = (radius, radius, 1)
            ring.location.z = 1.04 + .05 * sin(pi * ease(0, 10, age))
            ring.data.bevel_depth = flash * (.024 - .017 * ease(4, 13, age))
            ring.hide_render = f <= at

    stage.actors.append(close)


def teacups(stage):
    wood = marbled("Tea table", (.021, .009, .005), (.127, .046, .021), (.7, 22, 7), .32)
    lacquer = marbled("Bamboo", (.065, .02, .012), (.284, .106, .027), (16, .4, 4), .35)
    glaze = marbled("Longquan celadon", (.023, .218, .206), (.22, .56, .42), (6, 6, 6), .18)
    milk = material("Porcelain", (.72, .85, .72), coat=.7, rough=.2)
    indigo = material("Ink", (.006, .036, .063), coat=.32)
    tea = material("Amber", (.095, .022, .003), coat=.67, rough=.19)
    box("Tea table", (0, 0, -.39), (60, 70, .42), wood)
    box("Carved tray", (0, 0, -.104), (11.2, 5.0, .186), lacquer, bevel=.085)
    for j in range(32):
        box("Wood slat", ((j - 15.5)*.33, 0, .007), (.308, 4.4, .073), wood, bevel=.014)
    for side in [-1, 1]:
        for y in [2.26, 2.39]:
            box("Gilded rule", (0, side*y, -.008), (10.82, .022, .015), stage.brass, bevel=0)
    stage.lights()
    lamp = area("Shutter light", (-6, 1, 6), 610, (1, .72, .35), 2.5, ratio=.35)
    area("Silk softbox", (1, -5, 4), 155, (.79, 1, .91), 6, ratio=.46)
    stage.scene.view_settings.exposure = -.54
    steam = emissive("Pearl steam", (.74, .94, .91), .85)
    tree = steam.node_tree
    mix = tree.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = .064
    tree.links.new(tree.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    tree.links.new(tree.nodes.get("Emission").outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.get("Material Output").inputs[0])
    for i in range(4):
        porcelain(stage, i, glaze, milk, tea, indigo, steam)
    # Scattered plum blossoms sit on the actual wood, casting shadows.
    pink = sphere_data("Plum blossom", material("Blush", (1, .27, .24), rough=.47), 2)
    for x, y in [(-4.5, -1.4), (2.73, -1.78), (-2.85, 1.87), (4.7, 1.58), (-4.0, -1.62)]:
        for j in range(5):
            a = tau * j / 5 + x + y
            petal = link("Plum blossom", pink, (x + .12*cos(a), y+.12*sin(a), .084))
            petal.rotation_euler = (0, -.2, a)
            petal.scale = (.129, .087, .025)
        ball(stage.pearl, (x, y, .11), .04)
    sprig = link("Spring sprig", location=(-5.6, 3.9, 1.0))
    line("Bough", [(0,0,0), (1.2,-.54,-.12), (2.6,-.77,-.32), (3.3,-1,-.27)],
         lacquer, .055, sprig, radii=[1.4,1,.75,.13])
    jade = sphere_data("Bamboo leaf", material("Bamboo green", (.031,.138,.048)), 2)
    for j in range(11):
        u = .8 + j*.24
        a = (-1 if j%2 else 1) * stage.rng.uniform(.32, 1.45)
        leaf = link("Bamboo leaf", jade, (u, -.31*u + .4*sin(a), -.09*u), sprig)
        leaf.scale = (.53, .095, .021)
        leaf.rotation_euler = (.4, .17, a)
    stage.dust(200)

    def dolly(f):
        t = ease(-6, 42, f)
        stage.cam.location = (-1.5 * (1-t), -9.65 + t*3.25, 6.2 + t*4.9)
        stage.cam.data.lens = 36 + 4*t
        look_at(stage.cam, (-.24 * (1-t), 0, .96))
        lamp.location.x = -5.1 + 9.7 * ease(-3, 28, f)
        look_at(lamp, (lamp.location.x, 0, .6))

    stage.actors.append(dolly)


def twin(stage, side, paint, dark, teeth):
    head = link("Twinned dragon")
    eyes = mask(stage, head, paint, dark, teeth, stage.moon)
    head.scale = (1.21,) * 3
    parts = []
    vertebra = sphere_data("Dragon scale", paint, 3)
    for i in range(41):
        segment = link("Vertebra")
        bead = link("Enamel", vertebra, parent=segment)
        bead.scale = (1, 1, 1.26)
        disc((0, 0, -.22), .995, stage.brass, .045, segment, n=44)
        if i % 2 == 0:
            line("Dorsal fin", [(0, -.7, 0), (0, -1.27, .12), (0, -1.34, .67)],
                 stage.brass, .18, segment, radii=[1.2, .83, .01])
        parts.append(segment)
    # A pair of luminous spheres rise through the water and settle between the jaws.
    pearl = link("Dragon pearl")
    stone = material("Moonstone", (.49, 1, .89), metal=.24, rough=.14, coat=.6, emission=.74)
    link("Moonstone", sphere_data("Jade", stone, 5), parent=pearl)
    for tilt in [-.15, .15]:
        rim = disc((0, 0, 0), 1.09, stage.sunlight, .023, pearl)
        rim.rotation_euler.x = pi / 2 + tilt
    stage.ripples(side*.56, -.91, 13, .9)

    def spine(f, t):
        k = ease(-4, 30, f-8*t)
        a = 4.5*t - .73
        x = 1.91 + 2.15*sin(a) + 1.42*(1-t)**7
        z = 2.23 + 1.76*cos(a) - .36*(1-t)**8
        y = -.4 + 2.1*t + 1.55*sin(5*t)
        return Vector((side*(x + 3.35*(1-k) + .16*sin(f*.107 - 7*t)),
                       y + 3*(1-k), z + .37*cos(f*.14 - 7*t) + .33*(1-k)))

    def dance(f):
        head.location = spine(f, 0)
        head.rotation_euler = (.17 + .11*sin(.18*f), side*.084*cos(f*.13),
                               -side*(.55 + .39*ease(7, 39, f)))
        for eye, size in eyes:
            eye.scale.z = size.z * (1-.85*exp(-((f-22)/1.5)**2))
        for i, joint in enumerate(parts):
            t = (i+1)/41
            joint.location = spine(f, t)
            tangent = spine(f, t+.01) - spine(f, t-.01)
            joint.rotation_euler = tangent.to_track_quat("Z", "Y").to_euler()
            r = .43*(1-t**1.4) + .115
            joint.scale = (r, r, max(r, .224))
        k = ease(13, 32+2*side, f)
        pearl.location = (.56*side, -.91, -.36+2.40*k + k*.068*sin(.25*f+side))
        pearl.scale = (.414+.078*sin(pi*ease(26+2*side, 38+2*side, f)),)*3
        pearl.rotation_euler.y = f*.05

    stage.actors.append(dance)
    for j in range(2):
        def stream(t, j=j):
            a = (t*1.62-.43)*pi
            return (side*(1.7+(2.56+.17*j)*cos(a)), 1+1.52*sin(a), 2.21+2.02*sin(a)+.19*j)
        stage.trail(stream, stage.sunlight if j else stage.moon, 3+j*6, 39+j*7, .019, .35)


def twins(stage):
    backdrop(37, 63, 25, -1, .48, "stars")
    water = lake()
    stage.lights()
    paint = material("Black jade", (.008, .15, .155), metal=.48, coat=.62, rough=.18)
    dark = material("Pupils", (.001, .001, .006), coat=.3)
    teeth = material("Alabaster", (.95, .91, .65), coat=.26)
    for side in (-1, 1):
        twin(stage, side, paint, dark, teeth)
    stage.halo((0, 2.74, 2.57), 2.62, 5)
    stage.dust(540)
    area("Softbox", (0, -6, 5), 460, (.58, .91, 1), 4, (0, 0, 2.8), .32)
    fill = area("Jade fire", (0, -2, 1.47), 0, (.07, 1, .85), 1, (0, 0, 3))

    def dolly(f):
        t = ease(-7, 49, f)
        water.default_value = f*.013
        stage.cam.location = (0, -12.8+2.3*t, 1.3+1.87*t)
        stage.cam.data.lens = 38
        look_at(stage.cam, (0, 0, 2.15+.25*t))
        fill.data.energy = 31*ease(12, 32, f) + 95*exp(-((f-31)/4)**2)

    stage.actors.append(dolly)


def seal(stage):
    backdrop(12, 43, 13, -2, .52, "hall")
    wood = marbled("Writing desk", (.03, .009, .004), (.16, .051, .018), (1, 13, 6))
    paper = marbled("Xuan paper", (.61, .42, .24), (1, .89, .59), (16, 42, 63), .8)
    jade = marbled("Bloodstone", (.14, .006, .003), (.72, .058, .017), (2, 2, 3), .20)
    red = marbled("Cinnabar paste", (.26, .006, .002), (.60, .026, .012), (25, 25, 25), .73)
    ink = material("Ink well", (.007, .015, .016), rough=.19, coat=.58)
    box("Writing desk", (0, 0, -.28), (40, 40, .48), wood)
    box("Paper scroll", (0, 0, -.02), (9.6, 32, .04), paper, bevel=.005)
    for s in (-1, 1):
        for offset in [4.1, 4.2, 4.58]:
            box("Scroll edge", (s*offset, 0, .003), (.024, 30, .005), stage.brass, bevel=0)
    # Brush, inkstone and seal paste dish frame the impression.
    brush = link("Brush", location=(3.14, -1.19, .154))
    brush.rotation_euler = (-pi/2, -.46, 0)
    lathe("Bamboo handle", [(.1, .109), (.3, .13), (5.41, .12), (5.53, .13)], wood, brush)
    lathe("Ferrule", [(0, .139), (.59, .139)], ink, brush)
    lathe("Brush point", [(-.95, .002), (-.7, .057), (-.36, .151), (-.18, .148), (0, .13)], ink, brush)
    for at in [.03, .43, .53, .99]:
        disc((0, 0, at), .137, stage.brass, .017, brush)
    dish = link("Inkstone", location=(-3.84, 1.84, 0))
    lathe("Cinnabar", [(0, .77), (.27, .95), (.39, .93), (.40, .82), (.30, .74)], ink, dish)
    lathe("Paste", [(.25, .79), (.34, .78), (.38, .55)], red, dish)
    for h in [.21, .4]:
        disc((0, 0, h), .907, stage.brass, .016, dish)
    handle = link("Stone seal")
    box("Carved base", (0, 0, .56), (3.72, 3.72, 1.12), jade, handle, .12)
    box("Gold lip", (0, 0, .22), (3.74, 3.74, .13), stage.brass, handle, .05)
    box("Gilded capital", (0, 0, 1.14), (3.56, 3.56, .18), stage.brass, handle, .08)
    box("Bloodstone", (0, 0, 1.25), (3.3, 3.3, .27), jade, handle, .12)
    lathe("Knob", [(1.36, 1.26), (1.59, 1.18), (1.71, .81), (1.94, .77)], stage.brass, handle)
    lion = link("Seal guardian", location=(0, 0, 2.26), parent=handle)
    lion.scale = (1.46,) * 3
    lion.rotation_euler.x = -.31
    mask(stage, lion, jade, ink, stage.brass, stage.sunlight)
    for s in (-1, 1):
        for j in range(12):
            path = line("Key fret", [(0, 0, 0), (0, .344, 0), (.198, .344, 0),
                        (.198, .11, 0), (.087, .11, 0), (.087, .235, 0)],
                        stage.brass, .019, handle)
            path.location = (-1.61+j*.278, 1.861*s, .49)
            path.rotation_euler.x = pi/2
    mark = link("印")
    mark.rotation_euler.z = -.094
    for radius, width in [(1.69, .068), (1.81, .019)]:
        line("Seal border", [(x*radius, y*radius, .009)
             for x, y in [(-1, -1), (1, -1), (1, 1), (-1, 1)]], red, width, mark, True)
    for i, char in enumerate("東南西中"):
        inscription(char, mark, (.792*(-1 if i%2 == 0 else 1), .78*(1 if i<2 else -1), .012), 1.36, red)
    flecks = []
    dot = sphere_data("Pigment", red, 2)
    for i in range(127):
        a = stage.rng.uniform(0, tau)
        p = Vector((cos(a), sin(a), 0))
        flecks.append((link("Ink drop", dot), p, 1.72/max(abs(p.x), abs(p.y)),
                       stage.rng.uniform(.16, 1.87), stage.rng.uniform(.008, .067)))
    stage.lights()
    key = area("Window", (3, -3, 7), 365, (1, .86, .60), 3.5, ratio=.36)
    stage.scene.view_settings.exposure = -.8
    stage.dust(127, start=11)
    stage.cam.data.lens = 40

    def stamp(f):
        k = ease(1, 17, f)
        lift = ease(22, 40, f)
        t = ease(9, 46, f)
        handle.location = (4.7*lift, 9.8*lift, 2.03*(1-k) + 4.7*lift)
        handle.rotation_euler.z = -.094 - .33*(1-k) + lift*.65
        mark.location.z = 0 if f >= 17 else -1
        span = .943 + .057*ease(17, 29, f)
        mark.scale = (span, span, .08)
        for i, (obj, p, d, length, size) in enumerate(flecks):
            v = ease(17 + i%3, 22 + i%9, f)
            obj.location = p*(d+length*v**.76) + Vector((0, 0, length*.37*sin(v*pi)+.001))
            obj.scale = (size, size*.78, size*(1.17-.97*v))
            obj.hide_render = f < 17 + i%3
        shake = .17*sin(f*2)*exp(-.49*max(0, f-17)) if f>=17 else 0
        stage.cam.location = (2.5*(1-t), -10.5+9.26*t, 5.95+2.44*t+shake)
        look_at(stage.cam, (0, 0, (3.08-.67*k)*(1-t)-.4*sin(pi*t)))
        stage.cam.data.lens = 37+3.7*t
        key.location.x = 3-6.23*t
        look_at(key, (0, 0, 1))

    stage.actors.append(stamp)


def vapour(stage, coords, width, height):
    mist = emissive("Sunlit mist", (.97, .84, .63), 1.08)
    tree = mist.node_tree
    xyz = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    multiply = tree.nodes.new("ShaderNodeMath")
    multiply.operation = "MULTIPLY"
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.6
    noise.inputs["Detail"].default_value = 4
    tree.links.new(xyz, noise.inputs["Vector"])
    gradient = tree.nodes.new("ShaderNodeTexGradient")
    gradient.gradient_type = "QUADRATIC_SPHERE"
    tree.links.new(xyz, gradient.inputs[0])
    tree.links.new(gradient.outputs[0], multiply.inputs[0])
    tree.links.new(noise.outputs[0], multiply.inputs[1])
    mix = tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(multiply.outputs[0], mix.inputs[0])
    tree.links.new(tree.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    tree.links.new(tree.nodes.get("Emission").outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.get("Material Output").inputs[0])
    corners = [(x, 0, z) for x, z in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
    cloud = solid("Cloud bank", corners, [(0, 1, 2, 3)], mist)
    cloud.visible_shadow = False
    cloud.scale = (width, 1, height)
    cloud.location = coords
    speed = stage.rng.uniform(.031, .1)
    stage.actors.append(lambda f: setattr(cloud.location, "x", coords[0] + speed*(f-26)))


def stone_gate(stage, s, moss, slate, rock, face):
    pillar = link("Mountain pass", location=(s*3.15, -.12, 0))
    pillar.rotation_euler.z = -.31*s
    for i in range(23):
        a = i*tau/23
        x = 1.55*cos(a)
        y = 1.81*sin(a)
        h = stage.rng.uniform(-1.04, -.03)
        ob = box("Basalt", (x, y, h-3.3), (stage.rng.uniform(.47, 1.21), .88, 6.53),
                 rock, pillar, .12)
        ob.rotation_euler = (.087*sin(3*a), -.09*cos(2*a), a)
        for j in range(9):
            pos = (x+stage.rng.uniform(-.32,.32), y+stage.rng.uniform(-.29,.29), h-.04)
            lichens = link("Lichen", moss, pos, pillar)
            lichens.scale = (.154, .15, stage.rng.uniform(.028,.133))
    box("Summit", (0, 0, -3.03), (3.07, 3.37, 6.1), rock, pillar, .25)
    box("Stone step", (0, 0, .093), (2.52, 1.65, .28), slate, pillar, .09)
    box("Lotus seat", (0, 0, .33), (2.23, 1.41, .23), slate, pillar, .055)
    box("Gilt", (0, 0, .467), (2, 1.22, .051), stage.brass, pillar, .025)
    box("Stele", (0, 0, 1.94), (1.98, 1.21, 3.04), slate, pillar, .21)
    box("Jade plaque", (0, -.615, 1.96), (1.59, .08, 2.42), face, pillar, .039)
    for h in [.65, 3.21]:
        box("Gilt", (0, 0, h), (2.011, 1.23, .063), stage.brass, pillar)
    for offset in [0, .073]:
        x, z = .741-offset, 1.127-offset
        line("Cartouche", [(a*x, -.661, 1.96+b*z) for a, b in
             [(-1, -1), (1, -1), (1, 1), (-1, 1)]], stage.brass, .011, pillar, True)
    for h in [1.16, 2.75]:
        for i in range(3):
            bead = box("Diamond", ((i-1)*.19, -.67, h), (.087, .025, .087), stage.brass, pillar, .01)
            bead.rotation_euler.y = pi/4
    glyph = inscription("一" if s < 0 else "九", pillar, (0, -.69, 1.96), 1.25, stage.sunlight)
    glyph.rotation_euler.x = pi/2
    for j in range(2):
        for side in [-1, 1]:
            points = [(side*t*(1.1-.21*j), -.321, 3.47+.145*j - .117*sin(t*pi) + .052*t)
                      for t in [i/24 for i in range(25)]]
            line("Cloud crown", points, slate, .094, pillar, radii=[1-.66*i/24 for i in range(25)])
            line("Gold crest", [(x, y-.093, z) for x, y, z in points], stage.brass, .012, pillar)
    for i in range(17):
        step = box("Lost trail", (-s*(1.23+.117*i+.39*sin(i*.18)), .24*i, -.065*i-.0023*i*i),
                   (.59, .39, .16), slate, pillar)
        step.rotation_euler.z = -.19*s*cos(i*.26)
    at = 4 if s<0 else 19

    def unveil(f):
        t = ease(at-6, at+5, f)
        glyph.scale = (.125*t+.00001,) * 3
        pillar.location.z = -.68*(1-ease(at-14, at+6, f))

    stage.actors.append(unveil)


def passes(stage):
    sky = backdrop(24, 105, 28, -14.3, .94, "dawn")
    for point in sky.data.uv_layers[0].data:
        point.uv.x = point.uv.x*2-.78
    sky.data.materials[0].node_tree.nodes.get("Image Texture").extension = "MIRROR"
    rock = marbled("Basalt", (.014, .023, .044), (.16, .16, .139), (8, 8, 1.14), .66)
    slate = marbled("Verdigris", (.028, .066, .064), (.27, .4, .33), (5.1, 4.1, 2.8), .41)
    face = marbled("Serpentine", (.004, .03, .039), (.025, .125, .11), (1.4, 1.4, 3.7), .29)
    moss = sphere_data("Moss", material("Moss", (.048, .132, .052), rough=.93), 2)
    for s in (-1, 1):
        stone_gate(stage, s, moss, slate, rock, face)
        for j in range(2):
            def road(t, s=s, j=j):
                return (s*(3.1-3*t+.57*sin(tau*t)), 5*t, 2.03-1.23*sin(t*pi)+.31*t+.14*j)
            stage.trail(road, stage.sunlight, 6+j*3 if s<0 else 18+j*3, 44+j*3, .022, .45)
    for i in range(6):
        vapour(stage, (stage.rng.uniform(-3.5, 3.5), -2.3+i*1.2, -.51+.31*sin(i)), 6, 1.34)
    stage.lights()
    area("Setting sun", (0, 6, 4), 2100, (1, .56, .239), 4, (0, 0, 1))
    stage.dust(420)

    def crane(f):
        t = ease(-6, 45, f)
        stage.cam.location = (-1.52*(1-t), -9.92-1.62*t, 1.6+t*1.24)
        look_at(stage.cam, (-1.74*(1-t), 0, 1.84-.3*t))

    stage.actors.append(crane)


SHORT_SCENES = {
    "teacups": teacups,
    "twins": twins,
    "seal": seal,
    "passes": passes,
    "banners": banners,
    "lanterns": lanterns,
}
