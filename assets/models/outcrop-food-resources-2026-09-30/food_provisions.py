"""Three sealed Frontier Utility expedition provisions, authored in local Z-up space."""

from math import cos, sin, pi, sqrt


def _rounded_loop(width, depth, radius, z, steps=5):
    pts = []
    for cx, cy, start in (
        (width / 2 - radius, -depth / 2 + radius, -pi / 2),
        (width / 2 - radius, depth / 2 - radius, 0),
        (-width / 2 + radius, depth / 2 - radius, pi / 2),
        (-width / 2 + radius, -depth / 2 + radius, pi),
    ):
        for j in range(steps + 1):
            a = start + (pi / 2) * j / steps
            pts.append((cx + radius * cos(a), cy + radius * sin(a), z))
    return pts


def _shell(C, name, rings, material):
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = [tuple(reversed(range(n)))]
    for k in range(len(rings) - 1):
        for j in range(n):
            nxt = (j + 1) % n
            faces.append((k * n + j, k * n + nxt,
                          (k + 1) * n + nxt, (k + 1) * n + j))
    faces.append(tuple((len(rings) - 1) * n + j for j in range(n)))
    return C.mesh(name, verts, faces, material)


def _front_polygon(C, name, shape, y, material):
    return C.mesh(name, [(x, y, z) for x, z in shape],
                  [tuple(range(len(shape)))], material)


def _tin(C):
    C.start_item('Protein_Tin')
    C.cyl('Can_Base', (0, 0, .325), .565, .61, 'steel', vertices=32)
    C.cyl('Ivory_Label_Band', (0, 0, .326), .571, .382, 'ivory', vertices=32)
    # The printed band follows the can rather than forming a flat plaque.
    angles = [(-145 + i * 110 / 16) * pi / 180 for i in range(17)]
    verts = [( .574 * cos(a), .574 * sin(a), z)
             for z in (.139, .513) for a in angles]
    C.mesh('Blue_Label_Print', verts,
           [(i, i + 1, 18 + i, 17 + i) for i in range(16)], 'blue')
    C.ring('Bottom_Rolled_Seam', (0, 0, .032), .562, .032, 'steel', segments=32)
    C.ring('Top_Rolled_Seam', (0, 0, .628), .562, .031, 'steel', segments=32)
    C.cyl('Intact_Recessed_Lid', (0, 0, .619), .538, .014, 'foil', vertices=32)
    C.ring('Lid_Score_Line', (0, 0, .627), .474, .006, 'charcoal', segments=32)
    C.ring('Lid_Inner_Emboss', (0, 0, .630), .405, .006, 'steel', segments=32)
    # An intact pull ring above the lid; the sealed opening remains unbroken.
    loop = [(.087 * cos(2 * pi * j / 20), -.075 + .15 * sin(2 * pi * j / 20), .653)
            for j in range(21)]
    C.line('Raised_Pull_Ring', loop, .022, 'steel', sides=6)
    C.box('Pull_Tab_Bridge', (0, .090, .648), (.118, .101, .020), 'steel', bevel=.009)
    C.cyl('Pull_Tab_Rivet', (0, .108, .661), .027, .022, 'steel', vertices=12)
    # Bold fish pictogram and minimal expedition label on the front of the can.
    fish = [(-.145, .299), (-.081, .237), (.076, .239), (.142, .296),
            (.074, .353), (-.080, .355)]
    _front_polygon(C, 'Fish_Protein_Mark', fish, -.578, 'ivory')
    _front_polygon(C, 'Fish_Tail_Mark', [(-.136, .296), (-.228, .351),
                                       (-.228, .241)], -.563, 'ivory')
    C.cyl('Fish_Eye', (.084, -.581, .302), .012, .003, 'blue',
          vertices=8, rot=(pi / 2, 0, 0))
    C.text('PROTEIN', (0, -.581, .441), .083, 'ivory', rot=(pi / 2, 0, 0))
    C.text('01', (.348, -.459, .307), .090, 'ink', rot=(pi / 2, 0, .32))
    C.box('Rear_Label_Seal', (0, .573, .326), (.071, .009, .354), 'sand', bevel=.003)
    for x, width in ((-.155, .010), (-.131, .017), (-.098, .010),
                     (-.073, .019), (-.038, .009), (-.016, .012),
                     (.013, .018), (.049, .009), (.073, .016),
                     (.107, .010), (.132, .015)):
        y = sqrt(.576 ** 2 - x ** 2)
        C.box('Rear_Inventory_Bar', (x, y, .329), (width, .005, .139), 'ink', bevel=0)


