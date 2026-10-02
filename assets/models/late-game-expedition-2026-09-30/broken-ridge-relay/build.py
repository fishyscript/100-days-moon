"""Broken Ridge Relay. Blender 4.4 background authoring, unit = one stud, Z up.
Run blender --background --threads 3 --python build.py
All reusable authoring data is local to this directory. No game integration.
"""
import bpy, bmesh, math, random, json, shutil
from pathlib import Path
from mathutils import Vector, Matrix
O=Path(__file__).resolve().parent
random.seed(93002)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections): bpy.data.collections.remove(c)
def collection(n):
 c=bpy.data.collections.new(n); bpy.context.scene.collection.children.link(c); return c
ART=collection('Visuals'); COL=collection('Collision'); MARK=collection('Markers'); PRESENT=collection('Presentation')
C=ART
colors={'ivory':(.68,.68,.58),'sage':(.31,.40,.33),'sand':(.48,.41,.29),'metal':(.24,.28,.29),'charcoal':(.045,.061,.067),'silver':(.46,.51,.50),'yellow':(.90,.57,.085),'orange':(.68,.22,.075),'cyan':(.08,.63,.70),'solar':(.026,.064,.11),'dust':(.22,.23,.24)}
palette=bpy.data.images.new('Relay_Palette',width=128,height=128,alpha=True)
pixels=[]
for y in range(128):
 for x in range(128):
  rgb=list(colors.values())[min(len(colors)-1,x//(128//len(colors)))]
  pixels.extend((*rgb,1))
palette.pixels.foreach_set(pixels); palette.filepath_raw=str(O/'Relay_Palette.png'); palette.file_format='PNG'; palette.save(); palette.pack()
M={}
for i,(n,rgb) in enumerate(colors.items()):
 m=bpy.data.materials.new('Relay_'+n); m.diffuse_color=(*rgb,1); m.use_nodes=True; m.use_backface_culling=False
 p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Roughness'].default_value=.67; p.inputs['Metallic'].default_value=.55 if n in ['metal','silver','charcoal'] else .12
 t=m.node_tree.nodes.new('ShaderNodeTexImage');t.image=palette;m.node_tree.links.new(t.outputs['Color'],p.inputs['Base Color'])
 if n=='cyan': p.inputs['Emission Color'].default_value=(*rgb,1);p.inputs['Emission Strength'].default_value=.8
 m['palette_u']=(i*11+5.5)/128; M[n]=m
def finish(ob,n,mat,lod=0,bevel=0):
 ob.name=n
 for c in list(ob.users_collection): c.objects.unlink(ob)
 C.objects.link(ob);ob.data.materials.append(M[mat]);ob['lod_remove']=lod
 if bevel:
  mod=ob.modifiers.new('Machined_edge','BEVEL');mod.width=bevel;mod.segments=1
  mod=ob.modifiers.new('Weighted_normals','WEIGHTED_NORMAL');mod.keep_sharp=True
 return ob
def box(n,p,s,m='ivory',lod=0,b=.05):
 v=[(x*s[0]/2,y*s[1]/2,z*s[2]/2) for x,y,z in [(-1,-1,-1),(-1,-1,1),(-1,1,-1),(-1,1,1),(1,-1,-1),(1,-1,1),(1,1,-1),(1,1,1)]]
 ob=mesh(n,v,[(0,4,6,2),(1,3,7,5),(0,1,5,4),(2,6,7,3),(0,2,3,1),(4,5,7,6)],m,lod);ob.location=p
 if b:
  mod=ob.modifiers.new('Machined_edge','BEVEL');mod.width=min(b,.2*min(s));mod.segments=1
  mod=ob.modifiers.new('Weighted_normals','WEIGHTED_NORMAL');mod.keep_sharp=True
 return ob
def cyl(n,p,r,h,m='metal',v=16,lod=0,axis=None):
 verts=[(r*math.cos(i*math.tau/v),r*math.sin(i*math.tau/v),z) for z in [-h/2,h/2] for i in range(v)]
 faces=[tuple(reversed(range(v))),tuple(range(v,2*v))]+[(i,(i+1)%v,(i+1)%v+v,i+v) for i in range(v)]
 ob=mesh(n,verts,faces,m,lod);ob.location=p
 if not any(k in n for k in ['Bolt','Rivet','Stud','Fastener']):
  mod=ob.modifiers.new('Machined_edge','BEVEL');mod.width=.025;mod.segments=1
  mod=ob.modifiers.new('Weighted_normals','WEIGHTED_NORMAL');mod.keep_sharp=True
 if axis:ob.rotation_euler=Vector(axis).to_track_quat('Z','Y').to_euler()
 return ob
def beam(n,a,b,w,m='metal',lod=0):
 a,b=Vector(a),Vector(b);ob=box(n,(a+b)/2,(w,w,(b-a).length),m,lod,0 if any(k in n for k in ['Rib','Diagonal','Grip','Tripod','Handrail','Stanchion']) else min(w*.12,.035));ob.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();return ob
def mesh(n,v,f,m,lod=0):
 me=bpy.data.meshes.new(n);me.from_pydata(v,[],f);me.update();ob=bpy.data.objects.new(n,me);C.objects.link(ob);ob.data.materials.append(M[m]);ob['lod_remove']=lod;return ob
def cable(n,pts,r=.1,m='charcoal',lod=1):
 cu=bpy.data.curves.new(n,'CURVE');cu.dimensions='3D';cu.bevel_depth=r;cu.bevel_resolution=0;s=cu.splines.new('POLY');s.points.add(len(pts)-1)
 for p,co in zip(s.points,pts):p.co=(*co,1)
 ob=bpy.data.objects.new(n,cu);C.objects.link(ob);ob.data.materials.append(M[m]);ob['lod_remove']=lod;return ob
def label(n,body,p,size=.6,mat='ivory',rot=(math.pi/2,0,0)):
 cu=bpy.data.curves.new(n,'FONT');cu.body=body;cu.size=size;cu.extrude=.005;cu.resolution_u=1;ob=bpy.data.objects.new(n,cu);C.objects.link(ob);ob.location=p;ob.rotation_euler=rot;ob.data.materials.append(M[mat]);ob['lod_remove']=1;ob['text_geometry']=True
def bolt(n,p,axis=(0,-1,0),r=.13):return cyl(n,p,r,.13,'silver',6,1,axis)
def collider(n,p,s,rotation=(0,0,0)):
 global C
 C=COL;ob=box(n,p,s,'charcoal',b=0);ob.rotation_euler=rotation;ob.hide_render=True;ob.display_type='WIRE';C=ART;return ob
def walkway(n,a,b,width=8):
 a,b=Vector(a),Vector(b);t=(b-a).normalized();side=Vector((t.y,-t.x,0)).normalized();normal=side.cross(t).normalized()
 ob=box(n+'_Deck',(a+b)/2,(width,(b-a).length,.34),'metal',b=.02);ob.rotation_euler=Matrix((side,t,normal)).transposed().to_euler()
 collider(n+'_Deck',(a+b)/2,(width,(b-a).length,.34),tuple(ob.rotation_euler))
 for s in (-1,1):
  aa=a+side*(s*width*.47);bb=b+side*(s*width*.47);beam(n+'_Edge',aa,bb,.25,'yellow')
  # Open the east edge at the west-route T junction instead of blocking it.
  railstart=aa+Vector((0,4.8,0)) if n=='West_Service_Walk' and s==1 else aa
  for k in range(6):
   pt=aa.lerp(bb,k/5)
   if n=='West_Service_Walk' and s==1 and k<2:continue
   beam(n+'_Stanchion',pt,pt+Vector((0,0,2.8)),.19,'yellow',1)
  beam(n+'_Handrail',railstart+Vector((0,0,2.8)),bb+Vector((0,0,2.8)),.18,'yellow',1)
 for k in range(int((b-a).length/.8)):
  p=a.lerp(b,(k+.5)/int((b-a).length/.8))+normal*.2;beam(n+'_Grip',p-side*(width*.42),p+side*(width*.42),.055,'silver',1)
 return ob
# Habitable service shelter. The side/front wall modules leave a real clear doorway.
box('Shelter_Landing_Subframe',(0,-10,1.55),(27,19,.8),'charcoal',b=.15)
box('Shelter_Interior_Floor',(0,-10,2.1),(25,17,.35),'metal')
collider('Shelter_floor',(0,-10,2.1),(25,17,.35))
for x in [-12.5,12.5]:
 box('Shelter_Side_Wall',(x,-10,7.3),(.6,17,10.4),'sage',b=.13);collider('Shelter_side',(x,-10,7.3),(.6,17,10.4))
box('Shelter_Rear_Wall',(0,-1.5,7.3),(25,.6,10.4),'ivory');collider('Shelter_back',(0,-1.5,7.3),(25,.6,10.4))
for x in [-8.55,8.55]:
 box('Shelter_Front_Wall',(x,-18.5,7.3),(7.5,.75,10.4),'ivory',b=.16);collider('Shelter_front_cheek',(x,-18.5,7.3),(7.5,.75,10.4))
box('Shelter_Front_Lintel',(0,-18.5,12),(9.6,.9,1.1),'sage');collider('Shelter_lintel',(0,-18.5,12),(9.6,.9,1.1))
for x in [-4.6,4.6]:
 box('Door_Armor_Jamb',(x,-19.03,6.9),(.75,.7,9.5),'charcoal');box('Door_Yellow_Guide',(x,-19.42,7),(.18,.12,8.8),'yellow')
box('Door_Retracted_Shutter',(0,-18.35,11.84),(8.6,1,1.05),'charcoal');box('Door_Cyan_Access',(0,-19.49,11.15),(6,.08,.22),'cyan',1)
label('Shelter_Header','RIDGE / RELAY 12',(-11.7,-18.98,10.7),.66,'charcoal')
label('Shelter_Warning','SIGNAL LOST',(-11,-19,4),.63,'orange')
for x in [-12.8,12.8]:
 for y in [-18,-13,-8,-3]:
  box('Shelter_Exorib',(x,y,7.3),(.8,.35,10.8),'charcoal');box('Shelter_Base_Mount',(x,y,2.4),(1.1,.8,1.4),'yellow')
  for z in [3.2,10.4]:bolt('Shelter_Rib_Bolt',(x,y-.24,z))
box('Shelter_Roof', (0,-10,12.55),(24.6,18.4,.5),'ivory',b=.18)['roof_cutaway']=True
for x in [-10.5,-5.25,0,5.25,10.5]:
 box('Roof_Seam',(x,-10,12.87),(.14,18,.12),'metal',1)['roof_cutaway']=True
for y in [-17,-3]:box('Roof_Armor_Rail',(0,y,13),(26,.48,.34),'charcoal')['roof_cutaway']=True
box('Roof_Thermal_Cassette',(7,-8,13.4),(5,6,.8),'metal',1)['roof_cutaway']=True
for y in [-10.5+i*.5 for i in range(11)]:box('Roof_Cooling_Fin',(7,y,13.98),(4.3,.12,.5),'silver',1)['roof_cutaway']=True
for x in [-8.7,8.7]:
 box('Front_Service_Inset',(x,-18.96,7.7),(3.8,.14,3.1),'charcoal',1)
 for z in [6.7+i*.34 for i in range(7)]:box('Front_Service_Louver',(x,-19.06,z),(3.2,.1,.1),'metal',1)
for x in [-11.3,-5.9,5.9,11.3]:
 for z in [2.8,11.5]:bolt('Armor_Bolt',(x,-18.99,z),r=.16)
box('Door_Keypad',(5.2,-19.06,6.4),(.72,.4,1.4),'charcoal',1);box('Door_Keypad_Screen',(5.2,-19.29,6.7),(.51,.06,.36),'cyan',1)
# interior consoles, storage, conduit and intentionally walkable central aisle
for x in [-7,0,7]:
 box('Interior_Console_Base',(x,-4.3,3.3),(5.6,2.8,2.2),'charcoal',1)
 box('Interior_Console_Worktop',(x,-4.4,4.6),(6,3.2,.3),'silver',1)
 box('Interior_Terminal_Casing',(x,-3.4,6.2),(4.8,.5,2.5),'metal',1)
 box('Interior_Terminal_Screen',(x,-3.7,6.2),(4.2,.05,1.9),'cyan',1)
 for z in [5.7,6.05,6.4]:box('Interior_Signal_Trace',(x-.35,-3.74,z),(2.7,.025,.055),'solar',1)
 for k in range(5):box('Interior_Console_Switch',(x-1.4+k*.7,-5.2,4.81),(.28,.48,.09),'yellow',1)
for y in [-8,-12,-16]:
 box('Interior_Server_Rack',(-10.7,y,6),(2.3,2.9,7.2),'charcoal',1)
 for z in [3.1+i*.7 for i in range(9)]:
  box('Interior_Rack_Module',(-9.48,y,z),(.08,2.4,.5),'metal',1);box('Interior_Rack_Status',(-9.41,y-.8,z),(.08,.32,.08),'cyan',1)
box('Interior_Emergency_Bench',(9,-11,3.2),(3.5,7,1.8),'sand',1)
label('Interior_Service_Sign','CONTROL / 12',(-3.6,-1.85,9.2),.8,'charcoal')
cable('Interior_Cable_Bundle',[(-9,-2,8.8),(-9,-12,8.8),(-8,-15,8.5)],.15,lod=1)
# broad, metal human routes; detached from any generic terrain disk
walkway('Main_Approach',(0,-38,.1),(0,-23,2.12),9)
walkway('Door_Landing',(0,-23,2.12),(0,-18.9,2.12),9)
walkway('West_Approach',(-35,-30,.1),(-33,-15,2.2),8)
walkway('West_Service_Walk',(-33,-15,2.2),(-33,7,2.2),8)
walkway('West_Connector',(-33,-15,2.2),(-15,-15,2.2),8)
walkway('Rear_Service_Link',(-28,7,2.2),(-5,7,2.2),7)
# Grounded pedestal with four distinct footings and modular load triangles.
for x in [-2,12]:
 for y in [13,27]:
  cyl('Pedestal_Anchor_Pad',(x,y,.6),2.8,1.2,'charcoal',8)
  box('Pedestal_Anchor_Shoe',(x,y,1.6),(3.2,3.2,1.2),'sand',b=.16)
  for xx in [-.95,.95]:bolt('Pedestal_Foundation_Bolt',(x+xx,y,2.28),(0,0,1),.24)
cyl('Pedestal_Base_Drum',(5,20,3.3),8,5.6,'ivory',12)
cyl('Pedestal_Bearing_Band',(5,20,5.8),8.1,.8,'charcoal',32)
collider('Pedestal_base',(5,20,3.5),(15,15,7))
for i in range(12):
 a=i*math.tau/12; x=5+7.95*math.cos(a);y=20+7.95*math.sin(a)
 ob=box('Pedestal_Base_Armor',(x,y,3.3),(3.3,.18,3.6),'sage');ob.rotation_euler[2]=a-math.pi/2
 for z in [1.7,4.8]:bolt('Pedestal_Plate_Fastener',(x,y,z),(math.cos(a),math.sin(a),0),.16)
for x in [-.5,10.5]:
 for y in [14.5,25.5]:
  beam('Pedestal_Primary_Truss',(x,y,6),(5+(x-5)*.48,20+(y-20)*.44,23),1.65,'charcoal')
  beam('Pedestal_Inner_Strut',(x,y,8),(5-(x-5)*.48,20-(y-20)*.44,21),.65,'metal')
  box('Pedestal_Yellow_Load_Bracket',(x,y,7.1),(2.5,2.5,1.4),'yellow')
for z,w in [(8,11),(15,7.7),(22,5.5)]:
 for y in [20-w/2,20+w/2]:beam('Pedestal_Crossbar',(5-w/2,y,z),(5+w/2,y,z),.65,'metal')
 for x in [5-w/2,5+w/2]:beam('Pedestal_Crossbar',(x,20-w/2,z),(x,20+w/2,z),.65,'metal')
cyl('Dish_Azimuth_Bearing',(5,20,23.1),4.5,2.2,'metal',40)
cyl('Dish_Azimuth_Ring',(5,20,24.3),4.8,.4,'yellow',40)
for x in [1.3,8.7]:
 cyl('Dish_Elevation_Gear',(x,20,26),3.2,1.25,'charcoal',40,axis=(1,0,0))
 cyl('Dish_Elevation_Hub',(x+(-.7 if x<5 else .7),20,26),2.3,.25,'silver',32,axis=(1,0,0))
 cyl('Dish_Elevation_Cap',(x+(-.87 if x<5 else .87),20,26),1.2,.15,'yellow',20,axis=(1,0,0))
 for i in range(12):
  a=i*math.tau/12;bolt('Bearing_Stud',(x+(-.84 if x<5 else .84),20+1.83*math.cos(a),26+1.83*math.sin(a)),(1,0,0),.16)
cyl('Dish_Elevation_Axle',(5,20,26),1.22,11.1,'metal',24,axis=(1,0,0))
beam('Dish_Backbone_Load_Connection',(5,20,26),(5,16.9,29.6),3.2,'charcoal')
# Real parabolic concave dish, solid double sided individual panel strips.
# Local +Z is the open face; rotate to face south and partly up.
R=24; ROT=Matrix.Rotation(math.radians(63),4,'X'); D=Vector((5,16,30))
def dp(r,a,z=None):
 if z is None:z=.0125*r*r
 return D+(ROT@Vector((r*math.cos(a),r*math.sin(a),z)))
def localp(p):return D+(ROT@Vector(p))
missing=set(range(8,17))|{27,28}
panel_count=0
for s in range(32):
 if s in missing:continue
 a0=s*math.tau/32+.009;a1=(s+1)*math.tau/32-.009
 for ring in range(4):
  r0=2+ring*5.45+.03;r1=2+(ring+1)*5.45-.03
  verts=[]
  for side in [0,-.18]:
   for rr in range(5):
    r=r0+(r1-r0)*rr/4
    for aa in range(4):verts.append(tuple(dp(r,a0+(a1-a0)*aa/3,.0125*r*r+side)))
  faces=[]
  for rr in range(4):
   for aa in range(3):
    k=rr*4+aa;faces.append((k,k+1,k+5,k+4));faces.append((20+k+4,20+k+5,20+k+1,20+k))
  edge=[0,1,2,3,7,11,15,19,18,17,16,12,8,4]
  for k,j in zip(edge,edge[1:]+edge[:1]):faces.append((k,j,j+20,k+20))
  ob=mesh('Dish_Reflector_%02d_%02d'%(s,ring),verts,faces,'ivory' if (s+ring)%7 else 'sand');ob['dish_panel']=True;panel_count+=1
  # Staggered wear and bolted panel corners emphasize actual segmented metal.
  for r in [r0+.3,r1-.3]:
   for a in [a0+.025,a1-.025]:bolt('Dish_Panel_Rivet',dp(r,a,.0125*r*r+.085),tuple(ROT@Vector((0,0,1))),.10)
  if ring==3 and s%3==0:
   a=(a0+a1)/2;beam('Dish_Amber_Rim_Mark',dp(r0,a,.0125*r0*r0+.06),dp(r1,a,.0125*r1*r1+.06),.19,'yellow',1)
for s in range(32):
 a=s*math.tau/32
 for k in range(8):
  r0=2+k*2.75;r1=r0+2.75
  beam('Dish_Radial_Rib_%02d'%s,dp(r0,a,.0125*r0*r0-.55),dp(r1,a,.0125*r1*r1-.55),.30,'metal')
 for k in range(3):
  r=6+k*6.7;an=a+math.tau/32
  beam('Dish_Back_Diagonal',dp(r,a,.0125*r*r-1.7),dp(r+4.6,an,.0125*(r+4.6)**2-.6),.13,'silver',1)
for r in [7.4,13.4,19.3,24]:
 for s in range(64):
  a=s*math.tau/64;b=(s+1)*math.tau/64
  beam('Dish_Circumferential_Rib',dp(r,a,.0125*r*r-.55),dp(r,b,.0125*r*r-.55),.25 if r<24 else .42,'charcoal')
# Ragged remaining fragments only at the boundary of the missing wedge.
for s in [8,16,27]:
 a=s*math.tau/32;r=20
 v=[tuple(dp(r,a)),tuple(dp(24,a)),tuple(dp(24,a+.095)),tuple(dp(r+1.8,a+.07))]
 ob=mesh('Dish_Torn_Remnant',v,[(0,1,2,3)],'sand',1);sol=ob.modifiers.new('Torn_sheet_thickness','SOLIDIFY');sol.thickness=.13
for s in [8,12,16,28]:
 a=s*math.tau/32;beam('Dish_Broken_Rib_End',dp(20,a),dp(24.8,a+.025),.20,'silver',1)
# Receiver feed and its three braces.
beam('Feed_Central_Spar',localp((0,0,-1)),localp((0,0,13)),.85,'charcoal')
for a in [0,math.tau/3,2*math.tau/3]:beam('Feed_Tripod',dp(15,a),localp((0,0,12.5)),.34,'metal')
ob=cyl('Feed_Receiver',localp((0,0,13)),1.9,2.1,'ivory',24);ob.rotation_euler=ROT.to_euler()
ob=cyl('Feed_Yellow_Collar',localp((0,0,12)),2,.45,'yellow',24);ob.rotation_euler=ROT.to_euler()
ob=cyl('Dish_Central_Socket',localp((0,0,0)),2.4,1.1,'charcoal',32);ob.rotation_euler=ROT.to_euler()
# Small field utility cabinets, cylinders and relay cases.
def cabinet(n,x,y,w=4,h=6):
 box(n+'_Skid',(x,y,.45),(w+1,3.6,.9),'charcoal');box(n+'_Body',(x,y,h/2+.8),(w,3,h),'sage',b=.15)
 box(n+'_Face',(x,y-1.56,h/2+.8),(w-.45,.15,h-.65),'ivory',1)
 box(n+'_Inset',(x,y-1.67,h/2+1),(w-.85,.11,h*.52),'charcoal',1)
 for z in [.8+i*.43 for i in range(int(h/.5))]:box(n+'_Vent',(x,y-1.77,z+1),(w-1,.06,.1),'metal',1)
 for xx in [x-w/2+.2,x+w/2-.2]:box(n+'_Corner',(xx,y-1.66,h/2+.8),(.22,.23,h-.3),'yellow')
 label(n+'_Badge','12', (x-w/2+.4,y-1.83,h-.1),.65,'charcoal')
 collider(n+'_Collision',(x,y,h/2+.8),(w,3,h))
cabinet('Power_Converter',21,9,4.8,6.8);cabinet('Relay_Cabinet',-15,1,4,6)
for k,(x,y) in enumerate([(-17,-23),(-19,-20),(15,-19),(16,-22),(-22,5),(19,22),(24,23)]):
 h=2.6 if k%2 else 3.8;box('Service_Case',(x,y,h/2+.1),(2.7,2.2,h),'sand' if k%2 else 'sage',1,b=.12)
 box('Service_Case_Lid',(x,y,h+.12),(2.8,2.3,.3),'metal',1)
 for xx in [x-.85,x+.85]:box('Service_Case_Strapping',(xx,y,h+.32),(.17,2.35,.08),'charcoal',1)
 box('Service_Case_Handle',(x,y-1.2,h*.7),(.9,.15,.2),'charcoal',1)
for x in [15,17.5]:
 cyl('Pressure_Vessel',(x,-10,3.1),.85,4.8,'ivory',20,1);cyl('Pressure_Band',(x,-10,4),.88,.5,'yellow',20,1);cyl('Pressure_Valve',(x,-10,5.7),.22,.5,'metal',12,1)
cable('Converter_Trunk',[(20,9,1),(18,5,.2),(15,2,.2),(10,0,.2),(10,-2,1)],.17)
# Two broken solar wings: individual modular cells with missing holes and bent rail end.
for wing,(cx,cy,tilt) in enumerate([(31,-17,.27),(32,1,-.12)]):
 T=Matrix.Rotation(tilt,4,'X')@Matrix.Rotation(-.20 if wing==0 else .15,4,'Z');origin=Vector((cx,cy,3.7))
 def sp(p):return origin+T@Vector(p)
 def sb(n,p,sz,m,lod=0):
  ob=box(n,sp(p),sz,m,lod,.025);ob.rotation_euler=T.to_euler();return ob
 for row in range(5):
  for col in range(4):
   x=(col-1.5)*2.5;y=(row-2)*2.5
   if (row,col) in ([(1,1),(2,1),(2,2),(4,3)] if wing==0 else [(0,0),(3,2),(4,2)]):continue
   sb('Solar_%d_Cell'%wing,(x,y,0),(2.35,2.35,.16),'solar')
   for xx in [-.79,0,.79]:sb('Solar_Cell_Conductor',(x+xx,y,.09),(.025,2.29,.02),'silver',1)
   sb('Solar_Cell_Divider',(x,y,.11),(2.29,.025,.02),'silver',1)
 for x in [-5.05,5.05]:beam('Solar_Side_Spar',sp((x,-6.25,-.15)),sp((x,6.25,-.15)),.24,'silver')
 for y in [-6.25,-3.75,-1.25,1.25,3.75,6.25]:beam('Solar_Cross_Spar',sp((-5,y,-.2)),sp((5,y,-.2)),.18,'metal')
 for x in [-3.8,3.8]:
  beam('Solar_Support',(cx+x,cy,.3),sp((x,2,-.3)),.38,'charcoal');box('Solar_Foot',(cx+x,cy,.25),(1.8,2.4,.5),'yellow')
 cable('Solar_Lead',[tuple(sp((0,1,-.3))),(cx,cy,1),(cx-3,cy,.2),(21,9,.3)],.11)
 beam('Solar_Bent_Corner',sp((5,6.25,-.2)),sp((6.1,6.7,-1.2)),.22,'silver',1)
# Broken emergency lattice mast, with torn diagonals and hanging leads.
base=Vector((-23,14,0));end=Vector((-27,16,22))
for sx,sy in [(-1,-1),(-1,1),(1,-1),(1,1)]:
 a=base+Vector((sx*1.9,sy*1.9,.5));b=end+Vector((sx*.8,sy*.8,0));beam('Mast_Lattice_Leg',a,b,.36,'charcoal')
 for k in range(4):
  p=a.lerp(b,k/4);q=a.lerp(b,(k+1)/4);beam('Mast_Lattice_Diagonal',p,q+Vector((-sx*2.5,0,0)),.16,'metal',1)
 box('Mast_Anchor',(a.x,a.y,.3),(2.3,2.3,.6),'sand')
beam('Mast_Sheared_Tip',end+Vector((-1,0,0)),end+Vector((-3,0,3.5)),.31,'silver')
box('Mast_Broken_Array',(end.x-1,end.y,21),(4.7,.3,3),'ivory',1).rotation_euler[1]=.4
cable('Mast_Hanging_Wire',[tuple(end),(-28,16,19),(-26,16,15),(-27,16,12)],.08)
# Non-exported presentation terrain copied locally for reproducibility.
C=PRESENT
texdir=O/'textures';texdir.mkdir(exist_ok=True)
for n in ['regolith_color.png','regolith_roughness.png','regolith_normal.png']:
 if not (texdir/n).exists():raise RuntimeError('Missing bundled presentation texture '+n)
ground=bpy.data.materials.new('Presentation_regolith');ground.use_nodes=True;p=ground.node_tree.nodes.get('Principled BSDF')
for n,socket in [('color','Base Color'),('roughness','Roughness')]:
 im=bpy.data.images.load(str(texdir/('regolith_'+n+'.png')),check_existing=True);im.pack();t=ground.node_tree.nodes.new('ShaderNodeTexImage');t.image=im
 if n!='color':im.colorspace_settings.name='Non-Color'
 tc=ground.node_tree.nodes.get('Texture Coordinate') or ground.node_tree.nodes.new('ShaderNodeTexCoord');mapping=ground.node_tree.nodes.get('ShaderNodeVectorMath') or ground.node_tree.nodes.new('ShaderNodeVectorMath');mapping.operation='SCALE';mapping.inputs[3].default_value=18;ground.node_tree.links.new(tc.outputs['Generated'],mapping.inputs[0]);ground.node_tree.links.new(mapping.outputs['Vector'],t.inputs['Vector']);ground.node_tree.links.new(t.outputs['Color'],p.inputs[socket])
ob=box('Presentation_ground',(0,0,-.7),(800,800,1.2),'dust',b=0);ob.data.materials.clear();ob.data.materials.append(ground)
rockmat=bpy.data.materials.new('Presentation_basalt');rockmat.use_nodes=True;rockmat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.14,.16,.17,1);rockmat.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.94
for k in range(65):
 a=random.random()*math.tau;r=random.uniform(39,62);x=r*math.cos(a);y=r*math.sin(a)
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=(x,y,.7));ob=finish(bpy.context.object,'Presentation_ridge_rock','dust');ob.data.materials.clear();ob.data.materials.append(rockmat);ob.scale=(random.uniform(1.5,4),random.uniform(1.4,3.6),random.uniform(2,5));ob.rotation_euler=(.2,.1,a)
C=ART
# Convert bevels, curves and fonts, assign explicit per-material palette UVs.
bpy.ops.object.select_all(action='DESELECT')
last=None
for ob in list(ART.objects):
 if last:last.select_set(False)
 ob.select_set(True);bpy.context.view_layer.objects.active=ob
 if ob.type!='MESH':bpy.ops.object.convert(target='MESH');ob=bpy.context.object
 if ob.modifiers:
  dg=bpy.context.evaluated_depsgraph_get();new=bpy.data.meshes.new_from_object(ob.evaluated_get(dg),depsgraph=dg);old=ob.data;ob.modifiers.clear();ob.data=new
 if len(ob.data.polygons)==0:continue
 uv=ob.data.uv_layers.new(name='PaletteUV') if not ob.data.uv_layers else ob.data.uv_layers[0];uv.name='PaletteUV'
 for f in ob.data.polygons:
  u=ob.data.materials[f.material_index].get('palette_u',.1)
  for li in f.loop_indices:uv.data[li].uv=(u,.5)
 # Recalculate all closed body normals and authored double-side panel meshes.
 bm=bmesh.new();bm.from_mesh(ob.data)
 if ob.get('text_geometry'):
  bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-7]
  if bad:bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY')
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(ob.data);bm.free();last=ob
for ob in COL.objects:
 ob.hide_render=True;bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(ob.data);bm.free()
 uv=ob.data.uv_layers.new(name='ProxyUV')
 for d in uv.data:d.uv=(M['charcoal']['palette_u'],.5)
