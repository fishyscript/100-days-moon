"""Reference reconstruction, rigid articulation and export verification, Blender 4.4."""
MODEL_SCALE = 1.0  # One authored Blender unit = one stud. All dimensions scale here.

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
FAMILY = HERE.parent / "shield-generator"
sys.path.insert(0, str(FAMILY))
sys.path.insert(0, str(HERE))
import gen_kit as k
import kit_fab as f

REF = HERE.parent.parent / "concepts" / "fabricator-2026-10-19"
QUICK = "--quick" in sys.argv
GEOMETRY_ONLY = "--geometry-only" in sys.argv
COMPARE_ONLY = "--compare-only" in sys.argv
RES = 512 if QUICK else 800
SAMPLES = 8 if QUICK else 32
VIEWS = ("front", "back", "left", "right", "top", "three-quarter")
S = MODEL_SCALE
HEIGHT = 7.47
DEPTH = 6.80
PLATE_TOP = 2.48
PLATE_THICKNESS = .27
DECK_TOP = 2.10
PLATE_CENTRE = (0, -.70, PLATE_TOP)
source_files = [Path(__file__), HERE/"run_fabricator.py", HERE/"kit_fab.py",
                FAMILY/"gen_kit.py", FAMILY/"palette.json"]
source_hashes = {p.relative_to(HERE.parent).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                 for p in source_files}
baseline=json.loads((HERE/"before-fixpass"/"compare.json").read_text())
baseline_mesh=json.loads((HERE/"before-fixpass"/"mesh-report.json").read_text())
assert source_hashes["shield-generator/gen_kit.py"]==baseline["source_sha256"]["shield-generator/gen_kit.py"]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Blender studs: right +X, front -Y, up +Z; ground origin (0,0,0). Roblox mapping (X,Y,Z)=(Blender X,Blender Z,-Blender Y)."
scene["MODEL_SCALE"] = S
asset = k.make_collection("Fabricator")
preview = k.make_collection("Fabricator_Preview")
palette = json.loads((FAMILY/"palette.json").read_text())
materials = {}
for name, row in palette["materials"].items():
    materials[name] = k.material(name, row["srgb_hex"], row["RobloxMaterial"],
                                 .12 if row["RobloxMaterial"] == "Neon" else 0)
    if row["RobloxMaterial"] == "Neon":
        bs = f.bsdf(materials[name])
        bs.inputs["Coat Weight"].default_value = .65
        bs.inputs["Coat Roughness"].default_value = .1
k.write_json(HERE/"palette.json", {"inherits": "../shield-generator/palette.json",
    "inherited_sha256": source_hashes["shield-generator/palette.json"],
    "materials": {}, "note": "No new colours. Exact MK1 names, sRGB values and material settings."})

meshes, groups, objects = {}, {}, []
counts = {}


def part(role, colour, group=None, exact=None):
    name = exact or ("FAB_Anim_" if group else "FAB_")+role+"_"+("Neon" if colour == "Cyan" else colour)
    if name not in meshes:
        meshes[name] = k.Mesh(name, materials[colour], asset)
        if group:
            groups[group]["members"].append(name)
    return meshes[name]


def group(name, pivot, parent=None, axis="X", limits=(-35, 35), basis=f.HINGE, kind="hinge"):
    groups[name] = {"members": [], "pivot": tuple(pivot), "basis": basis, "parent": parent,
                    "axis": axis, "limits": limits, "kind": kind}


def bolt(mesh, p, axis=(0,-1,0), radius=.085, length=.06):
    mesh.cylinder(p, radius, length, axis, 6, .012, bevel_back=False)


def tapered(mesh, layers):
    mesh.loft([[(x,y,z) for x,y in k.chamfer_outline(x0,x1,y0,y1,c)]
               for z,x0,x1,y0,y1,c in layers])


static_bolts = part("PanelBolts", "PanelFasteners")
steel_bolts = part("BrightBolts", "Bolts")
recess = part("Recesses", "Recess")
seams = part("PanelSeams", "Charcoal")

# MK1 thick stepped plinth, chamfered foot nests and one yellow hex cap per foot.
plinth = part("Plinth", "Charcoal")
def bow_outline(w, front, rear, inset=0):
    """Flat central bow with swept shoulders, traced from the top reference."""
    return [(-2.0,front),(2.0,front),(w-.55,front+.74),
            (w,front+1.22),(w,rear-.42),(w-.42,rear),
            (-w+.42,rear),(-w,rear-.42),(-w,front+1.22),(-w+.55,front+.74)]

def bow_loft(mesh,layers):
    mesh.loft([[(x,y,z) for x,y in bow_outline(w,front,rear)]
               for z,w,front,rear in layers])

bow_loft(plinth,[(0,6.18,-3.40,3.12),(.66,6.18,-3.40,3.12),
                  (.78,6.12,-3.34,3.06),(.84,6.03,-3.25,2.97)])
