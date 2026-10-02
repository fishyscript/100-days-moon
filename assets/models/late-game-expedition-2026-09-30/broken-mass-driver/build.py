"""Editable Broken Mass Driver authoring + measured portable exports, Blender 4.4.
Run Blender background --threads 3 --python build.py. One unit = one intended stud.
"""
import bpy, bmesh, math, random, json, sys
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent
random.seed(93004)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections): bpy.data.collections.remove(c)
COL=None
ART=[]
def group(name):
 global COL
 COL=bpy.data.collections.new(name);bpy.context.scene.collection.children.link(COL)
 return COL
COLORS={'ivory':(.72,.73,.65),'sage':(.33,.40,.32),'sand':(.48,.40,.27),'charcoal':(.085,.105,.105),'steel':(.30,.35,.34),'yellow':(.83,.55,.12),'orange':(.72,.25,.085),'cyan':(.12,.56,.60),'rock':(.24,.26,.25),'black':(.025,.034,.036)}
atlas=bpy.data.images.new('FrontierUtility_PackedPalette',width=512,height=512,alpha=True)
pixels=[]
names=list(COLORS)
for y in range(512):
 for x in range(512):
  tile=(y//128)*4+x//128;rgb=COLORS[names[min(tile,len(names)-1)]]
  n=random.uniform(.94,1.035)
  if (x%128 in (7,8,9) and y%128>27) or ((x*13+y*7)%499==0): n*=.76
  pixels.extend((min(1,rgb[0]*n),min(1,rgb[1]*n),min(1,rgb[2]*n),1))
atlas.pixels.foreach_set(pixels);atlas.filepath_raw=str(OUT/'frontier-utility-palette.png');atlas.file_format='PNG';atlas.save();atlas.pack()
MATS={}
for name,rgb in COLORS.items():
 m=bpy.data.materials.new('FU_'+name);m.use_nodes=True;m.diffuse_color=(*rgb,1)
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Roughness'].default_value=.73;p.inputs['Metallic'].default_value=.55 if name in ['steel','charcoal'] else .18
 t=m.node_tree.nodes.new('ShaderNodeTexImage');t.image=atlas;t.interpolation='Linear';m.node_tree.links.new(t.outputs['Color'],p.inputs['Base Color'])
 MATS[name]=m
def finish(o,name,mat):
 o.name=name
 for c in list(o.users_collection):c.objects.unlink(o)
 COL.objects.link(o)
 if mat:o.data.materials.append(MATS[mat]);o['palette']=mat
 if not COL.name.startswith('Presentation'):ART.append(o)
 return o
def bevel(o,w=.05):
 if w:
  m=o.modifiers.new('Machined edge','BEVEL');m.width=w;m.segments=1
  m=o.modifiers.new('Face normals','WEIGHTED_NORMAL');m.keep_sharp=True
 return o
def box(name,loc,size,mat='steel',edge=.04):
 sx,sy,sz=[v/2 for v in size]
 o=mesh(name,[(-sx,-sy,-sz),(-sx,-sy,sz),(-sx,sy,-sz),(-sx,sy,sz),(sx,-sy,-sz),(sx,-sy,sz),(sx,sy,-sz),(sx,sy,sz)],[(0,4,6,2),(1,3,7,5),(0,1,5,4),(2,6,7,3),(0,2,3,1),(4,5,7,6)],mat,edge);o.location=loc;return o
def mesh(name,verts,faces,mat,edge=0):
 d=bpy.data.meshes.new(name);d.from_pydata(verts,[],faces);d.update();o=bpy.data.objects.new(name,d);COL.objects.link(o);d.materials.append(MATS[mat]);o['palette']=mat
 if not COL.name.startswith('Presentation'):ART.append(o)
 return bevel(o,edge)
def beam(name,a,b,w,mat='steel',depth=None,edge=.025):
 a,b=Vector(a),Vector(b);o=box(name,(a+b)/2,(w,depth or w,(b-a).length),mat,edge);o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();return o
def cylinder(name,loc,r,depth,mat='steel',axis='Z',vertices=12):
 vs=[(r*math.cos(i*2*math.pi/vertices),r*math.sin(i*2*math.pi/vertices),z) for z in [-depth/2,depth/2] for i in range(vertices)]
 fs=[tuple(reversed(range(vertices))),tuple(range(vertices,vertices*2))]+[(i,(i+1)%vertices,(i+1)%vertices+vertices,i+vertices) for i in range(vertices)]
 o=mesh(name,vs,fs,mat,0 if vertices==6 else .018);o.location=loc
 if axis=='X':o.rotation_euler[1]=math.pi/2
 if axis=='Y':o.rotation_euler[0]=math.pi/2
 return o
def pipe(name,points,r=.06,mat='charcoal'):
 for i in range(len(points)-1):
  a,b=Vector(points[i]),Vector(points[i+1]);o=cylinder(name+f'_{i}',(a+b)/2,r,(b-a).length,mat,vertices=8);o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()
def ramp(name,x0,x1,y,width,z0,z1,mat='steel'):
 v=[(x0,y-width/2,z0-.24),(x0,y+width/2,z0-.24),(x1,y+width/2,z1-.24),(x1,y-width/2,z1-.24),(x0,y-width/2,z0),(x0,y+width/2,z0),(x1,y+width/2,z1),(x1,y-width/2,z1)]
 o=mesh(name,v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat)
 # Closed wedge underside reaches grade, so this access ramp is fully supported.
 mesh(name+'_solid_grade_support',[(x0,y-width/2,.02),(x0,y+width/2,.02),(x1,y+width/2,.02),(x1,y-width/2,.02),(x0,y-width/2,max(.02,z0-.24)),(x0,y+width/2,max(.02,z0-.24)),(x1,y+width/2,max(.02,z1-.24)),(x1,y-width/2,max(.02,z1-.24))],[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'charcoal')
 for yy in [y-width/2,y+width/2]:
  beam(name+'_edge',(x0,yy,z0+.07),(x1,yy,z1+.07),.10,'yellow')
  beam(name+'_handrail',(x0,yy,z0+2),(x1,yy,z1+2),.10,'yellow')
  for t in [0,.5,1]:
   xx=x0+(x1-x0)*t;zz=z0+(z1-z0)*t;beam(name+'_post',(xx,yy,zz),(xx,yy,zz+2),.10,'yellow')
 return o
def label(body,loc,size=.65,rot=(math.pi/2,0,0),mat='ivory'):
 d=bpy.data.curves.new('Stencil '+body,'FONT');d.body=body;d.size=size;d.extrude=.002;d.resolution_u=1
 o=bpy.data.objects.new('Stencil '+body,d);COL.objects.link(o);o.location=loc;o.rotation_euler=rot;d.materials.append(MATS[mat]);o['palette']=mat;ART.append(o);return o
def railings(x0,x1,y,z,skip=[]):
 for i in range(int((x1-x0)/3)+1):
  x=x0+i*3
  if any(a-.3<x<b+.3 for a,b in skip):continue
  beam('Guard post',(x,y,z),(x,y,z+1.9),.10,'yellow')
 for i in range(int((x1-x0)/3)):
  x=x0+i*3
  if any(a-.3<x+1.5<b+.3 for a,b in skip):continue
  for h in [.85,1.85]:beam('Guard rail',(x,y,z+h),(min(x+3,x1),y,z+h),.09,'yellow')

# Main track: the two launch rails remain parallel until the damaged end.
group('01_Track_Girders')
for y in [-4.1,4.1]:
 box('Launch girder',(-2,y,2.25),(89,.72,1.3),'charcoal',.06)
 box('Rail running surface',(-2,y,3.04),(89,.48,.23),'steel',.03)
 box('Rail inner conductor',(-2,y+(.45 if y<0 else -.45),2.69),(89,.13,.28),'sand',.02)
 for x in range(-44,44,4):
  box('Girder flange clamp',(x,y,2.38),(.30,1.02,1.55),'steel',.02)
  box('Rail insulator',(x,y,1.39),(.80,1.24,.42),'sand',.03)
for x in range(-44,44,6):
 box('Sleeper footing',(x,0,.39),(1.4,10.6,.78),'charcoal',.10)
 box('Track crossmember',(x,0,1.22),(.42,9.4,.62),'steel',.02)
 for y in [-4.1,4.1]:box('Rail stanchion',(x,y,1.2),(.58,.74,1.5),'charcoal',.03)
for y in [-6,6]:
 pipe('Conduit trunk',[(-45,y,.95),(40,y,.95),(43,y,1.1)],.13)
 for x in range(-43,43,7):box('Conduit coupling',(x,y,.95),(.45,.42,.42),'sand',.03)

# Housing rings are layered, segmented industrial casings around a closed aperture.
OUTER=[(-8.5,.55),(-8.5,13.3),(-7.3,16.0),(-4.8,18.5),(4.8,18.5),(7.3,16.0),(8.5,13.3),(8.5,.55)]
INNER=[(-6.5,1.3),(-6.5,12.4),(-5.5,14.3),(-3.8,16.1),(3.8,16.1),(5.5,14.3),(6.5,12.4),(6.5,1.3)]
def sector(name,x,i,depth,mat,fraction=1,front=0):
 j=(i+1)%8;a=Vector(OUTER[i]);b=Vector(OUTER[j]);c=Vector(INNER[j]);d=Vector(INNER[i]);mid=(a+b+c+d)/4
 pts=[mid+(p-mid)*fraction for p in [a,b,c,d]]
 verts=[(x+front-depth/2,p.x,p.y) for p in pts]+[(x+front+depth/2,p.x,p.y) for p in pts]
 return mesh(name,verts,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat,.035)
for k,x in enumerate([-34,-16,2,20,38]):
 group(f'02_Coil_{k+1:02d}_Assembly')
 for y in [-8.1,8.1]:
  box('Coil spread footing',(x,y,.55),(5.0,5.2,1.1),'charcoal',.10)
  # Broad diagonal buttresses root the tall ring visibly in the regolith.
  for dx in [-1.7,1.7]:beam('Coil buttress',(x+dx,y*1.20,.65),(x+dx,y,5.0),1.14,'steel',depth=1.2,edge=.06)
  box('Coil foot cladding',(x,y*1.08,1.28),(4.1,3.4,.95),'ivory',.06)
 for i in range(8):
  sector('Coil structural segment',x,i,2.45,'charcoal')
  for front in [-1.27,1.27]:
   if not(k==4 and i==4 and front<0):sector('Coil armored face panel',x,i,.22,'ivory' if i not in [0,6] else 'sage',.88,front)
  # Inner conductor strip remains inset, warm metallic and unlit.
  a,b=Vector(INNER[i]),Vector(INNER[(i+1)%8])
  for front in [-.7,.7]:beam('Inner conductor',(x+front,a.x,a.y),(x+front,b.x,b.y),.23,'sand',edge=.02)
  if i!=7:
   n=max(3,int((b-a).length/.64))
   for t in range(n):
    p=a.lerp(b,(t+.5)/n)
    rib=box('Electromagnet winding rib',(x,p.x,p.y),(1.75,.16,.44),'sand' if t%4==0 else 'charcoal',0)
    rib.rotation_euler[0]=math.atan2((b-a).y,(b-a).x)
  # Six-sided machined fasteners, set into both panel faces.
  a,b=Vector(OUTER[i]),Vector(OUTER[(i+1)%8]);c,d=Vector(INNER[(i+1)%8]),Vector(INNER[i])
  for p in [a.lerp(d,.35).lerp(b.lerp(c,.35),.15),a.lerp(d,.35).lerp(b.lerp(c,.35),.85)]:
   for face in [-1.44,1.44]:cylinder('Coil captive bolt',(x+face,p.x,p.y),.11,.09,'steel','X',6)
 # Yellow side-mounted switching housings and physically routed cable bundles.
 for y in [-8.65,8.65]:
  box('Coil switchgear',(x,y,5.25),(1.45,.60,2.1),'yellow',.06)
  box('Switchgear access lid',(x-.81,y,5.25),(.16,.48,1.68),'charcoal',.025)
  for dx in [-.35,.35]:pipe('Coil coolant line',[(x+dx,y,1.0),(x+dx,y,4.05),(x+dx,y*1.015,6.1),(x+dx,y*.93,8.4)],.10,'charcoal')
  box('Coil junction foot',(x,y*1.025,1.5),(1.8,.9,1.45),'sand',.04)
 # Tall side cladding is divided into service panels rather than one portal-like slab.
 for y in [-7.55,7.55]:
  for zz in [4.2,8.2,11.3]:
   for xx in [x-1.435,x+1.435]:box('Side panel seam',(xx,y,zz),(.07,1.65,.09),'charcoal',0)
 box('Status label plate',(x-1.43,-.65,17.25),(.08,2.5,.72),'charcoal',.02)
 box('Inactive cyan status inset',(x-1.50,.05,17.25),(.08,.47,.14),'cyan',.005)
 # Index number lies on the outward side face of the crown.
 label(f'0{k+1}',(x-1.51,-1.60,17.08),.37,(math.pi/2,0,-math.pi/2),'ivory')
 if k==4:
  for a,b in [((x-1.49,5.1,16.9),(x-1.51,6.9,15.8)),((x-1.51,6.9,15.8),(x-1.51,6.6,14.6)),((x-1.51,6.7,11.4),(x-1.51,8.1,10.1))]:beam('Open fracture seam',a,b,.11,'black',edge=0)
  loose=sector('Hanging fractured crown panel',x,4,.18,'sand',.68,-1.56)
  center=sum((v.co for v in loose.data.vertices),Vector())/len(loose.data.vertices)
  from mathutils import Matrix
  for v in loose.data.vertices:v.co=center+Matrix.Rotation(-.18,3,'X')@(v.co-center)
  # Localized gouge opens the outer shoulder casing while preserving the five-coil silhouette.
  for oo in list(COL.objects):
   if oo.name.startswith('Coil structural segment') and oo.type=='MESH':
    for v in oo.data.vertices:
     if v.co.y>6.8 and 14.5<v.co.z<16.2:v.co.y-=.42;v.co.z-=.28
  for zz in [14.7,15.15,15.6]:beam('Exposed damaged winding',(x-1.60,5.6,zz),(x-1.60,7.0,zz+.47),.16,'sand',edge=0)
  pipe('Torn exposed cable',[(x-1.7,6.1,16),(x-2.4,6.1,13.3),(x-2.0,7.0,11.6)],.09,'sand')

# Last rail bay ripped downward to grade, with separated exposed metal ends.
group('03_Broken_Rail_End')
for y in [-4.1,4.1]:
 pts=[(44.9,y+.1,2.25),(48,y+.50,1.30),(52,y+1.1,.65),(56,y+1.5,.39)]
 for i in range(3):
  beam('Buckled launch girder',pts[i],pts[i+1],.69,'charcoal',depth=.86,edge=.04)
  a,b=Vector(pts[i]),Vector(pts[i+1]);a.z+=.39;b.z+=.39;beam('Broken rail surface',a,b,.34,'steel',depth=.43,edge=.02)
 for i in [1,2]:box('Ripped fastener',(pts[i][0],pts[i][1],pts[i][2]+.15),(.30,1.0,.90),'yellow',.035).rotation_euler[1]=-.16
 beam('Snapped undertrack brace',(48,0,1.10),(52,4.9,.4),.32,'steel')
 for dx in [0,.3]:beam('Jagged broken flange',(42.7+dx,y,2.10),(43.4+dx,y+.3,1.55),.18,'steel',edge=0)
 cylinder('Exposed rail coupling pin',(44.8,y+.1,2.25),.16,1.1,'yellow','Y',8)
for x,y,z,s in [(48,-7,.5,1.1),(51,6,.7,1.4),(55,1,.4,.9),(42,9,.3,.8),(45,7,.25,.55),(52,-3,.38,1.4),(55,4.8,.3,1.1),(55,-2.9,.25,.9)]:
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=(x,y,z));o=finish(bpy.context.object,'Regolith rubble','rock');o.scale=(s*1.5,s,s*.78);o.rotation_euler=(.1,.4,x*.43)
box('Fallen coil face shard',(41,9.6,.65),(3.4,1.2,.48),'ivory',.02).rotation_euler[2]=.45
pipe('Severed power trunk',[(41,-6,.95),(45,-6,1.3),(47,-7,.7)],.13)

# Stationary cargo sled centered in a coil bay. Sculpted pod, restrained orange end bumpers.
group('04_Cargo_Sled')
box('Sled load frame',(-5,0,3.72),(10.5,6.6,.65),'charcoal',.09)
for x in [-8.8,-1.2]:
 for y in [-4.1,4.1]:
  box('Magnetic carriage shoe',(x,y,3.29),(2.2,1.25,.61),'yellow',.07)
  cylinder('Carriage roller',(x,y,3.52),.42,1.36,'charcoal','Y',12)
body=box('Sealed cargo pod',(-5,0,5.75),(8.8,5.5,3.6),'ivory',.46)
for x in [-9.5,-.5]:
 box('Cargo end armored plate',(x,0,5.70),(.32,5.45,3.25),'sage',.20)
 for y in [-2.5,2.5]:box('Cargo bumper',(x,y,5.60),(.60,.60,3.55),'orange',.13)
 box('Cargo end inset',(x+(-.2 if x<-5 else .2),0,5.8),(.12,3.4,1.6),'charcoal',.07)
 for yy in [-1.6,1.6]:box('Cargo lock',(x,yy,4.16),(.85,.7,.60),'yellow',.04)
for x in [-8,-2]:
 box('Pod reinforcement belt',(x,0,5.75),(.18,5.72,3.83),'steel',.08)
 for y in [-2.93,2.93]:box('Cargo belt buckle',(x,y,5.35),(.75,.18,.67),'yellow',.03)
for y in [-2.81,2.81]:
 box('Cargo side access panel',(-5,y,5.73),(4.2,.15,1.8),'sand',.04)
 for x in [-6.7,-3.3]:box('Cargo side hinge',(x,y*1.015,5.73),(.15,.13,1.14),'steel',.025)
label('LUNAR FREIGHT  /  07',(-6.5,-2.93,5.84),.32)
box('Cargo roof service hatch',(-5,0,7.61),(3.5,2.6,.18),'sage',.05)
for x in [-8.9,-1.1]:
 for y in [-2.4,2.4]:pipe('Tie down loop',[(x-.25,y,7.45),(x-.25,y,7.85),(x+.25,y,7.85),(x+.25,y,7.45)],.07,'steel')

# Elevated deck and service trench do not intersect either rail or any coil foot.
group('05_Service_Deck_And_Trench')
for x in range(-44,45,4):
 box('Service deck grounded support',(x,-17,.45),(1.0,5.0,.90),'charcoal',.05)
 box('Service deck module',(x,-17,1.05),(3.97,5.0,.32),'steel',.02)
 for yy in [-19.45,-14.55]:box('Yellow deck edge',(x,yy,1.245),(3.94,.10,.05),'yellow',0)
 # Surface grooves rather than holes maintain avatar-safe walking geometry.
 for xx in [-1.4,-.6,.2,1.0]:box('Deck grip rib',(x+xx,-17,1.23),(.05,4.7,.025),'charcoal',0)
box('Trench floor',(0,-12.35,.18),(91,3.8,.36),'charcoal',.02)
for y in [-14.40,-10.30]:
 box('Trench retaining wall',(0,y,.79),(91,.22,1.58),'sage',.02)
 for x in range(-43,44,5):box('Trench stiffener',(x,y,.79),(.14,.42,1.6),'steel',.02)
for y in [-12.8,-12.2,-11.6]:pipe('Trench cable', [(-44,y,.52),(44,y,.52)],.10,'sand' if y==-12.2 else 'charcoal')
railings(-46,46,-19.4,1.23,[(-46,-41),(40,46)])
railings(-46,46,-14.65,1.23,[(-45,-40),(39,44)])
for x in [-42,44]:
 box('Footside trench crossover',(x,-11.7,1.40),(4.5,6.4,.34),'steel',.03)
 for xx in [x-2.25,x+2.25]:
  for y in [-14.3,-12.0,-9.0]:beam('Crossover railing post',(xx,y,1.57),(xx,y,3.4),.10,'yellow')
  beam('Crossover handrail',(xx,-14.9,3.4),(xx,-8.5,3.4),.10,'yellow')
 for y in [-14,-9.7]:box('Crossover supported trestle',(x,y,.6),(3.8,.4,1.2),'charcoal',.04)
 # Ends lower to regolith before reaching coil feet or rail shoulders.
 for xx in [-1.5,-.7,.1,.9,1.7]:box('Crossover grip rib',(x+xx,-11.7,1.585),(.055,6.1,.025),'charcoal',0)
 # Footside access to track shoulder via a grade-backed ramp directed along Y.
 o=ramp('Crossover grade ramp',0,3.1,0,4.4,1.57,.03)
 # Rotate entire newly built ramp assembly as one logical local transform.
 objs=[o2 for o2 in list(COL.objects) if o2.name.startswith('Crossover grade ramp') and not o2.get('placed')]
 for o2 in objs:
  o2.rotation_euler.rotate_axis('Z',math.pi/2);o2.location=Vector((x,-8.50,0))+Vector((-o2.location.y,o2.location.x,o2.location.z));o2['placed']=True
ramp('Loading end ground approach',-52,-46,-17,5,.03,1.23)
ramp('Break end ground approach',52,46,-17,5,.03,1.23)
for x in [-33,-15,3,21]:
 box('Service instrument pedestal',(x,-20.2,.92),(1.1,.9,1.84),'sage',.06)
 box('Service instrument face',(x,-20.73,1.50),(.82,.15,.54),'charcoal',.02)
 box('Service instrument dead display',(x-.13,-20.83,1.54),(.32,.04,.11),'cyan',.005)

# Loading yard and maintenance canopy on broad grounded slab.
group('06_Loading_Yard_Shelter')
box('Loading yard hardstand',(-48,5,.25),(15,20,.50),'charcoal',.04)
for y in [-4.5,14.5]:box('Loading apron yellow line',(-48,y,.51),(14.7,.13,.03),'yellow',0)
for x in [-54.5,-41.5]:box('Loading apron edge',(x,5,.51),(.13,19.0,.03),'yellow',0)
for x in [-54,-42]:
 for y in [1,13]:
  box('Canopy column foot',(x,y,.37),(1.45,1.45,.74),'steel',.06)
  box('Canopy column',(x,y,5.7),(.45,.45,10.65),'charcoal',.025)
  beam('Canopy knee brace',(x,y,7.9),(x+(.0),y+(2 if y==1 else -2),10.65),.22,'steel')
for y in [1,13]:beam('Canopy longitudinal beam',(-55,y,10.72),(-41,y,10.72),.42,'charcoal')
for x in [-54,-50,-46,-42]:beam('Canopy roof crossbeam',(x,0,10.7),(x,14,10.7),.33,'steel')
box('Maintenance canopy roof',(-48,7,11.02),(15.3,15.3,.32),'sage',.10)
for y in [i*.95 for i in range(16)]:box('Roof raised seam',(-48,y,11.22),(15.0,.09,.07),'steel',.02)
for x in [-55.55,-40.45]:box('Canopy yellow fascia',(x,7,10.97),(.13,15.3,.47),'yellow',.025)
box('Shelter rear service panel',(-48,13.68,3.3),(12,.23,5.6),'sage',.04)
box('Repair workbench',(-48,12.6,1.65),(7,1.7,.25),'steel',.04)
for x in [-51,-45]:box('Workbench legs',(x,12.6,.82),(.25,1.35,1.64),'charcoal',.03)
box('Parts locker',(-53,11.8,2.0),(2.3,2.5,4),'sand',.11)
for z in [.8,1.8,2.8]:box('Locker door seam',(-53,10.52,z),(2.0,.06,.045),'charcoal',0)
for x,y,z in [(-49,11.9,1.95),(-46,11.9,1.95)]:box('Bench tool crate',(x,y,z),(1.5,.95,.50),'yellow',.07)
label('MD-05   /   FIELD MAINTENANCE',(-54.1,.90,9.72),.51)
for x,y in [(-50,2),(-46,4),(-52,5.8)]:
 box('Freight crate',(x,y,1.06),(2.5,2.1,1.62),'sand',.11)
 for xx in [x-.87,x+.87]:box('Crate locking strap',(xx,y,1.1),(.12,2.3,1.8),'charcoal',.03)
 box('Crate latch',(x,y-1.13,1.10),(.4,.14,.34),'orange',.035)

# Leaning compact command tower with framed glazing and anchored legs.
group('07_Control_Tower')
tower_start=len(ART)
cylinder('Tower foundation',(-48,23,.45),4.8,.9,'charcoal',vertices=8)
# Body is authored upright, then rotated around a grounded pivot. Foundation stays upright.
pivot=Vector((-48,23,.8));start=len(ART)
cylinder('Tower lower service body',(-48,23,5.0),3.5,8.4,'ivory',vertices=8)
cylinder('Tower lower belt',(-48,23,2.5),3.62,.55,'charcoal',vertices=8)
cylinder('Tower control window band',(-48,23,9.15),3.7,2.75,'charcoal',vertices=8)
for i in range(8):
 a=(i+.5)*math.pi/4;cx=-48+3.49*math.cos(a);cy=23+3.49*math.sin(a)
 o=box('Tower window pane',(cx,cy,9.15),(2.45,.13,1.90),'black',.035);o.rotation_euler[2]=a-math.pi/2
 o=box('Tower dusty window sill',(cx,cy,8.09),(2.65,.20,.17),'orange',.02);o.rotation_euler[2]=a-math.pi/2
 cx=-48+3.56*math.cos(i*math.pi/4);cy=23+3.56*math.sin(i*math.pi/4)
 beam('Tower window mullion',(cx,cy,7.8),(cx,cy,10.5),.19,'steel')
cylinder('Tower overhanging roof',(-48,23,10.77),4.25,.47,'sage',vertices=8)
cylinder('Tower roof seam',(-48,23,11.08),3.9,.13,'steel',vertices=8)
cylinder('Tower roof mast',(-48,23,13.7),.13,5.2,'steel')
beam('Broken antenna spar',(-48,23,15.9),(-45.8,23.5,16.7),.08,'steel')
for y,z in [(21.5,12.6),(24.6,12.0)]:cylinder('Antenna stub',(-49,y,z),.08,2.1,'steel')
box('Tower access hatch',(-48,19.65,4.7),(2.0,.20,4.1),'sage',.10)
box('Tower door handle',(-47.4,19.5,4.8),(.14,.17,.68),'yellow',.025)
label('CONTROL 05',(-49.10,19.43,6.33),.37)
from mathutils import Matrix
R=Matrix.Rotation(math.radians(10),4,'X')
bpy.context.view_layer.update()
for o in ART[start:]:o.matrix_world=Matrix.Translation(pivot)@R@Matrix.Translation(-pivot)@o.matrix_world
for x,y in [(-52,19),(-44,19),(-52,27),(-44,27)]:
 beam('Tower foundation outrigger',(x,y,.4),(-48+(x+48)*.62,23+(y-23)*.62,4.5),.43,'yellow',depth=.56,edge=.04)
 box('Tower outrigger footing',(x,y,.35),(1.5,1.5,.7),'charcoal',.08)
# Seven chunky grounded stairs reach the service hatch from the yard side.
for i in range(7):box('Tower access stair',(-48,15.2+i*.54,.20+i*.19),(3.3,.58,.40+i*.38),'steel',.025)
for x in [-49.75,-46.25]:
 beam('Tower stair handrail',(x,14.9,2),(x,18.6,4.9),.10,'yellow')
 for y,z in [(15,0.5),(17,1.9),(18.4,2.8)]:beam('Tower stair railing post',(x,y,z),(x,y,z+1.8),.10,'yellow')

group('08_Power_Pack_And_Props')
for x in [-34,-27]:
 box('Power unit footing',(x,20,.35),(4.5,5.0,.7),'charcoal',.08)
 box('Power distribution cabinet',(x,20,3.25),(3.8,4.3,5.8),'sage',.17)
 box('Cabinet ivory upper shell',(x,20,6.15),(4.0,4.5,.5),'ivory',.06)
 box('Cabinet front door',(x,17.77,3.37),(3.3,.17,4.8),'sand',.07)
 for z in [1.3+i*.29 for i in range(7)]:box('Power cabinet vent',(x,17.65,z),(2.6,.11,.09),'charcoal',.005)
 box('Power locked display',(x,17.62,4.88),(1.7,.11,.6),'charcoal',.03)
 box('Power disabled indicator',(x-.4,17.55,4.9),(.4,.07,.13),'cyan',.005)
 for xx in [x-1.7,x+1.7]:box('Cabinet lifting lug',(xx,20,6.65),(.3,.8,.60),'yellow',.045)
 pipe('Power cabinet trunk',[(x,22.5,1.4),(x,24,1.4),(x,24,.36),(x+5,24,.36)],.15,'charcoal')
 label('OFFLINE', (x-.70,17.51,5.32),.31)
for x,y in [(-23,-22),(26,-22),(46,-23)]:
 box('Salvage service crate',(x,y,.6),(2.4,1.8,1.2),'steel',.08)
 box('Salvage orange lid',(x,y,1.25),(2.5,1.9,.15),'orange',.05)
 for xx in [x-.8,x+.8]:box('Salvage crate strap',(xx,y,.73),(.12,1.98,1.3),'charcoal',.025)

# Freeze authored modifiers for consistent UV and export topology, retaining separate editable parts.
def prepare(o):
 if o.type!='MESH':
  bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o.select_set(False)
 if o.modifiers:
  new=PREPARED[o.name];o.modifiers.clear();o.data=new
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-8]
 if bad:bmesh.ops.delete(bm,geom=bad,context='FACES')
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
 uv=o.data.uv_layers.new(name='PaletteUV') if not o.data.uv_layers else o.data.uv_layers.active
 idx=names.index(o.get('palette','steel'));cx=idx%4;cy=idx//4
 bounds=[max((v.co[a] for v in o.data.vertices),default=1)-min((v.co[a] for v in o.data.vertices),default=0) for a in range(3)]
 lo=[min((v.co[a] for v in o.data.vertices),default=0) for a in range(3)]
 for poly in o.data.polygons:
  axes=sorted(range(3),key=lambda a:abs(poly.normal[a]))[:2]
  for li in poly.loop_indices:
   co=o.data.vertices[o.data.loops[li].vertex_index].co
   uv.data[li].uv=((cx+.08+.84*(co[axes[0]]-lo[axes[0]])/max(.001,bounds[axes[0]]))/4,(cy+.08+.84*(co[axes[1]]-lo[axes[1]])/max(.001,bounds[axes[1]]))/4)
 o.select_set(False)
