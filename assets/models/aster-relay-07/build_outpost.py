"""Build an editable lunar POI and portable art exports in Blender 4.4.

Run: blender --background --python build_outpost.py
Geometry uses Z up, front -Y, and an origin at ground level.
"""

import bpy
import math
import random
import json
import sys
from pathlib import Path
from mathutils import Vector, Quaternion

OUT = Path(__file__).resolve().parent
sys.path.insert(0, str(OUT))
random.seed(707)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

COLORS = {
    "ivory": (0.64, 0.69, 0.67),
    "metal": (0.25, 0.32, 0.36),
    "dark": (0.065, 0.095, 0.12),
    "orange": (0.88, 0.27, 0.075),
    "navy": (0.025, 0.09, 0.19),
    "cyan": (0.07, 0.74, 0.85),
    "amber": (1.0, 0.39, 0.055),
    "rubber": (0.026, 0.035, 0.043),
    "silver": (0.46, 0.56, 0.60),
    "dust": (0.25, 0.28, 0.31),
    "rock": (0.16, 0.19, 0.23),
}
MATS = {}
for name, rgb in COLORS.items():
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.65
    bsdf.inputs["Metallic"].default_value = 0.45 if name in ("metal", "dark", "silver", "navy") else 0.1
    if name in ("cyan", "amber"):
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = 2.2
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
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    CURRENT.objects.link(obj)
    if mat:
        obj.data.materials.append(MATS[mat])
    return obj

def bevel_obj(obj, width):
    if width > 0:
        mod = obj.modifiers.new("Small machined edge", "BEVEL")
        mod.width = width
        mod.segments = 1
        mod.affect = "EDGES"
        mod = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj

def box(name, loc, size, mat, bevel=0.05):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish(obj, name, mat)
    return bevel_obj(obj, bevel)

