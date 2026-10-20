"""Deterministic Aegis Spire reconstruction. Blender 4.4; headless only."""
MODEL_SCALE = 1.0  # One authored unit = one stud; rest height 18.08.

import sys
sys.dont_write_bytecode = True
import json
import math
import hashlib
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import gen_kit as k
from kit_mk5 import IDENT, basis, point, panel, principled, apply_normals_triangles, local_to_world, compare_notes, map_components

REF = HERE.parents[2] / "concepts/shield-generator-2026-10-19/mk5"
QUICK = "--quick" in sys.argv
LOW_MEMORY = "--low-memory" in sys.argv
COMPARE_ONLY = "--compare-only" in sys.argv
GEOMETRY_ONLY = "--geometry-only" in sys.argv
RES = 640 if QUICK else 1000
SAMPLES = 16 if QUICK else (128 if LOW_MEMORY else 48)
EVIDENCE = HERE / "iteration" if QUICK else HERE
EVIDENCE.mkdir(exist_ok=True)
VIEWS = ("front", "back", "left", "right", "top", "three-quarter")
HEIGHT = 18.08
CRYSTAL_BOTTOM = 13.08
CRYSTAL_MIDDLE = (CRYSTAL_BOTTOM + HEIGHT) / 2
TIP_SURFACE = 12.78
CRYSTAL_GAP = CRYSTAL_BOTTOM - TIP_SURFACE
FOOTPRINT_FACTOR = 1.0
BODY_FOOTPRINT_FACTOR = 1.0
BASE_DEPTH_FACTOR = 1.0
SPIRE_YAW = 20
TOWER_TOP = 12.15

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Right +X; front -Y; up +Z. One Blender unit = one stud."
scene["MODEL_SCALE"] = MODEL_SCALE
asset = k.make_collection("MK5")
preview = k.make_collection("MK5_Preview")
palette = json.loads((HERE.parent / "palette.json").read_text(encoding="utf8"))
materials = {}
for name, row in palette["materials"].items():
    materials[name] = k.material(name, row["srgb_hex"], row["RobloxMaterial"],
                                 .12 if row["RobloxMaterial"] == "Neon" else 0)
    if name == "Cyan":
        principled(materials[name]).inputs["Coat Weight"].default_value = .10
        principled(materials[name]).inputs["Coat Roughness"].default_value = .30
        principled(materials[name]).inputs["Roughness"].default_value = .45

meshes, motions, groups = {}, {}, {}


def part(name, color):
    name = "GEN_" + name
    meshes[name] = k.Mesh(name, materials[color], asset)
    return meshes[name]


def moving(name, color, pivot, axes, motion, group=None):
    m = part(name, color)
    motions[m.name] = (pivot, axes, motion)
    if group:
        groups[m.name] = group
    return m


def rect(w, h, c=.06):
    return k.chamfer_outline(-w/2, w/2, -h/2, h/2, c)


def radial(angle, r, z):
    a = math.radians(angle)
    return Vector((math.sin(a)*r, -math.cos(a)*r, z))


def square_loft(mesh, x, y, layers):
    mesh.loft([[(x+u, y+v, z) for u, v in k.chamfer_outline(-w, w, -d, d, c)]
               for z, w, d, c in layers])


plinth = part("Plinth_Charcoal", "Charcoal")
plinth.chamfered_prism([(0, 9.05, -9.05, 9.05, 3.0),
                        (.82, 9.05, -9.05, 9.05, 3.0),
                        (.94, 8.99, -8.99, 8.99, 2.94),
                        (1.00, 8.90, -8.90, 8.90, 2.90)])
plinth.chamfered_prism([(1.00, 8.50, -8.50, 8.50, 2.65),
                        (1.48, 8.50, -8.50, 8.50, 2.65),
                        (1.57, 8.43, -8.43, 8.43, 2.60)])
feet = part("Feet_Charcoal", "Charcoal")
footbolts = part("FootBolts_Yellow", "Yellow")
seats = part("FastenerSeats_Charcoal", "Charcoal")
for x,y in ((-8.70,-3.5),(-3.8,-8.70),(8.70,-7.8),(8.70,5.6)):
    square_loft(feet, x, y, [(0, 1.0, 1.0, .27), (.68, .87, .87, .24),
                             (.83, .72, .72, .20)])
    # Radial mounting tongue lands inside the clipped slab for every foot.
    direction=Vector((x,y,0)).normalized()
    tangent=Vector((-direction.y,direction.x,0))
    center=Vector((x,y,.34))-direction*.70
    feet.box(center,(1.20,2.40,.68),.08,
             basis=(tangent,direction,Vector((0,0,1))),segments=1)
    seats.cylinder((x, y, .85), .30, .09, sides=12)
    footbolts.cylinder((x, y, 1.00), .265, .24, sides=6, bevel=.025)

# Full-depth corner seats bridge the clipped slab beneath each pylon.
for px, py in ((-7.55,-7.55),(7.55,-7.55),(7.55,7.55),(-7.55,7.55)):
    square_loft(plinth, px, py, [(0,1.45,1.45,.44),(.45,1.45,1.45,.44),
                                (.55,1.35,1.35,.40),(.94,1.30,1.30,.38),
                                (1.01,1.26,1.26,.37)])

body = part("Body_Sage", "Sage")
body_frame = part("HousingSeams_Charcoal", "Charcoal")
shoulder_plates = part("SteppedShoulderArmor_Sage", "Sage")
stripe = part("Stripe_Orange", "Orange")


def housing_loop(w, c, z):
    return [Vector((x, y, z if isinstance(z, (int, float)) else z[i]))
            for i, (x, y) in enumerate(k.chamfer_outline(-w, w, -w, w, c))]


def armor_strip(mesh, bottom, top, subdivisions=1, gap=.055, depth=.19):
    """Separate closed plates, with real recessed seams and exposed top edges."""
    for i in range(8):
        j = (i + 1) % 8
        count = subdivisions if i % 2 == 0 else 1
        for segment in range(count):
            length = (bottom[j] - bottom[i]).length
            t0 = segment / count + gap / (2 * length)
            t1 = (segment + 1) / count - gap / (2 * length)
            a, b = bottom[i].lerp(bottom[j], t0), bottom[i].lerp(bottom[j], t1)
            d, c = top[i].lerp(top[j], t0), top[i].lerp(top[j], t1)
            normal = (b-a).cross(d-a).normalized()
            mesh.loft([[a-normal*depth, b-normal*depth, c-normal*depth, d-normal*depth],
                       [a, b, c, d]])