feet = part("Feet", "Charcoal")
footbolts = part("FootBolts", "Yellow")
for x in (-5.78,5.78):
    for y in (-2.62,2.62):
        tapered(feet,[(0,x-.72,x+.72,y-.78,y+.78,.19),
                      (.50,x-.66,x+.66,y-.69,y+.69,.18),
                      (.65,x-.55,x+.55,y-.57,y+.57,.15)])
        sign = math.copysign(1,y)
        pocket = []
        for w,d,c,dz in ((.65,.68,.18,-.08),(.63,.65,.17,0),
                         (.59,.61,.15,.035),(.45,.46,.12,.035),(.43,.44,.11,-.08)):
            pocket.append([(x+dx,y+sign*dy,.64+.28*(.61-dy)/1.22+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        feet.cylinder((x,y,.65),.245,.06,sides=12)
        footbolts.cylinder((x,y,.77),.222,.20,sides=6,bevel=.025)
counts["feet"] = counts["yellow_foot_hex_caps"] = 4

# Central recessed bay and two side pods. The sloped front shoulders meet the
# elevated turret ledges; the plate remains visibly above the original 1.3 brief.
body = part("Body", "Sage")
bow_loft(body,[(.80,6.02,-3.16,2.94),
               (1.83,5.66,-3.04,2.82),(1.97,5.60,-2.96,2.74)])
pods = part("SidePods", "Sage")
for sign in (-1,1):
    bottom = [(2.48,-3.06,.84),(5.50,-2.42,.84),(5.96,-1.96,.84),
              (5.96,2.48,.84),(5.50,2.94,.84),(2.48,2.94,.84)]
    top = [(2.65,-1.22,3.38),(5.12,-.96,3.38),(5.38,-.62,3.38),
           (5.38,2.40,3.38),(5.12,2.66,3.38),(2.65,2.66,3.38)]
    # Inner lip is low in front and rises toward the turret platform.
    for row in (bottom,top):
        for i,(x,y,z) in enumerate(row): row[i]=(sign*x,y,z)
    if sign < 0:
        bottom.reverse(); top.reverse()
    pods.loft([bottom,top])
pods.bevel_edges(.10,2)
ledges = part("TurretLedges", "Sage")
for x in (-3.95,3.95):
    tapered(ledges,[(3.35,x-1.48,x+1.48,-1.15,2.63,.24),
                    (3.67,x-1.32,x+1.32,-1.01,2.52,.20),
                    (3.75,x-1.23,x+1.23,-.93,2.44,.18)])
    for xx in (-.83,.83):
        bolt(static_bolts,(x+xx,-1.055,3.53),radius=.10)
counts.update(main_plinth=1,raised_side_pods=2,central_sand_deck=1,arm_ledge_front_bolts=4)
deck = part("BuildDeck", "Sand")
tapered(deck,[(1.93,-2.76,2.76,-2.91,2.61,.40),
              (2.05,-2.76,2.76,-2.91,2.61,.40),
              (DECK_TOP,-2.69,2.69,-2.84,2.54,.38)])
for x in (-2.38,2.38):
    for y in (-2.40,2.22):
        bolt(static_bolts,(x,y,DECK_TOP+.035),(0,0,1),.10,.065)
counts["deck_fasteners"] = 4

# Circular plate with seven equally spaced clamps, front-central clamp follows master.
platebase = part("PlateBase", "Charcoal")
platebase.ring((0,-.70,DECK_TOP+.02),[(1.38,0),(2.04,0),(2.10,.06),(2.10,.28),
                            (2.03,.36),(1.38,.36)],f.IDENT,64)
platetop = part("BuildPlate","Charcoal",exact="Runtime_FAB_BuildPlate_LunarSilver")
platetop.cylinder((0,-.70,PLATE_TOP-PLATE_THICKNESS/2),1.35,PLATE_THICKNESS,sides=64)
clamps = part("PlateClamps", "Steel")
for i in range(7):
    a = -math.pi/2+i*math.tau/7
    basis = ((math.cos(a),math.sin(a),0),(-math.sin(a),math.cos(a),0),(0,0,1))
    clamps.box((1.97*math.cos(a),-.70+1.97*math.sin(a),DECK_TOP+.235),
               (.49,.39,.49),.065,basis,1)
group("PlateGlow",(0,-.70,PLATE_TOP+.005),axis=None,limits=(.12,3),basis=f.IDENT,kind="emission")
f.ring_strip(part("PlateGlow","Cyan","PlateGlow"),(0,-.70,PLATE_TOP+.005),1.44,.14,.045)
f.bsdf(materials["Cyan"]).inputs["Emission Strength"].default_value=1.6
counts.update(build_plates=1,plate_rings=1,silver_plate_clamps=7)

# Output slot, sand lintel and two yellow guards.
output = part("OutputLip", "Sand")
output.box((0,-2.96,1.65),(2.12,.46,.16),.055,segments=2)
for x in (-1.00,1.00):
    output.box((x,-2.95,1.37),(.11,.34,.52),.025)
recess.box((0,-2.852,1.37),(1.96,.03,.46),.015)
tray = part("OutputTray","Charcoal")
tray.box((0,-3.01,1.16),(1.98,.49,.18),.055,segments=2)
guards = part("OutputGuards","Yellow")
for x in (-1.25,1.25):
    guards.box((x,-2.98,1.43),(.45,.52,.74),.10,segments=2)
    bolt(static_bolts,(x,-3.265,1.45),radius=.09,length=.07)
counts.update(output_slots=1,output_guards=2,output_guard_bolts=2)

# Three independently pulseable bars.
indicator = part("StatusPanel","Charcoal")
ic = (2.05,-2.855,1.39)
f.panel(indicator,.77,.87,ic,thickness=.09,bevel=.025)
for x in (-.28,.28):
    for z in (-.32,.32):
        bolt(static_bolts,f.point(ic,f.FRONT,x,z,.115),radius=.045,length=.035)
for i,z in enumerate((-.18,0,.18)):
    p = f.point(ic,f.FRONT,y=z,z=.105)
    role = "Status"+str(i+1)
    group(role,p,axis=None,limits=(0,2),basis=f.IDENT,kind="emission")
    part(role,"Cyan",role).box(p,(.35,.035,.075),.012)
counts.update(status_bars=3,status_corner_bolts=4)

# Console: wedge-backed screen, separate smooth dark face, polygon and four corner marks.
console = part("ConsoleSupport","Charcoal")
console.loft([[(-5.91,-2.86,.84),(-4.13,-2.86,.84),(-4.13,-1.55,.84),(-5.91,-1.55,.84)],
              [(-5.99,-2.80,2.94),(-4.07,-2.80,2.94),(-4.07,-1.40,2.94),(-5.99,-1.40,2.94)]])
console.bevel_edges(.08,2)
f.panel(console,1.45,1.76,(-5.03,-2.875,1.88),thickness=.04,bevel=.015)
for x in (-5.64,-4.42):
    bolt(steel_bolts,(x,-2.94,2.59),radius=.08)
consolebase = part("ConsoleBase","Sage")
consolebase.box((-5.03,-2.16,3.00),(2.10,1.58,.27),.10,segments=2)
screenbasis = ((1,0,0),(0,.50,.8660254),(0,-.8660254,.50))
screen_origin = Vector((-5.03,-2.24,3.76))
back = part("ConsoleHousing","Sage")
back.loft([[(-6.00,-2.77,3.09),(-4.06,-2.77,3.09),(-4.06,-1.45,3.09),(-6.00,-1.45,3.09)],
           [(-5.91,-1.87,4.45),(-4.15,-1.87,4.45),(-4.15,-1.45,4.45),(-5.91,-1.45,4.45)]])
back.bevel_edges(.08,2)
bezel = part("ConsoleBezel","Sand")
f.panel(bezel,1.97,1.64,screen_origin,screenbasis,.16,.06,.12)
screen = part("ConsoleScreen","Recess")
f.panel(screen,1.61,1.25,f.point(screen_origin,screenbasis,z=.165),screenbasis,.025,.008,.08)
for x in (-.80,.80):
    for y in (-.62,.62):
        bolt(static_bolts,f.point(screen_origin,screenbasis,x,y,.20),screenbasis[2],.07,.05)
graphic = part("ConsoleGraphic","Cyan")
for sx in (-1,1):
    for sy in (-1,1):
        graphic.box(f.point(screen_origin,screenbasis,sx*.55,sy*.43,.20),
                    (.28,.035,.018),.009,screenbasis)
        graphic.box(f.point(screen_origin,screenbasis,sx*.67,sy*.32,.20),
                    (.035,.23,.018),.009,screenbasis)
# Six triangular cyan facets with tiny dark radial separations.
for i in range(6):
    a,b = math.pi/6+i*math.tau/6,math.pi/6+(i+1)*math.tau/6
    centre=f.point(screen_origin,screenbasis,z=.20)
    pa=f.point(screen_origin,screenbasis,.29*math.cos(a),.29*math.sin(a),.20)
    pb=f.point(screen_origin,screenbasis,.29*math.cos(b),.29*math.sin(b),.20)
    avg=(centre+pa+pb)/3
    graphic.add([avg+(v-avg)*.92 for v in (centre,pa,pb)],[(0,1,2)])
counts.update(consoles=1,console_bezel_bolts=4,console_support_front_bolts=2,console_corner_marks=4)

# Three-slot right vent and two simple rear service covers. Hidden-face
# completions are explicitly distinguished in the report.
panels = part("ServicePanels","Sage")
ventbasis=((0,1,0),(-.2455,0,.9694),(.9694,0,.2455))
vc=(5.63,.36,2.43)
f.panel(seams,2.16,1.66,vc,ventbasis,.025,.007,.09)
f.panel(panels,2.10,1.60,f.point(vc,ventbasis,z=.026),ventbasis,.04,.016,.08)
for z in (-.40,0,.40):
    f.panel(recess,1.50,.19,f.point(vc,ventbasis,y=z,z=.075),ventbasis,.012,.003,.03)
for y in (-.86,.86):
    for z in (-.62,.62):
        bolt(static_bolts,f.point(vc,ventbasis,y,z,.10),ventbasis[2],.075)
rear_basis=((-1,0,0),(0,-.1214,.9926),(0,.9926,.1214))
for x in (-4.38,4.38):
    rc=(x,2.78,2.31)
    f.panel(seams,1.86,1.53,rc,rear_basis,.025,.008,.08)
    f.panel(panels,1.80,1.47,f.point(rc,rear_basis,z=.027),rear_basis,.04,.015,.07)
    for dx in (-.67,.67):
        for z in (-.53,.53):
            bolt(static_bolts,f.point(rc,rear_basis,dx,z,.09),rear_basis[2],.075)
counts.update(right_vent_slots=3,right_vent_corner_bolts=4,rear_service_panels=2,rear_panel_bolts=8)

# Two rear sand posts, yellow collars and one dark rail.
gantry = part("GantryPosts","Sand")
gantrydark = part("GantryRail","Charcoal")
gantryyellow = part("GantryCollars","Yellow")
rail_end_vertex_ranges=[]
for x in (-4.00,4.00):
    gantry.prism([(x-.45,3.61),(x+.45,3.61),(x+.45,HEIGHT-.28),
                  (x+.22,HEIGHT-.06),(x-.22,HEIGHT-.06),(x-.45,HEIGHT-.28)],
                 1.55,2.61,axis="Y")
    gantrydark.prism([(x-.48,HEIGHT-.24),(x-.23,HEIGHT),
                      (x+.23,HEIGHT),(x+.48,HEIGHT-.24),
                      (x+.42,HEIGHT-.33),(x+.18,HEIGHT-.13),
                      (x-.18,HEIGHT-.13),(x-.42,HEIGHT-.33)],
                     1.51,2.65,axis="Y")
    gantryyellow.box((x,2.08,3.72),(1.02,1.11,.43),.10,segments=2)
    bolt(static_bolts,(x,1.50,3.72),radius=.09)
    bolt(static_bolts,(x,1.60,HEIGHT-.42),radius=.09)
    inner=x-math.copysign(.22,x)
    cap_start=len(gantrydark.v)
    gantrydark.box((inner,2.08,HEIGHT-.40),(.40,1.0,.82),.07,segments=2)
    rail_end_vertex_ranges.append((cap_start,len(gantrydark.v)))
    bolt(steel_bolts,(inner,1.54,HEIGHT-.39),radius=.105)
gantrydark.box((0,2.08,HEIGHT-.40),(7.0,.72,.66),.065,segments=2)
counts.update(gantry_posts=2,gantry_lower_collars=2,crossrails=1,rail_end_blocks=2,
              pillar_front_upper_bolts=2,rail_front_upper_bolts=2,lower_collar_front_bolts=2)
group("PrintHead",(0,2.08,HEIGHT-.41),axis="X",limits=(-2.55,2.55),basis=f.IDENT,kind="translation")
head=part("PrintHead","Sage","PrintHead")
head.box((0,2.04,HEIGHT-.42),(1.34,1.13,.91),.10,segments=2)
headbolt=part("PrintHead","PanelFasteners","PrintHead")
headrecess=part("PrintHead","Recess","PrintHead")
headrecess.box((0,1.459,HEIGHT-.45),(.86,.035,.25),.025)
for x in (-.49,.49):
    for z in (-.29,.29):
        bolt(headbolt,(x,1.44,HEIGHT-.42+z),radius=.045,length=.04)
part("PrintHead","Cyan","PrintHead").box((0,1.43,HEIGHT-.45),(.70,.035,.12),.015)
nozzle=part("PrintHead","Charcoal","PrintHead")
nozzle.cylinder((0,2.04,HEIGHT-1.05),.32,.39,sides=12,bevel=.04)
nozzle.cylinder((0,2.04,HEIGHT-1.30),.22,.18,sides=12,bevel=.02)
group("PrintNozzleLight",(0,2.04,HEIGHT-1.42),"PrintHead",None,(.12,3),f.IDENT,"emission")
part("PrintNozzleLight","Cyan","PrintNozzleLight").cylinder((0,2.04,HEIGHT-1.42),.19,.10,sides=16,bevel=.015)
counts.update(print_heads=1,print_head_front_bolts=4,print_head_displays=1,print_nozzle_lights=1)

# Rigid arms: turret -> upper -> fore -> tool -> fingers. Multi-colour
# followers share the leader's exact origin and local coordinate basis.
arm_landmarks={}
hose_data={}
for side,sign in (("L",-1),("R",1)):
    root="Arm"+side
    turret=Vector((-4.10 if side=="L" else 3.75,1.08,3.57 if side=="L" else 3.87))
    shoulder=turret+Vector((0,0,.58))
    elbow=Vector((sign*3.50,.75,shoulder.z+2.10))
    wrist=Vector((sign*1.85,.55,shoulder.z+.90))
    toolend=wrist+Vector((-sign*.55,-.12,-.60))
    arm_landmarks[side]={"turret":list(turret),"shoulder":list(shoulder),"elbow":list(elbow),
                         "wrist":list(wrist),"tool_end":list(toolend)}
    group(root+"_Turret",turret,axis="Z",limits=(-25,25),basis=f.IDENT,kind="yaw")
    tm=part(root+"_Turret","Charcoal",root+"_Turret")
    tm.cylinder(turret+Vector((0,0,.18)),.91,.36,sides=24,bevel=.07)
    tm.cylinder(shoulder-Vector((0,0,.27)),.29,.35,sides=16,bevel=.03)
    tmb=part(root+"_Turret","Steel",root+"_Turret")
    for i in range(6):
        a=i*math.tau/6
        bolt(tmb,turret+Vector((.74*math.cos(a),.74*math.sin(a),.365)),(0,0,1),.06,.04)
    group(root+"_Upper",shoulder,root+"_Turret",limits=(-30,30))
    upper=part(root+"_Upper","Sage",root+"_Upper")
    upper.cylinder(shoulder,.43,.76,axis=(0,1,0),sides=16,bevel=.05)
    f.link(upper,shoulder,elbow,.73,.72,.10)
    group(root+"_Fore",elbow,root+"_Upper",limits=(-45,55))
    fore=part(root+"_Fore","Sand",root+"_Fore")
    f.link(fore,elbow+(elbow-wrist).normalized()*.20,wrist+(elbow-wrist).normalized()*.27,.90,.78,.12)
    group(root+"_Tool",wrist,root+"_Fore",limits=(-40,40))
    tool=part(root+"_Tool","Charcoal",root+"_Tool")
    f.link(tool,wrist+(elbow-wrist).normalized()*.34,toolend,.43,.48,.065)
    for role,p,r in (("Upper",shoulder,.42),("Fore",elbow,.41),("Tool",wrist,.31)):
        key=root+"_"+role
        rim=part(key,"Charcoal",key)
        silver=part(key,"Steel",key)
        for yy in (-1,1):
            rim.cylinder(p+Vector((0,yy*.415,0)),r,.13,axis=(0,yy,0),sides=16 if yy<0 else 12,bevel=.035)
            silver.cylinder(p+Vector((0,yy*.50,0)),r*.55,.09,axis=(0,yy,0),sides=12,bevel=.02)
    if side=="L":
        direction=(toolend-wrist).normalized()
        for dist,r,length in ((.38,.30,.19),(.61,.26,.34),(.83,.22,.12)):
            tool.cylinder(wrist+direction*dist,r,length,direction,16,.025)
        tip=wrist+direction*.96
        group("WelderTip",tip,root+"_Tool",None,(.12,3),f.IDENT,"emission")
        part("WelderTip","Cyan","WelderTip").cylinder(tip,.195,.13,direction,16,.018)
        tool.cylinder(wrist+direction*1.055,.15,.07,direction,12,.012)
    else:
        direction=(toolend-wrist).normalized()
        palm=wrist+direction*.55
        tool.cylinder(palm,.30,.40,direction,16,.04)
        # Master silhouette: upper left finger, rear lower-left finger, near
        # lower-right finger. Their separated knuckles share an opposed palm.
        fingers=(
            ((-.08,0,.22),(-.46,0,.33),(-.77,0,.22)),
            ((-.20,.22,-.08),(-.40,.22,-.44),(-.60,.22,-.66)),
            ((.16,-.24,-.05),(.23,-.24,-.45),(.01,-.24,-.77)),
        )
        for i,(p0,p1,p2) in enumerate(fingers,1):
            hinge=Vector((0,-1,0))
            pivot=palm+Vector(p0)
            basis=f.HINGE
            role=root+"_Finger"+str(i)
            group(role,pivot,root+"_Tool","X",(-38,5) if i==3 else (-5,38),basis,"hinge")
            finger=part(role,"Yellow",role)
            fingertip=part(role,"Charcoal",role)
            fingerpin=part(role,"Steel",role)
            mid=palm+Vector(p1)
            end=palm+Vector(p2)
            # boxes along arbitrary 3D bones with a consistent flat finger face
            for a0,b0 in ((pivot,mid),(mid,end)):
                zz=(b0-a0).normalized(); xx=hinge; yy=zz.cross(xx).normalized()
                finger.box((a0+b0)/2,(.24,.25,(b0-a0).length+.10),.04,(xx,yy,zz),1)
            zz=(end-mid).normalized()
            fingertip.box(end+zz*.13,(.26,.27,.30),.055,(hinge,zz.cross(hinge),zz),1)
            for pin in (pivot,mid):
                fingerpin.cylinder(pin+hinge*.14,.075,.06,hinge,12,.012)
    # Flexible hose geometry follows endpoints in the proof, while every rigid
    # MeshPart stays rigid. JSON supplies centreline/control-point attachment data.
    start=turret+Vector((sign*.70,.20,.43))
    end=elbow+Vector((sign*.32,.14,.01))
    control1=start+Vector((sign*.14,0,1.15))
    control2=end+Vector((sign*.65,0,-.20))
    role=root+"_Hose"
    chord=(end-start).normalized()
    hose_x=Vector((0,-1,0))
    hose_x=(hose_x-chord*hose_x.dot(chord)).normalized()
    hose_basis=(hose_x,chord.cross(hose_x),chord)
    group(role,start,root+"_Turret",None,(0,1),hose_basis,"endpoint_span")
    hose=part(role,"Charcoal",role)
    path=k.cubic_bezier(start,control1,control2,end,12)
    hose.hose(path,.22,12)
    sockets=part(root+"_Turret","Charcoal",root+"_Turret")
    sockets.cylinder(start-Vector((0,0,.15)),.26,.50,sides=12,bevel=.03)
    collarlower=part(root+"_Turret","Collars",root+"_Turret")
    collarlower.cylinder(start+Vector((0,0,.07)),.27,.17,sides=12,bevel=.025)
    collarupper=part(root+"_Fore","Collars",root+"_Fore")
    collarupper.cylinder(end,.27,.18,(end-control2).normalized(),12,.025)
    hose_data[side]={"group":role,"start_world":list(start),"end_world":list(end),
                     "control1_world":list(control1),"control2_world":list(control2),
                     "start_parent":root+"_Turret","end_parent":root+"_Fore",
                     "radius":.22,"sides":12,"segments":12}
counts.update(arms=2,turrets=2,upper_links=2,forearms=2,elbows=2,wrists=2,tools=2,
              prominent_front_joint_faces=6,opposite_hidden_pin_faces=6,
              gripper_fingers=3,dark_fingertips=3,arm_hoses=2,main_hose_collars=4,
              emitting_groups=8)

# Match the side references' post-to-arm spacing. These adjustments are applied
# to complete fixed assemblies, including their fasteners and indicators.
for name in ("FAB_GantryPosts_Sand","FAB_GantryRail_Charcoal","FAB_GantryCollars_Yellow"):
    meshes[name].v=[(x*.90-.16,y,z) for x,y,z in meshes[name].v]
for g in ("PrintHead","PrintNozzleLight"):
    x,y,z=groups[g]["pivot"]
    groups[g]["pivot"]=(x*.90-.16,y,z)
    for name in groups[g]["members"]:
        meshes[name].v=[(x*.90-.16,y,z) for x,y,z in meshes[name].v]
# Gantry bolts were batched in shared colour meshes: select only the known
# post/rail height bands, never the arm or console fixtures.
for mesh in (static_bolts,steel_bolts):
    mesh.v=[(x*.90-.16,y,z) if y>1.35 and z>3.58 else (x,y,z) for x,y,z in mesh.v]
for name,mesh in meshes.items():
    if name.startswith("FAB_Console"):
        mesh.v=[(x,y+.28,z) for x,y,z in mesh.v]
for mesh in (static_bolts,steel_bolts):
    mesh.v=[(x,y+.28,z) if x<-4.0 and y<-1.4 and z>2.45 else (x,y,z) for x,y,z in mesh.v]
screen_origin.y+=.28

# Master-specific console prominence and the front feet's tall beveled nests.
for name,mesh in meshes.items():
    if name.startswith("FAB_Console"):
        mesh.v=[(-5.03+(x+5.03)*1.06,y,z+.14 if z>2.95 else z) for x,y,z in mesh.v]
feet.v=[(x,y,z*1.25) for x,y,z in feet.v]
footbolts.v=[(x,y,z+.16) for x,y,z in footbolts.v]
screen_origin.z+=.14
ledges.v=[(x-.20 if x<0 else x,y,z-.20 if x<0 else z+.10) for x,y,z in ledges.v]
for mesh in (static_bolts,steel_bolts):
    mesh.v=[(-5.03+(x+5.03)*1.06,y,z+.14) if x<-4 and y<-1.4 and z>3
            else (x,y,z) for x,y,z in mesh.v]

# Move the drawer and indicator onto the newly swept front face.
for name in ("FAB_OutputLip_Sand","FAB_OutputTray_Charcoal","FAB_OutputGuards_Yellow",
             "FAB_StatusPanel_Charcoal"):
    meshes[name].v=[(x,y-.25,z+.10) for x,y,z in meshes[name].v]
for g in ("Status1","Status2","Status3"):
    groups[g]["pivot"]=tuple(Vector(groups[g]["pivot"])+Vector((0,-.25,.10)))
    for name in groups[g]["members"]:
        meshes[name].v=[(x,y-.25,z+.10) for x,y,z in meshes[name].v]
recess.v=[(x,y-.25,z+.10) if y<-2.8 and abs(x)<1.1 else (x,y,z) for x,y,z in recess.v]
static_bolts.v=[(x,y-.25,z+.10) if y<-2.9 and abs(x)<2.5 and z<1.9 else (x,y,z)
                for x,y,z in static_bolts.v]

# Sparse seam lines on existing panel boundaries.
for sign in (-1,1):
    seams.hose([(sign*4.30,-2.685,.85),(sign*4.30,-2.62,1.82),
                (sign*4.18,-1.08,3.35)],.011,4)
    seams.hose([(sign*5.94,-.12,.86),(sign*5.40,-.12,3.35)],.011,4)

# The master wins the incompatible front/master height. Fit static hardware
# landmarks with one camera and an explicit authored vertical scale.
frame_fit=f.fit_master_frame(
    [(-5.78,-2.62,.77),(5.78,-2.62,.77),(5.78,2.62,.77),
     (-3.76,1.55,7.35),(3.44,1.55,7.35),(-3.76,1.50,3.72),(3.44,1.50,3.72),
     tuple(screen_origin),(-2.38,-2.40,DECK_TOP+.035),(2.38,-2.40,DECK_TOP+.035),
     (-2.38,2.22,DECK_TOP+.035),(0,-.70,PLATE_TOP)],
    [(105,709),(1231,876),(1444,712),(510,76),(1188,96),(553,413),(1257,478),
     (237,425),(501,644),(930,703),(682,549),(772,614)],
    [v for mesh in meshes.values() for v in mesh.v])
Z_FIT=frame_fit["height_scale"]
for mesh in meshes.values():
    mesh.v=[(x,y,z*Z_FIT) for x,y,z in mesh.v]
    if mesh.name.startswith(("FAB_Plate","FAB_Anim_PlateGlow","Runtime_FAB_BuildPlate")):
        mesh.v=[(x*.90,-.70+(y+.70)*.90,z) for x,y,z in mesh.v]
for row in groups.values():
    x,y,z=row["pivot"]; row["pivot"]=(x,y,z*Z_FIT)
for side,landmarks in arm_landmarks.items():
    for name,point in landmarks.items():
        point[2]*=Z_FIT
for h in hose_data.values():
    for name in ("start_world","end_world","control1_world","control2_world"):
        h[name][2]*=Z_FIT
    chord=(Vector(h["end_world"])-Vector(h["start_world"])).normalized()
    hx=Vector((0,-1,0)); hx=(hx-chord*hx.dot(chord)).normalized()
    groups[h["group"]]["basis"]=(hx,chord.cross(hx),chord)
screen_origin.z*=Z_FIT
PLATE_TOP*=Z_FIT
PLATE_THICKNESS*=Z_FIT
DECK_TOP*=Z_FIT
PLATE_CENTRE=(0,-.70,PLATE_TOP)
k.write_json(HERE/"master-frame-fit.json",frame_fit)
print("MASTER FRAME FIT",json.dumps(frame_fit),flush=True)

# Instantiate every single-material MeshPart, at its actual joint origin.
member_group={n:g for g,row in groups.items() for n in row["members"]}
for name,mesh in meshes.items():
    if not mesh.v: continue
    row=groups.get(member_group.get(name,""))
    pivot=row["pivot"] if row else (PLATE_CENTRE if name.startswith("Runtime_") else (0,0,0))
    basis=row["basis"] if row else f.IDENT
    obj=mesh.finish(pivot,basis,S)
    objects.append(obj)
bpy.context.view_layer.update()
for g,row in groups.items():
    leader=bpy.data.objects[row["members"][0]]
    row["leader"]=leader.name
    if row["parent"]:
        f.parent_keep_world(leader,bpy.data.objects[groups[row["parent"]]["leader"]])
    for n in row["members"][1:]:
        f.parent_keep_world(bpy.data.objects[n],leader)
for side,h in hose_data.items():
    startparent=bpy.data.objects[groups[h["start_parent"]]["leader"]]
    endparent=bpy.data.objects[groups[h["end_parent"]]["leader"]]
    h["start_local"]=list(startparent.matrix_world.inverted()@(Vector(h["start_world"])*S))
    h["end_local"]=list(endparent.matrix_world.inverted()@(Vector(h["end_world"])*S))
    h["rest_chord_length"]=(Vector(h["end_world"])-Vector(h["start_world"])).length*S
    h["runtime_contract"]="Endpoint-following affine span: origin=start, local Z aimed at end, local Z scale=current chord/rest chord. X/Y scale1. Rest shape retained; not a rigid-only CFrame."

# Orange paint is clipped onto actual body triangles, exactly as in MK1.
stripe=k.Mesh("FAB_Stripe_Orange",materials["Orange"],asset)
for n in ("FAB_Body_Sage","FAB_SidePods_Sage","FAB_ConsoleSupport_Charcoal"):
    f.paint_band(stripe,bpy.data.objects[n],1.20*Z_FIT*S,1.57*Z_FIT*S,.008*S)
objects.append(stripe.finish())
for obj in objects:
    f.finalize(obj,"Hose_" in obj.name or "PlateGlow" in obj.name)
bpy.context.view_layer.update()
report=k.object_report(objects)
report.update(axis_convention=scene["AxisConvention"],MODEL_SCALE=S,source_sha256=source_hashes,
              construction="MK1 palette, two-segment broad bevels, baked weighted normals, single material and triangulated mesh per object.",
              inventory=counts,arm_landmarks_studs=arm_landmarks,
              build_parameters={"resolution":RES,"samples":SAMPLES,"threads":2,"denoising":False})
print("MESH",json.dumps({key:report[key] for key in ("object_count","triangles","dimensions")}),flush=True)
k.write_json(HERE/"preview-mesh-report.json",report)
assert report["triangles"]<=16000,report["triangles"]
assert abs(report["dimensions"][0]-13*S)<1e-4,report["dimensions"]
assert report["bounds_min"][2]>=-1e-6
assert all(len(o.data.materials)==1 for o in objects)
assert all(r["zero_area_triangles"]==0 for r in report["objects"]),[(r["name"],r["zero_area_triangles"]) for r in report["objects"] if r["zero_area_triangles"]]

# Marker dimensions are specified in Roblox order then converted to Blender:
# Roblox 2.5 X, 2.8 vertical Y, 2.5 Z -> Blender (2.5,2.5,2.8).
hover=Vector((0,-.70,PLATE_TOP+.30+2.8/2))*S
camera_pos=hover+Vector((0,-10,10*math.tan(math.radians(10))))*S
look=(hover-camera_pos).normalized()
cam_right=look.cross(Vector((0,0,1))).normalized()
cam_up=cam_right.cross(look).normalized()
markers={"axis_convention":scene["AxisConvention"],"units":"studs","MODEL_SCALE":S,
    "HoverPart":{"position":list(hover),"size_blender":[2.5*S,2.5*S,2.8*S],
                 "size_roblox":[2.5*S,2.8*S,2.5*S],"bottom_z":(PLATE_TOP+.30)*S,
                 "plate_top_z":PLATE_TOP*S},
    "ConsolePrompt":{"position":list((screen_origin+Vector((0,-.8660254*.23,.5*.23*Z_FIT)))*S),
                     "normal":list(Vector((0,-.8660254,.5/Z_FIT)).normalized()),
                     "note":"On screen face; image-driven console is above nominal hand height."},
    "CameraFront":{"position":list(camera_pos),"look_at":list(hover),"elevation_degrees":10,
                    "right":list(cam_right),"up":list(cam_up),"look_vector":list(look)},
    "Collision":[
        {"name":"Base","center":[0,0,1.0*S],"size":[12*S,5.8*S,2.0*S]},
        {"name":"PlateSupport","center":[0,-.70,(1.83*Z_FIT+PLATE_TOP)/2],
         "size":[3.78,3.78,PLATE_TOP-1.83*Z_FIT]},
        *[{"name":"Pod"+side,"center":[sign*4.1,.70,2.26],"size":[2.45,3.8,2.92]} for side,sign in (("L",-1),("R",1))],
        {"name":"Console","center":[-5.03,-1.82,2.65],"size":[2.10,1.60,3.70]},
        *[{"name":"Gantry"+side,"center":[sign*3.6-.16,2.08,5.51],"size":[.81,1.06,3.92]} for side,sign in (("L",-1),("R",1))]
    ]}
for box in markers["Collision"]:
    if box["name"]!="PlateSupport":
        box["center"][2]*=Z_FIT
        box["size"][2]*=Z_FIT
camera_matrix=Matrix((cam_right,cam_up,-look)).transposed().to_4x4()
camera_matrix.translation=camera_pos
markers["CameraFront"]["matrix_world_blender"]=[list(r) for r in camera_matrix]
conversion=Matrix(((1,0,0,0),(0,0,1,0),(0,-1,0,0),(0,0,0,1)))
markers["CameraFront"]["roblox_cframe_matrix"]= [list(r) for r in conversion@camera_matrix]
for box in markers["Collision"][1:]:
    box["center"]=[v*S for v in box["center"]]; box["size"]=[v*S for v in box["size"]]
marker_lo=np.array(hover)-np.array(markers["HoverPart"]["size_blender"])/2
marker_hi=np.array(hover)+np.array(markers["HoverPart"]["size_blender"])/2
for box in markers["Collision"]:
    lo=np.array(box["center"])-np.array(box["size"])/2
    hi=np.array(box["center"])+np.array(box["size"])/2
    assert not np.all((lo<marker_hi)&(hi>marker_lo)),box["name"]
k.write_json(HERE/"markers.json",markers)

# Metadata extends MK1 object records with rigid groups and relative transforms.
pivots={"axis_convention":scene["AxisConvention"],"objects":[],
        "groups":{},"poses":{"rest":{},"craft":{}},"hoses":hose_data,
        "pose_convention":"All joint angles are degrees relative to the saved master rest pose; postmultiply the parent-local rest transform by a rotation around joint_axis_local. Translation uses studs.",
        "Roblox_import_note":"JSON is authoritative for custom origins; native importer behaviour is untested. No Studio work."}
rest={}
for obj in objects:
    rest[obj.name]=obj.matrix_basis.copy()
for g,row in groups.items():
    obj=bpy.data.objects[row["leader"]]
    rec=k.pivot_record(obj,row["kind"])
    rec.update(members=row["members"],parent_group=row["parent"],leader=row["leader"],
               joint_axis_local=row["axis"],joint_type=row["kind"],
               joint_limits=list(row["limits"]),rest_parent_local=[list(r) for r in obj.matrix_local])
    pivots["groups"][g]=rec
    pivots["objects"].extend(k.pivot_record(bpy.data.objects[n],row["kind"]) for n in row["members"])
    pivots["poses"]["rest"][g]=1.6 if row["kind"]=="emission" else 0
    pivots["poses"]["craft"][g]=0
pivots["objects"].extend(k.pivot_record(o,"static") for o in objects if o.name not in member_group)
assert {p["name"] for p in pivots["objects"]}=={o.name for o in objects}
for g,val in {"ArmL_Turret":-8,"ArmL_Upper":-10,"ArmL_Fore":-12,"ArmL_Tool":5,
              "ArmR_Turret":8,"ArmR_Upper":10,"ArmR_Fore":12,"ArmR_Tool":-5,
              "ArmR_Finger1":0,"ArmR_Finger2":0,"ArmR_Finger3":0,
              "PrintHead":0,"PlateGlow":2,"WelderTip":3,"PrintNozzleLight":3,
              "Status1":1.2,"Status2":1.2,"Status3":1.2}.items():
    pivots["poses"]["craft"][g]=val
pivots["print_head_travel_studs"]=[-2.55*S,2.55*S]
pivots["rigid_link_lengths_studs"]={s:{"upper":(Vector(v["elbow"])-Vector(v["shoulder"])).length*S,
                                     "fore":(Vector(v["wrist"])-Vector(v["elbow"])).length*S}
                                  for s,v in arm_landmarks.items()}

# Soft neutral studio rendering; only two CPU threads, no denoiser.
try:
    scene.render.engine="CYCLES"
except TypeError as exc:
    raise RuntimeError("Cycles unavailable: "+str(exc))
scene.cycles.samples=SAMPLES
scene.cycles.use_denoising=False
scene.render.threads_mode="FIXED"; scene.render.threads=2
scene.render.resolution_x=RES; scene.render.resolution_y=RES
scene.render.resolution_percentage=100
formats=[i.identifier for i in scene.render.image_settings.bl_rna.properties["file_format"].enum_items]
scene.render.image_settings.file_format=next(v for v in formats if v=="PNG")
scene.render.image_settings.color_mode="RGBA"
scene.render.film_transparent=True
scene.view_settings.view_transform="Standard"
scene.world=bpy.data.worlds.new("FAB_PreviewWorld"); scene.world.use_nodes=True
world=next(n for n in scene.world.node_tree.nodes if n.type=="BACKGROUND")
world.inputs["Color"].default_value=(.70,.70,.70,1)
world.inputs["Strength"].default_value=.85
for name,loc,energy,size in (("Key",(-7,-10,15),1500,8),("Fill",(7,-2,10),450,7),("Rim",(0,8,13),500,6)):
    data=bpy.data.lights.new("FAB_Light_"+name,"AREA")
    data.energy=energy*S*S; data.shape="DISK"; data.size=size*S
    obj=bpy.data.objects.new(data.name,data); preview.objects.link(obj)
    obj.location=Vector(loc)*S; k.aim(obj,Vector((0,0,3.5))*S)
camera_specs={"front":(0,1.0,14.0),"back":(180,1.0,14.0),
              "left":(-90,1.0,9.0),"right":(90,1.0,9.0),
              "top":(0,90,14.0),"three-quarter":(20,20,15.4)}
cameras={}
for name,(az,el,scale) in camera_specs.items():
    cameras[name]=k.camera(preview,name,Vector((0,0,3.7 if name!="top" else 0))*S,az,el,scale*S)
master=cameras["three-quarter"]
master_target=Vector((0,0,3.2*Z_FIT))*S
az,el=math.radians(frame_fit["azimuth"]),math.radians(frame_fit["elevation"])
master.location=master_target+Vector((math.sin(az)*math.cos(el),-math.cos(az)*math.cos(el),math.sin(el)))*frame_fit["distance"]*S
k.aim(master,master_target)
master.data.type="PERSP"; master.data.lens=frame_fit["distance"]*1.65
camera_specs["three-quarter"]={"projection":"perspective",**{key:frame_fit[key] for key in ("azimuth","elevation","distance")},
                             "lens_mm":master.data.lens,"target":list(master_target)}


def render(name,path):
    scene.camera=cameras[name]
    scene.render.filepath=str(path)
    bpy.ops.render.render(write_still=True)


def apply_pose(t,head=None):
    for g,row in groups.items():
        obj=bpy.data.objects[row["leader"]]
        val=pivots["poses"]["craft"][g]*t
        transform=Matrix.Identity(4)
        if row["kind"] in ("hinge","yaw"):
            transform=Matrix.Rotation(math.radians(val),4,row["axis"])
        elif row["kind"]=="translation":
            transform=Matrix.Translation(Vector((val if head is None else head,0,0))*S)
        obj.matrix_basis=rest[obj.name]@transform
    bpy.context.view_layer.update()
    update_hoses()


def update_hoses():
    for side,h in hose_data.items():
        obj=bpy.data.objects[groups[h["group"]]["leader"]]
        start=bpy.data.objects[groups[h["start_parent"]]["leader"]].matrix_world@Vector(h["start_local"])
        end=bpy.data.objects[groups[h["end_parent"]]["leader"]].matrix_world@Vector(h["end_local"])
        z=(end-start).normalized()
        x=Vector((0,-1,0));x=(x-z*x.dot(z)).normalized()
        y=z.cross(x)
        m=Matrix((x,y,z)).transposed().to_4x4()
        m.translation=start
        obj.matrix_world=m@Matrix.Diagonal((1,1,(end-start).length/h["rest_chord_length"],1))
        bpy.context.view_layer.update()
        assert (obj.matrix_world@Vector((0,0,h["rest_chord_length"]))-end).length<1e-5


def fit_craft_pose(master_rest=False):
    """Fixed-length joint angle fit to manually identified source pin centres."""
    from bpy_extras.object_utils import world_to_camera_view
    cam=cameras["three-quarter"]
    bpy.context.view_layer.update()
    def project(p):
        uv=world_to_camera_view(scene,cam,p)
        return np.array((uv.x,1-uv.y))
    # Registration is determined once from the unchanged rest model and master
    # image bounds, never recomputed from the moving arms.
    xy=np.array([project(o.matrix_world@v.co) for o in objects for v in o.data.vertices])
    lo,hi=xy.min(0),xy.max(0)
    bounds=np.array((44,45,1502,984),float)
    ratio=max(bounds[2:]-bounds[:2])/max(hi-lo)
    centre=(bounds[:2]+bounds[2:])/2
    def imagepoint(p):
        return (project(p)-(lo+hi)/2)*ratio+centre
    landmarks={
        "ArmL_Upper":(460,360),"ArmL_Fore":(525,145),"ArmL_Tool":(632,291),
        "WelderTip":(716,396),
        "ArmR_Upper":(1150,377),"ArmR_Fore":(1076,154),"ArmR_Tool":(964,293),
    }
    variables=[f"Arm{s}_{r}" for s in ("L","R") for r in ("Turret","Upper","Fore","Tool")]
    # Right wrist roll is underconstrained by pin centres; retain neutral, with
    # palm projection providing the extra observed tool-direction constraint.
    right_tool=bpy.data.objects[groups["ArmR_Tool"]["leader"]]
    palm_world=Vector(arm_landmarks["R"]["wrist"])+(
        Vector(arm_landmarks["R"]["tool_end"])-Vector(arm_landmarks["R"]["wrist"])).normalized()*.55
    palm_local=right_tool.matrix_world.inverted()@(palm_world*S)
    def evidence():
        out={g:imagepoint(bpy.data.objects[groups[g]["leader"]].matrix_world.translation)
             for g in landmarks}
        out["ArmR_Palm"]=imagepoint(right_tool.matrix_world@palm_local)
        return out
    targets={**landmarks,"ArmR_Palm":(911,354)}
    if master_rest:
        targets={"ArmL_Upper":(432,380),"ArmL_Fore":(477,231),"ArmL_Tool":(595,316),
                 "WelderTip":(660,390),"ArmR_Upper":(1192,422),"ArmR_Fore":(1145,259),
                 "ArmR_Tool":(1020,339),"ArmR_Palm":(968,368)}
    def loss():
        apply_pose(1,0)
        value=sum(float(np.sum((p-np.array(targets[g]))**2)) for g,p in evidence().items())
        if master_rest:
            # Leave real lift available in the craft pose, instead of authoring
            # the rest links almost fully upright to improve a single projection.
            for side,ceiling in (("L",5.45),("R",5.72)):
                elbow_z=bpy.data.objects[groups[f"Arm{side}_Fore"]["leader"]].matrix_world.translation.z/S
                value+=1000000*max(0,elbow_z-ceiling)**2
        else:
            for side in ("L","R"):
                g=f"Arm{side}_Fore"
                elbow_z=bpy.data.objects[groups[g]["leader"]].matrix_world.translation.z/S
                value+=1000000*max(0,groups[g]["pivot"][2]+.35-elbow_z)**2
            # A good screen fit must also put the real tools over the plate.
            for point in (bpy.data.objects[groups["WelderTip"]["leader"]].matrix_world.translation/S,
                          (right_tool.matrix_world@palm_local)/S):
                radial=math.hypot(point.x,point.y+.70)
                value+=40000*(max(0,radial-1.60)**2+max(0,point.y-.50)**2+
                              max(0,PLATE_TOP+.50-point.z)**2)
        return value
    loss()
    start_loss=sum(float(np.sum((p-np.array(targets[g]))**2)) for g,p in evidence().items())
    for step in (12,6,3,1.5,.5):
        for sweep in range(8):
            changed=False
            for g in variables:
                old=pivots["poses"]["craft"][g]
                choices=[]
                for val in (old,old-step,old+step):
                    # These authoring rotations define the zero/rest frame;
                    # runtime craft offsets still obey the preserved limits.
                    bounds=(-60,60) if master_rest and g.endswith("_Upper") else groups[g]["limits"]
                    val=max(bounds[0],min(bounds[1],val))
                    if master_rest and g.endswith("_Turret"):
                        val=max(-8,min(8,val))
                    pivots["poses"]["craft"][g]=val
                    choices.append((loss(),val))
                best=min(choices)
                pivots["poses"]["craft"][g]=best[1]
                changed|=best[1]!=old
            if not changed: break
    objective_loss=loss()
    fitted=evidence()
    final_loss=sum(float(np.sum((p-np.array(targets[g]))**2)) for g,p in fitted.items())
    craft_world={"welder":list(bpy.data.objects[groups["WelderTip"]["leader"]].matrix_world.translation/S),
                 "gripper_palm":list((right_tool.matrix_world@palm_local)/S)}
    elbow_lift={side:bpy.data.objects[groups[f"Arm{side}_Fore"]["leader"]].matrix_world.translation.z/S-
                groups[f"Arm{side}_Fore"]["pivot"][2] for side in ("L","R")}
    result={"reference":"../../concepts/fabricator-2026-10-19/"+("view-three-quarter.png" if master_rest else "arms-pose.png"),
            "method":"Manual pin/palm landmarks; bounded rigid-angle coordinate descent with tool-reach and elbow-lift constraints. RMS includes only the eight landmark residuals, not constraint penalties. Fixed rest silhouette registration to master; no link scaling.",
            "input_landmarks_px":targets,
            "projected_landmarks_px":{g:p.round(3).tolist() for g,p in fitted.items()},
            "residual_pixels":{g:round(float(np.linalg.norm(p-np.array(targets[g]))),3) for g,p in fitted.items()},
            "rms_pixels":math.sqrt(final_loss/len(targets)),
            "initial_rms_pixels":math.sqrt(start_loss/len(targets)),
            "objective_including_reach_penalty":objective_loss,
            "joint_angles_degrees":{g:pivots["poses"]["craft"][g] for g in variables},
            "tool_positions_studs":craft_world,
            "elbow_lift_studs":elbow_lift,
            "limitation":"Reference shoulder positions and apparent link lengths change. This is the best sampled fixed-link fit, not an exact pose reconstruction."}
    apply_pose(0,0)
    for obj in objects: obj.matrix_basis=rest[obj.name]
    bpy.context.view_layer.update()
    return result


rest_fit=fit_craft_pose(master_rest=True)
apply_pose(1,0)
# Freeze this fitted rest articulation into the authored joint transforms.
# Local geometry, all rigid link lengths, group names and numeric limits survive.
fitted_tool_ends={}
for side in ("L","R"):
    tool_obj=bpy.data.objects[groups[f"Arm{side}_Tool"]["leader"]]
    original_tool_matrix=Matrix(pivots["groups"][f"Arm{side}_Tool"]["rest_transform"]["matrix_world"])
    tool_local=original_tool_matrix.inverted()@(Vector(arm_landmarks[side]["tool_end"])*S)
    fitted_tool_ends[side]=list((tool_obj.matrix_world@tool_local)/S)
for side in ("L","R"):
    for point,role in (("turret","Turret"),("shoulder","Upper"),("elbow","Fore"),("wrist","Tool")):
        arm_landmarks[side][point]=list(bpy.data.objects[groups[f"Arm{side}_{role}"]["leader"]].matrix_world.translation/S)
    arm_landmarks[side]["tool_end"]=fitted_tool_ends[side]
for h in hose_data.values():
    obj=bpy.data.objects[groups[h["group"]]["leader"]]
    original_hose_matrix=Matrix(pivots["groups"][h["group"]]["rest_transform"]["matrix_world"])
    for control in ("control1_world","control2_world"):
        local=original_hose_matrix.inverted()@(Vector(h[control])*S)
        h[control]=list((obj.matrix_world@local)/S)
    # The affine hose has a new rest chord. Bake only its rest scale, preserving
    # the endpoint-derived orientation and the endpoint animation convention.
    scale_matrix=Matrix.Diagonal((*obj.scale,1))
    obj.data.transform(scale_matrix)
    obj.scale=(1,1,1)
    bpy.context.view_layer.update()
    start=bpy.data.objects[groups[h["start_parent"]]["leader"]].matrix_world@Vector(h["start_local"])
    end=bpy.data.objects[groups[h["end_parent"]]["leader"]].matrix_world@Vector(h["end_local"])
    h["start_world"]=list(start/S); h["end_world"]=list(end/S)
    h["rest_chord_length"]=(end-start).length
rest={obj.name:obj.matrix_basis.copy() for obj in objects}
pivots["objects"]=[]
for g,row in groups.items():
    obj=bpy.data.objects[row["leader"]]
    row["pivot"]=tuple(obj.matrix_world.translation/S)
    rec=k.pivot_record(obj,row["kind"])
    rec.update(members=row["members"],parent_group=row["parent"],leader=row["leader"],
               joint_axis_local=row["axis"],joint_type=row["kind"],
               joint_limits=list(row["limits"]),rest_parent_local=[list(r) for r in obj.matrix_local])
    pivots["groups"][g]=rec
    pivots["objects"].extend(k.pivot_record(bpy.data.objects[n],row["kind"]) for n in row["members"])
    if row["kind"] in ("hinge","yaw"):
        pivots["poses"]["craft"][g]=0
pivots["objects"].extend(k.pivot_record(o,"static") for o in objects if o.name not in member_group)
report.update(k.object_report(objects))
report["arm_landmarks_studs"]=arm_landmarks
pin_checks={}
for side in ("L","R"):
    for joint in ("Upper","Fore","Tool"):
        g=f"Arm{side}_{joint}"
        caps=bpy.data.objects[f"FAB_Anim_{g}_Steel"]
        coords=np.array([v.co[:] for v in caps.data.vertices])
        _,axes=np.linalg.eigh(np.cov(coords.T))
        alignment=abs(float(axes[0,-1]))
        pin_checks[g]={"bearing_axis_dot_local_X":alignment,"passes":alignment>.999}
assert all(row["passes"] for row in pin_checks.values()),pin_checks
report["bearing_axis_checks"]=pin_checks
# Check the full preserved slide range, including end blocks beside the posts.
# The carriage intentionally wraps the long rail; rail end blocks are obstacles.
head_x=[(bpy.data.objects[n].matrix_world@v.co).x/S
        for g in ("PrintHead","PrintNozzleLight") for n in groups[g]["members"]
        for v in bpy.data.objects[n].data.vertices]
obstacle_x=[p[0] for p in gantry.v]
obstacle_x.extend(gantrydark.v[i][0] for a,b in rail_end_vertex_ranges for i in range(a,b))
opening=(max(x for x in obstacle_x if x<-.16),min(x for x in obstacle_x if x>-.16))
travel=groups["PrintHead"]["limits"]
slide_clearance={"left_studs":min(head_x)+travel[0]-opening[0],
                 "right_studs":opening[1]-max(head_x)-travel[1],
                 "travel_studs":list(travel)}
slide_clearance["passes"]=min(slide_clearance["left_studs"],slide_clearance["right_studs"])>.03
assert slide_clearance["passes"],slide_clearance
report["print_head_slide_clearance"]=slide_clearance
pivots["rest_pose_fit"]=rest_fit
pivots["craft_pose_fit"]=fit_craft_pose()
print("POSE FIT",json.dumps(pivots["craft_pose_fit"]),flush=True)

if "--master-preview" in sys.argv:
    render("three-quarter",HERE/".runtime"/"master-preview.png")
    f.compare(REF/"view-three-quarter.png",HERE/".runtime"/"master-preview.png",
              HERE/".runtime"/"compare-master.png","three-quarter")
    apply_pose(1,0)
    render("three-quarter",HERE/".runtime"/"craft-preview.png")
    f.pose_comparison(REF/"arms-pose.png",HERE/".runtime"/"craft-preview.png",
                      HERE/".runtime"/"pose-preview.png")
    k.write_json(HERE/".runtime"/"pose-fit-preview.json",pivots["craft_pose_fit"])
    sys.exit(0)


differences=[
    "Exact reference matching is not achieved. The master, front and secondary projections disagree; the master drives the authored proportions and camera.",
    "The gantry width and print-head position are refitted to the master; the beam slope, post profiles and head details remain approximate.",
    "The plate is now thick and mounted on a raised sand slab, but the slab corner trajectories, plate position and ellipse remain offset from the master.",
    "Seven chunky steel clamps follow the master's front-central phase. Their individual positions and widths are approximate; the top reference uses a different phase.",
    "The console's screen tilt and housing profile, pod front transitions, three-slot vent frame and orange-band trajectory still differ in detail.",
    "The rigid hinge axes align with the visible bearing axes. Green-link depth, pin proportions and hidden joint details remain inferred from inconsistent projections.",
    "Both craft arms lift and reach inward at fixed lengths. The right elbow and shoulder retain the largest pose residuals; the source changes the shoulder stem and apparent link lengths.",
    "Gripper fingers have three separate knuckle pivots; their curl, thickness, spacing and tool-tip orientation remain approximate.",
    "Hose bows and collars differ from the source, and animation still requires endpoint-following orientation plus local-Z span scaling.",
    "Foot nests are taller, but their polygonal profiles, the front drawer depth, guard shapes, fastener sizes and panel seams are not exact traces.",
    "The master cannot establish the hidden back and left surfaces. Those service panels follow the secondary views and remain visibly inconsistent with some orthographic silhouettes.",
    "The inherited MK1 palette is unchanged. Clean PBR shading, orange/yellow intensity and cyan emission do not reproduce the concept's texture grain, bloom and highlights."
]
if not GEOMETRY_ONLY:
    comparisons={"method":{"alignment":"MK1 uniform longest-dimension fit, centred. No nonuniform warp, dilation, silhouette editing or camera cropping.",
                            "reference_mask":"Calibrated saturation>0.16 OR maxRGB<125; same MK1 enclosed-hole fill<=1000 source pixels. Raw .09/112 scores and images retained under raw-mk1-threshold/ because that threshold includes blue-grey reference backgrounds.",
                            "model_mask":"Transparent render alpha>0.5, no floor or glow; real interior air gaps preserved.",
                            "limitations":"IoU evaluates silhouettes, not detail alignment. Generated views are inconsistent."},
                 "views":{},"camera_parameters":camera_specs,"camera_projection":"Front/back/left/right/top orthographic; master perspective.",
                 "source_sha256":source_hashes,"remaining_visible_differences":differences,
                 "exact_reference_match":False,
                 "before_fixpass":{"views":{v:r["silhouette_iou"] for v,r in baseline["views"].items()},
                                   "craft_pose_rms_pixels":baseline_mesh["craft_pose_rms_pixels"]}}
    for name in VIEWS:
        path=HERE/("render-"+name+".png")
        render(name,path)
        raw_dir=HERE/"raw-mk1-threshold"; raw_dir.mkdir(exist_ok=True)
        raw=k.compare(REF/("view-"+name+".png"),path,raw_dir/("compare-"+name+".png"),name)
        comparisons["views"][name]=f.compare(REF/("view-"+name+".png"),path,HERE/("compare-"+name+".png"),name)
        comparisons["views"][name]["raw_mk1_threshold_iou"]=raw["silhouette_iou"]
        assert comparisons["views"][name]["render_not_clipped"]
        print("COMPARE",name,comparisons["views"][name]["silhouette_iou"],flush=True)
    k.write_json(HERE/"compare.json",comparisons)
    f.sheet([HERE/("render-"+v+".png") for v in VIEWS],["FAB / "+v for v in VIEWS],HERE/"fabricator-sheet.png")
    k.save_png(HERE/"fabricator-three-quarter.png",f.on_gray(k.load_image(HERE/"render-three-quarter.png")))
    if COMPARE_ONLY:
        k.write_json(HERE/"preview-mesh-report.json",report)
        print("COMPARISON PREVIEW COMPLETE",flush=True)
        sys.exit(0)
    if not QUICK:
        floor_mat=k.material("PreviewGray","#D9DBDF","SmoothPlastic")
        floor_mesh=k.Mesh("FAB_Preview_Ground",floor_mat,preview)
        floor_mesh.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
        floor_obj=floor_mesh.finish()
        for name in ("three-quarter",):
            path=HERE/("beauty-"+name+".png")
            render(name,path)
            f.compare(REF/("view-"+name+".png"),path,HERE/("compare-"+name+".png"),name,
                      mask_path=HERE/("render-"+name+".png"))
        f.sheet([HERE/(("beauty-" if v=="three-quarter" else "render-")+v+".png") for v in VIEWS],
                ["FAB / "+v for v in VIEWS],HERE/"fabricator-sheet.png")
        k.save_png(HERE/"fabricator-three-quarter.png",f.on_gray(k.load_image(HERE/"beauty-three-quarter.png")))
        floor_obj.hide_render=True

    # Key all rigid joints: rest, craft, craft/close/slide, rest. Material copies
    # make independent pulse channels; they are removed before saving.
    neons=[o for o in objects if o.data.materials[0]["RobloxMaterial"]=="Neon"]
    originals={o.name:o.data.materials[0] for o in neons}
    for obj in neons:
        obj.data.materials[0]=obj.data.materials[0].copy()
    frames=(1,9,17,25)
    demo=[]
    for i,(frame,t,head) in enumerate(zip(frames,(0,1,1,0),(0,0,.75,0))):
        apply_pose(t,head)
        if frame==17:
            for j,val in enumerate((22,22,-22),1):
                finger_group=groups["ArmR_Finger"+str(j)]
                assert finger_group["limits"][0]<=val<=finger_group["limits"][1]
                obj=bpy.data.objects[finger_group["leader"]]
                obj.matrix_basis=rest[obj.name]@Matrix.Rotation(math.radians(val),4,"X")
            bpy.context.view_layer.update()
        for row in groups.values():
            obj=bpy.data.objects[row["leader"]]
            obj.keyframe_insert("location",frame=frame)
            obj.keyframe_insert("rotation_euler",frame=frame)
            obj.keyframe_insert("scale",frame=frame)
        for obj in neons:
            bs=f.bsdf(obj.data.materials[0])
            value=1.6 if i in (0,3) else (3 if i==1 else .5)
            if "Status" in obj.name:
                bar=int(obj.name.split("Status")[1][0])
                value=1.5 if i in (1,2) and i>=bar-1 else 1.6
            bs.inputs["Emission Strength"].default_value=value
            bs.inputs["Emission Strength"].keyframe_insert("default_value",frame=frame)
    scene.frame_start=1; scene.frame_end=25
    hose_checks=[]
    for frame in range(1,26):
        scene.frame_set(frame);bpy.context.view_layer.update();update_hoses()
        errors=[]
        for h in hose_data.values():
            obj=bpy.data.objects[groups[h["group"]]["leader"]]
            start=bpy.data.objects[groups[h["start_parent"]]["leader"]].matrix_world@Vector(h["start_local"])
            end=bpy.data.objects[groups[h["end_parent"]]["leader"]].matrix_world@Vector(h["end_local"])
            errors.extend(((obj.matrix_world.translation-start).length,
                           (obj.matrix_world@Vector((0,0,h["rest_chord_length"]))-end).length))
            for channel in ("location","rotation_euler","scale"):
                obj.keyframe_insert(channel,frame=frame)
        hose_checks.append({"frame":frame,"max_endpoint_error_studs":max(errors)})
    pivots["hose_animation_checks"]=hose_checks
    for frame in frames:
        scene.frame_set(frame); bpy.context.view_layer.update()
        render("three-quarter",HERE/f"anim-frame-{frame:02d}.png")
        demo.append({"frame":frame,"leader_world_matrices":{g:[list(r) for r in bpy.data.objects[v["leader"]].matrix_world] for g,v in groups.items()},
                     "emissions":{o.name:f.bsdf(o.data.materials[0]).inputs["Emission Strength"].default_value for o in neons}})
    f.sheet([HERE/f"anim-frame-{v:02d}.png" for v in frames],
            ["REST","CRAFT / PULSE","CRAFT / SLIDE","REST"],HERE/"anim-check.png",4,450)
    f.pose_comparison(REF/"arms-pose.png",HERE/"anim-frame-09.png",HERE/"pose-compare.png")
    for obj in objects:
        obj.animation_data_clear(); obj.matrix_basis=rest[obj.name]
    for obj in neons:
        temp=obj.data.materials[0]; temp.node_tree.animation_data_clear()
        obj.data.materials[0]=originals[obj.name]; bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions): bpy.data.actions.remove(action)
    scene.frame_set(1); scene.frame_end=250; bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=demo
    assert demo[0]["emissions"]==demo[-1]["emissions"]
    assert all(np.allclose(demo[0]["leader_world_matrices"][g],demo[-1]["leader_world_matrices"][g],atol=2e-5) for g in groups)

k.write_json(HERE/"pivots.json",pivots)
scene.camera=cameras["three-quarter"]
for obj in bpy.context.selected_objects: obj.select_set(False)
for obj in objects: obj.select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects["FAB_Body_Sage"]
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"Fabricator.blend"))
bpy.ops.export_scene.fbx(filepath=str(HERE/"Fabricator.fbx"),use_selection=True,
    object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",
    bake_anim=False,add_leaf_bones=False,axis_forward="-Y",axis_up="Z",
    apply_unit_scale=False,global_scale=1.0,path_mode="AUTO",use_custom_props=True)
