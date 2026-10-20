"""MK2 Reinforced: measured reference reconstruction, headless Blender 4.4."""
MODEL_SCALE = 1.0  # One Blender unit = one stud; uniformly scales all geometry/pivots.

import sys
sys.dont_write_bytecode = True
import math
import json
from pathlib import Path
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import gen_kit as k
import kit_mk2 as kit

REF = HERE.parents[2] / "concepts" / "shield-generator-2026-10-19" / "mk2"
IDENT = ((1,0,0),(0,1,0),(0,0,1))
FRONT = ((1,0,0),(0,0,1),(0,-1,0))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Right +X; front -Y; up +Z. One Blender unit = one stud."
scene["MODEL_SCALE"] = MODEL_SCALE
asset = k.make_collection("MK2")
preview = k.make_collection("MK2_Preview")
palette = json.loads((HERE.parent / "palette.json").read_text())
materials = {
    n:k.material(n, p["srgb_hex"], p["RobloxMaterial"], .12 if n == "Cyan" else 0)
    for n,p in palette["materials"].items()
}
bs = next(n for n in materials["Cyan"].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bs.inputs["Coat Weight"].default_value = .65
bs.inputs["Coat Roughness"].default_value = .10
# The only new material is the master window's cyan-tinted glazing.
reference = k.load_image(REF / "view-three-quarter.png")
import numpy as np
rgb = np.median(reference[328:405,472:482,:3].reshape(-1,3), axis=0).astype(int)
glass_hex = "#" + "".join(f"{v:02X}" for v in rgb)
glass = k.material("WindowCyan", glass_hex, "Glass")
glass_bs = next(n for n in glass.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
glass_bs.inputs["Roughness"].default_value = .10
glass_bs.inputs["Transmission Weight"].default_value = 0.0
glass_bs.inputs["IOR"].default_value = 1.10
glass_bs.inputs["Alpha"].default_value = .045
glass.diffuse_color = (*glass.diffuse_color[:3], .045)
materials["Glass"] = glass
k.write_json(HERE / "palette.json", {
    "inherits": "../palette.json",
    "source": "../../../concepts/shield-generator-2026-10-19/mk2/view-three-quarter.png",
    "sampling": "Median sRGB of window side patch, top-left pixel coordinates.",
    "materials": {"WindowCyan": {"srgb_hex": glass_hex, "RobloxMaterial": "Glass",
        "material_name": "Glass_WindowCyan", "sample_rect_px": [472,328,482,405],
        "alpha": .045, "transmission": 0.0, "ior": 1.10}},
})
meshes = {}
def part(name, color):
    name = "GEN_" + name
    meshes[name] = k.Mesh(name, materials[color], asset)
    return meshes[name]

panel = kit.panel
rect = kit.rect
point = kit.point
smallbolts = part("PanelBolts_Metal", "PanelFasteners")
largebolts = part("CabinetBolts_Metal", "Bolts")
def bolt(center, axis=(0,-1,0), r=.095, depth=.07, sides=6, mesh=smallbolts):
    mesh.cylinder(center, r, depth, axis, sides, .012, bevel_back=False)

# Family plinth and four mitred foot pockets: same construction as MK1.
plinth = part("Plinth_Charcoal", "Charcoal")
plinth_rows=[]
for z,w,y0,y1,inset in ((0,5.12,-3.18,3.30,0),(.76,5.12,-3.18,3.30,0),(.86,5.06,-3.12,3.24,.06),(.92,4.98,-3.04,3.16,.14)):
    cx=2.72-inset; cy=1.35-inset; back=.50
    outline=[(-w+cx,y0),(w-cx,y0),(w,y0+cy),(w,y1-back),
             (w-back,y1),(-w+back,y1),(-w,y1-back),(-w,y0+cy)]
    plinth_rows.append([(x,y,z) for x,y in outline])
plinth.loft(plinth_rows)
feet = part("Feet_Charcoal", "Charcoal")
anchors = part("FootBolts_Yellow", "Yellow")
washers = part("FastenerSeats_Charcoal", "Charcoal")
for x in (-4.72,4.72):
    for y in (-2.44,2.775):
        rows = []
        for z,w,d,c in ((0,.72,.78,.19),(.50,.66,.69,.18),(.65,.55,.57,.15)):
            rows.append([(xx,yy,z) for xx,yy in k.chamfer_outline(x-w,x+w,y-d,y+d,c)])
        feet.loft(rows)
        sign = math.copysign(1,y)
        pocket = []
        for w,d,c,dz in ((.65,.68,.18,-.08),(.63,.65,.17,0),
                         (.59,.61,.15,.035),(.45,.46,.12,.035),(.43,.44,.11,-.08)):
            pocket.append([(x+dx,y+sign*dy,.69+.28*(.61-dy)/1.22+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        washers.cylinder((x,y,.68),.245,.06,sides=12)
        anchors.cylinder((x,y,.80),.222,.20,sides=6,bevel=.025)

# Outer sage shell. A central low saddle supports the cabinet; taller shoulders
# support the two five-fin banks. Corner breaks follow the master/top outlines.
body = part("Body_Sage", "Sage")
bottom = [
    (-5.00,-1.54,.92),(-2.20,-2.79,.92),(2.20,-2.79,.92),(5.00,-1.54,.92),
    (5.00,2.29,.92),(4.50,2.80,.92),(2.20,2.80,.92),(-2.20,2.80,.92),
    (-4.50,2.80,.92),(-5.00,2.29,.92)]
top = [
    (-4.28,-.96,4.94),(-2.57,-1.9485,3.94),(2.57,-1.9485,3.94),(4.28,-.96,4.94),
    (4.28,1.84,4.94),(3.96,2.10,4.94),(2.57,2.274,3.94),(-2.57,2.274,3.94),
    (-3.96,2.10,4.94),(-4.28,1.84,4.94)]
center_left=(-2.57,-2.13,3.94); center_right=(2.57,-2.13,3.94)
for i in range(len(bottom)):
    j=(i+1)%len(bottom)
    ends=(center_right,center_left) if i==1 else (top[j],top[i])
    body.add([bottom[i],bottom[j],*ends],[(0,1,2,3)])
body.add([bottom[1],center_left,top[1]],[(0,1,2)])
body.add([bottom[2],top[2],center_right],[(0,1,2)])
body.add([center_left,center_right,top[2],top[1]],[(0,1,2,3)])
body.add(bottom,[tuple(reversed(range(len(bottom))))])
inner = [
    (-2.15,-.96,4.94),(-2.15,-1.76,3.94),(2.15,-1.76,3.94),(2.15,-.96,4.94),
    (2.15,1.78,4.94),(2.15,1.98,4.94),(2.15,1.98,3.94),(-2.15,1.98,3.94),
    (-2.15,1.98,4.94),(-2.15,1.78,4.94)]
for i in range(len(top)):
    if i==1: continue
    j=(i+1)%len(top)
    body.add([top[i],top[j],inner[j],inner[i]],[(0,1,2,3)])
shoulders = part("Shoulders_Sage", "Sage")
shoulders.chamfered_prism([
    (3.90,2.27,-2.12,2.06,.16),(4.01,2.20,-1.98,1.98,.16)])
for s in (-1,1):
    # Five fins cover the inner part, sage shoulder remains exposed outside.
    rows=[]
    for z,x0,x1,y0,y1,c in ((4.83,3.79,4.28,-.25,2.25,.15),
                           (4.97,3.79,4.20,-.20,2.18,.15),
                           (5.74,3.82,4.07,.00,2.00,.08),
                           (5.83,3.85,3.98,.06,1.94,.04)):
        row=[(s*x,y,z) for x,y in k.chamfer_outline(x0,x1,y0,y1,c)]
        if s<0: row.reverse()
        rows.append(row)
    shoulders.loft(rows)
fins = part("HeatsinkFins_Charcoal", "Charcoal")
for s in (-1,1):
    fins.box((s*2.95,1.72,5.45),(1.65,.12,.92),0)
for s in (-1,1):
    for i in range(5):
        x=s*(2.40+i*.275)
        # Same two-segment chamfer as family hardware.
        # Long fins use a chamfered slab section, with two-segment end bevels.
        outline=k.chamfer_outline(-.38,1.895,4.96,6.00,.08)
        rings=[]
        for dx,inset in ((-.10,.045),(-.085,.015),(-.055,0),(.055,0),(.085,.015),(.10,.045)):
            rings.append([(x+dx, y+math.copysign(inset,.7575-y), z+math.copysign(inset,5.48-z)) for y,z in outline])
        fins.loft(rings)

seams = part("Seams_Charcoal", "Charcoal")
paneltrim = part("PanelGaps_Charcoal", "Charcoal")
panels = part("ServicePanels_Sage", "Sage")
slots = part("VentSlots_Recess", "Recess")

# Front cheek vents sit on the actual diagonal shell plane, not on an extra face.
def front_cheek(s, z, frac=.56):
    t=(z-.92)/(4.94-.92)
    outer=Vector(bottom[0 if s<0 else 3]).lerp(Vector(top[0 if s<0 else 3]),t)
    # Plane normal from the lower edge and outer rise.
    a=Vector(bottom[1 if s<0 else 2])
    b=Vector(bottom[0 if s<0 else 3])
    rise=Vector(top[0 if s<0 else 3])-b
    u=(b-a).normalized()*s
    n=u.cross(rise).normalized()
    if n.y>0: n=-n
    v=n.cross(u).normalized()
    x= s*3.56
    y=b.y-(n.x*(x-b.x)+n.z*(z-b.z))/n.y
    return Vector((x,y,z)),(tuple(u),tuple(v),tuple(n))
vc,VB=front_cheek(-1,3.66)
panel(paneltrim,rect(1.55,2.02,.09),vc,VB,.023,.008)
panel(panels,rect(1.49,1.96,.08),point(vc,VB,z=.019),VB,.045,.02)
for z in (-.43,0,.43):
    panel(slots,rect(1.04,.17,.025),point(vc,VB,y=z,z=.067),VB,.012,.003)
for x in (-.56,.56):
    for z in (-.78,.78): bolt(point(vc,VB,x,z,.09),VB[2],.09)
pc,PB=front_cheek(1,3.66)
bolt(point(pc,PB,.50,.77,.07),PB[2],.105)
for s in (-1,1):
    sidebasis=((0,s,0),(-s*.1763,0,.98434),(s*.98434,0,.1763))
    center=(s*4.563,.92,3.44)
    panel(paneltrim,rect(2.35,2.50,.10),center,sidebasis,.025,.008)
    panel(panels,rect(2.29,2.44,.09),point(center,sidebasis,z=.024),sidebasis,.045,.018)
    for z in (-.68,-.23,.23,.68):
        panel(slots,rect(1.57,.20,.03),point(center,sidebasis,y=z,z=.071),sidebasis,.012,.003)
    for y in (-.94,.94):
        for z in (-1.03,1.03): bolt(point(center,sidebasis,y,z,.10),sidebasis[2],.10)
rear=(( -1,0,0),(0,-.1716,.9852),(0,.9852,.1716))
rc=(0,2.469,2.85)
panel(paneltrim,rect(4.25,2.02,.10),rc,rear,.025,.006)
panel(panels,rect(4.18,1.95,.09),point(rc,rear,z=.023),rear,.045,.018)
for x in (-1.87,1.87):
    for z in (-.76,.76): bolt(point(rc,rear,x,z,.09),rear[2],.105)
for s in (-1,1):
    seams.hose([(s*x,y,z) for x,y,z in ((2.20,-2.803,.96),(2.56,-2.151,3.91))],.012,4)
    seams.hose([(s*x,y,z) for x,y,z in ((2.20,2.813,.96),(2.56,2.287,3.91))],.012,4)

# Cabinet is an enclosure with a front/side window, a solid rear and cap.
# The master takes priority: rear pair of rails borders the side glass at mid-depth.
housing = part("Cabinet_Sand", "Sand")
housing.chamfered_prism([(3.99,2.20,-1.80,1.32,.20),
                        (4.10,2.20,-1.80,1.32,.20),
                        (4.66,2.10,-1.72,1.25,.16),
                        (4.80,2.08,-1.70,1.23,.16)])
housing.chamfered_prism([(8.96,2.08,-1.70,1.23,.16),
                        (9.20,2.10,-1.72,1.25,.16)])
housing.box((0,1.10,6.88),(4.12,.26,4.18),.12,segments=2)
for s in (-1,1):
    housing.box((s*1.98,.465,6.88),(.25,1.17,4.20),.12,segments=2)
    # Narrow corner pilaster behind each front yellow guard.
    housing.box((s*1.91,-1.52,6.88),(.28,.32,4.20),.08,segments=2)
for x in (-2.00,2.00):
    bolt((x,-1.80,4.30),r=.105)

cap = part("Cap_Charcoal", "Charcoal")
cap.chamfered_prism([(9.20,2.10,-1.73,1.26,.15),(9.25,2.13,-1.76,1.29,.15),
                    (9.54,2.13,-1.76,1.29,.15),(9.63,2.05,-1.68,1.21,.14),
                    (9.67,1.98,-1.61,1.14,.13)])
for x in (-1.68,1.68):
    bolt((x,-1.795,9.40),r=.14,depth=.10,mesh=largebolts)
    bolt((x,1.325,9.40),axis=(0,1,0),r=.14,depth=.10,mesh=largebolts)
    for y in (-1.37,.90):
        bolt((x,y,9.637),axis=(0,0,1),r=.075,depth=.04,mesh=largebolts)
for s in (-1,1):
    # Master shows one side fascia bolt, not the generated sides' two.
    bolt((s*2.16,.89,9.40),axis=(s,0,0),r=.125,depth=.08,mesh=largebolts)

frame = part("WindowFrame_Charcoal", "Charcoal")
# Dark chamber-facing surface visible behind the cyan column; outer rear stays sand.
frame.box((0,.958,6.84),(3.76,.02,4.08),0)
frame.box((0,-1.745,4.79),(2.71,.18,.26),.04,segments=1)
frame.box((0,-1.745,8.88),(2.71,.18,.26),.04,segments=1)
for x in (-1.30,1.30):
    frame.box((x,-1.745,6.84),(.17,.18,4.00),.035,segments=1)
window = part("Window_Glass", "Glass")
window.box((0,-1.80,6.84),(2.44,.018,3.86),0)
for s in (-1,1):
    frame.box((s*2.075,-.89,4.80),(.13,1.56,.22),.03,segments=1)
    frame.box((s*2.075,-.89,8.88),(.13,1.56,.22),.03,segments=1)
    for y in (-1.57,-.21):
        frame.box((s*2.075,y,6.84),(.13,.14,3.96),.025)
    window.box((s*2.10,-.89,6.84),(.018,1.24,3.84),0)

rails = part("SafetyRails_Yellow", "Yellow")
for s in (-1,1):
    rails.box((s*1.58,-1.89,6.86),(.48,.38,4.62),.12,segments=2)
    for z in (5.13,8.61):
        bolt((s*1.58,-2.11,z),r=.105,depth=.075,mesh=largebolts)
    rails.box((s*2.095,-.26,6.86),(.19,.48,4.52),.12,segments=2)
    for z in (5.13,8.61):
        bolt((s*2.22,-.26,z),axis=(s,0,0),r=.105,depth=.075,mesh=largebolts)

# Two stepped collar assemblies = four cylindrical bands. No orbit rings.
collars = part("CoreCollars_Metal", "Steel")
core_y=-.76
for z,r,d in ((5.07,.94,.31),(5.34,.86,.20),(8.18,.86,.20),(8.46,.94,.34)):
    collars.cylinder((0,core_y,z),r,d,sides=24,bevel=.035,smooth=True)
core = part("Anim_Core_Neon", "Cyan")
core_center=(0,core_y,6.76)
core.cylinder(core_center,.80,2.64,sides=40,bevel=.055,smooth=True)

hoses = part("Hoses_Charcoal", "Charcoal")
sockets = part("HoseSockets_Charcoal", "Charcoal")
ferrules = part("HoseCollars_Metal", "Collars")
for s in (-1,1):
    p0=(s*3.32,.64,6.05); p1=(s*3.32,.64,6.91)
    p2=(s*2.72,.64,7.59); p3=(s*2.08,.64,7.80)
    hoses.hose(k.cubic_bezier(p0,p1,p2,p3,14),.29,12)
    sockets.box((s*3.32,.64,5.98),(.86,.80,.22),.08,segments=2)
    ferrules.cylinder((s*3.32,.64,6.19),.34,.22,sides=12,bevel=.025)
    axis=Vector((s*.83,0,-.56))
    sockets.box((s*2.12,.64,7.77),(.20,.70,.68),.065,segments=2)
    sockets.cylinder((s*2.22,.64,7.72),.32,.32,axis,10,.025)
    ferrules.cylinder((s*2.39,.64,7.60),.34,.23,axis,12,.025)
    for yy in (.34,.94):
        bolt((s*3.83,yy,5.90),axis=(0,0,1),r=.09)

# Projecting intake reuses MK1's hood/jamb/guard/tray construction.
intake = part("IntakeHood_Sand", "Sand")
intake.loft([[(-1.65,-3.48,2.77),(1.65,-3.48,2.77),(1.65,-2.54,2.77),(-1.65,-2.54,2.77)],
             [(-1.60,-3.48,3.00),(1.60,-3.48,3.00),(1.50,-2.54,3.39),(-1.50,-2.54,3.39)]])
intake.bevel_edges(.12,2)
for x in (-1.53,1.53):
    intake.box((x,-2.94,2.13),(.13,1.01,1.24),.025)
opening=part("Intake_Recess","Recess")
opening.box((0,-2.80,2.14),(2.95,.04,1.29),.015)
guards=part("IntakeGuards_Yellow","Yellow")
for s in (-1,1):
    guards.box((s*1.94,-3.16,1.97),(.50,.64,2.10),.12,segments=2)
    bolt((s*1.94,-3.382,2.56),axis=(0,-.9662,-.2577),r=.105)
guards.v=[(x,y+.56*(3.02-z)/2.10,z) for x,y,z in guards.v]
flap=part("Anim_IntakeFlap_Charcoal","Charcoal")
flap.box((0,-3.08,1.53),(3.04,.95,.17),.055,segments=2)
flap_pivot=(0,-2.605,1.53)

indicator=part("IndicatorPanel_Charcoal","Charcoal")
IB=PB
icenter=Vector((2.75,0,2.28))
icenter.y=pc.y-(PB[2][0]*(icenter.x-pc.x)+PB[2][2]*(icenter.z-pc.z))/PB[2][1]
icenter+=Vector(PB[2])*.025
panel(indicator,rect(.70,1.27,.05),icenter,IB,.08,.02)
for x in (-.245,.245):
    for z in (-.51,.51):
        bolt(point(icenter,IB,x,z,.108),IB[2],.048,.035,8)
motions={
    "GEN_Anim_Core_Neon":(core_center,IDENT,"pulse brightness and uniform scale 1.0 to 1.035; local Z up","Core"),
    "GEN_Anim_IntakeFlap_Charcoal":(flap_pivot,IDENT,"hinge local X from 0 to +25 degrees; positive lowers front lip","IntakeFlap"),
}
for n,z in (("Low",-.26),("Medium",0),("Full",.26)):
    center=point(icenter,IB,y=z,z=.092)
    part("Indicator_"+n+"_Neon","Cyan").box(center,(.35,.11,.035),.012,basis=IB)
    motions["GEN_Indicator_"+n+"_Neon"]=(center,IB,"brightness enable bottom to top with power level","Indicator_"+n)

# No cap emitter strip exists in this reference; do not invent one.
objects=[]
for name,mesh in meshes.items():
    if not mesh.v: continue
    pivot,basis,_,_=motions.get(name,((0,0,0),IDENT,"",""))
    objects.append(mesh.finish(pivot,basis,MODEL_SCALE))
kit.finalize(objects, MODEL_SCALE)
# Orange paint is clipped to the actual final body triangles, same as MK1.
stripe=kit.paint_stripe(bpy.data.objects["GEN_Body_Sage"],materials["Orange"],asset,
                        1.56*MODEL_SCALE,1.96*MODEL_SCALE,2.19*MODEL_SCALE,MODEL_SCALE)
objects.append(stripe)
bpy.context.view_layer.update()
kit.deliver(HERE,REF,scene,asset,preview,objects,motions,MODEL_SCALE,flap_pivot)