# Almost vertical lower belt, then two independent inward steps. The front
# shoulder is deliberately low so the short sand plates remain fully exposed.
skirt_bottom = housing_loop(6.72, 2.22, 1.57)
skirt_top = housing_loop(6.47, 2.18, 4.22)
armor_strip(body, skirt_bottom, skirt_top, subdivisions=3)
step_bottom = housing_loop(6.43, 2.18, 4.27)
step_top = housing_loop(5.94, 1.98, 4.67)
armor_strip(shoulder_plates, step_bottom, step_top, subdivisions=3)
roof_bottom = housing_loop(5.90, 1.96, 4.72)
roof_top = housing_loop(4.96, 1.90, [4.79, 4.79, 6.12, 6.12, 4.79, 4.79, 6.12, 6.12])
armor_strip(shoulder_plates, roof_bottom, roof_top, subdivisions=3)
body.bevel_edges(.045, 1)
shoulder_plates.bevel_edges(.045, 1)
# Backing sits under the seams, not coplanar with the green plate surfaces.
body_frame.loft([housing_loop(6.51, 2.22, 1.57), housing_loop(6.26, 2.18, 4.20)])
armor_strip(stripe, housing_loop(6.677, 2.22, 2.12),
            housing_loop(6.627, 2.21, 2.65), subdivisions=3, gap=.055, depth=.025)
# A recessed deck closes the housing behind the independently stepped skins.
body.chamfered_prism([(4.35, 5.86, -5.86, 5.86, 1.95),
                      (4.52, 5.76, -5.76, 5.76, 1.95)])

# Four corner pylons, each with a separate pulse-only cyan band.
pylon = part("PylonFrames_Charcoal", "Charcoal")
pylon_sage = part("PylonArmor_Sage", "Sage")
pylon_orange = part("PylonBands_Orange", "Orange")
smallbolts = part("PanelBolts_Metal", "PanelFasteners")
mainbolts = part("FrameBolts_Metal", "Bolts")


def bolt(center, axis, radius=.11, mesh=smallbolts, sides=6):
    mesh.cylinder(center, radius, .075, axis=axis, sides=sides,
                  bevel=.012, bevel_back=False)


for i, (x, y) in enumerate(((-7.55, -7.55), (7.55, -7.55),
                            (7.55, 7.55), (-7.55, 7.55)), 1):
    square_loft(pylon, x, y, [(1.0, 1.13, 1.13, .33), (1.42, 1.13, 1.13, .33)])
    square_loft(pylon, x, y, [(1.42, 1.13, 1.13, .33),
                             (3.73, .82, .82, .25), (3.84, .78, .78, .25)])
    square_loft(pylon_orange, x, y, [(1.57, 1.119, 1.119, .34),
                                    (2.09, 1.049, 1.049, .32)])
    # Four sage plates sit over the dark frame; exposed corners remain charcoal.
    for a in (0, 90, 180, 270):
        axes = basis(a, .1342)
        o=Vector((x,y,2.70))+radial(a,.965,0)
        panel(pylon_sage,[(-.76,-.65),(.76,-.65),(.56,.93),(-.56,.93)],
              o,axes,.045,.02)
        bolt(Vector((x, y, 3.32))+radial(a, .91, 0), axes[2], .10)
    square_loft(pylon, x, y, [(3.83, .78, .78, .23), (4.32, .67, .67, .20)])
    square_loft(pylon, x, y, [(4.28, .64, .64, .20), (4.44, .64, .64, .20),
                             (4.51, .58, .58, .18)])
    light = moving(f"Anim_PylonLight_{i}_Neon", "Cyan", (x, y, 4.12), IDENT,
                   "pulse emission; fixed geometric band", f"PylonLight_{i}")
    rows = []
    for z, w in ((3.98, .81), (4.26, .75), (4.29, .63)):
        rows.append([(x+u, y+v, z) for u, v in
                     k.chamfer_outline(-w, w, -w, w, .22)])
    light.loft(rows, cap=False)

# Tall radial spire and its raised panels.
tower = part("Spire_Charcoal", "Charcoal")
tower.chamfered_prism([(4.52, 3.62, -3.62, 3.62, 2.03),
                       (TOWER_TOP, .99, -.99, .99, .56)])
tower.bevel_edges(.10, 2)
armor = part("OuterBraces_Sand", "Sand")
short_armor = part("LowerArmor_Sand", "Sand")
backing = part("RailBacking_Sand", "Sand")
rails = part("ChannelRails_Sage", "Sage")
dark_rails = part("ChannelFrames_Charcoal", "Charcoal")
recess = part("ChannelRecesses_Charcoal", "Recess")
spire_bolts = part("SpireBolts_Metal", "PanelFasteners")
spire_mainbolts = part("SpireMainBolts_Metal", "Bolts")
spire_light = moving("Anim_SpireStrip_Neon", "Cyan", (0, 0, 9.0), IDENT,
                     "pulse emission across tower channels; no scale", "SpireStrip")


def tower_r(z, angle):
    w = 3.62-(z-4.52)*(3.62-.99)/(TOWER_TOP-4.52)
    return w if angle % 90 == 0 else w * 1.018


for a in range(0, 360, 45):
    slope = (3.62-.99)/(TOWER_TOP-4.52) * (1 if a % 90 == 0 else 1.018)
    axes = basis(a, slope)
    if a in (0, 180):
        o = radial(a, tower_r(8.35, a)+.045, 8.35)
        panel(dark_rails, [(-.58,-2.50),(.58,-2.50),(.47,3.30),(.29,3.50),
                           (-.29,3.50),(-.47,3.30)], o, axes, .14, .04)
        panel(recess, rect(.48,4.05,.03), point(o,axes,y=1.13,z=.143), axes,.025,.005)
        panel(spire_light, rect(.36,3.91,.025), point(o,axes,y=1.13,z=.17), axes,.03,.008)
        bolt(point(o,axes,y=-1.66,z=.22),axes[2],.23,spire_mainbolts)
    elif a in (90, 270):
        # Broad sand brace wraps the side so its near face reads in the master.
        brace_angle=60 if a==90 else 300
        brace_axes=basis(brace_angle,slope)
        o = radial(brace_angle, tower_r(8.0,a)+.45, 8.0)
        panel(armor,[(-.88,-3.30),(.88,-3.30),(.59,2.12),(-.59,2.12)],o,brace_axes,.30,.07)
        bolt(point(o,brace_axes,y=1.72,z=.29),brace_axes[2],.12,spire_bolts)
        o2=radial(a,tower_r(11.2,a)+.07,11.2)
        panel(dark_rails,rect(.68,1.75,.08),o2,axes,.12,.04)
        panel(spire_light,rect(.31,1.53,.025),point(o2,axes,z=.126),axes,.03,.008)
    else:
        # Upper channels and lower sage inset rails: five channels in the master.
        o = radial(a,tower_r(11.05,a)+.055,11.05)
        panel(dark_rails,rect(.74,2.3,.08),o,axes,.16,.04)
        panel(spire_light,rect(.28,2.04,.025),point(o,axes,z=.17),axes,.035,.009)
        o = radial(a,tower_r(7.72,a)+.09,7.72)
        panel(backing,rect(.90,3.22,.03),o,axes,.23,.055)
        panel(rails,[(-.57,-1.2),(.57,-1.2),(.45,1.30),(-.45,1.30)],
              point(o,axes,z=.24),axes,.27,.065)
        panel(recess,rect(.35,2.14,.03),point(o,axes,z=.515),axes,.02,.005)
        panel(spire_light,rect(.24,1.96,.025),point(o,axes,z=.54),axes,.03,.008)
        front=a in (45,315)
        sx=1 if a in (45,135) else -1
        o=Vector((sx*2.5,-3.98 if front else 3.98,5.55))
        plate_axes=basis(0 if front else 180,slope)
        panel(dark_rails,rect(1.86,2.20,.1),o,plate_axes,.25,.06)
        panel(short_armor,[(-.75,-1.08),(.75,-1.08),(.55,1.08),(-.55,1.08)],
              point(o,plate_axes,z=.26),plate_axes,.20,.06)
        for u,v in ((-.45,-.82),(.35,.77)):
            bolt(point(o,plate_axes,u,v,.5),plate_axes[2],.12,spire_bolts)