bpy.ops.export_scene.gltf(filepath=str(HERE/"Fabricator.glb"),export_format="GLB",
    use_selection=True,export_apply=True,export_yup=True,export_animations=False,
    export_extras=True,export_materials="EXPORT",export_normals=True)
expected_parents={o.name:o.parent.name if o.parent else None for o in objects}
expected_world={o.name:np.array(o.matrix_world) for o in objects}
expected_local={o.name:np.array(o.matrix_local) for o in objects}
roundtrips={}
for ext in ("fbx","glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext=="fbx":
        bpy.ops.import_scene.fbx(filepath=str(HERE/"Fabricator.fbx"),use_custom_normals=True)
    else:
        bpy.ops.import_scene.gltf(filepath=str(HERE/"Fabricator.glb"))
    imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    r=k.object_report(imported)
    source={o["name"]:o for o in report["objects"]}; dest={o["name"]:o for o in r["objects"]}
    names=set(source)==set(dest)
    checks={"object_count":len(imported)==report["object_count"],"names":names,
        "total_triangles":r["triangles"]==report["triangles"],
        "per_object_triangles":names and all(source[n]["triangles"]==dest[n]["triangles"] for n in source),
        "bounds":names and all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ("bounds_min","bounds_max")),
        "origins":names and all(np.allclose(source[n]["origin"],dest[n]["origin"],atol=2e-4) for n in source),
        "single_material":all(len(o.data.materials)==1 for o in imported),
        "material_names":names and all(source[n]["materials"]==dest[n]["materials"] for n in source),
        "parents":all((o.parent.name if o.parent else None)==expected_parents.get(o.name) for o in imported),
        "world_transforms":all(np.allclose(np.array(o.matrix_world),expected_world[o.name],atol=2e-4) for o in imported),
        "parent_local_transforms":all(np.allclose(np.array(o.matrix_local),expected_local[o.name],atol=2e-4) for o in imported),
        "no_actions":len(bpy.data.actions)==0}
    roundtrips[ext]={"checks":checks,"object_count":r["object_count"],"triangles":r["triangles"],"dimensions":r["dimensions"]}
    print("ROUNDTRIP",ext,json.dumps(roundtrips[ext]),flush=True)
    assert all(checks.values()),roundtrips[ext]