# Semantic markers, no promise of runtime registration.
markers={'GroundAnchor':[0,0,0],'PrimaryApproach':[0,-38,.3],'SecondaryApproach':[-35,-30,.3],'Doorway':[0,-18.8,2.3],'ControlLoot':[0,-6,2.3],'ServiceLoot':[-20,4,.3],'DishCenter':list(D),'ExitWest':[-33,7,2.4]}
for n,p in markers.items():
 ob=bpy.data.objects.new(n,None);MARK.objects.link(ob);ob.location=p;ob.empty_display_type='SPHERE';ob.empty_display_size=.5
manifest={'asset':'Broken Ridge Relay','units':'one authoring unit intended as one Roblox stud','up':'Z','front':'-Y','footprint_xy':[[-39,-40],[39,32]],'door_clearance':{'width':8.45,'height':9.1},'routes':[{'name':'main','width':9,'points':[[0,-38,.1],[0,-23,2.12],[0,-18.9,2.12]]},{'name':'west','width':8,'points':[[-35,-30,.1],[-33,-15,2.2],[-15,-15,2.2]]}],'markers':markers,'colliders':[{'name':ob.name,'center':list(ob.location),'dimensions':list(ob.dimensions),'rotation_euler':list(ob.rotation_euler)} for ob in COL.objects],'integration':'Offline art only; no Studio, socket registration, collision import or traversal Play test.'}
(O/'markers-and-collision.json').write_text(json.dumps(manifest,indent=2))
scene=bpy.context.scene;scene.unit_settings.system='NONE';scene.unit_settings.scale_length=1
scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=48
scene.render.resolution_x=1440;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
scene.world.color=(.12,.12,.12);scene.view_settings.view_transform='AgX'
C=PRESENT
def light(n,p,energy,size):
 da=bpy.data.lights.new(n,'AREA');da.energy=energy;da.shape='DISK';da.size=size;ob=bpy.data.objects.new(n,da);PRESENT.objects.link(ob);ob.location=p;ob.rotation_euler=(Vector((0,0,15))-ob.location).to_track_quat('-Z','Y').to_euler()