# Two raised hose shoulders; exactly two hoses and four metal ferrules.
shoulders = part("Shoulders_Sage", "Sage")
hoses = part("Hoses_Charcoal", "Charcoal")
sockets = part("HoseSockets_Charcoal", "Charcoal")
collars = part("HoseCollars_Metal", "Collars")
for s in (-1,1):
    square_loft(shoulders,s*4.23,0,[(4.40,.65,.65,.08),(6.12,.52,.50,.06)])
    p0=(s*4.23,0,6.37)
    p3=(s*2.82,0,8.56)
    path=k.cubic_bezier(p0,(s*4.23,0,7.27),(s*3.52,0,8.18),p3,14)
    hoses.hose(path,.29,12)
    sockets.box((s*4.23,0,6.24),(.86,.80,.26),.08,segments=2)
    collars.cylinder((s*4.23,0,6.47),.34,.21,sides=12,bevel=.025)
    axis=Vector((s*.76,0,-.65))
    sockets.cylinder((s*2.79,0,8.59),.32,.38,axis,10,.025)
    collars.cylinder((s*2.98,0,8.43),.34,.23,axis,12,.025)

# Three vent surfaces only: left 3, right 4, central 2. No rear vents.
supports=part("CenterShoulders_Sage","Sage")
for s in (-1,1):
    square_loft(supports,0,s*3.77,[(4.49,1.57,.56,.12),(5.78,1.34,.40,.10)])
vent_panels=part("VentPanels_Sage","Sage")
vent_gaps=part("VentPanelGaps_Charcoal","Charcoal")
slots=part("VentSlots_Recess","Recess")
for a,count in ((-45,3),(60,4),(0,2)):
    if a:
        axes=basis(a,.65 if a==-45 else .36)
        o=Vector((-4.70,-4.70,5.40)) if a==-45 else Vector((6.30,-2.20,5.03))
        w,h=(1.90,2.18) if a==-45 else (2.28,2.55)
    else:
        axes=basis(a,.32)
        o=radial(a,4.33,5.19)
        w,h=2.72,1.36
    if a:
        panel(shoulder_plates,rect(w+.24,h+.30,.08),
              point(o,axes,z=-.72),axes,.72,.045)
    panel(vent_gaps,rect(w+.08,h+.08,.07),o,axes,.04,.01)
    panel(vent_panels,rect(w,h,.06),point(o,axes,z=.045),axes,.06,.02)
    for j in range(count):
        y=(j-(count-1)/2)*(.37 if a else .45)
        panel(slots,rect(w*.65,.20,.03),point(o,axes,y=y,z=.108),axes,.015,.003)
    if a:
        for u in (-w*.4,w*.4):
            for v in (-h*.41,h*.41):
                bolt(point(o,axes,u,v,.14),axes[2],.09)

# Plain rear panel with four bolts.
service=part("ServicePanel_Sage","Sage")
rear_axes=basis(180,.0943)
o=Vector((0,6.59,2.95))
panel(service,rect(4.25,2.70,.10),o,rear_axes,.12,.03)
for u in (-1.81,1.81):
    for v in (-1.09,1.09):
        bolt(point(o,rear_axes,u,v,.16),rear_axes[2],.14,mainbolts)
# Stripe over the rear cover stays continuous.
panel(stripe,rect(4.26,.53,.005),point(o,rear_axes,y=-.67,z=.125),rear_axes,.012,0)

# Family intake: sand sloped hood, two guards, recessed aperture, hinged sill.
intake=part("IntakeHood_Sand","Sand")
intake_mount=part("IntakeMount_Sage","Sage")
intake_mount.box((0,-5.60,2.95),(4.10,2.00,2.10),.08,segments=2)
intake_bolts=part("IntakeBolts_Metal","PanelFasteners")
intake.loft([[(-1.58,-7.22,3.49),(1.58,-7.22,3.49),(1.58,-6.15,3.49),(-1.58,-6.15,3.49)],
             [(-1.53,-7.22,3.77),(1.53,-7.22,3.77),(1.43,-6.15,4.10),(-1.43,-6.15,4.10)]])
intake.bevel_edges(.12,2)
for x in (-1.46,1.46):
    intake.box((x,-6.86,2.81),(.13,.78,1.34),.025)
opening=part("Intake_Recess","Recess")
opening.box((0,-6.76,2.85),(2.80,.05,1.35),.015)
guards=part("Guards_Yellow","Yellow")
for s in (-1,1):
    guards.box((s*1.90,-6.93,2.65),(.57,.70,2.45),.12,segments=2)
    bolt((s*1.90,-7.315,3.32),(0,-1,0),.115,intake_bolts)
flappivot=(0,-6.40,2.24)
flap=moving("Anim_IntakeFlap_Charcoal","Charcoal",flappivot,IDENT,
            "hinge 0 to +25 degrees about local X; front edge lowers")
flap.box((0,-6.96,2.24),(2.91,1.12,.17),.055,segments=2)
indicator=part("IndicatorPanel_Charcoal","Charcoal")
iaxes=basis(0,.0943)
io=Vector((2.89,-6.62,3.06))
panel(indicator,rect(1.20,1.55,.05),io,iaxes,.08,.02)
for u in (-.45,.45):
    for v in (-.62,.62):
        bolt(point(io,iaxes,u,v,.108),iaxes[2],.06,intake_bolts,sides=8)
for name,v in (("Low",-.34),("Medium",0),("Full",.34)):
    c=point(io,iaxes,y=v,z=.112)
    bar=moving("Indicator_"+name+"_Neon","Cyan",c,iaxes,
               "emission enable bottom to top with power level")
    bar.box(c,(.62,.18,.035),.012,basis=iaxes)