bpy.ops.object.select_all(action='DESELECT')
dg=bpy.context.evaluated_depsgraph_get()
PREPARED={o.name:bpy.data.meshes.new_from_object(o.evaluated_get(dg)) for o in ART if o.type=='MESH' and o.modifiers}
for o in ART:prepare(o)
print('ART_PREPARED',len(ART),flush=True)

# Presentation only: real shared lunar regolith maps, packed into the editable blend.
group('Presentation_Terrain_Lights_Cameras')
groundmat=bpy.data.materials.new('Presentation lunar regolith');groundmat.use_nodes=True
p=groundmat.node_tree.nodes.get('Principled BSDF');p.inputs['Roughness'].default_value=.98
maps=OUT.parents[2]/'materials'/'lunar-terrain'/'bold-v3'/'rough-pass'
# OUT parents[2] is assets/models, so explicitly resolve shared asset root.
maps=OUT.parents[2]/'materials'/'lunar-terrain'/'bold-v3'/'rough-pass'
tc=groundmat.node_tree.nodes.new('ShaderNodeTexCoord');scale=groundmat.node_tree.nodes.new('ShaderNodeVectorMath');scale.operation='SCALE';scale.inputs[3].default_value=38;groundmat.node_tree.links.new(tc.outputs['Generated'],scale.inputs[0])
for fname,socket in [('regolith_color.png','Base Color'),('regolith_roughness.png','Roughness')]:
 im=bpy.data.images.load(str(maps/fname),check_existing=True);im.pack()
 if 'roughness' in fname:im.colorspace_settings.name='Non-Color'
 tex=groundmat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=im;groundmat.node_tree.links.new(scale.outputs['Vector'],tex.inputs['Vector']);groundmat.node_tree.links.new(tex.outputs['Color'],p.inputs[socket])