light('Key',(15,-45,85),125000,55);light('Fill',(-45,-20,45),85000,50);light('Rim',(25,55,65),145000,50)
bpy.ops.object.camera_add(location=(88,-112,79));cam=bpy.context.object
for c in list(cam.users_collection):c.objects.unlink(cam)
PRESENT.objects.link(cam);scene.camera=cam;cam.data.type='ORTHO'
def render(n,p,target,scale):
 cam.location=p;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=scale;scene.render.filepath=str(O/n);bpy.ops.render.render(write_still=True)
def select(obs):
 bpy.ops.object.select_all(action='DESELECT')
 for ob in obs:ob.select_set(True)
 if obs:bpy.context.view_layer.objects.active=obs[0]
def triangles(obs):return sum(sum(len(f.vertices)-2 for f in ob.data.polygons) for ob in obs if ob.type=='MESH')
near=list(ART.objects)
TRI_REPORT={}
def packed(obs):
 # Source keeps every editable component; art exports are material batches by
 # logical assembly so tiny bolts do not become hundreds of Roblox instances.
 buckets={}
 for ob in obs:
  n=ob.name.replace('LOD2_','');cat=('DishPanels' if ob.get('dish_panel') else 'DishFrame' if n.startswith(('Dish_','Feed_','Bearing_')) else 'Pedestal' if n.startswith('Pedestal') else 'ShelterInterior' if n.startswith('Interior') else 'ShelterShell' if n.startswith(('Shelter','Door','Front','Armor','Roof')) else 'Routes' if 'Approach' in n or 'Walk' in n or 'Landing' in n or 'Connector' in n or 'Link' in n else 'Solar' if n.startswith('Solar') else 'Mast' if n.startswith('Mast') else 'Equipment')
  mat=ob.data.materials[0];key=(cat,mat.name);v,f=buckets.setdefault(key,([],[]));offset=len(v);v.extend([tuple(ob.matrix_world@vert.co) for vert in ob.data.vertices]);f.extend([tuple(offset+i for i in p.vertices) for p in ob.data.polygons])
 out=[]
 for (cat,mn),(v,f) in buckets.items():
  me=bpy.data.meshes.new('Export_'+cat+'_'+mn);me.from_pydata(v,[],f);me.update()
  # Font conversion contains a few collinear cap triangles. Triangulate and
  # remove zero-area export faces explicitly, then verify fresh imports.
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[face for face in bm.faces if face.calc_area()<1e-7]
  if bad:bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY')
  bm.to_mesh(me);bm.free();me.update()
  ob=bpy.data.objects.new('BRR_'+cat+'_'+mn,me);ART.objects.link(ob);me.materials.append(bpy.data.materials[mn]);uv=me.uv_layers.new(name='PaletteUV')
  for d in uv.data:d.uv=(me.materials[0]['palette_u'],.5)
  out.append(ob)
 return out