# Collar: three front-visible windows, two upright tabs, open central gap.
collar=part("TipCollar_Charcoal","Charcoal")
collar.chamfered_prism([(11.95,1.04,-1.04,1.04,.45),(12.40,.85,-.85,.85,.38)])
tiplight=moving("Anim_EmitterStrip_Neon","Cyan",(0,0,12.22),IDENT,
                "pulse emission in tip collar windows", "EmitterStrip")
for a in range(0,360,45):
    axes=basis(a,.30)
    o=radial(a,.97 if a%90==0 else 1.07,12.22)
    panel(tiplight,rect(.46,.20,.035),o,axes,.026,.008)
for x in (-.61,.61):
    collar.loft([[(x-.16,-.50,12.15),(x+.16,-.50,12.15),(x+.16,.15,12.15),(x-.16,.15,12.15)],
                 [(x-.11,-.35,TIP_SURFACE),(x+.11,-.35,TIP_SURFACE),(x+.11,.05,TIP_SURFACE),(x-.11,.05,TIP_SURFACE)]])

# Floating elongated six-facet crystal: no stem, no cage.
core=moving("Anim_Core_Neon","Cyan",(0,0,CRYSTAL_MIDDLE),IDENT,
            "hover bob +0.00 to +0.18 stud along local Z; slow spin about local Z")
equator=[(1.24*math.cos(math.tau*j/6),1.24*math.sin(math.tau*j/6),CRYSTAL_MIDDLE)
         for j in range(6)]
core.add([(0,0,CRYSTAL_BOTTOM),*equator,(0,0,HEIGHT)],
         [(0,1+(j+1)%6,1+j) for j in range(6)]
         +[(7,1+j,1+(j+1)%6) for j in range(6)])

# Three floating ring groups. Every color shares the normal-aligned pivot.
ring_specs=((1,4.10,12.60,0,0,12),(2,2.96,14.88,4,-14,10),(3,2.28,16.70,3,-10,8))
for i,r,z,rx,ry,joiners in ring_specs:
    rotation=Matrix.Rotation(math.radians(ry),3,"Y") @ Matrix.Rotation(math.radians(rx),3,"X")
    axes=tuple(rotation.col[j] for j in range(3))
    c=Vector((0,0,z))
    frame=moving(f"Anim_Ring_{i}_Charcoal","Charcoal",c,axes,
                 f"spin about local Z / own normal; {'positive' if i%2 else 'negative'} direction",f"Ring_{i}")
    neon=moving(f"Anim_Ring_{i}_Neon","Cyan",c,axes,
                "follow same Ring group rotation and pivot; pulse emission",f"Ring_{i}")
    # Separate structural lips expose the cyan band both outside and inside.
    frame.ring(c,[(r-.37,-.22),(r,-.22),(r+.025,-.18),(r+.025,-.12),
                  (r-.37,-.12)],axes,48)
    frame.ring(c,[(r-.23,.12),(r+.025,.12),(r+.025,.18),(r,.22),
                  (r-.23,.22)],axes,48)
    neon.ring(c,[(r-.35,-.12),(r+.012,-.12),(r+.012,.12),(r-.35,.12)],axes,48)
    for j in range(joiners):
        a=j*math.tau/joiners + math.radians(15)
        tangent=axes[0]*(-math.sin(a))+axes[1]*math.cos(a)
        outward=axes[0]*math.cos(a)+axes[1]*math.sin(a)
        p=c+outward*(r-.12)
        frame.box(p,(.54,.49,.49),.045,basis=(tangent,outward,axes[2]),segments=1)

# One fixed physical mesh for every view; the former 0.78 platform compression
# is removed. The 19.4-stud footprint follows the front's width at 18.08 height.
lower_scaled={"GEN_Plinth_Charcoal","GEN_Feet_Charcoal","GEN_FootBolts_Yellow",
              "GEN_FastenerSeats_Charcoal","GEN_Body_Sage","GEN_Stripe_Orange",
              "GEN_VentPanels_Sage","GEN_VentPanelGaps_Charcoal","GEN_VentSlots_Recess",
              "GEN_ServicePanel_Sage"}
intake_shift={"GEN_IntakeHood_Sand","GEN_Intake_Recess","GEN_Guards_Yellow",
              "GEN_IntakeMount_Sage","GEN_IntakeBolts_Metal",
              "GEN_Anim_IntakeFlap_Charcoal","GEN_IndicatorPanel_Charcoal",
              "GEN_Indicator_Low_Neon","GEN_Indicator_Medium_Neon","GEN_Indicator_Full_Neon"}


def footprint_point(name,vertex,anchor=None):
    x,y,z=vertex
    ax,ay,az=anchor if anchor is not None else vertex
    if name in intake_shift:
        return (x,y+6.5*(1-BODY_FOOTPRINT_FACTOR),z+.40)
    if "Pylon" in name:
        cx,cy=math.copysign(7.55,x),math.copysign(7.55,y)
        return (cx+(x-cx)*1.10,cy+(y-cy)*1.10,z)
    if name in lower_scaled:
        # Center vent remains coupled to the central spire support.
        if "Vent" in name and abs(ax)<1.5:
            return (x,y,z)
        factor=BODY_FOOTPRINT_FACTOR if name in {"GEN_Body_Sage","GEN_Stripe_Orange",
            "GEN_VentPanels_Sage","GEN_VentPanelGaps_Charcoal","GEN_VentSlots_Recess","GEN_ServicePanel_Sage"} else FOOTPRINT_FACTOR
        return (x*factor,y*factor,z)
    if name in ("GEN_PanelBolts_Metal","GEN_FrameBolts_Metal") and az<5.9:
        if abs(ax)>6.5 and abs(ay)>6.5:
            cx,cy=math.copysign(7.55,x),math.copysign(7.55,y)
            return (cx+(x-cx)*1.10,cy+(y-cy)*1.10,z)
        if abs(ax)>4 or ay>5:
            return (x*BODY_FOOTPRINT_FACTOR,y*BODY_FOOTPRINT_FACTOR,z)
    return (x,y,z)


for name,m in meshes.items():
    map_components(m,lambda v,c:footprint_point(name,v,c))
    if name in motions:
        p,axes,motion=motions[name]
        motions[name]=(footprint_point(name,p),axes,motion)

spire_rotation=Matrix.Rotation(math.radians(SPIRE_YAW),3,"Z")
spire_rotated={"GEN_Spire_Charcoal","GEN_OuterBraces_Sand","GEN_LowerArmor_Sand",
               "GEN_RailBacking_Sand","GEN_ChannelRails_Sage","GEN_ChannelFrames_Charcoal",
               "GEN_ChannelRecesses_Charcoal","GEN_Anim_SpireStrip_Neon","GEN_Hoses_Charcoal",
               "GEN_HoseSockets_Charcoal","GEN_HoseCollars_Metal","GEN_CenterShoulders_Sage",
               "GEN_TipCollar_Charcoal","GEN_Anim_EmitterStrip_Neon",
               "GEN_SpireBolts_Metal","GEN_SpireMainBolts_Metal","GEN_Shoulders_Sage"}
