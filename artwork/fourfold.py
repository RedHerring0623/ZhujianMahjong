"""48 fan. Four matching silk fans and four ascending trios of jade bamboo."""

from math import cos, exp, pi, sin, sqrt, tau

from bamboo import lance
from shorts import box, marbled
from stage import backdrop, disc, ease, emissive, lake, lathe, sphere_data
from studio import area, line, link, look_at, material, solid


def medallion(stage, pivot, number, enamel, ink, gold):
    """An upright ivory insert with one, two or three tapered brush strokes."""
    badge = link("Ivory seal", parent=pivot)
    lathe("Ivory", [(-.035, .33), (-.01, .371), (.026, .345)], enamel, badge, 56)
    for radius, size, paint in ((.368, .023, stage.brass), (.312, .008, ink), (.388, .008, gold)):
        disc((0, 0, .022), radius, paint, size, badge, n=64)
    for i in range(number):
        y = (number - 1 - 2*i)*.084
        r = .246 if i+1 == number else (.14 if i else .183)
        line("Calligraphy", [(-r, y, .034), (-r*.7, y-.012, .034),
                             (r*.37, y+.006, .034), (r*.82, y+.02, .034), (r, y+.013, .034)],
             ink, .035, badge, radii=[.35, 1.05, .84, 1.22, .28])
    return badge


def folding_fan(stage, index, silk, bone, ivory, ink, foil):
    """The half-pleats pivot around the pin. Their slant height stays fixed."""
    x = 2.47 * (-1 if index % 2 == 0 else 1)
    y = .06 if index < 2 else -2.68
    pivot = link("Vermilion fan", location=(x, y, .34))
    lathe("Enamel pin", [(-.06, .128), (.078, .14), (.114, .116), (.123, .01)], bone, pivot)
    disc((0, 0, .111), .107, stage.brass, .024, pivot)
    jewel = link("Cabochon", sphere_data("Jade bead", stage.teal, 3), (0, 0, .124), pivot)
    jewel.scale = (.091, .091, .053)
    # Alternating narrow gold hems are part of the animated silk, not a flat texture.
    edges = (.81, .848, .963, 1, 2.269, 2.29, 2.414, 2.452, 2.477)
    folds = 24
    count = len(edges)
    faces = []
    for i in range(folds):
        for j in range(count-1):
            k = i * count + j
            faces.append((k, k+count, k+count+1, k+1))
    leaf = solid("Silk wave · folded paper", [(0, 0, 0)]*((folds+1)*count), faces, silk, pivot, False)
    for mat in (stage.brass, bone, foil):
        leaf.data.materials.append(mat)
    for k, poly in enumerate(leaf.data.polygons):
        poly.material_index = (1, 2, 1, 0, 3, 0, 1, 2)[k % (count-1)]
    ribs = []
    for i in range(0, folds+1, 2):
        rib = link("Bamboo splint", parent=pivot)
        side = i in (0, folds)
        length = 2.51 if side else 1.2
        box("Lacquer", (0, length/2, -.018), (.092 if side else .064, length, .045), bone, rib, .018)
        line("Inlay", [(0, .144, .012), (0, length-.05, .012)], stage.brass, .012, rib)
        if not side:
            line("Gold thread", [(0, .973, .008), (0, 2.44, .008)], stage.brass, .006, rib)
        line("Lozenge", [(0, 2.286, .02), (.035, 2.35, .02), (0, 2.417, .02),
                         (-.035, 2.35, .02)], foil, .009, rib, True)
        ribs.append((i, rib))
    badges = [medallion(stage, pivot, i+1, ivory, ink, foil) for i in range(3)]
    delay = index * 3

    def open_fan(frame):
        t = frame - delay
        k = ease(-3, 23, t)
        age = max(0, t-23)
        arc = .145 + .957*k + .025*sin(.55*age)*exp(-.19*age)
        pivot.rotation_euler.z = (.43 if x < 0 else -.43)*(1-k)
        pivot.rotation_euler.x = .045 + .246*(1-k)
        pivot.location.z = .34 + .19*sin(pi*k)
        step = arc*2/folds
        crease = sqrt(max(0, (.103**2 - (2*sin(step/2))**2)))
        coords = []
        for i in range(folds+1):
            a = step*i - arc
            for radius in edges:
                coords.extend((radius*sin(a), radius*cos(a), -radius*crease*(i % 2)))
        leaf.data.vertices.foreach_set("co", coords)
        leaf.data.update()
        for i, rib in ribs:
            rib.rotation_euler.z = arc - step*i
        for i, badge in enumerate(badges):
            a = (i-1)*arc*.601
            appear = ease(9+i*3, 18+i*3, t)
            badge.location = (1.674*sin(a), 1.674*cos(a), .065 + .16*sin(pi*appear))
            badge.scale = (max(.001, appear),)*3
            badge.rotation_euler.x = (1-appear)*1.42

    stage.actors.append(open_fan)


