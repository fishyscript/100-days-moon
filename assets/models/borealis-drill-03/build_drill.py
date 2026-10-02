"""Borealis Drill 03: reproducible editable Blender art and portable exports.

Blender 4.4, Z up, front -Y. One source unit is intended as two Roblox studs.
Run: blender --background --threads 4 --python build_drill.py
Use -- --skip-renders to regenerate geometry and exports without previews.
The optional portal dressing is exported separately from the core POI.
"""
import bpy
import bmesh
import json
import math
import random
import sys
from pathlib import Path
from mathutils import Vector, Matrix

OUT = Path(__file__).resolve().parent
random.seed(303)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

# Shared Selene-family linear colors; single palette for all portable modules.
COLORS = {
    "ivory": (.64, .69, .67), "metal": (.25, .32, .36),
    "dark": (.065, .095, .12), "orange": (.88, .27, .075),
    "navy": (.025, .09, .19), "cyan": (.07, .74, .85),
    "amber": (1., .39, .055), "rubber": (.026, .035, .043),
    "silver": (.46, .56, .60), "dust": (.25, .28, .31),
    "rock": (.16, .19, .23), "rust": (.24, .095, .048),
}
MATS = {}
for name, rgb in COLORS.items():
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = .67
    bsdf.inputs["Metallic"].default_value = .38 if name in ("metal", "dark", "silver", "navy") else .08
    if name in ("cyan", "amber"):
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = 1.5
    MATS[name] = mat

CURRENT = None
def group(name):
    global CURRENT
    CURRENT = bpy.data.collections.get(name)
    if CURRENT is None:
        CURRENT = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(CURRENT)
    return CURRENT

def finish(obj, name, mat):
    obj.name = name
    for col in list(obj.users_collection):
        col.objects.unlink(obj)
    CURRENT.objects.link(obj)
    if mat:
        obj.data.materials.append(MATS[mat])
    return obj

