"""Editable solar, storage, and gas-supply dressing for Aster Relay 07.

Called by build_outpost.py. Coordinates use Blender Z-up and -Y as front.
All geometry is created through the supplied modeling helpers.
"""

from math import cos, pi, sin


def build_props(api):
    box = api["box"]
    cyl = api["cyl"]
    beam = api["beam"]
    tube = api["tube"]
    text = api["text"]
    group = api["group"]

    group("Props_Solar")
    tilt = 24 * pi / 180

    # Actual separated cells and a structural frame keep the silhouette useful
    # in an untextured mesh import as well as in the presentation render.
    for wing, center_x in enumerate((10.45, 13.55), 1):
        prefix = f"Solar_{wing:02d}"
        center_y, center_z = 4.05, 3.38

        def panel_point(x, y, z=0):
            return (
                center_x + x,
                center_y + y * cos(tilt) - z * sin(tilt),
                center_z + y * sin(tilt) + z * cos(tilt),
            )

        def panel_box(name, local, size, material, bevel=0.025):
            obj = box(name, panel_point(*local), size, material, bevel=bevel)
            obj.rotation_euler[0] = tilt
            return obj

        panel_box(prefix + "_Backing", (0, 0, -0.07), (2.7, 4.8, 0.14), "dark")
        for row in range(5):
            for column in range(3):
                x = (column - 1) * 0.845
                y = (row - 2) * 0.91
                panel_box(
                    f"{prefix}_Cell_{row + 1:02d}_{column + 1:02d}",
                    (x, y, 0.035),
                    (0.79, 0.855, 0.055),
                    "navy",
                    bevel=0.008,
                )
        for side in (-1, 1):
            panel_box(prefix + f"_SideRail_{side}", (side * 1.32, 0, 0.045),
                      (0.095, 4.86, 0.14), "silver")
            panel_box(prefix + f"_EndRail_{side}", (0, side * 2.38, 0.045),
                      (2.64, 0.10, 0.14), "silver")
            x = center_x + side * 0.86
            foot_y = center_y + 0.28
            box(prefix + f"_Foot_{side}", (x, foot_y, 0.115),
                (0.68, 1.55, 0.23), "dark", bevel=0.08)
            beam(prefix + f"_Post_{side}", (x, foot_y, 0.24),
                 panel_point(side * 0.86, 0.1, -0.16), 0.16, "metal")
            beam(prefix + f"_Diagonal_{side}", (x, foot_y + 0.6, 0.25),
                 panel_point(side * 0.86, -1.7, -0.16), 0.11, "silver")
        for y in (-1.4, 1.4):
            panel_box(prefix + f"_BackSpar_{y}", (0, y, -0.21),
                      (2.46, 0.13, 0.22), "metal")

    box("Solar_JunctionEnclosure", (11.98, 4.28, 0.55), (0.70, 0.72, 0.86),
        "orange", bevel=0.07)
    box("Solar_JunctionFace", (11.98, 3.906, 0.62), (0.53, 0.035, 0.52),
        "dark", bevel=0.025)
    box("Solar_StatusBar", (11.98, 3.881, 0.72), (0.27, 0.025, 0.055),
        "cyan", bevel=0.012)
    for wing, x in enumerate((10.45, 13.55), 1):
        tube(f"Solar_{wing:02d}_PowerLead",
             [(x, 4.15, 3.15), (x, 4.46, 1.75), (x + 0.24, 4.48, 0.18),
              (11.96, 4.66, 0.14), (11.98, 4.54, 0.57)], 0.045, "rubber")
    tube("Solar_MainPowerConduit",
         [(11.7, 4.22, 0.34), (11.34, 3.76, 0.14), (9.2, 3.4, 0.10),
          (7.58, 3.74, 0.10), (6.7, 3.23, 0.14)], 0.065, "rubber")

    group("Props_Crates")

    def supply_crate(name, x, y, width, depth, height, material, label):
        z = height / 2 + 0.14
        box(name + "_Body", (x, y, z), (width, depth, height), material, bevel=0.075)
        box(name + "_BottomRail", (x, y, 0.16),
            (width + 0.045, depth + 0.045, 0.16), "dark", bevel=0.035)
        box(name + "_Lid", (x, y, height + 0.16),
            (width + 0.05, depth + 0.05, 0.17), "metal", bevel=0.045)
        for side in (-1, 1):
            strap_x = x + side * width * 0.32
            box(name + f"_TopStrap_{side}", (strap_x, y, height + 0.258),
                (0.12, depth + 0.055, 0.036), "dark", bevel=0.006)
            for face in (-1, 1):
                box(name + f"_Strap_{side}_{face}",
                    (strap_x, y + face * (depth / 2 + 0.027), z),
                    (0.12, 0.035, height + 0.08), "dark", bevel=0.006)
            box(name + f"_Buckle_{side}",
                (strap_x, y - depth / 2 - 0.053, z + height * 0.20),
                (0.19, 0.055, 0.19), "silver", bevel=0.018)
        box(name + "_HandleRecess", (x, y - depth / 2 - 0.025, z + height * 0.27),
            (width * 0.28, 0.032, 0.17), "dark", bevel=0.025)
        box(name + "_Handle", (x, y - depth / 2 - 0.066, z + height * 0.28),
            (width * 0.21, 0.08, 0.055), "silver", bevel=0.016)
        box(name + "_LabelPlate", (x, y - depth / 2 - 0.025, z - height * 0.19),
            (width * 0.43, 0.033, 0.25), "ivory", bevel=0.018)
        text(name + "_Label", label, (x, y - depth / 2 - 0.046, z - height * 0.23),
             min(0.125, width * 0.071), "dark", rotation=(pi / 2, 0, 0))

    supply_crate("Case_01_RelayParts", -5.02, -5.62, 1.75, 1.08, 1.30,
                 "orange", "RELAY")
    supply_crate("Case_02_FieldSupplies", -4.60, -8.12, 1.72, 1.28, 1.04,
                 "ivory", "FIELD 07")
    supply_crate("Case_03_Toolkit", -5.12, -6.64, 1.43, 0.63, 0.57,
                 "metal", "TOOLS")

    group("Props_Tanks")
    box("GasRack_Base", (5.95, 2.02, 0.17), (1.58, 2.72, 0.34),
        "dark", bevel=0.08)
    beam("GasRack_BackPost", (6.54, 2.02, 0.33), (6.54, 2.02, 2.92),
         0.12, "metal")
    beam("GasRack_UpperBrace", (6.53, 0.80, 2.59), (6.53, 3.23, 2.59),
         0.12, "metal")
    for tank, y in enumerate((1.34, 2.70), 1):
        prefix = f"GasTank_{tank:02d}"
        cyl(prefix + "_Vessel", (5.93, y, 1.48), 0.48, 2.18, "ivory", vertices=20)
        cyl(prefix + "_LowerRim", (5.93, y, 0.45), 0.51, 0.17, "metal", vertices=20)
        cyl(prefix + "_UpperRim", (5.93, y, 2.46), 0.49, 0.16, "metal", vertices=20)
        cyl(prefix + "_SafetyBand", (5.93, y, 1.98), 0.485, 0.25, "orange", vertices=20)
        cyl(prefix + "_Shoulder", (5.93, y, 2.62), 0.32, 0.19, "silver", vertices=16)
        cyl(prefix + "_ValveNeck", (5.93, y, 2.81), 0.11, 0.22, "dark", vertices=12)
        box(prefix + "_ValveHandle", (5.93, y, 2.95), (0.42, 0.105, 0.08),
            "orange", bevel=0.025)
        tube(prefix + "_FeedLine",
             [(5.82, y, 2.84), (5.47, y, 2.86), (5.25, y, 2.57),
              (5.25, y, 0.57), (5.04, y - 0.30, 0.30)], 0.047, "rubber")
    box("GasRack_Regulator", (5.23, 1.98, 1.46), (0.28, 0.39, 0.53),
        "metal", bevel=0.045)
    box("GasRack_PressureWindow", (5.23, 1.772, 1.55), (0.19, 0.035, 0.17),
        "cyan", bevel=0.014)