def _tube(C):
    C.start_item('Nutrient_Paste_Tube')
    # Broad, compressed crimp end tapers into a capped circular neck.
    sections = [(.065, .355, .045), (.145, .377, .090),
                (.340, .355, .129), (.720, .294, .130),
                (1.080, .227, .109), (1.265, .182, .081),
                (1.335, .164, .072)]
    rings = [[(a * cos(2 * pi * j / 16), b * sin(2 * pi * j / 16), z)
              for j in range(16)] for z, a, b in sections]
    _shell(C, 'Soft_Tapered_Tube', rings, 'ivory')
    C.box('Folded_Base_Crimp', (0, 0, .050), (.781, .084, .100), 'sand', bevel=.016)
    C.box('Crimp_Sealed_Fold', (0, -.050, .085), (.741, .018, .046), 'ivory', bevel=.006)
    for x in (-.310, -.232, -.155, -.077, 0, .077, .155, .232, .310):
        C.box('Crimp_Press_Ridge', (x, -.061, .067), (.015, .010, .066), 'steel', bevel=.002)

    def profile(z):
        for i in range(len(sections) - 1):
            z0, a0, b0 = sections[i]
            z1, a1, b1 = sections[i + 1]
            if z0 <= z <= z1:
                t = (z - z0) / (z1 - z0)
                return a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
        return sections[-1][1:]

    # Cyan print conforms to the soft oval body, including its taper.
    verts = []
    for z in (.262, .340, .720, .980):
        a, b = profile(z)
        for j in range(9):
            t = -3 * pi / 4 + j * pi / 16
            verts.append(((a + .003) * cos(t), (b + .003) * sin(t), z))
    C.mesh('Cyan_Nutrition_Print', verts,
           [(k * 9 + j, k * 9 + j + 1, (k + 1) * 9 + j + 1, (k + 1) * 9 + j)
            for k in range(3) for j in range(8)], 'cyan')
    C.line('Left_Fold_Seam', [(-a, 0, z) for z, a, b in sections], .008, 'sand')
    C.line('Right_Fold_Seam', [(a, 0, z) for z, a, b in sections], .008, 'sand')
    C.cyl('Sealed_Neck_Collar', (0, 0, 1.342), .158, .086, 'steel', vertices=24)
    C.ring('Collar_Thread_Lower', (0, 0, 1.329), .157, .013, 'steel')
    C.ring('Collar_Thread_Upper', (0, 0, 1.366), .158, .010, 'steel')
    C.cyl('Closed_Dust_Cap', (0, 0, 1.481), .177, .219, 'charcoal', vertices=24)
    C.cyl('Cap_End_Disc', (0, 0, 1.593), .171, .011, 'sage', vertices=24)
    C.ring('Cap_Seal_Band', (0, 0, 1.395), .178, .012, 'sand')
    for j in range(16):
        a = j * 2 * pi / 16
        C.line('Cap_Grip_Rib', [(.178 * cos(a), .178 * sin(a), 1.420),
                              (.178 * cos(a), .178 * sin(a), 1.561)],
               .006, 'steel', sides=4)
    drop = [(-.063, .641), (-.079, .689), (-.054, .752), (0, .831),
            (.054, .752), (.079, .689), (.063, .641), (0, .620)]
    _front_polygon(C, 'Nutrient_Drop_Mark', list(reversed(drop)), -.138, 'ivory')
    C.text('PASTE', (0, -.139, .497), .095, 'ink', rot=(pi / 2, 0, 0))
    C.text('02', (0, -.135, .360), .090, 'ink', rot=(pi / 2, 0, 0))
    C.box('Back_Batch_Print', (0, .133, .715), (.210, .008, .086), 'sage', bevel=.009)