def bevel(obj, width=.04):
    if width:
        mod = obj.modifiers.new("Machined edge", "BEVEL")
        mod.width = width
        mod.segments = 1
        mod = obj.modifiers.new("Corner normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj

def box(name, loc, size, mat, edge=.035):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return bevel(finish(obj, name, mat), edge)

def cyl(name, loc, radius, depth, mat, vertices=16, edge=.025):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    return bevel(finish(bpy.context.object, name, mat), min(edge, radius * .1))

def beam(name, a, b, width, mat, depth=None):
    a, b = Vector(a), Vector(b)
    obj = box(name, (a+b)/2, (width, depth or width, (b-a).length), mat, min(width/6, .03))
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return obj

def tube(name, points, radius, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = 1
    cu.bevel_depth = radius
    cu.bevel_resolution = 0
    spline = cu.splines.new("POLY")
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1)
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def text(name, body, loc, size, mat, rotation=(math.pi/2, 0, 0)):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = .002
    cu.resolution_u = 1
    cu.space_character = 1.13
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rotation
    obj.data.materials.append(MATS[mat])
    return obj

def mesh(name, verts, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    # Profiles can be supplied in either winding. Normalize closed solids only;
    # open curve ribbons and other deliberate sheets retain their authored side.
    bm=bmesh.new();bm.from_mesh(data)
    if bm.faces and all(edge.is_manifold for edge in bm.edges):
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        assert bm.calc_volume(signed=True)>0,name+" has inward closed-solid normals"
        bm.to_mesh(data);data.update()
    bm.free()
    obj = bpy.data.objects.new(name, data)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def prism(name, xz, yfront, yback, mat, edge=.025):
    n = len(xz)
    verts = [(x, yfront, z) for x, z in xz] + [(x, yback, z) for x, z in xz]
    # The closed-solid helper below normalizes either X/Z profile winding.
    faces = [tuple(range(n)), tuple(reversed(range(n, n*2)))]
    faces += [(i, i+n, (i+1)%n+n, (i+1)%n) for i in range(n)]
    return bevel(mesh(name, verts, faces, mat), edge)

def rock(name, loc, scale, mat="rock"):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1, location=loc)
    obj = finish(bpy.context.object, name, mat)
    obj.scale = scale
    obj.rotation_euler = (random.uniform(-.3, .3), random.uniform(-.3, .3), random.random()*6.28)
    return obj

def annulus(name, center, outer, inner, height, mat, n=20):
    x, y, z = center
    verts = []
    for dz in (-height/2, height/2):
        for r in (outer, inner):
            verts += [(x+r*math.cos(i*math.tau/n), y+r*math.sin(i*math.tau/n), z+dz) for i in range(n)]
    faces = []
    for i in range(n):
        j=(i+1)%n
        faces += [(i,j,2*n+j,2*n+i),(n+j,n+i,3*n+i,3*n+j),
                  (2*n+i,2*n+j,3*n+j,3*n+i),(j,i,n+i,n+j)]
    return bevel(mesh(name, verts, faces, mat), .025)

# Four tapering rails, large feet and spar joints establish the drill silhouette.
group("Drill_01_Footings")
cx, cy = 4., 2.
annulus("Segmented bore concrete collar", (cx, cy, .21), 3.05, 1.55, .42, "dust", 16)
annulus("Bore protective throat", (cx, cy, .5), 1.55, .82, .24, "dark", 20)
annulus("Bore polished collar", (cx, cy, .66), 1.26, .78, .16, "silver", 20)
for i in range(12):
    a=i*math.tau/12
    obj=box("Foundation expansion joint", (cx+2.34*math.cos(a),cy+2.34*math.sin(a),.438), (1.3,.06,.014), "dark", 0)
    obj.rotation_euler.z=a
for sx in (-1,1):
    for sy in (-1,1):
        x,y=cx+sx*4.8,cy+sy*3.8
        box("Tower footing", (x,y,.35), (2.25,2.15,.7), "dust", .2)
        box("Foot anchor plate", (x,y,.78), (1.6,1.6,.18), "dark", .075)
        for dx in (-.55,.55):
            for dy in (-.55,.55):
                cyl("Anchor stud", (x+dx,y+dy,.91), .12,.19,"silver",8)

group("Drill_02_Frame")
for sx in (-1,1):
    for sy in (-1,1):
        bottom=Vector((cx+sx*4.8,cy+sy*3.8,.9))
        top=Vector((cx+sx*2.1,cy+sy*1.85,20.25))
        beam("Heavy tapered tower rail",bottom,top,.62,"dark",.79)
        beam("Rail bright running face",bottom+Vector((0,-.44,.2)),top+Vector((0,-.44,-.2)),.18,"silver",.06)
        for t in (.18,.45,.74,.96):
            p=bottom.lerp(top,t)
            joint=box("Rail splice plate", p+Vector((0,-.46,0)), (.98,.17,1.1),"metal",.04)
            joint.rotation_euler= (top-bottom).to_track_quat("Z","Y").to_euler()
            for dz in (-.32,.32):
                bolt=cyl("Splice bolt",p+Vector((0,-.575,dz)),.09,.07,"silver",6,0)
                bolt.rotation_euler.x=math.pi/2
        # Short orange armored shins make the legs read at gameplay distance.
        p=bottom.lerp(top,.31)
        plate=box("Orange rail service cover",p+Vector((-.39*sx,0,0)),(.10,.62,3.0),"orange",.025)
        plate.rotation_euler=(top-bottom).to_track_quat("Z","Y").to_euler()
for z in (5.8,12.0,18.7):
    t=(z-.9)/19.35
    dx=4.8-2.7*t;dy=3.8-1.95*t
    for sy in (-1,1):
        beam("Orange horizontal tie",(cx-dx,cy+sy*dy,z),(cx+dx,cy+sy*dy,z),.36,"orange",.46)
    for sx in (-1,1):
        beam("Side cross tie",(cx+sx*dx,cy-dy,z),(cx+sx*dx,cy+dy,z),.28,"metal")
# Open front exposes the mechanical train. Back and sides carry diagonals.
beam("Rear diagonal tie",(-.15,5.30,5.8),(6.83,4.38,12),.24,"orange")
beam("Rear diagonal upper",(1.17,4.38,12),(6.3,3.97,18.7),.24,"metal")
beam("Port diagonal",(.30,-.80,8.0),(1.3,4.2,14.0),.25,"orange")
beam("Starboard diagonal",(7.7,4.8,8.0),(6.7,-.2,14.0),.25,"orange")

group("Drill_03_DriveTrain")
cyl("Solid drill drive shaft",(cx,cy,7.8),.62,14.5,"silver",20)
for z,r,d,mat in [(.96,1.18,.34,"metal"),(1.24,.98,.20,"orange"),
                  (4.15,.86,.38,"dark"),(4.43,1.0,.18,"silver"),
                  (5.05,.93,.44,"metal"),(6.0,1.34,1.02,"dark"),
                  (7.22,1.72,1.4,"ivory"),(6.52,1.81,.30,"orange"),
                  (7.97,1.82,.28,"metal"),(8.35,1.19,.5,"dark"),
                  (11.3,.83,.27,"silver"),(12.0,1.12,.75,"metal"),
                  (14.65,1.66,4.3,"ivory"),(12.58,1.74,.35,"dark"),
                  (16.63,1.74,.37,"orange"),(18.0,1.37,2.4,"metal"),
                  (19.23,1.59,.26,"silver"),(20.55,1.59,2.5,"ivory"),
                  (20.05,1.63,.5,"orange")]:
    cyl("Drive train / "+mat,(cx,cy,z),r,d,mat,20)
for z,r in ((1.05,1.08),(6.55,1.76),(8.0,1.77),(12.63,1.7),(16.7,1.69),(19.31,1.46),(21.8,1.35)):
    for i in range(8):
        a=i*math.tau/8
        cyl("Flange fastener",(cx+r*math.cos(a),cy+r*math.sin(a),z+.09),.085,.12,"silver",6,0)
for sx in (-1,1):
    x=cx+sx*1.42
    cyl("Exposed hydraulic ram",(x,cy,10.3),.16,4.25,"silver",12)
    cyl("Hydraulic cylinder",(x,cy,9.25),.26,1.5,"dark",12)
    box("Hydraulic orange mount",(x,cy,8.35),(.65,.6,.45),"orange",.05)
    tube("Hydraulic hose",[(x,cy+.3,9),(x+sx*.38,cy+.5,10),(x+sx*.4,cy+.4,12.1),(x,cy+.2,12.5)],.075,"rubber")
for z in (7.17,14.55,20.85):
    box("Drive inspection strip",(cx,cy-1.665,z),(.50,.065,.83),"dark",.015)
    box("Inspection cyan status",(cx,cy-1.708,z+.20),(.23,.025,.06),"cyan",.006)
text("Machine designation","03",(cx-.51,cy-1.688,14.1),.88,"dark")

group("Drill_04_ServiceDamage")
# A bent boom, torn plate and slack ends make damage directional and intentional.
beam("Damaged service boom root",(7.0,3.0,12.5),(10.25,3.65,11.55),.32,"orange")
beam("Damaged service boom bent end",(10.25,3.65,11.55),(11.4,3.7,10.9),.3,"orange")
tube("Severed boom cable",[(11.1,3.68,10.96),(11.27,3.62,9.8),(11.05,3.8,8.4),(11.38,3.8,7.4)],.065,"rubber")
tube("Bare cable contact",[(11.38,3.8,7.4),(11.45,3.8,7.17)],.036,"orange")
beam("Cracked bracing remnant",(7.7,-.65,8.3),(8.15,-.85,10.3),.25,"rust")
prism("Jagged hanging rail armor",[(7.75,8.4),(8.27,8.6),(8.53,7.75),(8.19,7.35),(8.37,6.62),(7.88,6.78)],-1.16,-1.05,"orange")
for z in (10.5,11.25,12.0,12.75,13.5,14.25,15.0,15.75,16.5,17.25):
    beam("Rear maintenance ladder rung",(2.7,4.1,z),(3.7,4.1,z),.07,"silver")
beam("Rear ladder rail",(2.7,4.1,10.35),(2.7,4.1,17.5),.08,"dark")
beam("Rear ladder rail",(3.7,4.1,10.35),(3.7,4.1,17.5),.08,"dark")
for x in (1.0,7.0):
    beam("Floodlight bracket",(x,.1,18.7),(x,-.8,19.1),.15,"dark")
    lamp=box("Tower floodlight housing",(x,-.94,19.25),(1.05,.35,1.4),"dark",.08)
    lamp.rotation_euler.x=-.22
    for dx in (-.24,.24):
        for dz in (-.38,0,.38):
            box("Floodlight lens",(x+dx,-1.145,19.25+dz),(.30,.035,.27),"ivory",.015)
tube("Drill main loom",[(-.45,5.45,.25),(-.62,5.52,2),(-.25,5.2,7),(.1,4.9,12),(1.0,4.25,18.8)],.13,"rubber")

# Low threshold, a 5.0-unit clear opening, and a broad 1:6 ramp.
group("Shelter_05_FloorRamp")
box("Shelter dark underframe",(-10,-2.5,.22),(10.8,8.8,.44),"dark",.08)
box("Shelter walking floor",(-10,-2.5,.48),(10.35,8.36,.14),"metal",.035)
for x in (-13.3,-11.6,-9.9,-8.2,-6.5):
    box("Floor panel joint",(x,-2.45,.554),(.035,8.1,.013),"dark",0)
for y in (-5.2,-3.1,-1.0,1.0):
    box("Floor cross seam",(-10,y,.554),(10.1,.035,.013),"dark",0)
prism("Wide usable entry ramp",[(-12.6,0),(-7.4,0),(-7.4,.09),(-12.6,.09)],-10.45,-10.25,"metal",0)
# Explicit wedge with upper endpoint meeting the floor, no high step.
mesh("Entry ramp wedge",[(-12.6,-10.3,0),(-7.4,-10.3,0),(-7.4,-6.86,0),(-12.6,-6.86,0),
                         (-12.6,-10.3,.09),(-7.4,-10.3,.09),(-7.4,-6.86,.55),(-12.6,-6.86,.55)],
     [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],"metal")
for x in (-12.26,-7.74):
    beam("Ramp orange edge marking",(x,-10.28,.11),(x,-6.88,.57),.13,"orange",.05)
for y in (-9.8,-9.1,-8.4,-7.7):
    z=.11+(.46*(y+10.3)/3.44)
    box("Ramp traction rib",(-10,y,z),(4.08,.035,.035),"silver",0)
for x in (-12.15,-7.85):
    box("Entry aisle stripe",(x,-3.8,.569),(.12,5.45,.024),"orange",.005)

group("Shelter_06_Walls")
box("Shelter rear wall",(-10,1.9,3.0),(10.6,.26,4.9),"ivory",.075)
for x in (-15.28,-4.72):
    box("Shelter side lower wall",(x,-2.5,1.22),(.26,8.5,1.34),"ivory",.065)
    box("Shelter side upper wall",(x,-2.5,4.78),(.26,8.5,1.34),"ivory",.065)
    for y in (-5.9,.9):
        box("Shelter side solid panel",(x,y,3.0),(.26,1.55,2.3),"ivory",.04)
    box("Recessed long side observation glass",(x,-2.5,3.07),(.12,5.5,2.12),"navy",.03)
    for z in (2.03,4.08):
        box("Side window seal",(x,-2.5,z),(.36,5.62,.13),"dark",.014)
    for y in (-5.25,.25):
        box("Side window upright",(x,y,3.05),(.35,.14,2.12),"dark",.014)
    box("Window center mullion",(x,-2.5,3.05),(.35,.13,2.06),"metal",.012)
    box("Side orange belt",(x,-2.5,1.71),(.30,8.3,.24),"orange",.012)
for x in (-13.86,-6.14):
    box("Front wall wing",(x,-6.75,3.0),(2.6,.30,4.9),"ivory",.065)
    box("Front recessed service panel",(x,-6.925,3.25),(1.42,.08,1.9),"dark",.03)
    box("Service panel inner plate",(x,-6.975,3.25),(1.12,.045,1.62),"metal",.035)
    for z in (2.7,2.9,3.1):
        box("Service panel vent",(x,-7.007,z),(.65,.015,.045),"dark",0)
for x in (-15.22,-4.78):
    for y in (-6.7,1.83):
        box("Shelter corner bumper",(x,y,3.02),(.55,.56,5.0),"orange",.10)
        box("Corner kick plate",(x,y-.08,1.0),(.60,.63,.85),"dark",.07)
box("Door broad lintel",(-10,-6.78,5.18),(5.1,.42,.53),"dark",.06)
for x in (-12.58,-7.42):
    box("Door side jamb",(x,-6.9,2.8),(.16,.31,4.46),"dark",.03)
    box("Door guide safety stripe",(x,-7.07,2.2),(.10,.03,2.1),"orange",.006)
box("Door illuminated strip",(-10,-7.025,4.98),(3.87,.06,.11),"ivory",.012)
box("Station name plaque",(-10,-6.965,5.31),(4.5,.03,.26),"navy",.012)
text("Station identification","BOREALIS / 03",(-12.03,-6.989,5.23),.21,"ivory")
text("Shelter caution","CONTROL",(-14.57,-6.949,1.72),.23,"dark")
text("Shelter number","03",(-6.6,-6.948,1.58),.6,"dark")

group("Shelter_07_RemovableRoof")
box("Shelter crown",(-10,-2.5,5.59),(10.9,8.99,.31),"ivory",.14)
for x in (-14.55,-5.45):
    box("Roof orange band",(x,-2.5,5.77),(.36,8.7,.036),"orange",.008)
for y in (-4.75,-.25):
    box("Roof panel seam",(-10,y,5.76),(10.1,.04,.012),"metal",0)
box("Roof folded radiator foot",(-11.35,-1.4,5.87),(3.1,2.5,.2),"metal",.045)
rad=box("Roof radiator dark frame",(-11.35,-1.4,6.18),(2.65,1.85,.14),"dark",.04)
rad.rotation_euler.x=.20
for i in range(8):
    x=-12.4+i*.30
    o=box("Roof radiator fin",(x,-1.4,6.28),(.055,1.65,.06),"silver",.008)
    o.rotation_euler.x=.20
cyl("Short communications mast",(-5.7,.6,6.60),.065,1.65,"silver",10)
cyl("Antenna base",(-5.7,.6,5.93),.20,.40,"dark",12)
box("Shelter roof fan housing",(-7.35,-1.4,5.99),(1.58,1.48,.39),"dark",.06)
for i in range(5):
    box("Fan slat",(-7.92+i*.29,-1.4,6.2),(.09,1.17,.06),"metal",.01)

group("Shelter_08_ReachableInterior")
# Console and lockers hug the perimeter, keeping the central aisle open.
box("Console plinth",(-10,.47,1.20),(4.4,1.3,1.29),"dark",.06)
box("Console worktop",(-10,.23,1.91),(4.65,1.8,.20),"metal",.075)
for x in (-11.42,-10,-8.58):
    box("Monitor frame",(x,.58,2.78),(1.31,.24,1.13),"dark",.055)
    box("Monitor cyan display",(x,.432,2.78),(1.10,.025,.88),"navy",.022)
    for i in range(3):
        box("Display telemetry line",(x-.18,.411,2.95-i*.17),(.54,.012,.035),"cyan",0)
    box("Display chart baseline",(x+.29,.41,2.73),(.04,.01,.47),"cyan",0)
    for i in range(4):
        box("Console hard key",(x-.35+i*.22,-.04,2.045),(.13,.15,.04),"silver",.008)
    box("Console amber key",(x+.39,-.35,2.045),(.18,.19,.04),"orange",.015)
text("Console header","CORE / DEPTH / LOAD",(-12.08,.419,3.45),.15,"dark")
for x in (-14.18,-5.77):
    box("Tall reachable locker",(x,.64,2.58),(1.42,1.62,4.03),"metal",.06)
    box("Locker inset door",(x,-.2,2.57),(1.24,.065,3.80),"ivory",.035)
    box("Locker recessed handle",(x+.35,-.25,2.43),(.10,.10,.61),"dark",.018)
    for z in (3.62,3.79,3.96):
        box("Locker ventilation",(x,-.252,z),(.67,.012,.047),"dark",0)
    box("Locker designation band",(x,-.253,1.16),(.72,.015,.16),"orange",.003)
box("Tool bench",(-5.71,-3.43,1.2),(1.35,2.7,1.3),"dark",.055)
box("Tool bench top",(-5.71,-3.43,1.91),(1.57,2.88,.20),"silver",.05)
for y in (-4.32,-3.40,-2.48):
    box("Bench drawer",(-6.416,y,1.21),(.08,.77,1.0),"ivory",.018)
    box("Drawer handle",(-6.48,y,1.48),(.08,.36,.09),"dark",.012)
box("Workbench sample case",(-5.68,-3.0,2.27),(.92,1.16,.49),"orange",.035)
box("Case lid",(-5.68,-3.0,2.54),(.97,1.2,.09),"dark",.025)
box("Safety kit rear",(-12.81,1.72,3.61),(.82,.15,1.03),"orange",.035)
box("Safety cross vertical",(-12.81,1.62,3.66),(.12,.02,.5),"ivory",.005)
box("Safety cross horizontal",(-12.81,1.616,3.66),(.48,.022,.13),"ivory",.005)

group("Site_09_PowerCables")
box("Detached power unit",(-14.0,-9.4,.85),(2.75,2.3,1.7),"orange",.13)
box("Generator dark top",(-14,-9.4,1.77),(2.81,2.35,.17),"dark",.06)
box("Generator vent inset",(-14,-10.59,.88),(1.88,.075,1.19),"dark",.035)
for z in (.43,.65,.87,1.09,1.31):
    box("Generator vent slat",(-14,-10.64,z),(1.63,.07,.08),"metal",.013)
for x in (-15.21,-12.79):
    box("Generator corner guard",(x,-9.4,.92),(.21,2.36,1.75),"dark",.03)
box("Generator status",(-14.80,-10.685,1.47),(.48,.025,.12),"cyan",.01)
tube("Cable from power unit around shelter",[(-15.1,-9.1,.2),(-16,-8.3,.14),(-16.2,-4,.13),(-16.0,2.65,.13),(-12,3.25,.13),(-5,3.3,.13),(-1,4.4,.14)],.115,"rubber")
tube("Generator short spare coil",[(-14,-10.8,.17),(-15.6,-11.1,.12),(-16,-10.5,.12),(-15.7,-9.7,.12),(-15.1,-9.3,.12)],.09,"rubber")

group("Site_10_SampleRacks")
for rx,ry in ((-2.5,-9.2),(1.15,-10.6)):
    box("Core sample rack skid",(rx,ry,.13),(3.15,1.45,.26),"dark",.035)
    for dx in (-1.40,1.40):
        for dy in (-.58,.58):
            beam("Sample rack post",(rx+dx,ry+dy,.23),(rx+dx,ry+dy,2.16),.13,"metal")
    for z in (.5,1.88):
        for dy in (-.57,.57):
            beam("Rack crossbar",(rx-1.47,ry+dy,z),(rx+1.47,ry+dy,z),.12,"silver")
    for dx in (-.94,-.31,.31,.94):
        cyl("Core canister",(rx+dx,ry,1.13),.24,1.69,"metal",12)
        for z in (.48,1.65):
            cyl("Canister orange seal",(rx+dx,ry,z),.263,.13,"orange",12,.014)
        cyl("Canister cap",(rx+dx,ry,2.0),.23,.11,"dark",12,.015)
        box("Canister ID",(rx+dx,ry-.239,1.14),(.14,.028,.36),"ivory",.006)
box("Sealed sample crate",(4.1,-10.75,.53),(1.5,1.45,1.06),"ivory",.065)
box("Crate lid",(4.1,-10.75,1.11),(1.57,1.5,.16),"metal",.035)
for x in (3.57,4.63):
    box("Crate orange retaining strap",(x,-10.75,.58),(.14,1.51,1.13),"orange",.012)

group("Site_11_TippedHopper")
# Open front and raised rear rim give a recognizable tipped scoop silhouette.
hx,hy=12.35,-6.25
prism("Hopper port cheek",[(hx-2.4,.15),(hx-2.4,2.0),(hx-1.8,2.7),(hx-1.8,.15)],hy-1.6,hy+1.8,"orange")
prism("Hopper starboard cheek",[(hx+1.8,.15),(hx+1.8,2.7),(hx+2.4,2.0),(hx+2.4,.15)],hy-1.6,hy+1.8,"orange")
box("Hopper rear wall",(hx,hy+1.66,1.35),(4.5,.24,2.4),"dark",.08)
beam("Hopper overhead rear lip",(hx-2.32,hy+1.6,2.68),(hx+2.32,hy+1.6,2.68),.27,"orange")
box("Hopper back armor",(hx,hy+1.8,1.42),(3.9,.10,1.97),"ivory",.06)
box("Hopper scuffed base",(hx,hy,.12),(4.15,3.32,.24),"metal",.04)
for i in range(16):
    x=hx+random.uniform(-1.5,1.5);y=hy+random.uniform(-2.5,1.2)
    rock("Spilled ore",(x,y,.24),(.3+random.random()*.3,.3+random.random()*.25,.25+random.random()*.30),"rock" if i%3 else "dust")
for x in (hx-2.0,hx+2.0):
    for z in (.56,1.42,2.14):
        bolt=cyl("Hopper exposed fastener",(x,hy-1.63,z),.085,.055,"silver",6,0)
        bolt.rotation_euler.x=math.pi/2
# Tip the empty hopper forward onto its lip. Spilled ore remains on the ground.
hopper_parts=[obj for obj in CURRENT.objects if obj.name.startswith("Hopper")]
tip=Matrix.Translation(Vector((hx,hy,0))) @ Matrix.Rotation(math.radians(57),4,"X") @ Matrix.Translation(Vector((-hx,-hy,0)))
for obj in hopper_parts:obj.matrix_world=tip@obj.matrix_world
bpy.context.view_layer.update()
lowest=min((obj.matrix_world@Vector(corner)).z for obj in hopper_parts for corner in obj.bound_box)
for obj in hopper_parts:obj.location.z-=lowest
panel=box("Separated drill armor",(9.7,-10.4,.23),(2.42,1.12,.15),"ivory",.025)
panel.rotation_euler=(.08,-.13,.30)
beam("Armor reinforcing bar",(8.7,-10.35,.31),(10.7,-9.73,.40),.13,"orange")

group("OptionalCave_12_Portal")
# An open arch only. It is neither a cave interior nor a terrain cut.
px,py=13.45,11.0
arch=[(-3.0,0),(-3.0,3.8),(-1.87,5.35),(1.87,5.35),(3.0,3.8),(3.0,0)]
for i,(a,b) in enumerate(zip(arch,arch[1:])):
    beam("Portal structural segment",(px+a[0],py,a[1]),(px+b[0],py,b[1]),.57,"dark",.78)
    if i in (1,2,3):
        beam("Portal orange outer trim",(px+a[0],py-.45,a[1]),(px+b[0],py-.45,b[1]),.12,"orange",.07)
for side in (-1,1):
    box("Portal foot",(px+side*3.0,py,.3),(1.04,1.25,.6),"metal",.06)
    box("Portal guide light",(px+side*2.98,py-.42,1.56),(.13,.04,.79),"ivory",.012)
beam("Portal lintel worklight",(px-.82,py-.42,5.3),(px+.82,py-.42,5.3),.10,"ivory",.06)
box("Portal identifier",(px,py-.48,5.72),(1.30,.075,.43),"orange",.025)
text("Portal number","03",(px-.30,py-.529,5.59),.35,"dark")

group("OptionalCave_13_RockSkirt")
for side in (-1,1):
    for j in range(5):
        x=px+side*(3.55+(j%2)*.8)
        y=py+(j//2)*1.15
        rock("Portal side rock",(x,y,1.1+(j%2)*1.3),(1.14,1.23,1.6),"rock")
for i in range(5):
    rock("Portal upper rock",(px-2.7+i*1.35,py+.65,5.53),(1.0,1.28,.77),"rock")

# Presentation objects never appear in any portable mesh export.
group("Presentation_Terrain")
pad=cyl("Lunar presentation ground",(0,1,-.37),23.8,.67,"rock",80,0)
pad.scale.y=.75
for i in range(86):
    a=random.random()*math.tau;r=random.uniform(17.7,22.8)
    rock("Regolith scatter",(math.cos(a)*r,1+math.sin(a)*r*.75,-.01),(.12+random.random()*.38,.12+random.random()*.31,.09+random.random()*.22),"dust")
# The optional portal remains visibly open, without a fake cave backdrop.
group("Presentation_Lights_Cameras")
box("Studio backdrop",(0,0,-.88),(2000,2000,.2),"dark",0)
def area(name,loc,color,power,size,target):
    data=bpy.data.lights.new(name,"AREA")
    data.energy=power;data.shape="DISK";data.size=size;data.color=color
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    return obj
area("Cold sky",(-10,-12,29),(.58,.76,1),3500,18,(0,0,7))
area("Warm lunar bounce",(7,17,25),(1,.63,.35),4200,13,(0,0,7))
area("Shelter gentle light",(-10,-2.2,4.8),(.56,.86,1),95,3,(-10,-.2,1.5))
data=bpy.data.lights.new("Lunar sun","SUN");data.energy=2.5;data.angle=.1;data.color=(1,.87,.70)
sun=bpy.data.objects.new("Lunar sun",data);CURRENT.objects.link(sun);sun.rotation_euler=(.48,-.5,-.6)
def camera(name,loc,target,scale):
    data=bpy.data.cameras.new(name);data.type="ORTHO";data.ortho_scale=scale;data.clip_end=3000
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    return obj
hero=camera("01 HERO",(40,-57,35),(0,0,8),52)
rear=camera("02 REAR",(-45,49,31),(0,1,8),52)
interior=camera("03 INTERIOR",(-26,-28,25),(-10,-2.8,2.3),17.5)
scene=bpy.context.scene
scene.camera=hero;scene.render.engine="CYCLES";scene.cycles.samples=24;scene.cycles.use_denoising=True
scene.cycles.max_bounces=6;scene.render.threads_mode="FIXED";scene.render.threads=4
scene.render.resolution_x=1800;scene.render.resolution_y=1400;scene.render.resolution_percentage=100
scene.world.use_nodes=True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value=(.16,.21,.3,1)
scene.world.node_tree.nodes.get("Background").inputs[1].default_value=.40
scene.view_settings.view_transform="AgX";scene.view_settings.look="AgX - Medium High Contrast"
scene.render.image_settings.file_format="PNG";scene.render.film_transparent=False
scene.unit_settings.system="NONE"
scene["Asset"]="BOREALIS DRILL 03 - damaged lunar extraction station"
scene["Scale"]="2 Roblox studs per Blender unit. Ground plane Z=0. Front=-Y."
scene["Integration caveat"]="Do not replace cave/socket transforms. Existing layout not verified. OptionalCave collections are separate dressing only."
scene["Clear opening"]="5.0 source units wide; minimum 4.2 source units high; low ramp to 0.55 floor"
for screen in bpy.data.screens:
    for ui in screen.areas:
        if ui.type=="VIEW_3D":
            ui.spaces.active.region_3d.view_perspective="CAMERA"
            ui.spaces.active.clip_end=3000
            ui.spaces.active.shading.type="MATERIAL"
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active=None
scene.render.filepath=str(OUT/"preview-hero.png")
# Editable collection structure is saved before any evaluated export join.
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"Borealis_Drill_03.blend"))
print("EDITABLE_SAVED",flush=True)
if "--skip-renders" not in sys.argv:
    bpy.ops.render.render(write_still=True)
    scene.camera=rear;scene.render.filepath=str(OUT/"preview-rear.png")
    bpy.ops.render.render(write_still=True)
    scene.camera=interior;scene.render.resolution_x=1500;scene.render.resolution_y=1400
    for obj in bpy.data.collections["Shelter_07_RemovableRoof"].objects: obj.hide_render=True
    scene.render.filepath=str(OUT/"preview-interior.png")
    bpy.ops.render.render(write_still=True)
    for obj in bpy.data.collections["Shelter_07_RemovableRoof"].objects: obj.hide_render=False
    scene.camera=hero
