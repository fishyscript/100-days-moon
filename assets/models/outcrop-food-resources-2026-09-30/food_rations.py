"""Three sealed expedition food packages; geometry stays in item-local space."""

from math import pi


def _loft(C, name, rings, material):
    count = len(rings[0])
    verts = [point for ring in rings for point in ring]
    faces = [tuple(reversed(range(count)))]
    for row in range(len(rings) - 1):
        a = row * count
        b = (row + 1) * count
        for index in range(count):
            nxt = (index + 1) % count
            faces.append((a + index, a + nxt, b + nxt, b + index))
    faces.append(tuple(range((len(rings) - 1) * count, len(rings) * count)))
    return C.mesh(name, verts, faces, material)


def _bar_ring(x, half_width, low, high, bevel):
    return [
        (x, -half_width + bevel, low),
        (x, half_width - bevel, low),
        (x, half_width, low + bevel),
        (x, half_width, high - bevel),
        (x, half_width - bevel, high),
        (x, -half_width + bevel, high),
        (x, -half_width, high - bevel),
        (x, -half_width, low + bevel),
    ]


def _pouch_ring(z, left, right, front, back, bevel):
    return [
        (left + bevel, front, z),
        (right - bevel, front, z),
        (right, front + bevel, z),
        (right, back - bevel, z),
        (right - bevel, back, z),
        (left + bevel, back, z),
        (left, back - bevel, z),
        (left, front + bevel, z),
    ]


def _panel(C, name, points, material, thickness=0.006):
    """Closed thin printed/folded panel, with thickness behind its front face."""
    count = len(points)
    verts = list(points) + [(x, y + thickness, z) for x, y, z in points]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    return C.mesh(name, verts, faces, material)


def _grain(C, x, y, z):
    C.line("Grain_stem", [(x - 0.18, y, z), (x + 0.18, y, z)], 0.010, "brown")
    for index, offset in enumerate((-0.11, 0.0, 0.11)):
        for side in (-1, 1):
            C.box(
                "Grain_kernel_%s_%s" % (index, side),
                (x + offset, y + side * 0.047, z + 0.001),
                (0.115, 0.045, 0.014),
                "brown",
                bevel=0.018,
                rot=(0, 0, side * 0.48),
            )


def _ration(C):
    C.start_item("Ration_Bar")
    # Thin heat seals broaden out after the soft wrapper's sloping shoulders.
    sections = [
        (-1.10, 0.30, 0.213, 0.277, 0.020),
        (-0.91, 0.31, 0.204, 0.289, 0.024),
        (-0.78, 0.33, 0.085, 0.441, 0.064),
        (-0.61, 0.345, 0.044, 0.480, 0.074),
        (0.61, 0.342, 0.044, 0.480, 0.073),
        (0.79, 0.327, 0.091, 0.431, 0.064),
        (0.91, 0.31, 0.204, 0.289, 0.024),
        (1.10, 0.30, 0.213, 0.277, 0.020),
    ]
    _loft(C, "Soft_wrapper", [_bar_ring(*section) for section in sections], "ivory")
    _loft(
        C,
        "Orange_wrapper_band",
        [_bar_ring(x, 0.348, 0.040, 0.484, 0.074) for x in (0.22, 0.59)],
        "orange",
    )
    for end in (-1, 1):
        for index in range(7):
            x = end * (0.925 + index * 0.025)
            C.line("Crimp_%s_%s" % (end, index), [(x, -0.265, 0.284), (x, 0.265, 0.284)], 0.006, "sand")
        C.line("End_seal_%s" % end, [(end * 1.087, -0.278, 0.269), (end * 1.087, 0.278, 0.269)], 0.007, "foil")
    # A longitudinal folded seam remains visible on the reverse underside.
    C.box("Reverse_overlap_seam", (0, 0.065, 0.049), (1.29, 0.070, 0.020), "sand", bevel=0.007)
    C.text("RATION", (-0.65, -0.06, 0.488), 0.125, "ink")
    _grain(C, -0.33, 0.17, 0.493)
    for index in range(3):
        C.box("Band_inventory_mark_%s" % index, (0.405, -0.10 + index * 0.074, 0.493), (0.19, 0.020, 0.010), "ivory", bevel=0.002)
    C.line("Wrapper_crease_left", [(-0.77, -0.24, 0.442), (-0.65, -0.265, 0.466), (-0.56, -0.235, 0.484)], 0.005, "sand")
    C.line("Wrapper_crease_right", [(0.63, 0.239, 0.477), (0.72, 0.22, 0.461), (0.80, 0.17, 0.429)], 0.005, "sand")
    C.box("Wrapper_scuff", (-0.53, -0.346, 0.235), (0.15, 0.008, 0.013), "sand", bevel=0.003, rot=(0, -0.13, 0))