def cyl(name, loc, radius, depth, mat, vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    obj = finish(bpy.context.object, name, mat)
    return bevel_obj(obj, min(0.04, radius * 0.1))

def beam(name, a, b, width, mat):
    a, b = Vector(a), Vector(b)
    obj = box(name, (a+b)/2, (width, width, (b-a).length), mat, min(width/6, 0.035))
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return obj

def tube(name, points, radius, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = 1
    cu.bevel_depth = radius
    cu.bevel_resolution = 0
    cu.resolution_u = 2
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
    cu.extrude = 0.003
    cu.resolution_u = 2
    cu.space_character = 1.15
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
    obj = bpy.data.objects.new(name, data)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def prism(name, xz, yfront, yback, mat):
    n = len(xz)
    verts = [(x, yfront, z) for x,z in xz] + [(x,yback,z) for x,z in xz]
    faces = [tuple(reversed(range(n))), tuple(range(n,n*2))]
    faces += [(i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n)]
    return bevel_obj(mesh(name, verts, [tuple(reversed(f)) for f in faces], mat), 0.045)

# A real open doorway, full interior, and a separately editable roof.
group("Habitat_Structure")
for x in (-4.4,4.4):
    for y in (-3.3,3.3):
        cyl("Landing foot", (x,y,0.12),0.76,0.24,"dark",8)
        box("Isolation mount", (x,y,0.44),(0.55,0.6,0.5),"orange")
box("Floor subframe",(0,0,0.65),(10.1,7.8,0.5),"dark",0.15)
box("Interior floor",(0,0,0.95),(9.6,7.5,0.16),"metal")
for x in (-4.85,4.85):
    box("Thick side wall",(x,0,2.65),(0.3,7.65,3.4),"metal")
box("Back pressure bulkhead",(0,3.7,2.85),(9.45,0.32,3.8),"ivory")
# Front lower panels flank a 2.8-unit clear opening.
prism("Front left cheek",[(-4.85,0.92),(-1.42,0.92),(-1.42,5.03),(-3.9,5.03),(-4.85,4.08)],-3.94,-3.64,"ivory")
prism("Front right cheek",[(1.42,0.92),(4.85,0.92),(4.85,4.08),(3.9,5.03),(1.42,5.03)],-3.94,-3.64,"ivory")
prism("Door upper transom",[(-1.42,4),(-1.03,4.42),(1.03,4.42),(1.42,4),(1.42,5.03),(-1.42,5.03)],-3.96,-3.62,"dark")
for x in (-1.55,1.55):
    box("Door upright",(x,-4.08,2.48),(0.2,0.38,3.15),"orange")
    box("Door guide light",(x + (0.14 if x<0 else -0.14),-4.29,2.6),(0.055,0.035,1.85),"cyan",0.012)
beam("Door chamfer L",(-1.55,-4.08,4.05),(-1.03,-4.08,4.48),0.2,"orange")
beam("Door chamfer R",(1.55,-4.08,4.05),(1.03,-4.08,4.48),0.2,"orange")
box("Door lintel",(0,-4.08,4.47),(2.2,0.38,0.2),"orange")
# Emergency shutter is held open inside its cassette above the passage.
box("Retracted shutter cassette",(0,-3.51,4.64),(3.2,0.52,0.65),"metal")
for x in (-4.2,4.2):
    box("Wall sill protection",(x,-4.11,1.26),(1.05,0.2,0.32),"dark")
for x in (-4.0, 3.25):
    box("Front inset panel",(x,-4.12,2.75),(1.16,0.12,1.55),"dark")
    for z in (2.27,2.5,2.73,2.96,3.19):
        box("Bulkhead ventilation",(x,-4.2,z),(0.89,0.08,0.055),"metal",0.01)
box("Station badge",(-2.48,-4.12,3.3),(1.14,0.13,1.04),"orange")
text("Station number","07",(-2.95,-4.205,2.98),0.68,"ivory")
text("Access caption","AIRLOCK",(-0.9,-4.30,4.17),0.18,"ivory")
box("Manual access keypad",(1.99,-4.1,2.5),(0.43,0.22,0.65),"dark")
box("Keypad screen",(1.99,-4.22,2.66),(0.29,0.025,0.15),"amber")
for z in (2.34,2.46):
    for x in (1.87,2,2.13):
        box("Keypad key",(x,-4.23,z),(0.07,0.025,0.055),"silver",0.008)

group("Habitat_Roof")
box("Central roof",(0,0,5.12),(7.9,7.95,0.27),"ivory",0.13)
for s in (-1,1):
    roof = box("Chamfered roof shoulder",(s*4.43,0,4.62),(1.61,7.95,0.26),"ivory")
    roof.rotation_euler[1] = s*math.radians(43)
    for y in (-3.6,-1.2,1.2,3.6):
        beam("Exoskeleton sloping rib",(s*3.9,y,5.34),(s*5.17,y,4.08),0.19,"dark")
        box("Exoskeleton side rib",(s*5.02,y,2.57),(0.26,0.26,3.08),"dark")
    box("Roof safety stripe",(s*3.48,0,5.27),(0.27,7.74,0.03),"orange",0.005)
for y in (-3.61,-1.2,1.2,3.61):
    box("Roof transverse rib",(0,y,5.33),(7.93,0.18,0.17),"dark")
box("Rooftop thermal unit",(1.35,1.25,5.62),(2.75,2.5,0.65),"dark",0.12)
for y in [0.25+i*0.22 for i in range(10)]:
    box("Thermal radiator fin",(1.35,y,6.0),(2.43,0.075,0.26),"silver",0.008)
box("Rooftop comms cabinet",(-1.65,1.5,5.78),(1.2,1.4,1.0),"orange",0.1)
cyl("Short aerial",(-1.65,1.5,6.8),0.045,1.25,"dark",8)
cyl("Aerial light",(-1.65,1.5,7.46),0.12,0.18,"amber",12)
box("Roof label plate",(0,-2.25,5.31),(4.1,1.9,0.03),"dark",0.01)
text("Roof relay title","ASTER",(-1.55,-2.55,5.34),0.7,"ivory",(0,0,0))

group("Habitat_Details")
# Shallow window assemblies on the right-hand side, with geometric reflections.
for y in (-2.45,0.0,2.45):
    box("Window armor frame",(5.06,y,3.0),(0.2,1.68,1.58),"dark",0.12)
    box("Blue pressure window",(5.18,y,3.04),(0.05,1.39,1.23),"navy",0.09)
    box("Window central mullion",(5.225,y,3.04),(0.04,0.065,1.31),"metal",0.01)
    box("Window reflection",(5.232,y-0.31,3.5),(0.012,0.48,0.08),"silver",0.003)
    box("Window lower sill",(5.22,y,2.35),(0.18,1.7,0.18),"orange")
text("Exterior station name","ASTER / RELAY 07",(5.26,-3.10,1.6),0.36,"ivory",(math.pi/2,0,math.pi/2))
# Bolted panels and subtle damage on the front; large marks read at game scale.
for x in (-4.55,-3.5,-2.1,2.55,4.5):
    for z in (1.15,3.85):
        bolt = cyl("Bulkhead bolt",(x,-4.13,z),0.065,0.09,"silver",6)
        bolt.rotation_euler[0] = math.pi/2
for x,z,l in [(-3.1,1.7,.45),(-2.8,1.58,.29),(3.5,3.73,.51),(3.85,3.53,.3)]:
    obj=box("Paint chip",(x,-3.98,z),(l,0.02,0.045),"dark",0)
    obj.rotation_euler[1]=0.18

group("Habitat_Interior")
box("Interior equipment bench",(-2.6,2.55,1.72),(3.4,1.35,1.35),"dark")
box("Desk control surface",(-2.6,2.39,2.45),(3.5,1.65,0.15),"metal")
for x in (-3.45,-1.8):
    panel=box("Terminal housing",(x,2.45,3.14),(1.38,0.3,1.1),"dark")
    screen=box("Terminal screen",(x,2.275,3.14),(1.12,0.022,0.82),"cyan",0.015)
    for i in range(4):
        box("Screen signal line",(x-.16,2.252,2.9+i*.13),(.54-i*.07,.012,.025),"navy",0)
box("Rear orange service wall",(2.95,3.47,2.65),(2.9,0.12,3.04),"orange")
text("Interior service caption","SIGNAL LOST",(1.67,3.385,3.52),0.32,"dark")
box("Bunk dark frame",(3.25,1.65,1.43),(2.4,3.1,0.8),"dark")
box("Emergency bunk pad",(3.25,1.65,1.88),(2.17,2.85,0.2),"ivory",0.1)
box("Folded emergency blanket",(3.25,.67,2.02),(2.12,0.66,0.15),"orange")
box("Ceiling utility light",(0,0,4.96),(0.22,3.5,0.04),"cyan",0.01)
for y in (-2.8,-1.0,0.8):
    box("Floor access plate",(-2.2,y,1.044),(2.8,1.35,0.04),"dark",0.04)

group("Access_Deck")
box("Entry platform",(0,-5.05,0.75),(6.5,2.65,0.36),"dark",0.1)
for x in [-2.8+i*.4 for i in range(15)]:
    box("Deck non slip tread",(x,-5.05,0.95),(0.09,2.18,0.035),"silver",0.008)
for y,z,w in [(-6.6,.53,5.2),(-7.13,.32,5.2),(-7.65,.13,5.2)]:
    box("Wide access step",(0,y,z),(w,.57,.21),"metal")
    box("Step warning nosing",(0,y-.27,z+.11),(w,.035,.035),"orange",0.007)
for x in (-3.1,3.1):
    for y in (-6.08,-4.5):
        beam("Deck rail stanchion",(x,y,.88),(x,y,2.03),.1,"orange")
    beam("Deck upper handrail",(x,-6.08,2.03),(x,-4.5,2.03),.11,"orange")
    beam("Deck lower handrail",(x,-6.08,1.49),(x,-4.5,1.49),.075,"metal")
    box("Deck corner lamp",(x,-6.18,1.02),(.28,.25,.15),"amber")

# Dish tower: an open truss with a maintenance ladder and a gimballed receiver.
group("Dish_Tower")
CX,CY=-8.1,3.5
for a in (math.radians(-90), math.radians(30), math.radians(150)):
    x,y=CX+2.7*math.cos(a),CY+2.7*math.sin(a)
    box("Dish anchor pad",(x,y,.15),(1.45,1.45,.3),"dark",.14)
    beam("Orange tower leg",(x,y,.32),(CX+.6*math.cos(a),CY+.6*math.sin(a),6.1),.42,"orange")
    beam("Tower inner tie",(x,y,.55),(CX-.65*math.cos(a),CY-.65*math.sin(a),4.6),.15,"metal")
cyl("Tower base bearing",(CX,CY,5.85),1.25,.48,"dark",24)
cyl("Azimuth motor ring",(CX,CY,6.17),1.0,.3,"silver",24)
cyl("Yoke central spindle",(CX,CY,6.57),.52,.6,"orange",16)
for x in (CX-1.07,CX+1.07):
    beam("Receiver yoke",(x,CY,6.28),(x,CY+.8,7.72),.35,"dark")
    hub=cyl("Elevation bearing",(x,CY+.8,7.72),.53,.35,"orange",20)
    hub.rotation_euler[1]=math.pi/2
for x in (CX-.43,CX+.43):
    beam("Ladder stile",(x,CY-1.58,.3),(x,CY-1.0,5.52),.08,"silver")
for i in range(15):
    z=.45+i*.34
    y=CY-1.58+(z-.3)/5.22*.58
    beam("Ladder rung",(CX-.43,y,z),(CX+.43,y,z),.072,"silver")
tube("Tower electrical conduit",[(CX+.4,CY,6.0),(CX+.75,CY-.2,3.1),(CX+1.8,CY-1.0,.5),(CX+2.3,CY-2.5,.1),(-5.0,-1,.1)],.09,"rubber")
box("Tower drive electronics",(CX,CY-1.2,2.0),(1.18,.66,1.34),"dark")
text("Tower id","A-07",(CX-.43,CY-1.54,2.15),.27,"ivory")

group("Dish_Reflector")
origin=Vector((CX,CY,8.4))
normal=Vector((-.10,-.58,.808)).normalized()
rotation=Vector((0,0,1)).rotation_difference(normal)
def dp(x,y,z):
    return origin+rotation@Vector((x,y,z))
R=4.7
SECTORS=48
RINGS=8
verts=[]
for depth in (0,-.13):
    for r in range(RINGS+1):
        radius=max(.025,R*r/RINGS)
        for j in range(SECTORS):
            theta=2*math.pi*j/SECTORS
            verts.append(tuple(dp(radius*math.cos(theta),radius*math.sin(theta),radius*radius/14+depth)))
faces=[]
mi=[]
layer=(RINGS+1)*SECTORS
for r in range(RINGS):
    for j in range(SECTORS):
        if r>=6 and j in (4,5):
            continue
        nj=(j+1)%SECTORS
        a,b,c,d=r*SECTORS+j,r*SECTORS+nj,(r+1)*SECTORS+nj,(r+1)*SECTORS+j
        faces.append((d,c,b,a)); mi.append(1 if j%12==0 else 0)
        faces.append((b+layer,c+layer,d+layer,a+layer));mi.append(2)
# Close the rim, central opening, and chipped section with correct side normals.
edges={}
for face in faces:
    if max(face)>=layer:continue
    for a,b in zip(face,face[1:]+face[:1]):
        key=tuple(sorted((a,b)))
        if key in edges:edges[key]=None
        else:edges[key]=(a,b)
for edge in edges.values():
    if edge is not None:
        a,b=edge
        faces.append((b,a,a+layer,b+layer));mi.append(2)
dish=mesh("Segmented parabolic reflector",verts,faces,"ivory")
dish.data.materials.append(MATS["silver"])
dish.data.materials.append(MATS["dark"])
for p,m in zip(dish.data.polygons,mi):p.material_index=m
# Panel seams and structure are geometry, so the export has the same silhouette.
for j in range(16):
    a=2*math.pi*j/16
    pts=[dp(r*math.cos(a),r*math.sin(a),r*r/14+.018) for r in [0.2+i*(R-.2)/10 for i in range(11)]]
    tube("Reflector radial seam",pts,.025,"metal")
    rear=[dp(r*math.cos(a),r*math.sin(a),r*r/14-.19) for r in [0.4+i*(R-.4)/6 for i in range(7)]]
    tube("Reflector rear rib",rear,.074,"dark")
for start,end in ((0,4),(6,48)):
    pts=[dp(R*math.cos(2*math.pi*j/SECTORS),R*math.sin(2*math.pi*j/SECTORS),R*R/14) for j in range(start,end+1)]
    tube("Heavy reflector rim",pts,.11,"silver")
for j in (3,19,35):
    a=2*math.pi*j/48
    beam("Receiver feed strut",dp(4.15*math.cos(a),4.15*math.sin(a),4.15**2/14+.1),dp(0,0,3.68),.115,"orange")
feed=cyl("Central feed assembly",dp(0,0,3.64),.4,.8,"dark",16)
feed.rotation_euler=rotation.to_euler()
feed=cyl("Feed status band",dp(0,0,4.02),.33,.11,"cyan",16)
feed.rotation_euler=rotation.to_euler()
for j in range(0,48,4):
    a=2*math.pi*j/48
    obj=box("Rim clamp",dp(R*math.cos(a),R*math.sin(a),R*R/14),(.31,.18,.17),"orange",.025)
    obj.rotation_euler=(rotation@Quaternion((0,0,1),a)).to_euler()

from props import build_props
build_props(dict(box=box,cyl=cyl,beam=beam,tube=tube,text=text,group=group))

group("Exterior_Utilities")
# Asymmetric signal mast, restrained lights, and loose cabling.
for x,y,h in [(6.7,-5.6,5.7),(-6.7,-6.6,3.9)]:
    box("Floodlight footing",(x,y,.17),(1.05,.92,.34),"dark")
    beam("Floodlight mast",(x,y,.3),(x,y,h),.16,"metal")
    beam("Floodlight arm",(x,y,h),(x-.65,y,h),.14,"metal")
    box("Floodlight hood",(x-.65,y,h),(.86,.65,.28),"dark")
    box("Floodlight lens",(x-.65,y-.03,h-.15),(.69,.44,.04),"amber",.01)
    box("Mast warning band",(x,y,1.5),(.19,.19,.38),"orange",.01)
tube("Solar power cable",[(5.05,3,.23),(6.2,4.6,.1),(7.6,5.3,.1),(9.6,4.9,.11),(10.8,3.9,.36)],.095,"rubber")
tube("Loose field umbilical",[(-4,-3.7,.15),(-5.7,-4.1,.1),(-6.7,-5.1,.1),(-7.5,-6.2,.13),(-8.6,-6.0,.13),(-8.9,-5.1,.11),(-8.2,-4.7,.11)],.09,"rubber")
box("Wayfinding sign panel",(6.7,-6.7,2.3),(2.55,.18,1.05),"dark",.06)
beam("Sign support",(6.7,-6.7,0),(6.7,-6.7,2.4),.15,"metal")
text("Warning sign","NO CARRIER",(5.58,-6.81,2.34),.25,"orange")
text("Station sign subline","DEEP SPACE / 07",(5.6,-6.81,1.96),.14,"ivory")

# Art-only planning guides. These are excluded from every mesh export.
group("Guides_NOT_RUNTIME_SOCKETS")
for name,loc in [("PlacementOrigin",(0,0,0)),("EntranceGuide",(0,-7.9,.1)),("RescueGuide",(2.9,.4,1.02)),("LootGuide",(-3,-6.5,.1))]:
    obj=bpy.data.objects.new(name,None)
    CURRENT.objects.link(obj)
    obj.location=loc
    obj.empty_display_type="CUBE"
    obj.empty_display_size=.5
    obj.hide_render=True
    obj["purpose"]="Art planning only; not a registered Roblox POI socket"

# Presentation regolith island and loose rocks are kept in a separate export.
group("Presentation_Terrain")
N=64
radii=[1+random.uniform(-.09,.09) for _ in range(N)]
verts=[(0,0,-.08)]
for k in range(1,9):
    t=k/8
    for j in range(N):
        a=2*math.pi*j/N
        x=19*t*radii[j]*math.cos(a)
        y=14.3*t*radii[j]*math.sin(a)
        z=-.10+random.uniform(-.1,.10)*t
        if t>.7:z+=.2*math.sin(a*7)*t
        verts.append((x,y,z))
faces=[]
for j in range(N):faces.append((0,1+j,1+(j+1)%N))
for k in range(7):
    for j in range(N):
        a=1+k*N+j;b=1+k*N+(j+1)%N;c=1+(k+1)*N+(j+1)%N;d=1+(k+1)*N+j
        faces.extend([(a,b,c),(a,c,d)])
for j in range(N):
    a=1+7*N+j;b=1+7*N+(j+1)%N
    va=verts[a];vb=verts[b]
    idx=len(verts);verts += [(va[0]*.97,va[1]*.97,-.85),(vb[0]*.97,vb[1]*.97,-.85)]
    faces.append((a,idx,idx+1,b))
terrain=mesh("Removable lunar ground patch",verts,faces,"dust")
terrain.data.materials.append(MATS["rock"])
for p in terrain.data.polygons:
    if random.random()<.16:p.material_index=1
for i in range(56):
    a=random.random()*math.tau
    r=random.uniform(.74,1.0)
    x,y=18*r*math.cos(a),13*r*math.sin(a)
    if abs(x)<6 and y<-5:continue
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=(x,y,.1))
    obj=finish(bpy.context.object,"Loose angular lunar rock","rock")
    size=random.uniform(.2,.85)
    obj.scale=(size*1.45,size,size*.8)
    obj.rotation_euler=[random.random() for _ in range(3)]
    for v in obj.data.vertices:v.co*=random.uniform(.8,1.17)
# A broken thermal panel tells the abandonment story near the approach.
panel=box("Detached wreck panel",(-10.5,-6.8,.15),(2.8,1.8,.13),"ivory")
panel.rotation_euler=(.08,.10,.34)
for i in range(6):
    a=-.9+i*.18
    obj=box("Footpath dust scuff",(a,-8.2-i*.52,-.022),(.4,.64,.009),"rock",0)
    obj.rotation_euler[2]=(-1 if i%2 else 1)*.15

group("Presentation_Lights_Cameras")
backdrop=box("Studio backdrop",(0,0,-1.03),(2000,2000,.2),"dark",0)
def area(name,loc,color,power,size,target):
    data=bpy.data.lights.new(name,"AREA")
    data.energy=power; data.shape="DISK";data.size=size;data.color=color
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj)
    obj.location=loc;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    return obj