im=bpy.data.images.load(str(maps/'regolith_normal.png'),check_existing=True);im.colorspace_settings.name='Non-Color';im.pack()
tex=groundmat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=im;groundmat.node_tree.links.new(scale.outputs['Vector'],tex.inputs['Vector'])
normal=groundmat.node_tree.nodes.new('ShaderNodeNormalMap');normal.inputs['Strength'].default_value=.35;groundmat.node_tree.links.new(tex.outputs['Color'],normal.inputs['Color']);groundmat.node_tree.links.new(normal.outputs['Normal'],p.inputs['Normal'])
ground=box('PRESENTATION_ONLY_LUNAR_GROUND',(0,0,-.16),(340,300,.30),'rock',0);ground.data.materials.clear();ground.data.materials.append(groundmat)
def light(name,loc,target,power,size,color):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.shape='DISK';d.size=size;d.color=color;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
light('Large neutral fill',(0,-35,50),(0,0,3),35000,65,(.78,.87,1))
light('Warm rear fill',(-40,40,38),(0,0,5),26000,45,(1,.87,.66))
d=bpy.data.lights.new('Lunar broad sun','SUN');d.energy=2.4;d.angle=.10;o=bpy.data.objects.new('Lunar broad sun',d);COL.objects.link(o);o.rotation_euler=(.48,-.4,-.55)
def camera(name,loc,target,scale):
 d=bpy.data.cameras.new(name);d.type='ORTHO';d.ortho_scale=scale;d.clip_end=2000;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