def _fruit(C):
    C.start_item("Dried_Fruit_Pouch")
    sections = [
        (0.018, -0.50, 0.55, -0.16, 0.16, 0.06),
        (0.14, -0.61, 0.65, -0.25, 0.23, 0.09),
        (0.31, -0.62, 0.65, -0.26, 0.25, 0.09),
        (0.78, -0.60, 0.63, -0.26, 0.24, 0.09),
        (1.14, -0.54, 0.58, -0.125, 0.11, 0.055),
        (1.27, -0.57, 0.60, -0.043, 0.043, 0.025),
        (1.40, -0.56, 0.59, -0.041, 0.041, 0.023),
    ]
    _loft(C, "Gusseted_sage_pouch", [_pouch_ring(*section) for section in sections], "sage")
    # Angular side gussets turn inward toward the crown and spread at the foot.
    _panel(C, "Left_gusset_fold", [(-0.531, -0.259, 0.26), (-0.535, -0.258, 0.68), (-0.463, -0.149, 1.11), (-0.467, -0.207, 0.48)], "sand")
    _panel(C, "Fruit_label_field", [(-0.405, -0.267, 0.38), (0.403, -0.267, 0.38), (0.414, -0.240, 0.85), (-0.39, -0.240, 0.85)], "ivory")
    _panel(C, "Orange_label_footer", [(-0.405, -0.274, 0.38), (0.403, -0.274, 0.38), (0.406, -0.267, 0.50), (-0.401, -0.267, 0.50)], "orange")
    # Two flat fruit silhouettes and a leaf supply a readable pictogram.
    C.cyl("Apricot_left", (-0.135, -0.270, 0.661), 0.104, 0.013, "orange", vertices=10, rot=(pi / 2, 0, 0))
    C.cyl("Apricot_right", (0.07, -0.270, 0.666), 0.105, 0.014, "brown", vertices=10, rot=(pi / 2, 0, 0))
    C.line("Fruit_stems", [(-0.135, -0.279, 0.74), (-0.05, -0.279, 0.793), (0.07, -0.279, 0.747)], 0.009, "ink")
    _panel(C, "Fruit_leaf", [(-0.048, -0.282, 0.791), (0.053, -0.282, 0.81), (0.014, -0.282, 0.748)], "sage")
    C.text("FRUIT", (-0.195, -0.282, 0.411), 0.100, "ink", rot=(pi / 2, 0, 0))
    C.box("Heat_sealed_crown", (0.014, 0, 1.344), (1.16, 0.096, 0.115), "ivory", bevel=0.013)
    for index in range(5):
        C.box("Crown_rib_%s" % index, (0.013, -0.052, 1.302 + index * 0.018), (1.11, 0.012, 0.005), "sand", bevel=0.002)
    C.line("Shoulder_crease", [(0.468, -0.235, 0.83), (0.40, -0.181, 0.97), (0.49, -0.120, 1.14)], 0.006, "sand")
    C.line("Base_gusset_crease", [(-0.41, -0.239, 0.12), (0.05, -0.263, 0.20), (0.48, -0.237, 0.12)], 0.007, "sand")
    C.box("Reverse_label", (0.01, 0.251, 0.59), (0.49, 0.012, 0.34), "ivory", bevel=0.018)
    for index in range(3):
        C.box("Reverse_print_%s" % index, (-0.035, 0.260, 0.51 + index * 0.076), (0.30 - index * 0.04, 0.008, 0.014), "sage", bevel=0.003)