report["export_roundtrips"]=roundtrips
bpy.ops.wm.open_mainfile(filepath=str(HERE/"Fabricator.blend")); bpy.context.view_layer.update()
saved=list(bpy.data.collections["Fabricator"].objects)
checks={"no_actions":len(bpy.data.actions)==0,"no_object_keys":all(o.animation_data is None for o in saved),
        "no_material_keys":all(m.node_tree.animation_data is None for m in bpy.data.materials if m.use_nodes),
        "no_modifiers":all(len(o.modifiers)==0 for o in saved),
        "rest_matrices":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=2e-5) for p in pivots["objects"]),
        "all_materials_from_MK1":all(o.data.materials[0].name in [m["RobloxMaterial"]+"_"+n for n,m in palette["materials"].items()] for o in saved),
        "plate_top_horizontal":bool(abs(np.ptp([v.co.z for v in bpy.data.objects["Runtime_FAB_BuildPlate_LunarSilver"].data.vertices])-PLATE_THICKNESS*S)<1e-5)}
assert all(checks.values()),checks
report["saved_rest_checks"]=checks
report["remaining_visible_differences"]=differences
report["craft_pose_rms_pixels"]=pivots["craft_pose_fit"]["rms_pixels"]
report["master_frame_fit"]=frame_fit
report["plate"]={"top_z":PLATE_TOP*S,"disc_thickness":PLATE_THICKNESS*S,
                 "deck_top_z":DECK_TOP*S,"disc_diameter":2.43*S,
                 "outer_diameter":3.78*S,"clamps":7}