cameras=[camera('Hero',(-105,-126,90),(-1,1,5.5),127),camera('Reverse',(97,117,80),(-1,1,5.5),127),camera('Overhead',(-1,1,160),(-1,1,0),127),camera('Mechanical detail',(29,-42,32),(7,-1,8),50),camera('Damaged rail detail',(78,-49,35),(44,-1,6),34)]
scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=48
scene.render.resolution_x=1440;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.24,.28,.33,1);scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.45
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
scene.unit_settings.system='NONE';scene['Scale contract']='One Blender unit = one intended Roblox stud; Z up; grounded origin'
scene['Asset status']='Offline authored static POI; no runtime, loot, Studio or publish integration'
scene.camera=cameras[0]
for screen in bpy.data.screens:
 for area in screen.areas:
  if area.type=='VIEW_3D':area.spaces.active.region_3d.view_perspective='CAMERA';area.spaces.active.clip_end=2000
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Broken_Mass_Driver.blend'))
for cam,fname in zip(cameras,['preview-hero.png','preview-reverse.png','preview-overhead.png','preview-detail.png','preview-damage-detail.png']):
 if '--skip-renders' not in sys.argv:
  scene.camera=cam;scene.render.filepath=str(OUT/fname);bpy.ops.render.render(write_still=True);print('RENDER',fname,flush=True)