for name,m in meshes.items():
    if name in spire_rotated:
        m.v=[spire_rotation@Vector(v) for v in m.v]
    elif "Vent" in name:
        map_components(m,lambda v,c:spire_rotation@Vector(v) if abs(c.x)<1.5 else v)

# Preserve square tiers, square clipped pylon caps and one physical mesh.
# Width is restored without a camera-specific compression of depth.
depth_scaled = (set(meshes) - spire_rotated
                - {n for n in meshes if "Anim_Ring_" in n or "Anim_Core_" in n})
for name in depth_scaled:
    m = meshes[name]
    structural_base = any(s in name for s in ("Plinth", "Feet", "FootBolts", "FastenerSeats", "Pylon"))
    depth_factor = BASE_DEPTH_FACTOR
    width_factor = 1.0 if structural_base else 1.10
    if "Vent" in name:
        map_components(m, lambda v,c: (v[0]*width_factor,v[1]*depth_factor,v[2])
                       if abs(c.x)>2.1 else (v[0]*1.10,v[1]*1.10,v[2]))
    elif name in ("GEN_PanelBolts_Metal","GEN_FrameBolts_Metal"):
        map_components(m, lambda v,c: (v[0],v[1]*BASE_DEPTH_FACTOR,v[2])
                       if abs(c.x)>6.5 and abs(c.y)>6.5
                       else (v[0]*width_factor,v[1]*depth_factor,v[2]))
    else:
        m.v = [(x*width_factor,y*depth_factor,z) for x,y,z in m.v]
    if name in motions:
        p,axes,motion = motions[name]
        motions[name] = ((p[0]*width_factor,p[1]*depth_factor,p[2]),axes,motion)

for name in spire_rotated | {"GEN_Anim_Core_Neon"}:
    meshes[name].v = [(x*1.10,y*1.10,z) for x,y,z in meshes[name].v]


objects=[]
for name,m in meshes.items():
    if not m.v:
        continue
    pivot,axes,_=motions.get(name,((0,0,0),IDENT,""))
    objects.append(m.finish(pivot,axes,MODEL_SCALE))
bpy.context.view_layer.update()
apply_normals_triangles(objects)
bpy.context.view_layer.update()
report=k.object_report(objects)
report.update({
    "axis_convention":scene["AxisConvention"],"MODEL_SCALE":MODEL_SCALE,
    "collection":"MK5","palette_source":"../palette.json","new_colors":False,
    "build_parameters":{"resolution":RES,"samples":SAMPLES,"denoising":not LOW_MEMORY,
                        "adaptive_sampling":True,"adaptive_threshold":.1,"adaptive_min_samples":8},
    "source_sha256":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in
                     (HERE/"build_mk5.py",HERE/"kit_mk5.py",HERE/"run_mk5.py",HERE.parent/"gen_kit.py",HERE.parent/"palette.json")},
    "crystal_clearance_studs":CRYSTAL_GAP*MODEL_SCALE,
    "reference_decisions":{
        "footprint_factor":FOOTPRINT_FACTOR,"body_footprint_factor":BODY_FOOTPRINT_FACTOR,
        "base_depth_factor":BASE_DEPTH_FACTOR,
        "housing_width_multiplier":1.10,"spire_width_multiplier":1.10,
        "spire_yaw_degrees":SPIRE_YAW,
        "ring_specs_radius_z_rx_ry_joiners":[list(row) for row in ring_specs],
        "anchor_centers_xy":[[-8.70,-3.5],[-3.8,-8.70],[8.70,-7.8],[8.70,5.6]],
        "front_reference_implied_width_studs":18.08*1225/1141,
        "side_reference_implied_depth_studs":18.08*1231/1150,
        "exact_multiview_fit_achieved":False,
    },
    "part_counts":{"platform_tiers":2,"pylon_corner_supports":4,"pylons":4,"pylon_caps":4,"pylon_emitter_bands":4,
                   "anchor_feet":4,"yellow_anchor_bolts":4,"hoses":2,"hose_ferrules":4,
                   "rings":3,"floating_crystals":1,"intakes":1,"guards":2,
                   "indicator_bars":3,"vent_panels":3,"vent_slots":[3,4,2],
                   "rear_vents":0,"crystal_cages":0,"closed_housing_skin_plates":48,
                   "housing_shoulder_steps":2,"ring_joiners":[12,10,8]},
})
print("MESH REPORT",json.dumps({a:report[a] for a in ("object_count","triangles","dimensions")}),flush=True)
assert report["triangles"]<=20000,report["triangles"]
assert abs(report["dimensions"][2]-HEIGHT*MODEL_SCALE)<1e-4
assert report["bounds_min"][2]>=-1e-6
assert all(len(o.data.materials)==1 for o in objects)
assert all(r["zero_area_triangles"]==0 for r in report["objects"]),[r["name"] for r in report["objects"] if r["zero_area_triangles"]]
pivots={"axis_convention":scene["AxisConvention"],
        "rest_pose":"All animation removed before blend/export; transforms are Blender local-to-world.",
        "objects":[],"groups":{}}
for name,(_,_,motion) in motions.items():
    row=k.pivot_record(bpy.data.objects[name],motion)
    if name in groups:
        row["group"]=groups[name]
        pivots["groups"].setdefault(groups[name],[]).append(name)
    pivots["objects"].append(row)

# MK1 render path: Cycles, Standard view, neutral world, no textures.
scene.render.engine="CYCLES"
scene.cycles.samples=SAMPLES
scene.cycles.use_denoising=not LOW_MEMORY
scene.cycles.use_adaptive_sampling=True
scene.cycles.adaptive_threshold=.1
scene.cycles.adaptive_min_samples=8
scene.render.resolution_x=RES
scene.render.resolution_y=RES
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.image_settings.color_mode="RGBA"
scene.render.film_transparent=True
scene.view_settings.view_transform="Standard"
scene.view_settings.look="None"
scene.world=bpy.data.worlds.new("GEN_PreviewWorld")
scene.world.use_nodes=True
bg=next(n for n in scene.world.node_tree.nodes if n.type=="BACKGROUND")
bg.inputs["Color"].default_value=(.70,.70,.70,1)
bg.inputs["Strength"].default_value=.60
for name,loc,energy,size in (
    ("Key",(-14,-20,30),5200,16),("Fill",(14,-4,20),1400,14),("Rim",(0,16,26),1600,12)):
    data=bpy.data.lights.new("GEN_Light_"+name,"AREA")
    data.energy=energy*MODEL_SCALE**2
    data.shape="DISK"
    data.size=size*MODEL_SCALE
    o=bpy.data.objects.new(data.name,data)
    preview.objects.link(o)
    o.location=Vector(loc)*MODEL_SCALE
    k.aim(o,Vector((0,0,8))*MODEL_SCALE)
