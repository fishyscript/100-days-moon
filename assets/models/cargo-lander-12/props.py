"""Editable freight, folded cabin equipment, and restrained crash debris.

Blender Z-up; the cabin floor is Z=1.3 and the exterior ground is Z=-0.1.
Keeps the rear ramp and the central side-hatch approach unobstructed.
"""

from math import cos, pi, sin


def build_props(api):
    box, cyl = api["box"], api["cyl"]
    beam, tube = api["beam"], api["tube"]
    text, group = api["text"], api["group"]
    ground = -0.1

    group("Cargo_Freight")

    def freight_case(name, x, y, width, depth, height, material, label, tip=0,
                     battery=False):
        parts = []

        def part(suffix, local, size, mat, bevel=0.035):
            obj = box(name + "_" + suffix, (0, 0, 0), size, mat, bevel=bevel)
            parts.append((obj, local, size))
            return obj

        part("Body", (0, 0, height / 2 + 0.10), (width, depth, height), material, 0.065)
        part("SealedLid", (0, 0, height + 0.14),
             (width + 0.04, depth + 0.04, 0.19), "metal", 0.045)
        for side in (-1, 1):
            part(f"Skid_{side}", (0, side * depth * 0.32, 0.075),
                 (width * 0.91, 0.18, 0.15), "dark")
            for end in (-1, 1):
                part(f"CornerGuard_{side}_{end}",
                     (side * (width / 2 - 0.035), end * (depth / 2 - 0.025), height / 2 + 0.10),
                     (0.14, 0.14, height + 0.06), "dark", 0.025)
            for rib in (-1, 0, 1):
                part(f"WallRib_{side}_{rib}",
                     (rib * width * 0.33, side * (depth / 2 + 0.04), height / 2 + 0.10),
                     (0.10, 0.09, height * 0.78), "silver", 0.016)
        part("HandlePocket", (0, -depth / 2 - 0.09, height * 0.72),
             (width * 0.31, 0.05, 0.22), "dark", 0.025)
        part("RecessedHandle", (0, -depth / 2 - 0.13, height * 0.74),
             (width * 0.23, 0.08, 0.07), "silver", 0.017)
        part("InventoryPlate", (0, -depth / 2 - 0.098, height * 0.37),
             (width * 0.54, 0.035, 0.28), "ivory", 0.014)
        if battery:
            part("ChargePanel", (0, 0, height + 0.246),
                 (width * 0.57, depth * 0.45, 0.035), "dark", 0.016)
            for index in range(3):
                part(f"ChargeSegment_{index}", ((index - 1) * 0.22, 0, height + 0.27),
                     (0.13, depth * 0.27, 0.025), "cyan", 0.008)

        angle = tip * pi / 180
        ca, sa = cos(angle), sin(angle)
        # Ground the tilted case using its complete box envelope, including
        # corner guards and skids, so its lower edge really meets the surface.
        lowest_z = min(
            -sa * (local[0] + sx * size[0] / 2)
            + ca * (local[2] + sz * size[2] / 2)
            for _, local, size in parts for sx in (-1, 1) for sz in (-1, 1)
        )
        base = ground - lowest_z
        for obj, (lx, ly, lz), _ in parts:
            obj.location = (x + ca * lx + sa * lz, y + ly, base - sa * lx + ca * lz)
            obj.rotation_euler[1] = angle
        if tip == 0:
            text(name + "_InventoryText", label,
                 (x - width * 0.23, y - depth / 2 - 0.119, base + height * 0.34),
                 0.12, "dark", rotation=(pi / 2, 0, 0))

    freight_case("Freight_01_Medical", -5.70, -8.45, 2.25, 1.55, 1.55,
                 "ivory", "MED / 12")
    freight_case("Freight_02_Industrial", -4.17, -10.07, 2.05, 1.48, 1.10,
                 "orange", "PARTS")
    freight_case("Freight_03_Power", -6.04, -10.16, 1.64, 1.32, 0.79,
                 "navy", "PWR 03", battery=True)
    freight_case("Freight_04_Tipped", 7.50, -7.0, 1.85, 1.48, 1.42,
                 "rust", "", tip=58)

    group("Interior_LifeSupport")
    for index, x in enumerate((2.65, 4.30), 1):
        name = f"FoldedSeat_{index:02d}"
        box(name + "_WallFrame", (x, 2.90, 2.39), (1.30, 0.19, 1.53), "metal", 0.06)
        box(name + "_BackCushion", (x, 2.755, 2.60), (1.10, 0.16, 1.05), "navy", 0.075)
        box(name + "_FoldedSeatPan", (x, 2.575, 2.04), (1.11, 0.21, 0.73), "dark", 0.055)
        beam(name + "_HingeBar", (x - 0.55, 2.54, 1.65), (x + 0.55, 2.54, 1.65),
             0.10, "silver")
        for side in (-1, 1):
            box(name + f"_Harness_{side}", (x + side * 0.31, 2.657, 2.66),
                (0.085, 0.025, 0.87), "rubber", 0.006)
        box(name + "_Latch", (x, 2.448, 2.02), (0.24, 0.05, 0.19), "orange", 0.025)
        box(name + "_HarnessBuckle", (x, 2.645, 2.34), (0.22, 0.055, 0.16),
            "silver", 0.022)

    box("FirstAidLocker_Cabinet", (3.57, 2.91, 4.02), (1.18, 0.60, 1.44),
        "ivory", 0.085)
    box("FirstAidLocker_Door", (3.57, 2.59, 4.02), (1.04, 0.055, 1.27),
        "orange", 0.035)
    box("FirstAidLocker_CrossVertical", (3.57, 2.55, 4.15), (0.16, 0.025, 0.60),
        "ivory", 0.007)
    box("FirstAidLocker_CrossHorizontal", (3.57, 2.548, 4.15), (0.55, 0.03, 0.17),
        "ivory", 0.007)
    box("FirstAidLocker_Latch", (3.98, 2.532, 3.93), (0.085, 0.06, 0.28),
        "dark", 0.014)
    text("FirstAidLocker_Label", "FIRST AID", (3.16, 2.551, 3.56), 0.125,
         "ivory", rotation=(pi / 2, 0, 0))

    box("LowStorage_Base", (-4.50, 2.64, 1.80), (2.90, 0.62, 1.0), "dark", 0.055)
    box("LowStorage_Top", (-4.50, 2.64, 2.32), (2.96, 0.70, 0.10), "metal", 0.032)
    for index in range(3):
        x = -5.46 + index * 0.96
        box(f"LowStorage_Door_{index:02d}", (x, 2.31, 1.86), (0.86, 0.048, 0.77),
            "ivory", 0.025)
        box(f"LowStorage_Handle_{index:02d}", (x, 2.25, 2.07), (0.36, 0.075, 0.08),
            "dark", 0.015)
        box(f"LowStorage_Identification_{index:02d}", (x, 2.278, 1.66),
            (0.24, 0.02, 0.085), "orange", 0.005)

    group("Debris_Salvage")

    def torn_panel(name, x, y, width, depth, yaw, material):
        angle = yaw * pi / 180

        def fragment(suffix, lx, ly, z, sx, sy, sz, mat, tip=0):
            obj = box(name + "_" + suffix,
                      (x + lx * cos(angle) - ly * sin(angle),
                       y + lx * sin(angle) + ly * cos(angle), z),
                      (sx, sy, sz), mat, bevel=0.012)
            obj.rotation_euler = (tip, 0, angle)
            return obj

        fragment("MainSheet", 0, 0, ground + 0.075, width * 0.82, depth, 0.12, material)
        for index, length in enumerate((0.37, 0.60, 0.29)):
            fragment(f"TornLip_{index}", width * 0.40 + length / 2 - 0.04,
                     (index - 1) * depth * 0.31, ground + 0.078,
                     length, depth * 0.24, 0.10, material)
        fragment("ExposedBackRib", -width * 0.20, 0, ground + 0.18,
                 0.12, depth * 0.92, 0.16, "dark")
        fragment("FadedStripe", 0, -depth * 0.21, ground + 0.142,
                 width * 0.71, 0.13, 0.018, "orange")

    torn_panel("Debris_01_SkinPanel", 7.90, 8.12, 2.5, 1.34, -14, "ivory")
    torn_panel("Debris_02_ServicePanel", 12.62, 9.95, 2.18, 1.10, 21, "metal")
    cyl("Debris_03_LandingFoot", (10.30, 8.14, ground + 0.17), 0.84, 0.34,
        "dark", vertices=8)
    cyl("Debris_03_FootCollar", (10.30, 8.14, ground + 0.42), 0.34, 0.21,
        "orange", vertices=12)
    beam("Debris_03_BrokenStrut", (10.30, 8.14, ground + 0.46), (11.05, 8.44, 1.49),
         0.24, "silver")
    box("Debris_03_FracturedHousing", (11.05, 8.44, 1.45), (0.35, 0.33, 0.38),
        "rust", bevel=0.035)
    box("Debris_04_ElectricalHousing", (14.09, 7.92, ground + 0.35),
        (1.07, 1.25, 0.70), "metal", bevel=0.045)
    box("Debris_04_OpenFace", (14.09, 7.27, ground + 0.40),
        (0.86, 0.055, 0.46), "dark", bevel=0.02)
    for index in range(3):
        box(f"Debris_04_ExposedContact_{index}", (13.86 + index * 0.23, 7.224, ground + 0.42),
            (0.10, 0.055, 0.25), "silver", bevel=0.008)
    tube("Debris_05_SeveredCable",
         [(6.76, 10.35, -0.04), (7.07, 10.68, -0.04), (7.79, 10.69, -0.04),
          (8.24, 10.41, -0.04), (8.29, 9.93, -0.04), (7.93, 9.79, -0.04)],
         0.055, "rubber")
    box("Debris_05_CableCoupler", (6.74, 10.34, 0.015), (0.23, 0.23, 0.21),
        "orange", bevel=0.032)