def fans(stage):
    silk = marbled("Cinnabar silk", (.215, .004, .014), (.85, .054, .016), (6, 6, 2), .43)
    bone = material("Rosewood", (.041, .006, .007), coat=.52)
    ivory = material("Warm ivory", (.94, .773, .482), coat=.32, emission=.32)
    ink = material("Pine soot", (.014, .005, .008), rough=.57)
    foil = emissive("Gold on silk", (1, .536, .095), 1.96)
    enamel = marbled("Night lacquer", (.003, .012, .026), (.015, .083, .094), (1.5, 1.3, 4), .43)
    box("Lacquer screen", (0, 0, -.15), (36, 24, .3), enamel)
    # A pair of engraved wave borders, visible between the opening fans.
    trim = material("Aged gilt", (.382, .132, .031), metal=.73, rough=.43)
    for side in (-1, 1):
        for i in range(-8, 9):
            for r in (.184, .258, .342, .41):
                disc((i*.826, side*3.15, .008), r, trim, .009, start=pi if side>0 else 0,
                     end=tau if side>0 else pi, n=30)
        for x in (4.96, 5.033):
            line("Frame", [(side*x, -5, .012), (side*x, 5, .012)], trim, .014)
    for radius in (1.7, 1.77, 2.59, 2.64):
        disc((0, 0, .009), radius, trim, .009)
    for i in range(4):
        folding_fan(stage, i, silk, bone, ivory, ink, foil)
    petal_mesh = sphere_data("Plum petal", material("Blush", (1, .37, .27), rough=.53), 2)
    petals = []
    for i in range(44):
        x = stage.rng.uniform(-6.3, 5.3)
        y = stage.rng.uniform(-4, 5)
        # Leave the numerals clear for the final hold and the poster.
        if -4.5 < x < -1.15 and -1.65 < y < .98:
            x = -5.95 + .15*cos(i)
        petal = link("Petal", petal_mesh)
        petal.scale = (.107, .062, .023)
        petals.append((petal, x, y, stage.rng.uniform(.025, 1)))
    stage.dust(270, start=-20)
    area("Soft daylight", (-3, -5, 8), 860, (.74, .93, 1), 5)
    area("Amber edge", (4, 4, 5), 550, (1, .53, .21), 4, ratio=.34)
    lamp = area("Apricot light", (-5, 2, 4), 230, (1, .73, .42), 1.1, ratio=3)
    lamp.visible_glossy = False
    # A pierced quatrefoil knot in the space the unfolded fans leave between them.
    for angle in (0, pi/2, pi, 3*pi/2):
        loop = link("Fretted knot", location=(0, -.075, .021))
        loop.rotation_euler.z = angle
        for r in (.87, 1):
            line("Knot", [(x*r, y*r, 0) for x, y in (
                (0, .09), (.34, .43), (.34, .635), (0, .975),
                (-.34, .635), (-.34, .43), (0, .09))], trim, .015, loop)
        disc((0, .577, .001), .132, trim, .015, loop, n=28)
    disc((0, -.075, .024), .254, trim, .023)
    stage.scene.view_settings.exposure = -.33

    def crane(f):
        t = ease(-8, 51, f)
        stage.cam.location = (.69*(1-t), -3.2+2.25*t, 12.2)
        stage.cam.data.lens = 36.5+3.4*t
        look_at(stage.cam, (0, -.13, .42))
        lamp.location.x = -6 + 12*ease(3, 42, f)
        look_at(lamp, (lamp.location.x, 0, 0))
        for i, (petal, x, y, speed) in enumerate(petals):
            z = 1.38 + 1.53*speed - f*.012
            petal.location = (x+.026*f*speed+.13*sin(i+.09*f), y-.028*f*speed, z)
            petal.rotation_euler = (.92*sin(.13*f+i), .24*cos(i+f*.09), i+f*.062*speed)

    stage.actors.append(crane)