camera_specs={
    "front":(0,.3,(0,0,9.04),21),
    "back":(180,.3,(0,0,9.04),21),
    "left":(-90,.3,(0,0,9.04),21),
    "right":(90,.3,(0,0,9.04),21),
    "top":(0,90,(0,0,0),21.3),
    "three-quarter":(30,17,(0,0,8.0),27),
}
cameras={n:k.camera(preview,n,Vector(t)*MODEL_SCALE,a,e,s*MODEL_SCALE)
         for n,(a,e,t,s) in camera_specs.items()}
cameras["demo-rear"]=k.camera(preview,"demo-rear",Vector((0,0,8))*MODEL_SCALE,
                              -150,17,27*MODEL_SCALE)


def render(name,path):
    scene.camera=cameras[name]
    scene.render.filepath=str(path)
    bpy.ops.render.render(write_still=True)


def on_gray(im):
    alpha=im[:,:,3:4].astype(float)/255
    return np.uint8(np.clip(im[:,:,:3]*alpha+196*(1-alpha),0,255))


if "--camera-sweep" in sys.argv:
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.cycles.samples = 1
    trial = cameras["three-quarter"]
    results = []
    sweep = EVIDENCE / "camera-sweep"
    sweep.mkdir(exist_ok=True)
    for distance in (40, 80, 0):
        for azimuth in (10, 20, 30):
            for elevation in (10, 20, 30):
                az,el=map(math.radians,(azimuth,elevation))
                target=Vector((0,0,8))
                trial.location=target+Vector((math.sin(az)*math.cos(el),
                    -math.cos(az)*math.cos(el),math.sin(el)))*(distance or 40)
                k.aim(trial,target)
                trial.data.type="PERSP" if distance else "ORTHO"
                trial.data.lens=distance or 40
                trial.data.ortho_scale=30
                name=f"d{distance}-a{azimuth}-e{elevation}"
                render("three-quarter",sweep/(name+".png"))
                metric=compare_notes(REF/"view-three-quarter.png",sweep/(name+".png"),
                                     sweep/(name+"-compare.png"),name)
                results.append({"distance":distance,"azimuth":azimuth,"elevation":elevation,
                                "iou":metric["silhouette_iou"]})
    results.sort(key=lambda r:r["iou"],reverse=True)
    k.write_json(sweep/"results.json",results)
    print("CAMERA SWEEP",json.dumps(results[:8]),flush=True)
    sys.exit(0)


differences=[
    "This fix pass remains an unapproved reference-matching draft. The all-view 0.92 gate and exact visual match are not achieved.",
    "Rest width is now 19.4 studs versus 15.132 before. The square platform tiers remain square; asymmetric master-led feet give an overall depth of 18.75. This wider physical footprint improves elevation proportions but reduces master-view silhouette agreement at the unchanged orthographic camera.",
    "The mesh has not resolved the proportions indicated by the master and front views. Camera projection and physical proportions remain uncertain; all comparison cameras and mask/alignment rules are unchanged from before-fix.",
    "The lower housing now has a near-vertical segmented belt, two separate inward shoulder steps, 48 closed armor panels and recessed seams. Shoulder slopes, terrace widths and the transition around the proud sand plates still differ from the master.",
    "The two charcoal tiers, chamfers, orange housing belt and pylon bands are rebuilt/exposed. Four stepped corner seats now support the pylons down to ground. Platform overhang, corner-seat contours and four anchor-foot positions remain approximate.",
    "Spire yaw remains 20 degrees to expose the master's central channel. Front/back elevations therefore show asymmetric brace/channel presentation. The cyan channel and both center vent slots remain exposed after removing an unsuccessful nonlinear taper experiment.",
    "Rings have bolder stepped frames, continuous cyan inner/outer bands and 12/10/8 joiners. Their radii are 4.10/2.96/2.28 studs and centers are at Z 12.60/14.88/16.70. Exact projected ellipse, segment phase, thickness and heights still differ from the master; hidden joiner counts are inferred.",
    "The four clipped-square pylon caps now have broad top-facing cyan rims. Pylon height, front/side armor proportions and cap bevels remain approximate, especially the master's different near/far apparent sizes.",
    "Hoses have grounded supports and four ferrules, but curvature, end angles and thickness remain approximate. Vent counts are 3/4/2; side vent exposure and backing shapes still differ from the master/front references.",
    "Sand braces and short plates stand proud; brace widths/taper, rail lengths, seven visible main-bolt placement and occlusion still require visual refinement.",
    "Intake guards and three-bar indicator are larger and the display is upright. Hood bevel, sill projection and side-wall depth differ; the aperture is backed by a recessed dark surface rather than a boolean cavity.",
    "Crystal-to-highest-static-tip clearance remains exactly 0.30 stud, with +0.18-stud demonstrated bob. Master appears near-contact. Crystal width/faceting, glow and tip window/tab shapes remain approximate.",
    "The shared MK1 palette is unchanged. Material shading and cyan saturation differ from the master, and hidden/rear plate details remain interpretations rather than established master geometry.",
]

