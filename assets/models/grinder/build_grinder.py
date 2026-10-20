"""Deterministic Blender 4.4 reconstruction. Run with run_grinder.py."""
MODEL_SCALE = 1.0  # Only uniform scale: one authored unit = one Roblox stud.

import sys
sys.dont_write_bytecode = True
import math
import json
import hashlib
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
FAMILY = HERE.parent / "shield-generator"
REF = HERE.parent.parent / "concepts" / "grinder-2026-10-19"
sys.path.insert(0, str(FAMILY))
sys.path.insert(0, str(HERE))
import gen_kit as k
import kit_grinder as g

QUICK = "--quick" in sys.argv
LIGHT = "--light" in sys.argv
GEOMETRY_ONLY = "--geometry-only" in sys.argv
COMPARE_ONLY = "--compare-only" in sys.argv
RES, SAMPLES = (448, 8) if QUICK else ((640, 24) if LIGHT else (900, 40))
VIEWS = ("front", "back", "left", "right", "top", "three-quarter")
DEPTH = 5.60
CX = -.61
FLOOR_SIZE = (4.04, 1.85, .12)
FLOOR_CENTER = (CX, -1.65, 2.19)
FLOOR_TOP = FLOOR_CENTER[2] + FLOOR_SIZE[2]/2
MOUTH_FRONT = FLOOR_CENTER[1] - FLOOR_SIZE[1]/2
MOUTH_REAR = FLOOR_CENTER[1] + FLOOR_SIZE[1]/2
AXLE_Y = -.20
ROLLER_Z = {"Top": 4.03, "Bottom": 2.93}
BAND_SPACING = .65
BAND_WIDTH = .27
ROOF_TOP = 5.15
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Right +X; front -Y; up +Z. One Blender unit = one stud."
scene["MODEL_SCALE"] = MODEL_SCALE
asset = k.make_collection("Grinder")
preview = k.make_collection("Grinder_Preview")
palette_source = json.loads((FAMILY/"palette.json").read_text())
materials = {}
for name, value in palette_source["materials"].items():
    materials[name] = k.material(name, value["srgb_hex"], value["RobloxMaterial"],
                                 .12 if value["RobloxMaterial"] == "Neon" else 0)
    if value["RobloxMaterial"] == "Neon":
        bs = next(n for n in materials[name].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bs.inputs["Coat Weight"].default_value = .65
        bs.inputs["Coat Roughness"].default_value = .1
k.write_json(HERE/"palette.json", {
    "inherits": "../shield-generator/palette.json",
    "inherits_sha256": hashlib.sha256((FAMILY/"palette.json").read_bytes()).hexdigest(),
    "materials": {}, "note": "No new colours. Exact inherited material names and sRGB values."})

meshes, motions, groups = {}, {}, {}
def part(name, colour):
    name = name if name.startswith("Runtime_") else "GRN_"+name
    meshes[name] = k.Mesh(name, materials[colour], asset)
    return meshes[name]

bolts = part("Fasteners_Metal", "PanelFasteners")
silver = part("Hardware_Metal", "Steel")
def bolt(center, axis=(0,0,1), radius=.095, depth=.065, mesh=bolts, sides=6):
    mesh.cylinder(center, radius, depth, axis, sides, .012, bevel_back=False)

plinth = part("Plinth_Charcoal", "Charcoal")
plinth.chamfered_prism([
    (0,4.20,-2.60,2.60,.46),(.43,4.20,-2.60,2.60,.46),
    (.51,4.12,-2.52,2.52,.42)])
feet = part("Feet_Charcoal", "Charcoal")
yellow = part("FootBolts_Yellow", "Yellow")
for x in (-3.82,3.82):
    for y in (-2.12,2.12):
        feet.loft([[(xx,yy,z) for xx,yy in k.chamfer_outline(x-w,x+w,y-d,y+d,c)]
                   for z,w,d,c in ((0,.68,.68,.18),(.47,.59,.59,.16),(.57,.51,.51,.14))])
        sign = math.copysign(1,y)
        pocket = []
        for w,d,c,dz in ((.58,.59,.16,-.07),(.56,.57,.15,0),(.52,.53,.13,.025),
                         (.39,.40,.11,.025),(.37,.38,.10,-.07)):
            pocket.append([(x+dx,y+sign*dy,.60+.26*(.53-dy)/1.06+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        feet.cylinder((x,y,.60),.23,.05,sides=12)
        yellow.cylinder((x,y,.69),.205,.17,sides=6,bevel=.025)

# Low casing: front fascia follows the mouth, rear shoulders support the drive.
body = part("Body_Sage", "Sage")
bottom_xy = [(-3.92,-1.30),(-3.18,-2.38),(-2.98,-2.52),(1.76,-2.52),
             (2.00,-2.34),(2.00,-1.30),(3.90,-1.30),(4.02,-1.04),(4.02,2.12),
             (3.78,2.36),(-3.78,2.36),(-4.02,2.12),(-4.02,-1.04)]
top_xyz = [(-3.58,-1.03,2.35),(-3.18,-2.10,2.18),(-2.98,-2.49,2.09),(1.76,-2.49,2.09),
           (2.00,-2.10,2.18),(2.00,-1.03,2.35),(3.58,-1.03,2.35),(3.77,-.80,2.40),(3.77,1.96,2.40),
           (3.53,2.20,2.40),(-3.53,2.20,2.40),(-3.77,1.96,2.40),(-3.77,-.80,2.40)]
body.loft([[(x,y,.50) for x,y in bottom_xy], top_xyz],cap=False)
# The fascia returns vertically before the shoulder, avoiding a twisted
# quad that would create a diagonal crease across the flat side panel.
body.add([(x,y,.50) for x,y in bottom_xy],[tuple(reversed(range(len(bottom_xy))))])
# A closed top ring routes around the horizontal floor rectangle. Each point
# projects to its nearest floor edge, so no shoulder polygon crosses the tray.
inner=[]
for x,y,z in top_xyz:
    inner.append((max(CX-FLOOR_SIZE[0]/2,min(CX+FLOOR_SIZE[0]/2,x)),
                  max(MOUTH_FRONT,min(MOUTH_REAR,y)),2.10))
for i in range(len(top_xyz)):
    j=(i+1)%len(top_xyz)
    poly=[]
    for p in (top_xyz[i],top_xyz[j],inner[j],inner[i]):
        if p not in poly: poly.append(p)
    if len(poly)>=3:
        body.add(poly,[tuple(range(len(poly)))])
body.add([(CX-FLOOR_SIZE[0]/2,MOUTH_FRONT,2.10),(CX+FLOOR_SIZE[0]/2,MOUTH_FRONT,2.10),
          (CX+FLOOR_SIZE[0]/2,MOUTH_REAR,2.10),(CX-FLOOR_SIZE[0]/2,MOUTH_REAR,2.10)],[(0,1,2,3)])
body.bevel_edges(.10,2)

# A separate clean box is the runtime intake floor. No edge bevel or rotation.
floor = part("Runtime_RSP_Hopper_DarkRubber", "Charcoal")
floor.box(FLOOR_CENTER, FLOOR_SIZE, bevel=0)
motions[floor.name] = (FLOOR_CENTER,g.IDENT,"Static horizontal intake floor; never animate.")
walls = part("HopperWalls_Sand", "Sand")
wall_profile = [(MOUTH_FRONT-.04,2.15),(MOUTH_FRONT-.04,2.44),
                (-2.22,2.94),(-.68,3.22),(-.60,2.30),(-2.22,2.18)]
for x in (CX-2.19,CX+2.19):
    walls.prism(wall_profile,x-.17,x+.17,"X")
walls.bevel_edges(.12,2)
rearstop = part("HopperRearStop_Charcoal", "Charcoal")
rearstop.box((CX,MOUTH_REAR+.02,2.29),(4.04,.12,.10),.015)

# Hazard lip does not extend above the floor surface.
lip = part("HazardLip_Charcoal","Charcoal")
lip.box((CX,MOUTH_FRONT,2.12),(4.04,.22,.24),.025)
hazard = part("HazardPaint_Yellow","Yellow")
# Clip a constant diagonal pattern onto the upper and front lip planes.
for i in range(9):
    x0 = CX-2.02+i*.51-.12
    poly = [Vector((x0,MOUTH_FRONT-.115,2.00)),Vector((x0+.28,MOUTH_FRONT-.115,2.00)),
            Vector((x0+.45,MOUTH_FRONT-.115,2.24)),Vector((x0+.17,MOUTH_FRONT-.115,2.24))]
    poly = g.clip_plane(g.clip_plane(poly,CX-2.02,0,True),CX+2.02,0,False)
    if len(poly)>2: hazard.add(poly,[tuple(range(len(poly)))])
    poly = [Vector((x0+.17,MOUTH_FRONT-.115,2.246)),Vector((x0+.45,MOUTH_FRONT-.115,2.246)),
            Vector((x0+.50,MOUTH_FRONT+.11,2.246)),Vector((x0+.22,MOUTH_FRONT+.11,2.246))]
    poly = g.clip_plane(g.clip_plane(poly,CX-2.02,0,True),CX+2.02,0,False)
    if len(poly)>2: hazard.add(poly,[tuple(range(len(poly)))])
stripseat = part("IntakeStripSeat_Charcoal","Charcoal")
stripseat.box((CX,MOUTH_FRONT-.02,1.91),(4.12,.16,.19),.035)
stripcenter = (CX,MOUTH_FRONT-.116,1.91)
strip = part("Anim_FrontStrip_Neon","Cyan")
strip.box(stripcenter,(4.04,.035,.105),.015)
motions[strip.name] = (stripcenter,g.IDENT,"Pulse emission; optional local X scale 1.0 to 1.015.")

cheeks = part("HousingCheeks_Sand","Sand")
profile = [(-.84,2.34),(-.84,3.05),(-.46,4.90),(-.29,ROOF_TOP),
           (1.43,ROOF_TOP),(1.61,4.90),(1.76,2.34)]
for x in (CX-2.01,CX+2.01):
    cheeks.prism(profile,x-.27,x+.27,"X")
cheeks.v=[(x+math.copysign(max(0,ROOF_TOP-z)*.075,x-CX),y,z) for x,y,z in cheeks.v]
cheeks.bevel_edges(.085,2)
roof = part("HousingRoof_Sand","Sand")
roof.box((CX,.57,4.90),(3.54,1.92,.50),.09,segments=2)
back = part("HousingBack_Sand","Sand")
back.box((CX,1.61,3.73),(3.55,.23,2.75),.06,segments=2)
opening = part("RollerOpening_Recess","Recess")
opening.box((CX,.73,3.53),(3.99,.12,2.40),.02)
for x in (CX-2.01,CX+2.01):
    for y in (-.05,1.15):
        bolt((x,y,5.21),radius=.12,depth=.12)
    for y,axis in ((-.85,(0,-1,0)),(1.78,(0,1,0))):
        bolt((x+math.copysign(.17,x-CX),y,2.58),axis,radius=.11,depth=.08)

bearings = part("Bearings_Charcoal","Charcoal")
for side in (-1,1):
    for z in ROLLER_Z.values():
        x = CX+side*(2.35+(ROOF_TOP-z)*.075)
        if side == 1:
            bearings.cylinder((2.22,AXLE_Y,z),.37,1.00,(1,0,0),16,.04)
            silver.cylinder((2.77,AXLE_Y,z),.235,.17,(1,0,0),8,.035)
        else:
            bearings.cylinder((x,AXLE_Y,z),.37,.20,(1,0,0),16,.04)
            silver.cylinder((x+side*.13,AXLE_Y,z),.235,.17,(1,0,0),8,.035)

for label,z in ROLLER_Z.items():
    pivot = (CX,AXLE_Y,z)
    drum = part("Anim_Roller_"+label+"_Charcoal","Charcoal")
    drum.cylinder(pivot,.385,3.50,(1,0,0),24,.045,smooth=True)
    drum.cylinder((CX+.15,AXLE_Y,z),.13,5.55,(1,0,0),12,0,smooth=True)
    for x in (CX-1.74,CX+1.74):
        drum.cylinder((x,AXLE_Y,z),.40,.11,(1,0,0),16,.02)
    teeth = part("Anim_Roller_"+label+"_Steel","Steel")
    for i in range(5):
        g.cog(teeth,(CX+(i-2)*BAND_SPACING,AXLE_Y,z),BAND_WIDTH,.40,.515,
              phase=0 if label=="Top" else math.pi/8)
    direction = 1 if label=="Top" else -1
    for mesh in (drum,teeth):
        motions[mesh.name]=(pivot,g.IDENT,f"Continuous spin about local X; sign {direction}; shared axle pivot.")
    groups[label]={"objects":[drum.name,teeth.name],"pivot_studs":[v*MODEL_SCALE for v in pivot],
                   "rotation_axis_local":"X","direction":direction,
                   "teeth_per_band":8,"bands_per_roller":5,
                   "band_spacing_studs":BAND_SPACING,"band_width_studs":BAND_WIDTH}

drive = part("DriveCover_Sand","Sand")
drive.prism([(-.17,2.48),(-.35,2.70),(-.35,4.30),(-.19,4.48),
             (.10,4.43),(.39,4.15),(1.30,2.96),(1.25,2.65),
             (.79,2.43),(.19,2.38)],2.35,2.62,"X")
drive.v=[(x,y-.28,z) for x,y,z in drive.v]
drive.bevel_edges(.09,2)
mounts = part("MotorMounts_Charcoal","Charcoal")
mounts.box((2.50,.30,2.43),(.67,1.04,.15),.04)
bolt((2.67,.42,2.67),(1,0,0),.11,.09)
motorcenter=(3.32,.93,3.11)
motor = part("Motor_Sage","Sage")
motor.cylinder(motorcenter,.65,1.26,(1,0,0),12,.085)
for x in (2.78,3.87):
    motor.cylinder((x,.93,3.11),.67,.10,(1,0,0),12,.025)
motor.box((3.32,.93,3.73),(.65,.61,.16),.05,segments=2)
mounts.box((3.32,.93,2.45),(1.40,1.30,.18),.045)
mounts.cylinder((2.53,.93,3.11),.33,.36,(1,0,0),12,.04)
mounts.box((2.37,.60,3.11),(.44,.72,.34),.025)
capcenter=(4.07,.93,3.11)
cap = part("Anim_MotorCap_Charcoal","Charcoal")
cap.cylinder(capcenter,.635,.26,(1,0,0),12,.075)
motions[cap.name]=(capcenter,g.IDENT,"Optional local X rotation if the installer treats this cap as a fan; reference face is plain.")
motorvents=part("MotorVents_Recess","Recess")
for z in (2.63,3.05,3.32):
    motorvents.box((3.32,.313,z),(.79,.025,.11),.025)
clamp=part("MotorClamp_Yellow","Yellow")
clamp.box((3.32,.28,2.61),(.46,.28,.24),.035)
for x in (2.77,3.87):
    for y in (.40,1.46):
        bolt((x,y,2.57),radius=.07,depth=.07,mesh=silver,sides=8)
for z in (2.65,3.57):
    bolt((4.03,.60,z),(0,-1,0),.055,.045)

hose=part("Hose_Charcoal","Charcoal")
socket=part("HoseSockets_Charcoal","Charcoal")
collar=part("HoseCollars_Metal","Collars")
hosepoints=k.cubic_bezier((2.49,.16,4.58),(3.36,.16,4.60),
                          (3.37,.83,4.44),(3.37,.83,3.84),12)
hose.hose(hosepoints,.185,12)
socket.cylinder((2.00,.16,4.58),.26,.90,(1,0,0),10,.025)
collar.cylinder((2.53,.16,4.58),.23,.18,(1,0,0),12,.025)
socket.box((3.37,.83,3.81),(.58,.55,.14),.045,segments=2)
collar.cylinder((3.37,.83,3.94),.235,.16,sides=12,bevel=.025)

# Raised vent panels and their recesses use the MK1 panel/fastener construction.
panels=part("ServicePanels_Sage","Sage")
seams=part("PanelSeams_Charcoal","Charcoal")
vents=part("VentSlots_Recess","Recess")
for s in (-1,1):
    basis=((0,s,0),(-s*.130,0,.9915),(s*.9915,0,.130))
    center=(s*3.88,.79,1.56)
    g.panel(seams,g.rect(1.92,1.22,.09),center,basis,.022,.008)
    g.panel(panels,g.rect(1.86,1.16,.08),g.point(center,basis,z=.022),basis,.045,.018)
    for zz in (-.31,0,.31):
        g.panel(vents,g.rect(1.36,.16,.06),g.point(center,basis,y=zz,z=.069),basis,.015,.004)
    for yy in (-.78,.78):
        for zz in (-.46,.46):
            bolt(g.point(center,basis,yy,zz,.09),basis[2],.075)
    seams.hose([(s*4.02,-.48,.56),(s*3.78,-.24,2.33)],.012,4)
    bolt((s*3.62,-1.13,2.16),(0,-1,0),.095,.07)
rear_basis=((-1,0,0),(0,-.084,.9965),(0,.9965,.084))
rearcenter=(CX,2.272,1.56)
g.panel(seams,g.rect(4.73,1.20,.10),rearcenter,rear_basis,.022,.008)
g.panel(panels,g.rect(4.67,1.14,.09),g.point(rearcenter,rear_basis,z=.021),rear_basis,.045,.018)
for x in (-2.13,2.13):
    for z in (-.43,.43):
        bolt(g.point(rearcenter,rear_basis,x,z,.09),rear_basis[2],.095)

indicator=part("IndicatorPanel_Charcoal","Charcoal")
icenter=(.12,-2.537,1.30)
g.panel(indicator,g.rect(.79,.88,.06),icenter,g.FRONT,.075,.02)
for x in (-.30,.30):
    for z in (-.34,.34):
        bolt(g.point(icenter,g.FRONT,x,z,.10),g.FRONT[2],.052,.035,mesh=silver,sides=8)
bar_names=[]
for label,z in (("Low",-.21),("Medium",0),("Full",.21)):
    c=g.point(icenter,g.FRONT,y=z,z=.09)
    bar=part("Indicator_"+label+"_Neon","Cyan")
    bar.box(c,(.34,.035,.10),.01)
    motions[bar.name]=(c,g.IDENT,"Sequential emission: Low, Medium, Full.")
    bar_names.append(bar.name)
gaugecenter=(1.15,-2.56,1.31)
rim=part("GaugeRim_Charcoal","Charcoal")
rim.ring(gaugecenter,[(.32,0),(.43,0),(.45,.045),(.45,.09),(.41,.13),(.34,.13)],g.FRONT,32)
face=part("GaugeFace_Sand","Sand")
face.cylinder(g.point(gaugecenter,g.FRONT,z=.085),.346,.035,(0,-1,0),32)
ticks=part("GaugeTicks_Charcoal","Charcoal")
for i in range(8):
    a=math.pi/2+i*math.tau/8
    a0=g.point(gaugecenter,g.FRONT,.28*math.cos(a),.28*math.sin(a),.111)
    a1=g.point(gaugecenter,g.FRONT,.329*math.cos(a),.329*math.sin(a),.111)
    ticks.hose([a0,a1],.008,4)
needle=part("GaugeNeedle_Charcoal","Charcoal")
g.panel(needle,[(-.018,-.055),(.025,-.025),(-.195,.24),(-.14,.03)],gaugecenter,g.FRONT,.119,0)
needle.cylinder(g.point(gaugecenter,g.FRONT,z=.12),.047,.025,(0,-1,0),12)
motions[needle.name]=(gaugecenter,g.FRONT,"Optional needle rotation about local Z; rest points upper-left as master.")

# Shorten only the lower casing by lowering its complete supported assembly.
# Circular fittings retain their shapes; floor, roof, rollers and pivots move
# together, preserving the .105 roof and .165 floor-to-tooth clearances.
DECK_DROP = .20
for name, mesh in meshes.items():
    if name in ("GRN_Plinth_Charcoal", "GRN_Feet_Charcoal", "GRN_FootBolts_Yellow"):
        continue
    mesh.v = [(x,y,z-DECK_DROP if z > .75 else z) for x,y,z in mesh.v]
for name,(pivot,basis,motion) in list(motions.items()):
    motions[name] = ((pivot[0],pivot[1],pivot[2]-DECK_DROP),basis,motion)
for group in groups.values():
    group["pivot_studs"][2] -= DECK_DROP*MODEL_SCALE
FLOOR_CENTER = (FLOOR_CENTER[0],FLOOR_CENTER[1],FLOOR_CENTER[2]-DECK_DROP)
FLOOR_TOP -= DECK_DROP
motorcenter = (motorcenter[0],motorcenter[1],motorcenter[2]-DECK_DROP)
ROOF_TOP -= DECK_DROP

objects=[]
for name,mesh in meshes.items():
    if not mesh.v: continue
    pivot,basis,_=motions.get(name,((0,0,0),g.IDENT,""))
    obj=mesh.finish(pivot,basis,MODEL_SCALE)
    g.finish_mesh(obj,smooth_radial=(name=="GRN_Hose_Charcoal" or name.endswith("_Charcoal") and "Roller_" in name))
    objects.append(obj)
bpy.context.view_layer.update()
stripe=part("Stripe_Orange","Orange")
g.surface_stripe(bpy.data.objects["GRN_Body_Sage"],stripe,.66,.93,MODEL_SCALE)
obj=stripe.finish(scale=MODEL_SCALE)
g.finish_mesh(obj)
objects.append(obj)
bpy.context.view_layer.update()

report=k.object_report(objects)
for row in report["objects"]:
    row["matrix_world"]=[list(r) for r in bpy.data.objects[row["name"]].matrix_world]
report["axis_convention"]=scene["AxisConvention"]
report["MODEL_SCALE"]=MODEL_SCALE
report["build_parameters"]={"resolution":RES,"samples":SAMPLES,"mask_samples":min(SAMPLES,4),"denoising":False,"threads":2}
report["source_sha256"]={p.name:hashlib.sha256(p.read_bytes()).hexdigest()
                         for p in (HERE/"build_grinder.py",HERE/"kit_grinder.py",HERE/"run_grinder.py",FAMILY/"gen_kit.py",FAMILY/"palette.json")}
report["family_materials"]={name:{"material_name":m.name,"srgb_hex":m["sRGBHex"],"RobloxMaterial":m["RobloxMaterial"]}
                             for name,m in materials.items()}
report["hopper_floor"]={"name":floor.name,"size_studs":[v*MODEL_SCALE for v in FLOOR_SIZE],
                        "center_studs":[round(v*MODEL_SCALE,6) for v in FLOOR_CENTER],"top_z_studs":round(FLOOR_TOP*MODEL_SCALE,6),
                        "rotation_euler":[0,0,0],"clean_box":True}
report["proportions"]={"plinth_height":.51,"body_shoulder_top":2.20,
                      "body_height_above_plinth":1.70,"housing_bottom":2.14,
                      "housing_top":4.95,"housing_height":2.81,"housing_depth":2.60,
                      "mouth_width":FLOOR_SIZE[0],"mouth_depth":FLOOR_SIZE[1],
                      "roof_to_teeth_clearance":.105,"floor_to_teeth_clearance":.165}
print("MESH REPORT",json.dumps({key:report[key] for key in ("object_count","triangles","dimensions")}),flush=True)
if report["triangles"] > 12000:
    print("BUDGET DETAIL",json.dumps({r["name"]:r["triangles"] for r in report["objects"]}),flush=True)
assert report["triangles"] <= 12000, report["triangles"]
assert abs(report["dimensions"][0]-9*MODEL_SCALE)<1e-4,report["dimensions"]
assert report["bounds_min"][2] >= -1e-6
assert all(len(o.data.materials)==1 for o in objects)
assert all(r["zero_area_triangles"]==0 for r in report["objects"]),[(r["name"],r["zero_area_triangles"]) for r in report["objects"] if r["zero_area_triangles"]]
assert all(o.name.startswith("GRN_") or o.name==floor.name for o in objects)

def box_marker(name,center,size,purpose):
    return {"name":name,"shape":"box","center_studs":[round(v*MODEL_SCALE,6) for v in center],
            "size_studs":[round(v*MODEL_SCALE,6) for v in size],"rotation_euler_radians":[0,0,0],"purpose":purpose}
markers={"axis_convention":scene["AxisConvention"],
         "Roblox_install_note":"Coordinates here are Blender coordinates. Installer must align the imported model so Blender front -Y becomes Roblox front -Z, and +Z becomes Roblox +Y. Resolve positions from the actual imported root basis; this JSON does not assume an unverified importer transform.",
         "created_by":"Installer; metadata only, not exported geometry.",
         "VisualHitbox":box_marker("VisualHitbox",(CX,FLOOR_CENTER[1],FLOOR_TOP+.55),(FLOOR_SIZE[0],FLOOR_SIZE[1],1.10),
                                  f"Open hopper intake from floor Z={FLOOR_TOP:.2f}; CanCollide=false."),
         "Collision":[box_marker("Collision_Base",(0,0,.95),(7.70,4.70,1.90),"Below intake floor; does not block intake."),
                      box_marker("Collision_RollerHousing",(CX,.53,3.51),(5.10,2.50,2.82),"Behind hopper rear; encloses roller housing."),
                      box_marker("Collision_Motor",motorcenter,(1.76,1.35,1.35),"Right-rear motor only.")],
         "Root":{"name":"Root","shape":"point","position_studs":[0,0,0],"purpose":"PrimaryPart origin; non-colliding; do not lower model below ground."},
         "Prompt":{"name":"Prompt","optional":True,"shape":"point","position_studs":[CX*MODEL_SCALE,(MOUTH_FRONT-.2)*MODEL_SCALE,1.6*MODEL_SCALE],
                   "purpose":"Optional front label; no game logic authored."}}
# Collision boxes must not overlap the open volume above the floor.
hit=markers["VisualHitbox"]
def overlap(a,b):
    return all(abs(a["center_studs"][i]-b["center_studs"][i]) <
               (a["size_studs"][i]+b["size_studs"][i])*.5-1e-6 for i in range(3))
assert not any(overlap(hit,c) for c in markers["Collision"])
k.write_json(HERE/"markers.json",markers)
pivots={"axis_convention":scene["AxisConvention"],
        "rest_pose":"All animation removed before blend/export; transforms are Blender local-to-world.",
        "objects":[k.pivot_record(bpy.data.objects[name],motion) for name,(_,_,motion) in motions.items() if name!=floor.name],
        "animation_groups":groups,"followers":{},
        "Roblox_import_note":"FBX and GLB origins verified by Blender reimport. pivots.json is authoritative; Studio intentionally excluded."}
k.write_json(HERE/"pivots.json",pivots)
k.write_json(HERE/"mesh-report.json",report)

# Two CPU threads, no denoiser, light preview renders while other jobs run.
scene.render.engine="CYCLES"
scene.cycles.samples=SAMPLES
scene.cycles.use_denoising=False
scene.render.resolution_x=RES
scene.render.resolution_y=RES
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.image_settings.color_mode="RGBA"
scene.render.film_transparent=True
scene.view_settings.view_transform="Standard"
scene.view_settings.look="None"
scene.world=bpy.data.worlds.new("GRN_PreviewWorld")
scene.world.use_nodes=True
bg=next(n for n in scene.world.node_tree.nodes if n.type=="BACKGROUND")
bg.inputs["Color"].default_value=(.70,.70,.70,1)
bg.inputs["Strength"].default_value=.70
for name,loc,energy,size in (("Key",(-7,-10,10),1500,8),("Fill",(7,-2,10),350,7),("Rim",(0,8,13),400,6)):
    data=bpy.data.lights.new("GRN_Light_"+name,"AREA")
    data.energy=energy*MODEL_SCALE**2
    data.shape="DISK"
    data.size=size*MODEL_SCALE
    o=bpy.data.objects.new(data.name,data)
    preview.objects.link(o)
    o.location=Vector(loc)*MODEL_SCALE
    k.aim(o,Vector((0,0,3.3))*MODEL_SCALE)
camera_specs={
    "front":(0,0,(0,0,2.65),10.3),"back":(180,0,(0,0,2.65),10.3),
    "left":(-90,1.5,(0,0,2.65),8.1),"right":(90,1.5,(0,0,2.65),8.1),
    "top":(0,90,(0,0,0),10.3),"three-quarter":(24,8,(0,-.1,2.55),12.5)}
cameras={name:k.camera(preview,"Grinder_"+name,Vector(target)*MODEL_SCALE,az,el,scale*MODEL_SCALE)
         for name,(az,el,target,scale) in camera_specs.items()}
for cam in cameras.values():
    cam.name=cam.name.replace("GEN_","GRN_")
master=cameras["three-quarter"]
target=Vector(camera_specs["three-quarter"][2])*MODEL_SCALE
master.location=target+(master.location-target)*.75
master.data.type="PERSP"
master.data.lens=78

def render(name,path=None):
    scene.camera=cameras[name]
    scene.render.filepath=str(path or HERE/("render-"+name+".png"))
    bpy.ops.render.render(write_still=True)

differences=[
    "MK1's exact muted Sand, Yellow and Orange differ visibly from the warmer, brighter grinder reference.",
    "The requested 4.04-stud mouth follows the front elevation. The master's mouth is substantially wider relative to its plinth; both cannot be reproduced by this one rigid model.",
    "The master-prioritized low body and shorter housing reduce total height to 5.07 studs. The front implies about 6.55 and back about 7.00; their silhouettes regress rather than matching exactly.",
    "The 5.60-stud depth prioritizes the master's shallow plinth; the top reference implies about 7.40, and its silhouette regresses.",
    "The housing/mouth assembly remains narrower relative to the base than in the master; cheek slopes, roof depth and hopper ramp profiles remain approximate.",
    "Five steel bands per roller are counted from both master and front, with 0.65-stud center spacing. Tooth chamfers and silver highlight shapes remain approximate; eight teeth around hidden circumference are a reconstruction assumption.",
    "The right drive cover is moved forward and its two caps exposed, but its banana outline, motor silhouette and hose arc still do not register exactly with the master.",
    "Gauge points upper-left as master; front reference points upper-right, about 90 degrees different.",
    "The hopper floor is a horizontal box per the runtime contract; reference shading suggests a slope in some views.",
    "Foot nests, plinth corner cuts, front panel seam locations, grille slot ends, gauge/indicator placement and screw offsets remain approximate.",
    "Fine chamfer highlights, collar transitions, surface shading and shadow falloff do not reproduce the references."
]
if not GEOMETRY_ONLY:
    comparisons={"method":{"alignment":"MK1 uniform longest-dimension silhouette fit and centering. No image warp, contour fit, dilation or view-dependent mesh.",
                          "reference_mask":"MK1 saturation/darkness and small-hole method, with bright blue-gray backdrop pixels neutralized before segmentation.",
                          "raw_MK1":"Unmodified gen_kit.compare outputs retained under raw-mk1/ and raw_MK1_views; cool reference background is not neutral.",
                          "model_mask":"Rendered alpha > .5, no ground or shadows.",
                          "limits":"IoU measures outline, not details; not proof of exact identity."},
                 "views":{},"raw_MK1_views":{},"camera_parameters":camera_specs,
                 "camera_projection":{v:("perspective; distance 30; lens 78mm" if v=="three-quarter" else "orthographic") for v in VIEWS},
                 "exact_reference_match":False,"remaining_visible_differences":differences,
                 "source_sha256":report["source_sha256"]}
    baseline=json.loads((HERE/"before-fix/compare.json").read_text(encoding="utf8"))
    comparisons["before_fix"]={"source":"before-fix/compare.json",
                              "views":{n:baseline["views"][n]["silhouette_iou"] for n in VIEWS},
                              "camera_parameters":baseline["camera_parameters"]}
    raw=HERE/"raw-mk1"
    raw.mkdir(exist_ok=True)
    scene.cycles.samples=min(SAMPLES,4)
    for name in VIEWS:
        render(name)
        comparisons["views"][name]=g.comparison(REF/("view-"+name+".png"),HERE/("render-"+name+".png"),HERE/("compare-"+name+".png"),name)
        comparisons["raw_MK1_views"][name]=g.comparison(REF/("view-"+name+".png"),HERE/("render-"+name+".png"),raw/("compare-"+name+".png"),name,legacy=True)
        assert comparisons["views"][name]["render_not_clipped"]
        print("COMPARE",name,comparisons["views"][name]["silhouette_iou"],"RAW",comparisons["raw_MK1_views"][name]["silhouette_iou"],flush=True)
    # Separate geometry improvement from camera changes, using the old camera
    # literally on the new mesh. No image warp or view-specific geometry.
    old_camera_state=(master.location.copy(),master.rotation_euler.copy(),master.data.lens)
    old_target=Vector((0,-.1,3.25))
    a,e=math.radians(23),math.radians(8)
    master.location=old_target+Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))*50
    k.aim(master,old_target)
    master.data.lens=145
    render("three-quarter",HERE/"render-before-camera.png")
    comparisons["master_at_before_camera"]=g.comparison(
        REF/"view-three-quarter.png",HERE/"render-before-camera.png",
        HERE/"compare-before-camera.png","three-quarter-before-camera")
    master.location,master.rotation_euler,master.data.lens=old_camera_state
    comparisons["all_views_pass_0_92"]=all(r["passes_0_92"] for r in comparisons["views"].values())
    k.write_json(HERE/"compare.json",comparisons)
    if COMPARE_ONLY:
        bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"iteration.blend"))
        print("COMPARISON COMPLETE",flush=True)
        sys.exit(0)
    scene.cycles.samples=SAMPLES
    ground=k.Mesh("GRN_Preview_Ground",k.material("PreviewGray","#DBDBDB","SmoothPlastic"),preview)
    ground.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
    ground.finish(scale=MODEL_SCALE)
    for name in VIEWS:
        render(name,HERE/("beauty-"+name+".png"))
        g.comparison(REF/("view-"+name+".png"),HERE/("beauty-"+name+".png"),
                     HERE/("compare-"+name+".png"),name,mask_path=HERE/("render-"+name+".png"))
        g.comparison(REF/("view-"+name+".png"),HERE/("beauty-"+name+".png"),
                     raw/("compare-"+name+".png"),name,legacy=True,mask_path=HERE/("render-"+name+".png"))
    tile=450
    sheet=np.full((2*(tile+50),3*tile,3),214,np.uint8)
    for i,name in enumerate(VIEWS):
        xx=(i%3)*tile; yy=(i//3)*(tile+50)
        k.label(sheet,"GRINDER / "+name,xx+12,yy+17,2)
        sheet[yy+50:yy+50+tile,xx:xx+tile]=k.resize(g.gray(k.load_image(HERE/("beauty-"+name+".png"))),tile,tile)
    k.save_png(HERE/"grinder-sheet.png",sheet)
    k.save_png(HERE/"grinder-three-quarter.png",g.gray(k.load_image(HERE/"beauty-three-quarter.png")))

    rest={o.name:(o.location.copy(),o.rotation_euler.copy(),o.scale.copy()) for o in objects}
    animated=[bpy.data.objects[n] for n in [*bar_names,strip.name]]
    originals={o.name:o.data.materials[0] for o in animated}
    for o in animated:
        o.data.materials[0]=o.data.materials[0].copy()
    frames=(1,9,17,25)
    for i,frame in enumerate(frames):
        for group in groups.values():
            for name in group["objects"]:
                o=bpy.data.objects[name]
                o.rotation_euler.x=math.radians(i*17)*group["direction"]
                o.keyframe_insert("rotation_euler",frame=frame)
        o=bpy.data.objects[cap.name]
        o.rotation_euler.x=math.radians(i*31)
        o.keyframe_insert("rotation_euler",frame=frame)
        for j,o in enumerate(animated):
            bs=next(n for n in o.data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED")
            strength=(.1+.6*i/3) if j==3 else (.75 if i>j else 0)
            bs.inputs["Emission Strength"].default_value=strength
            bs.inputs["Emission Strength"].keyframe_insert("default_value",frame=frame)
            bs.inputs["Base Color"].default_value=originals[o.name].diffuse_color if j==3 or i>j else (.004,.012,.012,1)
            bs.inputs["Base Color"].keyframe_insert("default_value",frame=frame)
    anim=np.full((425,4*400,3),216,np.uint8)
    demo=[]
    oldres=(scene.render.resolution_x,scene.render.resolution_y)
    scene.render.resolution_x=400; scene.render.resolution_y=400
    for i,frame in enumerate(frames):
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        row={"frame":frame,"rollers":{}}
        for label,group in groups.items():
            row["rollers"][label]=[{"name":n,"angle_degrees":math.degrees(bpy.data.objects[n].rotation_euler.x),
                                   "pivot":list(bpy.data.objects[n].matrix_world.translation)} for n in group["objects"]]
        row["bar_emission"]=[next(n for n in bpy.data.objects[name].data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED").inputs["Emission Strength"].default_value for name in bar_names]
        demo.append(row)
        render("three-quarter",HERE/f"anim-frame-{frame:02d}.png")
        k.label(anim,"FRAME "+str(frame)+" / "+str(i*17)+" DEG",i*400+10,9,2)
        anim[25:425,i*400:(i+1)*400]=g.gray(k.load_image(HERE/f"anim-frame-{frame:02d}.png"))
    k.save_png(HERE/"anim-check.png",anim)
    scene.render.resolution_x,scene.render.resolution_y=oldres
    for o in objects:
        o.animation_data_clear()
        o.location,o.rotation_euler,o.scale=rest[o.name]
    for o in animated:
        temp=o.data.materials[0]
        temp.node_tree.animation_data_clear()
        o.data.materials[0]=originals[o.name]
        bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    scene.frame_set(1)
    bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=demo
    assert all(np.allclose(d["pivot"],groups[label]["pivot_studs"],atol=1e-6)
               for row in demo for label,ds in row["rollers"].items() for d in ds)
    pivots["demo_pivots_stationary"]=True
    k.write_json(HERE/"pivots.json",pivots)

scene.camera=cameras["three-quarter"]
for o in bpy.context.selected_objects: o.select_set(False)
for o in objects: o.select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects["GRN_Body_Sage"]
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"Grinder.blend"))
bpy.ops.export_scene.fbx(filepath=str(HERE/"Grinder.fbx"),use_selection=True,
                         object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",
                         bake_anim=False,add_leaf_bones=False,axis_forward="-Y",axis_up="Z",
                         apply_unit_scale=False,global_scale=1.0,path_mode="AUTO",use_custom_props=True)
bpy.ops.export_scene.gltf(filepath=str(HERE/"Grinder.glb"),export_format="GLB",
                          use_selection=True,export_apply=True,export_yup=True,export_animations=False,
                          export_extras=True,export_materials="EXPORT",export_normals=True)
roundtrips={}
for ext in ("fbx","glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext=="fbx": bpy.ops.import_scene.fbx(filepath=str(HERE/"Grinder.fbx"),use_custom_normals=True)
    else: bpy.ops.import_scene.gltf(filepath=str(HERE/"Grinder.glb"))
    imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    r=k.object_report(imported)
    source={o["name"]:o for o in report["objects"]}
    dest={o["name"]:o for o in r["objects"]}
    checks={"object_count":len(imported)==report["object_count"],"names":set(source)==set(dest),
            "total_triangles":r["triangles"]==report["triangles"],
            "per_object_triangles":all(n in dest and source[n]["triangles"]==dest[n]["triangles"] for n in source),
            "bounds":all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ("bounds_min","bounds_max")),
            "origins":all(np.allclose(source[n]["origin"],dest[n]["origin"],atol=2e-4) for n in source),
            "world_matrices_and_local_axes":all(np.allclose(source[n]["matrix_world"],np.array(bpy.data.objects[n].matrix_world),atol=2e-4) for n in source),
            "runtime_floor_unit_scale":np.allclose(list(bpy.data.objects[floor.name].scale),[1,1,1],atol=1e-6),
            "runtime_floor_identity_rotation":np.allclose(np.array(bpy.data.objects[floor.name].matrix_world.to_3x3()),np.eye(3),atol=1e-6),
            "single_material":all(len(o.data.materials)==1 for o in imported),
            "material_names":all(source[n]["materials"]==dest[n]["materials"] for n in source),
            "no_actions":len(bpy.data.actions)==0}
    roundtrips[ext]={"checks":checks,"object_count":r["object_count"],"triangles":r["triangles"],
                     "dimensions":r["dimensions"],"objects":r["objects"]}
    print("ROUNDTRIP",ext,json.dumps(checks),flush=True)
    assert all(checks.values())
report["export_roundtrips"]=roundtrips
report["export_axis_conventions"]={"fbx":"Z up, -Y forward, unit scaling disabled.",
    "glb":"Standard glTF Y up. Blender importer restores Z up. Roblox installation not tested."}
bpy.ops.wm.open_mainfile(filepath=str(HERE/"Grinder.blend"))
bpy.context.view_layer.update()
saved=[o for o in bpy.data.collections["Grinder"].objects if o.type=="MESH"]
restchecks={"no_actions":len(bpy.data.actions)==0,"no_object_animation":all(o.animation_data is None for o in saved),
            "no_material_animation":all(not m.node_tree or m.node_tree.animation_data is None for m in bpy.data.materials),
            "no_modifiers":all(len(o.modifiers)==0 for o in saved),
            "rest_matrices_match_pivots":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"])}
assert all(restchecks.values())
report["rest_pose_checks"]=restchecks
k.write_json(HERE/"mesh-report.json",report)
if not GEOMETRY_ONLY:
    rows="\n".join(f"| {n} | {comparisons['before_fix']['views'][n]:.6f} | {comparisons['views'][n]['silhouette_iou']:.6f} | {comparisons['raw_MK1_views'][n]['silhouette_iou']:.6f} |" for n in VIEWS)
    diff="\n".join("- "+s for s in differences)
    (HERE/"README.md").write_text(f"""# Ore grinder — measured reconstruction

Status: fix pass built and export-verified. Exact-reference identity is NOT claimed.
All silhouette views pass 0.92: {comparisons['all_views_pass_0_92']}.

## Size and mesh

Bounds: {report['bounds_min']} to {report['bounds_max']} studs.
Dimensions X/Y/Z: {report['dimensions']}. {report['triangles']:,} triangles,
{report['object_count']} mesh objects in `Grinder`, one material per object.
Origin (0,0,0) at base centre; front -Y, up +Z; one unit per stud.
`Grinder_Preview` cameras/lights are excluded from exports.

## Fix pass measurements

Width stays 9.00. Depth 7.50 -> 5.60, overall height 6.61 -> 5.07.
Plinth height .79 -> .51; front corner cuts 1.35 -> .46.
Body shoulder top 3.27 -> 2.20; body above plinth 2.48 -> 1.70.
Housing height 3.35 -> 2.81 and depth 3.18 -> 2.60.
Mouth width 5.50 -> 4.04 and depth 2.80 -> 1.85.
These are authored dimensions fitted to the master, not calibrated 3D
measurements from a single perspective image. The front-derived mouth is
preserved explicitly; incompatible height/depth evidence is documented in
`reference-parts.md`.

The tray side walls rise toward the rear. The yellow/black lip and separate
cyan strip both span the mouth. The right drive plate, two exposed caps,
motor and hose were resized/repositioned; the hose socket now overlaps the
housing. Five bands per drum use .65 center spacing, .27 width and steel
faces over charcoal drums. Plinth/feet retain separate single-material meshes.

## Reference comparisons

| View | Before IoU | After IoU | After raw MK1 IoU |
|---|---:|---:|---|
{rows}

Before evidence is preserved under `before-fix/`. The master camera changed
from azimuth/elevation 23/8, distance 50, lens 145 to 24/8, distance 30,
lens 78. On the literal old camera the new mesh scores
{comparisons['master_at_before_camera']['silhouette_iou']:.6f}; see
`compare-before-camera.png`. Geometry is identical for every view.
Front/back/top regressions are retained, not hidden or rescaled separately.

Comparisons use MK1's uniform bounding-box alignment and raster IoU. The
references have a cool blue background; the unmodified MK1 saturation test
counts parts of that backdrop as object. Both scores and masks are retained.
The only segmentation adaptation neutralizes bright blue-gray background
pixels before the same MK1 mask routine. No contour fitting, image stretching
or mask dilation is used. See `compare.json`, `compare-*.png`, `mask-*.png`
and `raw-mk1/`. IoU says nothing about detail or colour identity.

## Runtime and animation contract

`Runtime_RSP_Hopper_DarkRubber` is one unrotated box:
size {report['hopper_floor']['size_studs']}, centre {report['hopper_floor']['center_studs']},
top Z={report['hopper_floor']['top_z_studs']}. No walls or other geometry merged.
`markers.json` contains VisualHitbox, three Collision boxes, Root and optional
Prompt. They are metadata, not meshes. Collision boxes do not intersect the
hopper volume. No Studio installation or gameplay behavior was tested.

Top and bottom rollers each have separate Charcoal and Steel objects sharing
an axle pivot with local X along the axle. Five bands per roller are visible
in both authoritative images; eight teeth around each band is the reconstruction
assumption for the hidden circumference.
Top +X and bottom -X counter-rotate, drawing into the +Y nip. `pivots.json` uses MK1 object records plus
`animation_groups`, with four-frame keyframed proof in `anim-check.png`.
Motor cap, three indicator bars, front cyan strip and gauge needle are separate.
All keys and actions were removed before saving the rest pose.

## Family construction and exports

`gen_kit.py` is imported read-only through sys.path. Exact MK1 material names,
sRGB values, bevel primitives, splayed foot nests, hex bolts, collared hose,
surface-clipped stripe, indicator construction and export flags are reused.
`palette.json` lists zero new colours. FBX and GLB reimports verify object
count/names, per-object and total triangles, bounds, origins, complete world
matrices/local axes, runtime floor identity rotation/unit scale, material names
and the single-material rule. Detailed evidence: `mesh-report.json`.

## Remaining differences

{diff}

Full source hierarchy and prompt/image conflicts: `reference-parts.md`.

## Rebuild

```powershell
python -B assets/models/grinder/run_grinder.py
```

`--quick --compare-only`: 448px, 8 samples, six diagnostic views.
`--light`: 640px, 24 samples; used for this fix pass and export verification.
Default: 900px, 40 samples, two CPU threads, no denoiser. Animation tiles 400px.
Transparent silhouette passes use four samples; presentation renders use the
full sample count. Current artifact settings are in `mesh-report.json`.
`--geometry-only`: export and roundtrip verification, does not refresh renders.
All caches, logs, temp files and outputs stay in this folder.
`--camera-fit` checks 18 camera poses at 224px/one sample on `iteration.blend`;
it never deforms geometry and does not write exports.

Sources: supplied brief, reference PNGs, `build_grinder.py`, `kit_grinder.py`,
inherited `../shield-generator/gen_kit.py` and `palette.json`, generated reports.
No commit, Studio, source, docs or shared-helper edits.
""",encoding="utf8")
print("GRINDER BUILD COMPLETE",flush=True)