def _crackers(C):
    C.start_item("Cracker_Pack")
    sections = [
        (0.018, -0.57, 0.57, -0.24, 0.24, 0.045),
        (0.12, -0.66, 0.65, -0.31, 0.30, 0.067),
        (0.55, -0.65, 0.64, -0.31, 0.30, 0.067),
        (0.67, -0.63, 0.62, -0.285, 0.275, 0.058),
        (0.80, -0.48, 0.47, -0.15, 0.15, 0.045),
    ]
    _loft(C, "Folded_cracker_wrapper", [_pouch_ring(*section) for section in sections], "cream")
    _panel(C, "Front_envelope_flap", [(-0.57, -0.294, 0.664), (0.56, -0.294, 0.664), (0.02, -0.321, 0.41)], "ivory")
    C.line("Flap_fold_edge", [(-0.57, -0.301, 0.66), (0.02, -0.329, 0.41), (0.56, -0.301, 0.66)], 0.006, "sand")
    # A continuous mustard paper belt folds over the sloped top and rear.
    _panel(C, "Mustard_front_belt", [(0.30, -0.32, 0.12), (0.48, -0.32, 0.12), (0.48, -0.316, 0.56), (0.30, -0.316, 0.56)], "yellow")
    _panel(C, "Mustard_shoulder_belt", [(0.30, -0.317, 0.55), (0.48, -0.317, 0.55), (0.47, -0.151, 0.804), (0.30, -0.151, 0.804)], "yellow")
    C.box("Mustard_top_belt", (0.385, 0, 0.804), (0.172, 0.30, 0.009), "yellow", bevel=0.002)
    _panel(C, "Mustard_reverse_belt", [(0.30, 0.301, 0.12), (0.48, 0.301, 0.12), (0.48, 0.301, 0.55), (0.47, 0.151, 0.801), (0.30, 0.151, 0.801)], "yellow", thickness=0.008)
    C.box("Top_folded_seal", (-0.02, 0.005, 0.813), (0.91, 0.065, 0.029), "sand", bevel=0.009)
    C.line("Left_side_fold", [(-0.657, -0.20, 0.16), (-0.652, 0.012, 0.33), (-0.637, -0.18, 0.62)], 0.007, "sand")
    C.line("Right_side_fold", [(0.645, 0.19, 0.16), (0.647, 0.018, 0.33), (0.626, 0.16, 0.63)], 0.007, "sand")
    # The biscuit is printed on sealed packaging; dark dots are ink, not holes.
    C.box("Printed_biscuit", (-0.225, -0.329, 0.338), (0.39, 0.014, 0.325), "sand", bevel=0.037, rot=(0, 0.11, 0))
    for row in range(2):
        for column in range(3):
            C.cyl("Biscuit_dot_%s_%s" % (row, column), (-0.335 + column * 0.11, -0.341, 0.281 + row * 0.108), 0.012, 0.005, "brown", vertices=8, rot=(pi / 2, 0, 0))
    C.text("CRACKERS", (-0.18, -0.323, 0.53), 0.075, "ink", rot=(pi / 2, 0, 0))
    C.box("Belt_registration_mark", (0.39, -0.330, 0.287), (0.088, 0.009, 0.020), "ink", bevel=0.002)
    C.box("Reverse_batch_patch", (-0.21, 0.311, 0.355), (0.33, 0.012, 0.23), "ivory", bevel=0.014)
    for index in range(2):
        C.box("Reverse_batch_line_%s" % index, (-0.23, 0.320, 0.325 + index * 0.068), (0.21, 0.008, 0.012), "sage", bevel=0.002)


def build(C):
    _ration(C)
    _fruit(C)
    _crackers(C)