comparisons=None
if not GEOMETRY_ONLY:
    comparisons={"method":{"alignment":"MK1 gen_kit.compare: uniform longest-dimension bounding-box fit, centered; no warp.",
                           "reference_mask":"MK5 reference notes: RGB chroma >35 OR sum <384. Boundary-padded flood fill, enclosed holes <=1000px filled.",
                           "raw_mk1_mask":"Unmodified gen_kit reference_mask and compare are also saved under raw-mk1-mask and raw_mk1_mask_scores. Its top-left flood seed fails on the MK5 left PNG background; this result is preserved, not silently substituted.",
                           "model_mask":"Alpha >0.5, no ground/shadow/glow.",
                           "limits":"IoU is silhouette agreement, not proof of internal detail accuracy."},
                 "views":{},"raw_mk1_mask_scores":{},"camera_parameters":camera_specs,
                 "camera_projection":{n:"orthographic" for n in VIEWS},
                 "remaining_visible_differences":differences,"exact_reference_match":False}
    preview_views = ("three-quarter",) if "--hero-only" in sys.argv else (
        ("front", "three-quarter") if "--focus" in sys.argv else VIEWS)
    for name in preview_views:
        render(name,EVIDENCE/("render-"+name+".png"))
        rawdir=EVIDENCE/"raw-mk1-mask"
        rawdir.mkdir(exist_ok=True)
        comparisons["raw_mk1_mask_scores"][name]=k.compare(REF/("view-"+name+".png"),EVIDENCE/("render-"+name+".png"),
                                                          rawdir/("compare-"+name+".png"),name)
        comparisons["views"][name]=compare_notes(REF/("view-"+name+".png"),EVIDENCE/("render-"+name+".png"),
                                                  EVIDENCE/("compare-"+name+".png"),name)
        print("COMPARE",name,comparisons["views"][name]["silhouette_iou"],flush=True)
        assert comparisons["views"][name]["render_not_clipped"],name
    comparisons["all_views_pass_0_92"]=len(comparisons["views"])==6 and all(r["passes_0_92"] for r in comparisons["views"].values())
    baseline=json.loads((HERE/"before-fix"/"compare.json").read_text(encoding="utf8"))
    comparisons["before_after"]={n:{"before":baseline["views"][n]["silhouette_iou"],
        "after":row["silhouette_iou"],
        "delta":round(row["silhouette_iou"]-baseline["views"][n]["silhouette_iou"],6)}
        for n,row in comparisons["views"].items()}
    k.write_json(EVIDENCE/"compare.json",comparisons)
    if COMPARE_ONLY:
        sys.exit(0)
    floor=k.Mesh("GEN_Preview_Ground",k.material("PreviewGray","#DBDBDB","SmoothPlastic"),preview)
    floor.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
    floor.finish(scale=MODEL_SCALE)
    for name in VIEWS:
        render(name,EVIDENCE/("beauty-"+name+".png"))
        compare_notes(REF/("view-"+name+".png"),EVIDENCE/("beauty-"+name+".png"),EVIDENCE/("compare-"+name+".png"),
                  name,mask_path=EVIDENCE/("render-"+name+".png"))
    sheet=np.full((1310,1800,3),214,np.uint8)
    for i,name in enumerate(("three-quarter","front","back","left","right","top")):
        x=(i%3)*600
        y=(i//3)*655
        k.label(sheet,"MK5 / "+name,x+18,y+18,3)
        sheet[y+55:y+655,x:x+600]=k.resize(on_gray(k.load_image(EVIDENCE/("beauty-"+name+".png"))),600,600)
    k.save_png(EVIDENCE/"mk5-sheet.png",sheet)
    k.save_png(EVIDENCE/"mk5-three-quarter.png",on_gray(k.load_image(EVIDENCE/"beauty-three-quarter.png")))

    # Demonstrate every moving object, then completely remove keys/material copies.
    rest={o.name:(o.location.copy(),o.rotation_euler.copy(),o.scale.copy()) for o in objects}
    originals={}
    neon_objects=[bpy.data.objects[n] for n in motions if n.endswith("_Neon")]
    for o in neon_objects:
        originals[o.name]=o.data.materials[0]
        o.data.materials[0]=o.data.materials[0].copy()
    frames=(1,9,13,25)
    for j,f in enumerate(frames):
        t=(f-1)/24
        coreobj=bpy.data.objects["GEN_Anim_Core_Neon"]
        coreobj.location.z=CRYSTAL_MIDDLE*MODEL_SCALE+.18*MODEL_SCALE*math.sin(math.pi*t)
        coreobj.rotation_euler.z=math.radians(35)*t
        coreobj.keyframe_insert("location",frame=f)
        coreobj.keyframe_insert("rotation_euler",frame=f)
        flapobj=bpy.data.objects["GEN_Anim_IntakeFlap_Charcoal"]
        flapobj.rotation_euler.x=math.radians(25)*t
        flapobj.keyframe_insert("rotation_euler",frame=f)
        for i,_,_,_,_,_ in ring_specs:
            for suffix in ("Charcoal","Neon"):
                o=bpy.data.objects[f"GEN_Anim_Ring_{i}_{suffix}"]
                base=rest[o.name][1].to_matrix()
                spin=Matrix.Rotation(math.radians(45)*t*(1 if i%2 else -1),3,"Z")
                o.rotation_euler=(base@spin).to_euler()
                o.keyframe_insert("rotation_euler",frame=f)
        for o in neon_objects:
            bs=principled(o.data.materials[0])
            strength=.12+1.0*(.5-.5*math.cos(t*math.tau))
            if "Indicator_" in o.name:
                level=("Low","Medium","Full").index(o.name.split("_")[2])+1
                strength=1.2 if j>=level else 0
                bs.inputs["Base Color"].default_value=originals[o.name].diffuse_color if j>=level else (.005,.025,.025,1)
                bs.inputs["Base Color"].keyframe_insert("default_value",frame=f)
            bs.inputs["Emission Strength"].default_value=strength
            bs.inputs["Emission Strength"].keyframe_insert("default_value",frame=f)
    scene.frame_start=1
    scene.frame_end=25
    strip=np.full((1090,2000,3),216,np.uint8)
    demo=[]
    for j,f in enumerate(frames):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        render("three-quarter",EVIDENCE/f"anim-frame-{f:02}.png")
        render("demo-rear",EVIDENCE/f"anim-rear-{f:02}.png")
        k.label(strip,f"FRAME {f} / FRONT",j*500+10,18,2)
        strip[55:555,j*500:(j+1)*500]=k.resize(on_gray(k.load_image(EVIDENCE/f"anim-frame-{f:02}.png")),500,500)
        k.label(strip,"REAR / PYLON PULSE",j*500+10,568,2)
        strip[590:1090,j*500:(j+1)*500]=k.resize(on_gray(k.load_image(EVIDENCE/f"anim-rear-{f:02}.png")),500,500)
        demo.append({"frame":f,"objects":{n:{"matrix_world":[list(r) for r in bpy.data.objects[n].matrix_world],
                       "emission":principled(bpy.data.objects[n].data.materials[0]).inputs["Emission Strength"].default_value
                       if n.endswith("_Neon") else None} for n in motions}})
    k.save_png(EVIDENCE/"anim-check.png",strip)
    for o in objects:
        o.animation_data_clear()
        o.location,o.rotation_euler,o.scale=rest[o.name]
    for o in neon_objects:
        temp=o.data.materials[0]
        temp.node_tree.animation_data_clear()
        o.data.materials[0]=originals[o.name]
        bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    scene.frame_set(1)
    scene.frame_end=250
    bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=demo
    pivots["demo_frames"]=list(frames)
    pivots["demo_crystal_maximum_bob_studs"]=.18*MODEL_SCALE
    pivots["demo_peak_height_studs"]=(HEIGHT+.18)*MODEL_SCALE

k.write_json(HERE/"pivots.json",pivots)
scene.camera=cameras["three-quarter"]
for o in bpy.context.selected_objects:
    o.select_set(False)
for o in objects:
    o.select_set(True)
bpy.context.view_layer.objects.active=objects[0]
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"Shield_Generator_MK5.blend"))
bpy.ops.export_scene.fbx(filepath=str(HERE/"Shield_Generator_MK5.fbx"),use_selection=True,
                         object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",
                         bake_anim=False,add_leaf_bones=False,axis_forward="-Y",axis_up="Z",
                         apply_unit_scale=False,global_scale=1.0,path_mode="AUTO",use_custom_props=True)
bpy.ops.export_scene.gltf(filepath=str(HERE/"Shield_Generator_MK5.glb"),export_format="GLB",
                          use_selection=True,export_apply=True,export_yup=True,export_animations=False,
                          export_extras=True,export_materials="EXPORT",export_normals=True)