# Art exports: join only per authored subsystem, presentation excluded.
def select(objs):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objs:o.select_set(True)
 bpy.context.view_layer.objects.active=objs[0] if objs else None
def tris(objs):
 return sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in objs if o.type=='MESH')
def bounds(objs):
 coords=[o.matrix_world@v.co for o in objs for v in o.data.vertices]
 return {'min':[min(v[a] for v in coords) for a in range(3)],'max':[max(v[a] for v in coords) for a in range(3)]}
export=[]
for col in bpy.data.collections:
 if col.name.startswith('Presentation'):continue
 objs=[o for o in col.objects if o.type=='MESH']
 if not objs:continue
 copies=[]
 for o in objs:
  c=o.copy();c.data=o.data.copy();bpy.context.scene.collection.objects.link(c);copies.append(c)
 select(copies);bpy.ops.object.join();o=bpy.context.object;o.name='BMD_'+col.name;o['subsystem']=col.name
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-10]
 if bad:bmesh.ops.delete(bm,geom=bad,context='FACES')
 bm.to_mesh(o.data);bm.free();export.append(o)
select(export)
bpy.ops.export_scene.gltf(filepath=str(OUT/'Broken_Mass_Driver_Near.glb'),export_format='GLB',use_selection=True,export_yup=True,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_extras=True)
bpy.ops.export_scene.fbx(filepath=str(OUT/'Broken_Mass_Driver_Near.fbx'),use_selection=True,axis_forward='-Z',axis_up='Y',global_scale=1.0,apply_unit_scale=False,bake_space_transform=True,object_types={'MESH'},use_mesh_modifiers=True,path_mode='COPY',embed_textures=True)
report={'asset':'Broken Mass Driver','unit_contract':'1 authored unit = 1 intended Roblox stud, Z-up source, glTF Y-up','near':{'triangles':tris(export),'bounds_z_up':bounds(export),'objects':len(export)},'palette_image':'frontier-utility-palette.png','coil_count':5,'parallel_launch_rails':2,'source_parts':len(ART),'presentation_exported':False}
for label_name,ratio in [('LOD1',.36),('LOD2',.09)]:
 copies=[]
 if label_name=='LOD1':
  for o in export:
   c=o.copy();c.data=o.data.copy();bpy.context.scene.collection.objects.link(c);c.name=o.name+'_'+label_name;copies.append(c)
   bpy.context.view_layer.objects.active=c
   mod=c.modifiers.new('Silhouette reduction','DECIMATE');mod.ratio=ratio;mod.use_collapse_triangulate=True;bpy.ops.object.modifier_apply(modifier=mod.name)
   bm=bmesh.new();bm.from_mesh(c.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-10]
   if bad:bmesh.ops.delete(bm,geom=bad,context='FACES')
   bm.to_mesh(c.data);bm.free()
 else:
  # Purpose-built far geometry: whole closed casing faces, no collapse-decimated UV islands.
  source_parts=list(ART)
  group('LOD2_Simplified_ExportOnly')
  for k,x in enumerate([-34,-16,2,20,38]):
   ringparts=[]
   for i in range(8):
    o=sector('Far structural segment',x,i,2.45,'charcoal');o.modifiers.clear();ringparts.append(o)
    for front in [-1.27,1.27]:
     o=sector('Far armored segment',x,i,.22,'ivory' if i not in [0,6] else 'sage',.88,front);o.modifiers.clear();ringparts.append(o)
   for o in ringparts:prepare(o)
   select(ringparts);bpy.ops.object.join();o=bpy.context.object;o.name=f'BMD_02_Coil_{k+1:02d}_LOD2';copies.append(o)
  keep=['Launch girder','Rail running surface','Sleeper footing','Coil spread footing','Coil buttress','Coil foot cladding','Coil switchgear','Buckled launch girder','Broken rail surface','Fallen coil face shard','Sled load frame','Magnetic carriage shoe','Sealed cargo pod','Cargo end armored plate','Cargo bumper','Pod reinforcement belt','Cargo roof service hatch','Loading yard hardstand','Canopy column','Maintenance canopy roof','Shelter rear service panel','Repair workbench','Parts locker','Freight crate','Tower foundation outrigger','Power unit footing','Power distribution cabinet','Cabinet ivory upper shell','Salvage service crate','Salvage orange lid']
  for original in source_parts:
   if any(original.name.startswith(prefix) for prefix in keep):
    lo=[min(v.co[a] for v in original.data.vertices) for a in range(3)];hi=[max(v.co[a] for v in original.data.vertices) for a in range(3)]
    o=box('BMD_Far_'+original.name,((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,(lo[2]+hi[2])/2),[hi[a]-lo[a] for a in range(3)],original.get('palette','steel'),0)
    # Local box coordinates keep long inclined buttresses/rails correctly oriented.
    for v in o.data.vertices:v.co+=Vector([(lo[a]+hi[a])/2 for a in range(3)])
    o.matrix_world=original.matrix_world.copy();prepare(o);copies.append(o)
   elif original.name.startswith(('Regolith rubble','Tower foundation','Tower lower service body','Tower control window band','Tower overhanging roof','Tower roof mast')):
    o=original.copy();o.data=original.data.copy();COL.objects.link(o);o.name='BMD_Far_'+original.name;copies.append(o)
  deck=box('BMD_Far_service_deck',(0,-17,.65),(92,5,1.3),'steel',0);prepare(deck);copies.append(deck)
  wall=box('BMD_Far_trench',(0,-12.4,.79),(91,3.8,1.58),'charcoal',0);prepare(wall);copies.append(wall)
  for x in [-42,44]:
   cross=box('BMD_Far_crossover',(x,-11.7,.79),(4.5,6.4,1.58),'steel',0);prepare(cross);copies.append(cross)
  for yy in [-19.4,-14.65]:
   guard=box('BMD_Far_yellow_guard',(0,yy,3.02),(92,.10,.10),'yellow',0);prepare(guard);copies.append(guard)
  # Reuse the already closed supported ramp wedges, with no decorative railing/grip ribs.
  for original in source_parts:
   if original.name.startswith(('Loading end ground approach','Break end ground approach','Crossover grade ramp')) and ('solid_grade_support' in original.name or original.name in ['Loading end ground approach','Break end ground approach','Crossover grade ramp','Crossover grade ramp.001']):
    o=original.copy();o.data=original.data.copy();COL.objects.link(o);o.name='BMD_Far_'+original.name;copies.append(o)
 if label_name=='LOD2':
  rings=[o for o in copies if o.name.startswith('BMD_02_Coil_')];bulk=[o for o in copies if o not in rings]
  select(bulk);bpy.ops.object.join();bulk_obj=bpy.context.object;bulk_obj.name='BMD_LOD2_Bulk';copies=rings+[bulk_obj]
 for o in copies:
  bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-8]
  if bad:bmesh.ops.delete(bm,geom=bad,context='FACES')
  bm.to_mesh(o.data);bm.free()
 select(copies);bpy.ops.export_scene.gltf(filepath=str(OUT/f'Broken_Mass_Driver_{label_name}.glb'),export_format='GLB',use_selection=True,export_yup=True,export_texcoords=True,export_materials='EXPORT')
 report[label_name]={'triangles':tris(copies),'bounds_z_up':bounds(copies),'objects':len(copies)}
 for o in copies:bpy.data.objects.remove(o,do_unlink=True)