def _tray(C):
    C.start_item('Expedition_Meal_Tray')
    _shell(C, 'Tapered_Rounded_Tray', [
        _rounded_loop(1.355, 1.030, .159, 0),
        _rounded_loop(1.426, 1.104, .171, .064),
        _rounded_loop(1.568, 1.240, .187, .270),
        _rounded_loop(1.592, 1.264, .195, .296),
    ], 'sage')
    # Broad flange and a continuous foil film retain all enclosed food.
    _shell(C, 'Continuous_Lid_Flange', [
        _rounded_loop(1.628, 1.296, .199, .287),
        _rounded_loop(1.628, 1.296, .199, .320),
    ], 'ivory')
    _shell(C, 'Intact_Sealed_Foil', [
        _rounded_loop(1.556, 1.224, .168, .319),
        _rounded_loop(1.556, 1.224, .168, .329),
    ], 'foil')
    rim = _rounded_loop(1.592, 1.260, .186, .325)
    C.line('Continuous_Seal_Edge', rim + [rim[0]], .012, 'steel')
    # Shallow embossed compartment outlines read as a divided meal tray.
    for name, w, d, r, ox, oy in (
        ('Large_Compartment_Emboss', .815, 1.048, .105, -.280, 0),
        ('Upper_Small_Compartment_Emboss', .475, .474, .076, .409, .281),
        ('Lower_Small_Compartment_Emboss', .475, .474, .076, .409, -.281),
    ):
        pts = [(x + ox, y + oy, z) for x, y, z in _rounded_loop(w, d, r, .337)]
        C.line(name, pts + [pts[0]], .012, 'steel')
    _shell(C, 'Sage_Meal_Label', [
        [(x - .280, y, z) for x, y, z in _rounded_loop(.650, .631, .041, .338)],
        [(x - .280, y, z) for x, y, z in _rounded_loop(.650, .631, .041, .341)],
    ], 'sage')
    C.text('MEAL', (-.280, -.220, .345), .120, 'ivory')
    # Simple plate and utensil pictogram printed on the sealed lid.
    C.ring('Meal_Plate_Mark', (-.277, .100, .347), .115, .009, 'ivory', segments=20)
    C.ring('Meal_Plate_Inner_Mark', (-.277, .100, .347), .084, .004, 'ivory', segments=20)
    C.line('Fork_Handle_Mark', [(-.459, -.030, .347), (-.459, .157, .347)], .010, 'ivory')
    C.line('Fork_Crossbar_Mark', [(-.493, .134, .347), (-.425, .134, .347)], .009, 'ivory')
    for x in (-.493, -.459, -.425):
        C.line('Fork_Tine_Mark', [(x, .132, .347), (x, .202, .347)], .007, 'ivory')
    C.line('Knife_Mark', [(-.096, -.034, .347), (-.096, .203, .347)], .009, 'ivory')
    C.text('03', (.409, -.295, .345), .125, 'sage')
    for y in (.181, .225, .269, .313):
        C.box('Small_Tray_Label_Bar', (.409, y, .341), (.213, .012, .005), 'sand', bevel=.001)
    # Peel corner stays bonded to the flange and has no exposed opening.
    verts = [(.633, -.576, .330), (.771, -.607, .330),
             (.908, -.651, .351), (.944, -.710, .375),
             (.866, -.757, .374), (.729, -.708, .346)]
    C.mesh('Bonded_Peel_Tab', verts, [tuple(reversed(range(6)))], 'foil')
    C.line('Peel_Tab_Grip', [(.833, -.683, .368), (.881, -.707, .377)], .009, 'sand')
    C.box('Front_Batch_Band', (0, -.580, .176), (.581, .022, .114), 'ivory', bevel=.017)
    C.text('EXPEDITION', (0, -.595, .172), .066, 'ink', rot=(pi / 2, 0, 0))


def build(C):
    _tin(C)
    _tube(C)
    _tray(C)