def grove(stage):
    backdrop(42, 72, 34, -11.5, .64, "night")
    water = lake()
    jade = marbled("Feicui", (.006, .073, .086), (.026, .503, .362), (5, 5, .85), .26, .21)
    lip = material("Pale jade", (.15, .69, .496), coat=.5)
    hollow = material("Interior", (.004, .029, .022), rough=.62)
    leaf = lance(material("Bamboo leaves", (.025, .303, .119), coat=.32))
    stage.lights()
    area("Sky", (3, -4, 7), 522, (.95, 1, .81), 5, (1, 0, 2.8), .28)
    stage.dust(380, start=-18)
    for i in range(4):
        x = (i-1.5)*2.56
        cluster = link("Jade flutes", location=(x, 0, 0))
        height = 1.16*(i+1)+.31
        for offset in [-.726, 0, .726]:
            stalk = link("Culm", location=(offset, 0, 0), parent=cluster)
            for j in range(i+1):
                base = height - 1.16*(j+1)
                part = lathe("Internode", [(-.05,.303), (.04,.323), (.14,.304), (.63,.277),
                              (1.06,.296), (1.115,.322), (1.17,.312), (1.178,.225), (1.06,.218)],
                             jade, stalk, 48)
                part.location.z = base
                for h, r, w, mat in ((.03,.315,.022,stage.brass), (.11,.305,.009,stage.brass),
                                     (1.11,.312,.023,lip), (1.167,.302,.015,stage.brass)):
                    disc((0, 0, base+h), r, mat, w, stalk, n=48)
            lathe("Heel", [(-height,.302), (.3,.302), (.32,.299)], jade, stalk, 48)
            lathe("Bore", [(height-.13,.222), (height-.083,.222)], hollow, stalk, 48)
            disc((0, 0, height+.01), .25, stage.sunlight, .015, stalk, n=48)
            # Foil follows the cylinder instead of floating in a plane in front of it.
            for x0, z0, dx, dz, width in [
                (-.31,-.92,.47,.59,.011),(-.09,-.62,.65,.08,.034),
                (-.05,-.55,-.52,.17,.038),(.03,-.49,.53,.23,.033),
                (.09,-.41,-.36,.23,.032)]:
                points, pressure = [], []
                for k in range(12):
                    t = k/11
                    a, z = x0+dx*t, z0+dz*t+.045*sin(t*pi)
                    r = .286 + .05*abs(z+.53)
                    points.append((r*sin(a), -r*cos(a), height+z))
                    pressure.append(.18+.82*sin(t*pi))
                line("Bamboo inlay", points, stage.brass, width, stalk, radii=pressure)
        # One sprung branch on the outer culm of each trio.
        sprig = link("Sprig", location=(-.92, .09, height-.94), parent=cluster)
        sprig.scale = (.733, .9, .91)
        line("Stem", [(0,0,0),(-.20,-.04,.13),(-.35,0,.49),(-.7,0,.72),(-.93,.04,.74)],
             jade, .041, sprig, radii=[1,.84,.57,.4,.12])
        for j in range(7):
            twig = link("Leaf", leaf, (-.38-j*.067, 0, .51+.063*min(j,3)), sprig)
            twig.scale = (.52+.29*sin(j*.6), .77, .81)
            twig.rotation_euler = (.97, .89 - (j % 3)*.715, pi+.42*sin(j*3.6))
        at = 1+6*i
        stage.ripples(x, 0, at, .75)

        def emerge(f, at=at, cluster=cluster, height=height, sprig=sprig):
            t = ease(at-4, at+17, f)
            age = max(0, f-at-17)
            cluster.location.z = (t-1)*(height+.048) + .088*sin(.57*age)*exp(-.25*age)
            sprig.rotation_euler.y = .10*sin(.27*f+at) - .57*(1-t)

        stage.actors.append(emerge)

    def rise(f):
        t = ease(-1, 38, f)
        stage.cam.location = (-4.8*(1-t)-.3, -10.89-1.33*t, 1.64+3.42*t)
        look_at(stage.cam, (-3.1*(1-t)-.29, 0, .72+1.68*t))
        stage.cam.data.lens = 45 - 6*t
        water.default_value = .015*f

    stage.actors.append(rise)