for o in export:bpy.data.objects.remove(o,do_unlink=True)
(OUT/'authoring-report.json').write_text(json.dumps(report,indent=2))

# Simple gameplay collision contract, deliberately excludes rails from service route.
proxy=[]
def proxybox(name,loc,size):proxy.append({'name':name,'shape':'box','center_z_up':loc,'size':size})
proxybox('service_deck',(0,-17,.65),(92,5,1.3))
proxybox('trench_inner_wall',(0,-10.3,.79),(91,.22,1.58))
proxybox('trench_outer_wall',(0,-14.4,.79),(91,.22,1.58))
for x in [-42,44]:proxybox('footside_crossover_'+str(x),(x,-11.7,.79),(4.5,6.4,1.58))
for x in [-34,-16,2,20,38]:
 for y in [-8.1,8.1]:proxybox('coil_foot_'+str(x)+'_'+str(y),(x,y,2.5),(5,4.9,5))
 for y in [-7.5,7.5]:proxybox('coil_upright_'+str(x)+'_'+str(y),(x,y,9),(2.45,2.2,14))
 proxybox('coil_crown_'+str(x),(x,0,17.4),(2.45,13,2.5))
proxybox('cargo_sled',(-5,0,5.4),(10.5,6.6,4.3))
proxybox('loading_slab',(-48,5,.25),(15,20,.5))
proxybox('leaning_tower',(-48,21.8,6.5),(8.7,10.5,13.0))
for i in range(7):proxybox('tower_stair_'+str(i),(-48,15.2+i*.54,.20+i*.19),(3.3,.58,.40+i*.38))
for x in [-54,-42]:
 for y in [1,13]:proxybox('canopy_pillar_'+str(x)+'_'+str(y),(x,y,5.7),(.55,.55,10.7))