report["requirements"]={"geometry_and_export_checks_pass":True,
    "all_six_iou_at_least_0_92":False if GEOMETRY_ONLY else all(r["passes_0_92"] for r in comparisons["views"].values()),
    "exact_visual_match":False,"art_approval":"not obtained",
    "studio_or_runtime_proof":False}
report["artifact_sha256"]={name:hashlib.sha256((HERE/name).read_bytes()).hexdigest()
                          for name in ("Fabricator.blend","Fabricator.fbx","Fabricator.glb","pivots.json","markers.json","palette.json")}
k.write_json(HERE/"mesh-report.json",report)
if not GEOMETRY_ONLY:
    rows="\n".join(f"| {v} | {baseline['views'][v]['silhouette_iou']:.6f} | {comparisons['views'][v]['silhouette_iou']:.6f} | {'PASS' if comparisons['views'][v]['passes_0_92'] else 'BELOW 0.92'} |" for v in VIEWS)
    grows="\n".join(f"| {g} | {tuple(round(v,4) for v in r['pivot'])} | {r['parent'] or '-'} | {r['kind']} {r['axis'] or ''} {r['limits']} | {pivots['poses']['craft'][g]} |" for g,r in groups.items())
    (HERE/"README.md").write_text(f"""# Fabricator - reference reconstruction / fix pass

**Status: built and export-verified; exactness gate not yet met. Not art-approved.**

## Geometry
- Bounds {report['bounds_min']} to {report['bounds_max']} studs.
- Dimensions {report['dimensions']}; {report['triangles']:,} triangles / 16,000; {report['object_count']} single-material mesh objects.
- Collection `Fabricator`; +Z up, front -Y; model ground origin (0,0,0).
- Required `Runtime_FAB_BuildPlate_LunarSilver` is a 2.43-stud diameter charcoal disc, {PLATE_THICKNESS*S:.5f} studs thick, top Z={PLATE_TOP*S:.5f}. The thick charcoal rim is 3.78 studs across; its bright cyan ring and seven chunky steel clamps are separate single-material objects.
- Chamfered sand slab top Z={DECK_TOP*S:.5f}, with four corner bolts. The green body and plinth use a flat central bow and swept front shoulders traced from `view-top.png`, resolved against the master.
- Steeper pods, enlarged console housing, longer articulated links, larger pin caps, revised hoses, chamfered sand posts and charcoal caps, raised foot nests, and refreshed drawer/guards/lights/stripe.
- All palette materials and exact names inherited from `../shield-generator/palette.json`. No new colours.

## Comparison
| View | Before | After | Gate |
|---|---:|---:|---|
{rows}

The comparison uses the same uniform scale/centering, calibrated .16/125 reference threshold, enclosed-hole handling, and transparent render alpha as before. No image warp, silhouette editing or camera cropping. Raw .09/112 results are also refreshed. Silhouette overlap does not establish detail matching.

Master priority, then front, then secondary views. Earlier sources, exports, comparisons and metadata are preserved in `before-fixpass/`. `master-frame-fit.json` records the current camera and explicit authored height scale {Z_FIT:.4f}; every view renders the same mesh. `camera-fit.json` is the old silhouette-only diagnostic.

## Rig
Every role has one leader MeshPart and optional single-material children at an identical joint origin. Group leader parents form the articulated hierarchy. `pivots.json` extends MK1 object records with members, parent group, world axes, parent-local rest matrices, limits and poses. Rest angles are zero offsets. Angles below are degrees, translations studs, emission entries strengths.

| Group | Rest pivot XYZ | Parent | Joint and limits | Craft offset |
|---|---|---|---|---:|
{grows}

The craft pose uses the same eight manual pin/palm landmarks in `arms-pose.png`, at fixed link lengths, with constraints for tool reach and actual elbow lift. RMS is **{baseline_mesh['craft_pose_rms_pixels']:.2f} -> {pivots['craft_pose_fit']['rms_pixels']:.2f} pixels** in the 1536x1024 source, using the updated rest camera registration; RMS excludes constraint penalties. `pivots.json` records each residual, the rest fit and measured angles. Elbow rise from rest is **left {pivots['craft_pose_fit']['elbow_lift_studs']['L']:.3f}, right {pivots['craft_pose_fit']['elbow_lift_studs']['R']:.3f} studs**. Both arms lift and reach inward. All {len(groups)} groups, parent relationships and numeric limits survive; rest pivots and shoulder local frames are refitted. The six arm hinge axes align with their modeled round bearings, verified from pin-cap geometry.

`anim-check.png` is rendered from actual keys at 1/9/17/25: rest, craft/pulse, craft/fingers closing/head slide, rest. Keyframes/actions and demo materials are removed before save. Hoses use endpoint-following CFrame plus local-Z span scaling; all 25 sampled frames assert coincident endpoints. Metadata includes their endpoint parent-local coordinates, rest length and scale formula. This requires that extra presentation handling in the game; no game implementation is supplied.

## Markers
`markers.json`: HoverPart Blender position (0, -0.7, {hover.z:.5f}); Roblox position (0, {hover.z:.5f}, 0.7). Roblox size 2.5 x 2.8 x 2.5; Blender size 2.5 x 2.5 x 2.8. Bottom Z={PLATE_TOP+.30:.5f}, exactly 0.3 above the plate. Seven updated collision boxes avoid HoverPart. Console face prompt and the front camera at 10 degrees elevation target the new hover centre. Markers are metadata, not exported visible meshes.

## Remaining visible differences
{chr(10).join('- '+s for s in differences)}

## Rebuild
```powershell
python -B assets/models/fabricator/run_fabricator.py
```
`--quick --master-preview`: two 512 px, 8-sample previews in `.runtime/`. `--quick --compare-only`: six comparison previews. Full build: 800 px, 32 samples, including animation. All use two CPU threads, no denoising, factory startup and background mode. `--geometry-only` skips evidence refresh and must not be used as final visual proof. Runtime/config/temp/log files stay here. `gen_kit.py` is imported read-only and its SHA-256 is checked against the baseline. Bytecode writes are disabled.

## Export verification
`Fabricator.blend`, `Fabricator.fbx`, `Fabricator.glb`. MK1 export flags exactly retained: FBX -Y forward/Z up, unit scale disabled; GLB standard Y up. Both fresh reimports check every object name/count, triangles, bounds, origins, material names, one material, parents, full world/parent-local transforms and no actions. Saved blend is reopened to verify all 75 rest matrices and no animation or modifiers. Print-head end-of-travel clearance from posts and rail end blocks is {slide_clearance['left_studs']:.3f}/{slide_clearance['right_studs']:.3f} studs, with the original +/-2.55 travel retained. `mesh-report.json` records evidence.

Native Roblox importer/pivot and game animation are untested; no Studio work. No commit. Task writes confined to this directory.
""",encoding="utf8")
print("FABRICATOR BUILD COMPLETE",flush=True)