area("Large cold sky fill",(4,-12,20),(.53,.70,1),2600,14,(0,0,0))
area("Soft warm rim",(-10,8,17),(1,.64,.35),3300,9,(0,0,3))
area("Door interior bounce",(0,-2,3.8),(.15,.77,1),95,2,(0,2,2))
data=bpy.data.lights.new("Low lunar sun","SUN");data.energy=2.6;data.angle=.07;data.color=(1,.85,.68)
obj=bpy.data.objects.new("Low lunar sun",data);CURRENT.objects.link(obj);obj.rotation_euler=(.45,-.52,-.55)
def camera(name,loc,target,scale):
    data=bpy.data.cameras.new(name);data.type="ORTHO";data.ortho_scale=scale
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    data.lens=48;data.clip_end=3000
    return obj
hero=camera("01 HERO",(28,-38,29),(.1,.1,4.1),41)
rear=camera("02 REAR",(-28,34,26),(0,0,4.0),42)
interior=camera("03 INTERIOR",(9,-14,13),(0,0,2.2),17)
scene=bpy.context.scene
scene.camera=hero
scene.render.engine="CYCLES"
scene.cycles.samples=32
scene.cycles.use_denoising=True
scene.cycles.max_bounces=6
scene.render.resolution_x=1800;scene.render.resolution_y=1500;scene.render.resolution_percentage=100
scene.world.color=(.13,.13,.13)
scene.world.use_nodes=True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value=(.15,.20,.30,1)
scene.world.node_tree.nodes.get("Background").inputs[1].default_value=.35
scene.view_settings.view_transform="AgX"
scene.view_settings.look="AgX - Medium High Contrast"
scene.render.image_settings.file_format="PNG"
scene.render.film_transparent=False
scene.use_nodes=True
nodes=scene.node_tree.nodes;nodes.clear()
rl=nodes.new("CompositorNodeRLayers")
glare=nodes.new("CompositorNodeGlare");glare.glare_type="FOG_GLOW";glare.quality="MEDIUM";glare.threshold=2
glare.mix=-.94
comp=nodes.new("CompositorNodeComposite")
scene.node_tree.links.new(rl.outputs["Image"],glare.inputs["Image"])
scene.node_tree.links.new(glare.outputs["Image"],comp.inputs["Image"])
scene.unit_settings.system="NONE"
scene["Asset"]="ASTER RELAY 07 - abandoned communications outpost"
scene["Scale guidance"]="Scale model in Studio so clear doorway is at least 6 studs tall. No runtime registration included."
scene["Export collections"]="All collections except Presentation_* and Guides_*"
for screen in bpy.data.screens:
    for area_ui in screen.areas:
        if area_ui.type=="VIEW_3D":
            area_ui.spaces.active.region_3d.view_perspective="CAMERA"
            area_ui.spaces.active.clip_end=3000
            area_ui.spaces.active.shading.type="MATERIAL"