report["export_roundtrips"]={}
source={r["name"]:r for r in report["objects"]}
for ext in ("fbx","glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path=str(HERE/f"Shield_Generator_MK5.{ext}")
    if ext=="fbx":
        bpy.ops.import_scene.fbx(filepath=path,use_custom_normals=True)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    result=k.object_report(imported)
    dest={r["name"]:r for r in result["objects"]}
    checks={
        "object_count":len(imported)==report["object_count"],"names":set(source)==set(dest),
        "total_triangles":result["triangles"]==report["triangles"],
        "per_object_triangles":all(source[n]["triangles"]==dest[n]["triangles"] for n in source),
        "bounds":all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ("bounds_min","bounds_max")),
        "origins":all(np.allclose(source[n]["origin"],dest[n]["origin"],atol=2e-4) for n in source),
        "single_material":all(len(o.data.materials)==1 for o in imported),
        "material_names":all(source[n]["materials"]==dest[n]["materials"] for n in source),
        "animation_matrices":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),
                                            p["rest_transform"]["matrix_world"],atol=2e-4) for p in pivots["objects"]),
        "no_actions":len(bpy.data.actions)==0,
    }
    report["export_roundtrips"][ext]={"checks":checks,"object_count":result["object_count"],
                                     "triangles":result["triangles"],"dimensions":result["dimensions"]}
    print("ROUNDTRIP",ext,json.dumps(report["export_roundtrips"][ext]),flush=True)
    assert all(checks.values()),checks
bpy.ops.wm.open_mainfile(filepath=str(HERE/"Shield_Generator_MK5.blend"))
bpy.context.view_layer.update()
saved=list(bpy.data.collections["MK5"].objects)
report["rest_pose_checks"]={
    "actions":len(bpy.data.actions),"objects_with_animation":sum(o.animation_data is not None for o in saved),
    "animated_materials":sum(m.node_tree is not None and m.node_tree.animation_data is not None for m in bpy.data.materials),
    "unapplied_modifiers":sum(len(o.modifiers) for o in saved),
    "matrices_match":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),
                                    p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"]),
}
assert all(report["rest_pose_checks"][n]==0 for n in ("actions","objects_with_animation","animated_materials","unapplied_modifiers"))
assert report["rest_pose_checks"]["matrices_match"]
k.write_json(HERE/"mesh-report.json",report)
if comparisons:
    scores="\n".join(f"| {n} | {comparisons['before_after'][n]['before']:.6f} | {comparisons['views'][n]['silhouette_iou']:.6f} | {'PASS' if comparisons['views'][n]['passes_0_92'] else 'BELOW TARGET'} |" for n in VIEWS)
    prows="\n".join(f"| `{p['name']}` | {p.get('group','-')} | {p['pivot_studs']} | {p['suggested_motion']} |" for p in pivots["objects"])
    text=f"""# MK5 Aegis Spire

Status: **unfinished reference-matching draft; the required all-view 0.92 gate is not met**.
The exports and animation setup are verified, but this is not an exact or approved replica.

## Geometry

- Bounds: {report['bounds_min']} to {report['bounds_max']}.
- Dimensions: {report['dimensions']} studs; {report['triangles']} triangles; {report['object_count']} mesh objects.
- Collection MK5. Origin at ground center, +X right, -Y front, +Z up.
- One material per object. Exact MK1 palette from ../palette.json; no new colors.
- Applied edge bevels, weighted normals and triangles; no textures or unapplied modifiers.
- Near-vertical lower belt plus two separate inward armor steps; 48 closed housing plates with visible seams.
- Bolder ring rails, 12/10/8 joiners, four broad cyan pylon rims, enlarged guards/indicator, grounded hose pedestals.
- Four anchor feet follow the master-visible front/side arrangement; square platform tiers and four stepped corner seats support the pylons.
- Crystal clearance above highest spire tab: {CRYSTAL_GAP:.3f} stud.

## Comparison

| View | Before fix | After fix | 0.92 gate |
|---|---:|---:|---|
{scores}

All six cameras are orthographic. Alignment and IoU are the unchanged parent
gen_kit.compare: uniform longest-bounding-dimension fit and centering.
The table uses the reference notes' chroma/darkness mask with boundary-padded
flood filling. The original MK1 mask is also run unchanged and preserved:

| View | Original MK1-mask IoU |
|---|---:|
{chr(10).join(f"| {n} | {comparisons['raw_mk1_mask_scores'][n]['silhouette_iou']:.6f} |" for n in VIEWS)}

MK1's flood fill starts at pixel (0,0); on the left reference that seed is
classified as foreground, so its filled mask includes most of the background.
The notes-mask result is therefore explicitly separate. Both versions fail the
overall gate. See compare.json and raw-mk1-mask/; root compare PNGs use the notes mask.
Reference / render / 50% overlay; masks saved separately. No image distortion,
mask dilation or per-camera geometry. IoU does not measure internal details.

## Remaining differences and reference conflicts

{chr(10).join('- '+d for d in differences)}

## Animation pivots

| Object | Group | Pivot XYZ | Motion |
|---|---|---|---|
{prows}

Local axes and full rest matrices are in pivots.json. Rings rotate around their
local Z, which is their plane normal; both colors have the identical pivot and axes.
anim-check.png is a four-frame strip of actual keyed Blender frames 1, 9, 13, 25,
with front and rear rows so rear pylon pulses are exposed. Frame 13 reaches the
full +0.18-stud crystal bob; animated peak height is 18.26 studs (rest is 18.08).
Keys, actions and demo materials were removed before saving.

## Export verification

FBX and GLB were reimported separately and verified for names, counts, total and
per-object triangles, bounds, origins, materials and complete animation rest
matrices. Saved blend reopened with no animation or unapplied modifiers.
See mesh-report.json. No Studio import or Roblox runtime verification.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk5/run_mk5.py
```

Iteration: add --quick --low-memory --compare-only (640px/16 samples, no denoiser); --focus renders front/master only.
The launcher limits Blender to two threads. Before-fix metrics/source/evidence are retained in before-fix/.
Default final evidence: 1000px, up to 48 samples with denoising; adaptive sampling
uses threshold 0.10 and at least 8 samples to limit CPU use. --low-memory at final
resolution uses the MK1 128-sample path. --geometry-only skips PNGs.
All caches, config, logs and temp files stay in mk5/. Shared helpers are imported
read-only with bytecode writing disabled. No dependencies installed.

Sources: user MK5 fix-pass brief (2026-10-20), supplied MK5 reference PNGs and notes.md; parent MK1 build_mk1.py,
gen_kit.py, palette.json and README.md. Geometry and results: build_mk5.py,
kit_mk5.py, compare.json, pivots.json, mesh-report.json.
"""
    (HERE/"README.md").write_text(text,encoding="utf8")