def clearpacked(obs):
 for ob in obs:bpy.data.objects.remove(ob,do_unlink=True)
def export_glb(n,obs):
 pack=packed(obs);TRI_REPORT[n]=triangles(pack);select(pack);bpy.ops.export_scene.gltf(filepath=str(O/n),export_format='GLB',use_selection=True,export_texcoords=True,export_normals=True,export_yup=True);num=len(pack);clearpacked(pack);return num
near_count=export_glb('Broken_Ridge_Relay.glb',near)
pack=packed(near);select(pack);bpy.ops.export_scene.fbx(filepath=str(O/'Broken_Ridge_Relay.fbx'),use_selection=True,object_types={'MESH'},apply_unit_scale=True,axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,add_leaf_bones=False);clearpacked(pack)
mid=[ob for ob in near if ob.get('lod_remove',0)==0]
mid_count=export_glb('Broken_Ridge_Relay_LOD1.glb',mid)
# LOD2 keeps shell, dish surface, major bearing and primary supports, simplified to <8K.
far=[]
for ob in mid:
 if ob.name.startswith('Dish_Radial_Rib_') and int(ob.name.split('_')[-1].split('.')[0])%2:continue
 if any(w in ob.name for w in ['Circumferential','Radial','Primary_Truss','Anchor','Base_Drum','Bearing','Gear','Elevation_Cap','Shelter_Front','Shelter_Side','Shelter_Rear','Shelter_Roof','Subframe','Approach_Deck','Door_Landing_Deck','West_Service_Walk_Deck','West_Connector_Deck','Rear_Service_Link_Deck','Solar_0_Cell','Solar_1_Cell','Lattice_Leg','Torn','Central_Socket','Receiver','Feed_Tripod'] ) or ob.get('dish_panel'):
  dup=ob.copy();dup.data=ob.data.copy();ART.objects.link(dup);dup.name='LOD2_'+ob.name;far.append(dup)
  if len(dup.data.polygons)>20 and not any(k in dup.name for k in ['Deck','Shelter','Primary_Truss','Base_Drum','Axle','Backbone','Anchor']):
   mod=dup.modifiers.new('Far_simplify','DECIMATE');mod.ratio=.16;mod.use_collapse_triangulate=True;bpy.context.view_layer.objects.active=dup;dup.select_set(True);bpy.ops.object.modifier_apply(modifier=mod.name)