# Keep lamps and guides from cluttering the initial Blender camera view.
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active=None
scene.render.filepath=str(OUT/"preview-hero.png")
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"Aster_Relay_07.blend"))
print("ASSET_SAVED",flush=True)
def render_preview():
    if "--skip-renders" not in sys.argv:
        bpy.ops.render.render(write_still=True)
render_preview()
print("HERO_RENDERED",flush=True)
scene.camera=rear
scene.render.resolution_x=1500;scene.render.resolution_y=1250
scene.render.filepath=str(OUT/"preview-rear.png")
render_preview()
scene.camera=interior
scene.render.resolution_x=1500;scene.render.resolution_y=1250
for obj in bpy.data.collections["Habitat_Roof"].objects:obj.hide_render=True
bpy.data.objects["Ceiling utility light"].hide_render=True
scene.render.filepath=str(OUT/"preview-interior.png")
render_preview()
for obj in bpy.data.collections["Habitat_Roof"].objects:obj.hide_render=False
bpy.data.objects["Ceiling utility light"].hide_render=False
scene.camera=hero
print("PREVIEWS_COMPLETE",flush=True)

# Export joined modules, with deterministic solid-color UVs and a tiny shared
# palette texture. Originals stay editable in the saved .blend file.
palette=bpy.data.images.new("Aster_Palette",width=128,height=128,alpha=True)
names=list(COLORS)
pixels=[0.0]*(128*128*4)
for y in range(128):
    for x in range(128):
        index=(y//32)*4+(x//32)
        rgb=COLORS[names[index]] if index<len(names) else COLORS["dark"]
        # This byte-buffer image stores sRGB values. Encode the scene-linear
        # material colors before saving so texture sampling restores them.
        encoded=[12.92*c if c<=0.0031308 else 1.055*c**(1/2.4)-0.055 for c in rgb]
        k=(y*128+x)*4;pixels[k:k+4]=[*encoded,1]
palette.pixels.foreach_set(pixels)
palette.filepath_raw=str(OUT/"Aster_Palette.png");palette.file_format="PNG";palette.save()
palette.pack()
export_mat=bpy.data.materials.new("Aster_shared_palette")
export_mat.use_nodes=True
bsdf=export_mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value=.65
tex=export_mat.node_tree.nodes.new("ShaderNodeTexImage");tex.image=palette
export_mat.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
source_collections=[c for c in bpy.data.collections if not c.name.startswith(("Presentation_","Guides_","EXPORT"))]
group("EXPORT_TEMP")
exports=[];stats={}
deps=bpy.context.evaluated_depsgraph_get()
for collection in source_collections:
    pieces=[]
    for source in list(collection.objects):
        if source.type not in ("MESH","CURVE","FONT"):continue
        data=bpy.data.meshes.new_from_object(source.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
        obj=bpy.data.objects.new(source.name+"_export",data)
        CURRENT.objects.link(obj);obj.matrix_world=source.matrix_world.copy()
        for old_uv in list(data.uv_layers):
            data.uv_layers.remove(old_uv)
        uv=data.uv_layers.new(name="PaletteUV")
        uv.active_render=True
        for p in data.polygons:
            material=data.materials[p.material_index] if len(data.materials)>p.material_index else MATS["dark"]
            index=names.index(material.name) if material.name in names else 2
            coord=((index%4+.5)/4,(index//4+.5)/4)
            for loop in p.loop_indices:uv.data[loop].uv=coord
            p.material_index=0
        data.materials.clear();data.materials.append(export_mat)
        pieces.append(obj)
    if not pieces:continue
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces:obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.join()
    obj=bpy.context.object;obj.name=collection.name
    scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.data.calc_loop_triangles()
    stats[obj.name]={"triangles":len(obj.data.loop_triangles),"vertices":len(obj.data.vertices)}
    exports.append(obj)
bpy.ops.object.select_all(action="DESELECT")
for obj in exports:obj.select_set(True)
bpy.context.view_layer.objects.active=exports[0]
bpy.ops.export_scene.fbx(filepath=str(OUT/"Aster_Relay_07.fbx"),use_selection=True,object_types={"MESH"},axis_forward="-Z",axis_up="Y",use_mesh_modifiers=True,add_leaf_bones=False,path_mode="COPY",embed_textures=True,bake_anim=False)
bpy.ops.export_scene.gltf(filepath=str(OUT/"Aster_Relay_07.glb"),export_format="GLB",use_selection=True,export_apply=True)
coords=[obj.matrix_world@Vector(corner) for obj in exports for corner in obj.bound_box]
bounds={a:[round(min(v[i] for v in coords),3),round(max(v[i] for v in coords),3)] for i,a in enumerate("XYZ")}
report={"asset":"Aster Relay 07","blender":bpy.app.version_string,"mesh_modules":len(exports),"triangles":sum(s["triangles"] for s in stats.values()),"bounds_blender_z_up":bounds,"modules":stats,"excludes":["presentation terrain","lights","cameras","art planning guides"],"runtime_integration":"Not registered or imported in Roblox; concept art model only"}
(OUT/"mesh-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("EXPORT_COMPLETE",json.dumps(report),flush=True)