print("PREVIEWS_COMPLETE",flush=True)

# Deterministic palette UVs preserve color without per-piece material imports.
palette=bpy.data.images.new("Borealis_Palette",width=128,height=128,alpha=True)
names=list(COLORS);pixels=[0.0]*(128*128*4)
for y in range(128):
    for x in range(128):
        index=(y//32)*4+x//32
        rgb=COLORS[names[index]] if index<len(names) else COLORS["dark"]
        encoded=[12.92*c if c<=.0031308 else 1.055*c**(1/2.4)-.055 for c in rgb]
        k=(y*128+x)*4;pixels[k:k+4]=[*encoded,1]
palette.pixels.foreach_set(pixels)
palette.filepath_raw=str(OUT/"Borealis_Palette.png");palette.file_format="PNG";palette.save();palette.pack()
export_mat=bpy.data.materials.new("Borealis_shared_palette");export_mat.use_nodes=True
bsdf=export_mat.node_tree.nodes.get("Principled BSDF");bsdf.inputs["Roughness"].default_value=.67
tex=export_mat.node_tree.nodes.new("ShaderNodeTexImage");tex.image=palette
export_mat.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
source_cols=[c for c in bpy.data.collections if not c.name.startswith("Presentation_")]
group("EXPORT_TEMP")
exports=[];stats={};deps=bpy.context.evaluated_depsgraph_get()
for col in source_cols:
    pieces=[]
    for source in list(col.objects):
        if source.type not in ("MESH","CURVE","FONT"):continue
        data=bpy.data.meshes.new_from_object(source.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
        bm=bmesh.new();bm.from_mesh(data)
        if bm.faces and all(edge.is_manifold for edge in bm.edges):
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            bm.to_mesh(data);data.update()
        bm.free()
        obj=bpy.data.objects.new(source.name+"_export",data);CURRENT.objects.link(obj);obj.matrix_world=source.matrix_world.copy()
        for old_uv in list(data.uv_layers): data.uv_layers.remove(old_uv)
        uv=data.uv_layers.new(name="PaletteUV");uv.active_render=True
        for poly in data.polygons:
            material=data.materials[poly.material_index] if len(data.materials)>poly.material_index else MATS["dark"]
            index=names.index(material.name) if material.name in names else 2
            for loop in poly.loop_indices:uv.data[loop].uv=((index%4+.5)/4,(index//4+.5)/4)
            poly.material_index=0
        data.materials.clear();data.materials.append(export_mat);pieces.append(obj)
    if not pieces:continue
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces:obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join()
    obj=bpy.context.object;obj.name=col.name
    scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.data.calc_loop_triangles()
    stats[obj.name]={"triangles":len(obj.data.loop_triangles),"vertices":len(obj.data.vertices)}
    exports.append(obj)

def export_set(stem,objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.export_scene.fbx(filepath=str(OUT/(stem+".fbx")),use_selection=True,object_types={"MESH"},axis_forward="-Z",axis_up="Y",use_mesh_modifiers=True,add_leaf_bones=False,path_mode="COPY",embed_textures=True,bake_anim=False)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(stem+".glb")),export_format="GLB",use_selection=True,export_apply=True)
    coords=[obj.matrix_world@Vector(corner) for obj in objects for corner in obj.bound_box]
    bounds={a:[round(min(v[i] for v in coords),4),round(max(v[i] for v in coords),4)] for i,a in enumerate("XYZ")}
    return {"stem":stem,"mesh_modules":len(objects),"triangles":sum(stats[obj.name]["triangles"] for obj in objects),"bounds_blender_z_up":bounds,"modules":{obj.name:stats[obj.name] for obj in objects}}

core=export_set("Borealis_Drill_03",[obj for obj in exports if not obj.name.startswith("OptionalCave_")])
optional=export_set("Borealis_Drill_03_Cave_Optional",[obj for obj in exports if obj.name.startswith("OptionalCave_")])
report={"asset":"Borealis Drill 03","blender":bpy.app.version_string,"mesh_modules":len(exports),"triangles":sum(s["triangles"] for s in stats.values()),"exports":{"core":core,"optional_cave":optional},"units":{"roblox_studs_per_source_unit":2,"up_axis":"Z","front_axis":"-Y","ground_z":0},"access":{"door_clear_width_source_units":5.0,"door_min_clear_height_source_units":4.2,"floor_z":.55,"ramp_run":3.44,"ramp_rise":.46,"interior_aisle_min_width_source_units":3.5},"excludes":["presentation terrain","lights","cameras"],"runtime_integration":"Not imported, registered, playtested or published. Existing cave/socket transforms not verified; preserve them at future approved integration."}
assert report["mesh_modules"]<=15,report["mesh_modules"]
assert report["triangles"]<=30000,report["triangles"]
(OUT/"mesh-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("EXPORT_COMPLETE",json.dumps(report),flush=True)