far_count=export_glb('Broken_Ridge_Relay_LOD2.glb',far)
report={'near':{'source_objects':len(near),'export_objects':near_count,'triangles':TRI_REPORT['Broken_Ridge_Relay.glb']},'lod1':{'source_objects':len(mid),'export_objects':mid_count,'triangles':TRI_REPORT['Broken_Ridge_Relay_LOD1.glb']},'lod2':{'source_objects':len(far),'export_objects':far_count,'triangles':TRI_REPORT['Broken_Ridge_Relay_LOD2.glb']},'dish_panels':panel_count,'materials':len({m.name for ob in near for m in ob.data.materials}),'collision_count':len(COL.objects),'open_doorway':True}
(O/'mesh-report.json').write_text(json.dumps(report,indent=2))
for ob in far:bpy.data.objects.remove(ob,do_unlink=True)
select(list(COL.objects));bpy.ops.export_scene.gltf(filepath=str(O/'Broken_Ridge_Relay_Collision.glb'),export_format='GLB',use_selection=True,export_yup=True)
select(near)
render('hero.png',(88,-112,79),(0,3,21),120)
render('reverse.png',(-84,99,71),(0,3,20),113)
render('layout.png',(0,-20,145),(0,-2,0),105)
for ob in ART.objects:
 if ob.get('roof_cutaway'):ob.hide_render=True
render('interior.png',(26,-43,31),(0,-9,5),42)
for ob in ART.objects:ob.hide_render=False
render('detail.png',(44,-39,44),(5,15,30),64)
cam.location=(88,-112,79);cam.rotation_euler=(Vector((0,3,21))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=120
bpy.ops.wm.save_as_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
print('RELAY_BUILD_COMPLETE',json.dumps(report))