proxybox('canopy_roof',(-48,7,11.02),(15.3,15.3,.45))
for x in [-34,-27]:proxybox('power_cabinet_'+str(x),(x,20,3.4),(4,4.5,6.8))
group('Collision_Proxies_ExportOnly');coll=[]
for p in proxy:
 o=box('COL_'+p['name'],p['center_z_up'],p['size'],'charcoal',0);o.hide_render=True;coll.append(o)
ramp_contract=[{'name':'loading_approach','x0':-52,'x1':-46,'y':-17,'width':5,'z0':.03,'z1':1.23},{'name':'break_approach','x0':52,'x1':46,'y':-17,'width':5,'z0':.03,'z1':1.23},{'name':'loading_crossover_grade','axis':'Y','x':-42,'y0':-8.5,'y1':-5.4,'width':4.4,'z0':1.57,'z1':.03},{'name':'break_crossover_grade','axis':'Y','x':44,'y0':-8.5,'y1':-5.4,'width':4.4,'z0':1.57,'z1':.03}]
for p in ramp_contract:
 if p.get('axis')=='Y':
  a,b=p['y0'],p['y1'];x=p['x'];w=p['width']/2;verts=[(x-w,a,.01),(x+w,a,.01),(x+w,b,.01),(x-w,b,.01),(x-w,a,p['z0']),(x+w,a,p['z0']),(x+w,b,p['z1']),(x-w,b,p['z1'])]
 else:
  a,b=p['x0'],p['x1'];y=p['y'];w=p['width']/2;verts=[(a,y-w,.01),(a,y+w,.01),(b,y+w,.01),(b,y-w,.01),(a,y-w,p['z0']),(a,y+w,p['z0']),(b,y+w,p['z1']),(b,y-w,p['z1'])]
 o=mesh('COL_'+p['name'],verts,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'charcoal');o.hide_render=True;coll.append(o)
select(coll);bpy.ops.export_scene.gltf(filepath=str(OUT/'Broken_Mass_Driver_Collision.glb'),export_format='GLB',use_selection=True,export_yup=True,export_materials='NONE')
for o in coll:bpy.data.objects.remove(o,do_unlink=True)
routes={'main_service_route':[[-52,-17,.03],[-46,-17,1.23],[46,-17,1.23],[52,-17,.03]],'clear_width':4.55,'headroom':'open sky','crossovers':[{'x':-42,'polyline_z_up':[[-42,-17,1.23],[-42,-11.7,1.58],[-42,-8.5,1.58],[-42,-5.4,.03]],'clear_width':4.3},{'x':44,'polyline_z_up':[[44,-17,1.23],[44,-11.7,1.58],[44,-8.5,1.58],[44,-5.4,.03]],'clear_width':4.3}],'route_note':'Crossovers stop at track shoulder. They do not claim a walkable crossing over launch rails. Track itself is static machinery and not the primary navigation corridor.'}
# Ramp collision meshes encode their real sloping top rather than broad rectangular blockage.
(OUT/'collision-proxies.json').write_text(json.dumps({'unit':'stud','source_up_axis':'Z','boxes':proxy,'ramps':ramp_contract,'offline_only':True},indent=2))
(OUT/'routes-sockets-footprint.json').write_text(json.dumps({'asset':'Broken Mass Driver','origin':[0,0,0],'ground_anchor':[0,0,0],'footprint_z_up':report['near']['bounds_z_up'],'recommended_flat_pad':[119,57],'routes':routes,'sockets':[{'name':'cargo_inspection','position':[-5,-7,.03]},{'name':'maintenance_salvage','position':[-48,7,.55]},{'name':'broken_rail_salvage','position':[54,7,.03]},{'name':'power_salvage','position':[-30,17,.03]}],'integration':'Marker suggestions only; no gameplay registration'},indent=2))
scene.camera=cameras[0];select([]);bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Broken_Mass_Driver.blend'))
print('BUILD_COMPLETE',json.dumps(report),flush=True)
