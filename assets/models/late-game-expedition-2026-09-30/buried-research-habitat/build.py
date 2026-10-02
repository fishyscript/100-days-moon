"""Buried Research Habitat. Blender 4.4: --background --threads 3 --python build.py"""
import bpy, bmesh, math, random, json, sys
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent
random.seed(130)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections): bpy.data.collections.remove(c)
COLORS={'chalk':(.64,.61,.53),'panel':(.48,.51,.45),'metal':(.20,.235,.24),'dark':(.065,.08,.085),'orange':(.68,.225,.065),'yellow':(.80,.50,.10),'cyan':(.06,.68,.79),'light':(.94,.77,.48),'blue':(.04,.10,.20),'dust':(.25,.26,.255),'rock':(.14,.16,.17),'rust':(.27,.115,.06),'seat':(.25,.29,.25),'floor':(.32,.34,.32)}
palette=bpy.data.images.new('FrontierUtility_Palette',width=256,height=16,alpha=True)
pixels=[]
for y in range(16):
 for x in range(256):
  col=list(COLORS.values())[min(x//16,len(COLORS)-1)]; pixels.extend((*col,1))
palette.pixels=pixels;palette.filepath_raw=str(OUT/'frontier-palette.png');palette.file_format='PNG';palette.save();palette.pack()
M={}
for i,(name,rgb) in enumerate(COLORS.items()):
 m=bpy.data.materials.new('FU_'+name);m.use_nodes=True;m.diffuse_color=(*rgb,1)
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*rgb,1)
 tx=m.node_tree.nodes.new('ShaderNodeTexImage');tx.image=palette;tx.interpolation='Closest';m.node_tree.links.new(tx.outputs['Color'],bs.inputs['Base Color'])
 bs.inputs['Roughness'].default_value=.78 if name in ['chalk','dust','rock','seat'] else .52
 bs.inputs['Metallic'].default_value=.55 if name in ['metal','dark','blue'] else .12
 if name in ['cyan','light']: bs.inputs['Emission Color'].default_value=(*rgb,1);bs.inputs['Emission Strength'].default_value=1.4
 M[name]=m
terrain_path=OUT.parents[2]/'materials/lunar-terrain/bold-v3/rough-pass'
for matname,rockname in [('dust','bedrock'),('rock','basalt')]:
 m=M[matname];bs=m.node_tree.nodes.get('Principled BSDF');tx=next(n for n in m.node_tree.nodes if n.type=='TEX_IMAGE')
 tx.image=bpy.data.images.load(str(terrain_path/(rockname+'_color.png')));tx.image.pack();tx.interpolation='Linear'
 rt=m.node_tree.nodes.new('ShaderNodeTexImage');rt.image=bpy.data.images.load(str(terrain_path/(rockname+'_roughness.png')));rt.image.colorspace_settings.name='Non-Color';rt.image.pack();m.node_tree.links.new(rt.outputs['Color'],bs.inputs['Roughness'])
COL=None; ART=[];COLL=[];ROOFS=[]
def group(name):
 global COL
 COL=bpy.data.collections.new(name);bpy.context.scene.collection.children.link(COL);return COL
def finish(o,name,mat,lod=2,bev=0):
 o.name=name
 for c in list(o.users_collection):c.objects.unlink(o)
 COL.objects.link(o)
 if mat:o.data.materials.append(M[mat])
 o['lod']=lod
 if COL.name.startswith('ART_'):ART.append(o)
 if 'Roof' in COL.name:ROOFS.append(o)
 if o.type=='MESH' and mat:
  for old in list(o.data.uv_layers):o.data.uv_layers.remove(old)
  uv=o.data.uv_layers.new(name='PaletteUV');idx=list(COLORS).index(mat)
  for p in o.data.polygons:
   for li in p.loop_indices:
    co=o.data.vertices[o.data.loops[li].vertex_index].co
    uv.data[li].uv=(co.x*.13+co.z*.06,co.y*.13+co.z*.06) if mat in ['dust','rock'] else ((idx+.35+(.3*(co.x%1)))/16,.35+.3*(co.y%1))
 if bev:
  b=o.modifiers.new('Edge chamfers','BEVEL');b.width=bev;b.segments=1
  n=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL');n.keep_sharp=True
 return o
def box(name,p,s,mat='metal',bev=.05,lod=2,angle=0,col=False):
 vs=[(x*s[0]/2,y*s[1]/2,z*s[2]/2) for x,y,z in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 o=mesh(name,vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat,lod,min(bev,min(s)*.22));o.location=p;o.rotation_euler.z=angle
 if col:COLL.append({'name':name,'center':list(p),'size':list(s),'rotation_z':angle})
 return o
def mesh(name,v,f,mat,lod=2,bev=0):
 me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.update();o=bpy.data.objects.new(name,me);COL.objects.link(o);return finish(o,name,mat,lod,bev)
def beam(name,a,b,r,mat='metal',lod=1):
 a,b=Vector(a),Vector(b);o=box(name,(a+b)/2,(r,r,(b-a).length),mat,min(r/5,.04),lod);o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();return o
def cyl(name,p,r,d,mat='metal',n=12,lod=1):
 bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=d,location=p);return finish(bpy.context.object,name,mat,lod,.025)
def text(name,body,p,size,rot=(math.pi/2,0,0),mat='chalk'):
 cu=bpy.data.curves.new(name,'FONT');cu.body=body;cu.size=size;cu.extrude=.006;cu.resolution_u=1
 o=bpy.data.objects.new(name,cu);COL.objects.link(o);o.location=p;o.rotation_euler=rot;return finish(o,name,mat,0)
def slab(name,poly,z1,z2,mat,lod=2):
 n=len(poly);vs=[(x,y,z) for z in [z1,z2] for x,y in poly]
 fs=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 return mesh(name,vs,fs,mat,lod,.04)
def rock(name,p,s,mat='rock',lod=1):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=p);o=bpy.context.object
 for v in o.data.vertices:v.co*=random.uniform(.8,1.15)
 o.scale=s;o.rotation_euler=(random.random(),random.random(),random.random()*6);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return finish(o,name,mat,lod)
POLY=[(-5,-12),(5,-12),(12,-5),(12,5),(5,12),(-5,12),(-12,5),(-12,-5)]
ROOMS=[('A_Living',(-20,-12),[0,3]),('B_Laboratory',(0,8),[7,1]),('C_Stores',(20,-12),[0,5])]
def wallpiece(name,a,b,z1,z2,mat='chalk',thick=.65,lod=2,col=False,offset=0):
 a,b=Vector(a),Vector(b);d=b-a;normal=Vector((d.y,-d.x));normal.normalize();mid=(a+b)/2+normal*offset
 return box(name,(mid.x,mid.y,(z1+z2)/2),(d.length,thick,z2-z1),mat,.045,lod,math.atan2(d.y,d.x),col)
def doorframe(name,a,b,broken=False):
 a,b=Vector(a),Vector(b);u=(b-a).normalized();mid=(a+b)/2;normal=Vector((u.y,-u.x));w=8.8
 for sign in [-1,1]:
  q=mid+u*sign*(w/2+.33)
  wallpiece(name+'_Jamb',q-u*.3,q+u*.3,.65,10,'dark',.95,2,False,.15)
  beam(name+'_SafetyGrab',(q.x+normal.x*.65,q.y+normal.y*.65,2),(q.x+normal.x*.65,q.y+normal.y*.65,7),.13,'yellow')
 wallpiece(name+'_Header',mid-u*5,mid+u*5,9.9,10.7,'dark',1,2,False,.25)
 wallpiece(name+'_StatusLight',mid-u*2.6,mid+u*2.6,10.15,10.34,'cyan',.15,0,False,.85)
 if broken:
  for k in range(7):
   side=-1 if k<4 else 1;q=mid+u*side*(4.7+random.uniform(0,.8))+normal*.4
   rock(name+'_TornInsulation',(q.x,q.y,random.uniform(6,10)),(.45,.5,.8),'chalk',1)
def make_room(name,center,doors):
 cx,cy=center;poly=[(x+cx,y+cy) for x,y in POLY]
 group('ART_'+name+'_Structure')
 slab(name+'_Foundation',poly,-.65,.55,'dark');slab(name+'_Deck',[(cx+x*.965,cy+y*.965) for x,y in POLY],.55,.75,'metal')
 # Tiled pressure floor with seams, central clear movement space.
 for x in range(-9,10,3):
  for y in range(-9,10,3):
   if abs(x)+abs(y)>14:continue
   box(name+'_FloorTile',(cx+x,cy+y,.79),(2.91,2.91,.09),'floor',.02,1)
 for i in range(8):
  a,b=Vector(poly[i]),Vector(poly[(i+1)%8]);d=b-a;u=d.normalized();mid=(a+b)/2
  intervals=[(a,b,.75,10.75)] if i not in doors else [(a,mid-u*4.4,.75,10.75),(mid+u*4.4,b,.75,10.75),(mid-u*4.4,mid+u*4.4,10,10.75)]
  for j,(p,q,z1,z2) in enumerate(intervals):
   if (q-p).length<.1:continue
   wallpiece(name+'_PressureWall_%d_%d'%(i,j),p,q,z1,z2,'dark',.8,2,True)
   wallpiece(name+'_InnerLiner',p+u*.09,q-u*.09,z1+.13,z2-.14,'panel',.12,1,False,-.47)
   # Individual sheet-metal bays, slight gaps expose structural core.
   count=max(1,math.ceil((q-p).length/3.9))
   for k in range(count):
    p1=p+(q-p)*(k/count)+u*.045;q1=p+(q-p)*((k+1)/count)-u*.045
    missing=(name=='A_Living' and i==6 and k==0) or (name=='B_Laboratory' and i==4 and k==1) or (name=='C_Stores' and i==2 and k==0)
    if not missing:wallpiece(name+'_Armor_%d_%d_%d'%(i,j,k),p1,q1,z1+.04,z2-.04,'chalk',.22,2,False,.52)
    else:
     for zz in [2.2,4.8,8.0]:wallpiece(name+'_ExposedWallRib',p1,q1,zz,zz+.18,'metal',.36,1,False,.42)
     pp=(p1+q1)/2
     wallpiece(name+'_ExposedConduit',pp-u*.08,pp+u*.08,1.2,9.9,'yellow',.19,1,False,.57)
    if z1<6.7<z2:wallpiece(name+'_MissionStripe',p1,q1,5.95,6.7,'orange',.024,1,False,.645)
    if z2-z1>4:
     wallpiece(name+'_BaseDustBand',p1,q1,z1+.05,z1+.7,'dust',.026,0,False,.655)
     for wear in range(2):
      wp=p1+(q1-p1)*random.uniform(.1,.8);zz=random.uniform(1.9,8.9)
      wallpiece(name+'_PaintWear',wp,wp+u*random.uniform(.12,.40),zz,zz+.04,'metal',.03,0,False,.66)
    if z2-z1>3:
     for zz in [z1+.35,z2-.35]:
      wallpiece(name+'_PanelFastener',p1+u*.17,p1+u*.30,zz,zz+.12,'dark',.04,0,False,.68)
  wallpiece(name+'_LowerRail',a,b,.80,1.15,'metal',1.1,2)
  # Remove threshold rail at door openings so it cannot mask access.
  if i in doors:
   o=ART.pop();bpy.data.objects.remove(o,do_unlink=True);doorframe(name+'_Door_%d'%i,a,b,name=='C_Stores' and i==0)
  wallpiece(name+'_RoofRing',a,b,10.6,11.15,'metal',1.05,2)
  if i not in doors:
   wallpiece(name+'_InteriorBelt',a,b,6.5,6.7,'yellow',.05,0,False,-.48)
  for p in [a]:
   box(name+'_VerticalSpine',(p.x,p.y,5.65),(.48,.48,10.1),'metal',.08,1)
 group('ART_'+name+'_Roof_Removable')
 inner=[(cx+x*.78,cy+y*.78) for x,y in POLY]
 for i in range(8):
  if name=='C_Stores' and i in [0,1]:continue
  a,b=poly[i],poly[(i+1)%8];c,d=inner[(i+1)%8],inner[i]
  vs=[(*a,11),(*b,11),(*c,13.8),(*d,13.8)]
  o=mesh(name+'_ChamferRoof_%d'%i,vs,[(0,1,2,3)],'chalk');sol=o.modifiers.new('Pressure roof thickness','SOLIDIFY');sol.thickness=.3
  beam(name+'_ShoulderRib',(*a,11.1),(*d,13.93),.17,'metal',1)
 # Four quadrant roof plates allow individually removable sections.
 for i in range(8):
  if name=='C_Stores' and i in [0,1]:continue
  a,b=inner[i],inner[(i+1)%8]
  slab(name+'_RoofPanel_%d'%i,[(cx,cy),a,b],13.8,14.05,'panel' if i%3==0 else 'chalk')
  beam(name+'_RoofPlateSeam',(cx,cy,14.09),(*a,14.09),.045,'metal',0)
 for hx,hy in [(-4,2),(4,-1)]:
  if name=='C_Stores' and hx>0:continue
  cyl(name+'_VentFlange',(cx+hx,cy+hy,14.2),1.7,.25,'dark',16)
  cyl(name+'_VentHousing',(cx+hx,cy+hy,14.4),1.4,.3,'metal',12)
  for x in [-.9,-.45,0,.45,.9]:box(name+'_VentLouvre',(cx+hx+x,cy+hy,14.6),(.15,1.9,.12),'dark',.02,0)
 for x in [-6,6]:
  beam(name+'_RoofHandrail',(cx+x,cy+4,14.3),(cx+x,cy+8,14.3),.11,'yellow',1)
  for y in [4,8]:beam(name+'_RailFoot',(cx+x,cy+y,14.05),(cx+x,cy+y,14.3),.1,'metal',1)
 group('ART_'+name+'_Furnishings')
 # Furnishings hug walls; routes remain clear through the center.
 for j in range(0 if name=='C_Stores' else 3):
  x=cx-6+j*3.4;y=cy+8
  box(name+'_Cabinet',(x,y,2.3),(3.2,2.2,3),'chalk',.12,1,col=True)
  box(name+'_Counter',(x,y,3.9),(3.35,2.4,.22),'dark',.04,1)
  box(name+'_DrawerFace',(x,y-1.14,2.5),(2.8,.1,2.3),'panel',.05,0)
  box(name+'_DrawerPull',(x,y-1.24,2.8),(1,.1,.1),'yellow',.02,0)
  if j!=1:
   sc=box(name+'_Monitor',(x,y,4.9),(2,.25,1.6),'dark',.10,1);sc.rotation_euler.x=math.radians(15)
   box(name+'_Display',(x,y-.18,4.95),(1.6,.04,1.10),'cyan',.025,0)
   for k in range(3):box(name+'_DisplayTelemetry',(x-.35,y-.21,4.7+k*.25),(.75-k*.17,.03,.035),'light',0,0)
 if name=='A_Living':
  for y in [-4,1,5]:
   box(name+'_BunkFrame',(cx-8.1,cy+y,1.65),(3.5,4,1.2),'dark',.08,1,col=True)
   box(name+'_BunkCushion',(cx-8.1,cy+y,2.4),(3.3,3.8,.35),'seat',.13,1)
   box(name+'_BunkPillow',(cx-8.1,cy+y+1.1,2.7),(2.9,1,.3),'chalk',.14,0)
  box(name+'_MessTable',(cx+5,cy,3.25),(4.8,5,.3),'chalk',.12,1,col=True)
  cyl(name+'_TablePedestal',(cx+5,cy,1.9),.45,2.8,'dark')
  for y in [-3.3,3.3]:
   box(name+'_Seat',(cx+5,cy+y,2),(3.4,1.4,.4),'seat',.14,1)
   beam(name+'_SeatStem',(cx+5,cy+y,.85),(cx+5,cy+y,1.8),.4,'dark')
  for x in [4.1,5.2,6.2]:cyl(name+'_DrinkCan',(cx+x,cy+.5,3.65),.2,.48,'orange',8,0)
 elif name=='B_Laboratory':
  box(name+'_ResearchIsland',(cx,cy+1,2),(6,3,2.4),'chalk',.13,1,col=True)
  box(name+'_ResearchTop',(cx,cy+1,3.35),(6.2,3.2,.28),'dark',.05,1)
  for x in [-2,0,2]:
   cyl(name+'_SpecimenBase',(cx+x,cy+1,3.65),.55,.25,'metal',12,0)
   cyl(name+'_SpecimenCanister',(cx+x,cy+1,4.2),.35,.85,'cyan',10,0)
  for y in [-3,2,6]:
   box(name+'_ServerRack',(cx+8,cy+y,3.5),(2.3,3.5,5.4),'dark',.08,1,col=True)
   for z in [1.5,2.5,3.5,4.5,5.5]:
    box(name+'_RackBlade',(cx+6.8,cy+y,z),(.16,3,.65),'metal',.04,0)
    box(name+'_RackStatus',(cx+6.69,cy+y-1,z),(.03,.28,.18),'cyan',.01,0)
 else:
  for y in [-3,3,6]:
   sx=cx+(7 if y==6 else 9)
   for z in [1.1,3.5,5.9]:
    box(name+'_StorageShelf',(sx,cy+y,z),(3.3,4.5,.2),'metal',.04,1)
    for j in [-1,1]:box(name+'_SupplyCase',(sx,cy+y+j,z+.85),(2.6,1.7,1.45),'orange' if z==3.5 else 'chalk',.13,1)
   for yy in [-2,2]:beam(name+'_ShelfLeg',(sx-1.5,cy+y+yy,.8),(sx-1.5,cy+y+yy,7),.2,'dark')
  box(name+'_FallenLocker',(cx-8,cy-3,1.65),(3.8,5,1.8),'panel',.15,1,angle=.2,col=True)
 group('ART_'+name+'_Signs')
 box(name+'_IdentificationPlate',(cx,cy-12.12,11.55),(9,.28,.92),'metal',.07,1)
 text(name+'_Label','HAB / '+name[0]+'  07',(cx-4.1,cy-12.29,11.42),.55)
 if name!='A_Living':text(name+'_SmallLabel',{'B':'RESEARCH','C':'SUPPLY / 03'}[name[0]],(cx+.2,cy-12.29,11.44),.25)
 for x in [-4.4,4.4]:box(name+'_CornerIndicator',(cx+x,cy-12.29,11.6),(.18,.1,.24),'light',.025,0)
for room in ROOMS:make_room(*room)
group('ART_C_Stores_TornShell')
# Jagged folded sheet edges around the missing roof, outside the usable aperture.
for side in [-1,1]:
 x=20+side*5.2
 vs=[(x,-24,10.8),(x+side*1.8,-23.1,12),(x+side*2.6,-21.9,13.4),(x+side*1.7,-23.8,13.1),(x+side*.4,-25,12.1),(x+side*.7,-24.7,11.4)]
 ob=mesh('Impact_TornRoofLip',vs,[(0,1,2,3,4,5)],'chalk',1);so=ob.modifiers.new('Torn metal thickness','SOLIDIFY');so.thickness=.13
 beam('Exposed_BentRoofRib',(x,-23.8,10.9),(x+side*2.4,-22.5,13.3),.22,'dark',1)
beam('Snapped_RoofSupport',(25,-22,11),(27,-24,12.8),.24,'metal',1)
# Diagonal, genuinely open connecting pressure passages.
group('ART_ConnectedPassages')
# Room facing chamfers meet along their projected doorway plane. A 6-stud long
# coupling straddles the shared chamfer and is open at both ends.
for name,c,angle in [('AB',(-10,-2),math.pi/4),('BC',(10,-2),-math.pi/4)]:
 u=Vector((math.cos(angle),math.sin(angle)));v=Vector((-u.y,u.x));c=Vector(c)
 for sign in [-1,1]:
  mid=c+v*sign*4.75
  o=box(name+'_ConnectorSide',(mid.x,mid.y,5.3),(5.7,.65,9.4),'metal',.08,2,angle,True)
 box(name+'_ConnectorFloor',(c.x,c.y,.72),(5.7,9.4,.28),'dark',.06,2,angle)
 box(name+'_ConnectorRoof',(c.x,c.y,10.2),(5.7,10.1,.55),'chalk',.08,2,angle)
 for t in [-2.5,-1.7,-.9,0,.9,1.7,2.5]:
  pc=c+u*t
  for sign in [-1,1]:
   pt=pc+v*sign*5.05;beam(name+'_BellowsRib',(pt.x,pt.y,1),(pt.x,pt.y,10.1),.13,'dark',1)
  beam(name+'_RoofBellow',(pc.x-v.x*5.05,pc.y-v.y*5.05,10.6),(pc.x+v.x*5.05,pc.y+v.y*5.05,10.6),.13,'dark',1)
# Accessible shallow ramps; art is segmented but collision is a continuous slope.
group('ART_EntrancesAndCourtyard')
for cx in [-20,20]:
 poly=[(cx-4.8,-32),(cx+4.8,-32),(cx+4.8,-24),(cx-4.8,-24)]
 mesh('Entry_Ramp',[(x,y,z) for (x,y),z in zip(poly,[0,0,.75,.75])],[(0,1,2,3)],'metal',2)
 for y in range(-31,-24):box('Ramp_Traction',(cx,y,(y+32)*.75/8+.025),(8.5,.10,.08),'dark',.015,0)
 for sign in [-1,1]:
  x=cx+sign*5
  for y in [-31,-27,-24]:beam('Entry_RailStanchion',(x,y,(y+32)*.75/8),(x,y,2.9+(y+32)*.75/8),.16,'yellow',1)
  beam('Entry_Rail',(x,-31,3),(x,-24,3.7),.14,'yellow',1)
 for sign in [-1,1]:box('Threshold_Corner',(cx+sign*4.6,-24.3,.83),(.5,.6,.2),'yellow',.02,1)
for y in [-18,-12,-6]:
 box('Courtyard_ServicePlate',(0,y,.08),(8,4.5,.16),'metal',.06,1)
 for x in [-3,-1.5,0,1.5,3]:box('Courtyard_Drain',(x,y,.18),(.15,3.7,.05),'dark',.01,0)
def crate(p,scale=1):
 x,y,z=p;box('Salvage_Case',(x,y,z+1*scale),(2.8*scale,2.1*scale,2*scale),'chalk',.12,1)
 for a in [-1,1]:box('Case_Strapping',(x+a*.85*scale,y,z+1*scale),(.16*scale,2.15*scale,2.05*scale),'metal',.03,0)
 box('Case_ID',(x,y-1.08*scale,z+1*scale),(.8*scale,.05,.5*scale),'orange',.02,0)
for p in [(-8,-18,0),(8,-10,0),(-12,-27,0),(-8,-17,2),(7,-9,2)]:crate(p,.85)
# Damaged mast behind rear lab; panel wings are lattice-built, with missing cells.
group('ART_DamagedSolarMast')
base=Vector((0,25,0));top=Vector((-4,27,29))
for dx,dy in [(-2,-2),(2,-2),(2,2),(-2,2)]:
 beam('Mast_Longeron',base+Vector((dx,dy,0)),top+Vector((dx*.3,dy*.3,0)),.26,'yellow',2)
for z in range(2,28,4):
 center=base.lerp(top,z/29);r=2*(1-z/40)
 for j in [-1,1]:
  beam('Mast_Crossbrace',center+Vector((-r,j*r,0)),center+Vector((r,j*r,3.3)),.12,'metal',1)
  beam('Mast_Crossbar',center+Vector((-r,j*r,0)),center+Vector((r,j*r,0)),.15,'yellow',1)
cyl('Mast_AntennaHead',top,.7,1.4,'metal',12,1)
beam('Solar_Axle',(-19,26,20),(14,26,20),.35,'metal',2)
def solar(name,center,rot,cols,missing):
 c=Vector(center);u=Vector((1,0,0));v=Vector((0,math.cos(rot),math.sin(rot)));n=u.cross(v)
 w=cols*2.2;h=8.6
 def P(x,y,z=0):return c+u*x+v*y+n*z
 for s in [-1,1]:
  beam(name+'_Frame',P(-w/2,s*h/2),P(w/2,s*h/2),.18,'metal',2)
  beam(name+'_Frame',P(s*w/2,-h/2),P(s*w/2,h/2),.18,'metal',2)
 for i in range(cols):
  for j in range(4):
   if (i,j) in missing:continue
   x=-w/2+1.1+i*2.2;y=-h/2+1.075+j*2.15
   o=mesh(name+'_PhotovoltaicCell',[P(x-1.02,y-.98),P(x+1.02,y-.98),P(x+1.02,y+.98),P(x-1.02,y+.98)],[(0,1,2,3)],'blue',2)
   sol=o.modifiers.new('Cell backplate','SOLIDIFY');sol.thickness=.10
   for k in [-.5,0,.5]:beam(name+'_ConductiveTrace',P(x+k,y-.96,.06),P(x+k,y+.96,.06),.025,'chalk',0)
   beam(name+'_Busbar',P(x-1,y,.06),P(x+1,y,.06),.03,'chalk',0)
solar('LeftWing',(-12,26,20),.95,7,{(5,1),(6,2),(5,2)})
solar('RightWing',(9,27,14),.75,5,{(0,3),(1,3),(4,0)})
beam('Bent_SolarSpar',(-3,26,20),(6,27,14),.33,'metal',2)
for x in [-7,-3,1]:beam('Broken_Cable',(-4,26,22),(x,24,12),.08,'dark',1)
# Low localized dust skirts and rubble conceal foundation edges, never a terrain slab.
group('ART_LocalBurialAndRubble')
for name,(cx,cy),doors in ROOMS:
 for i in range(8):
  if i in doors:continue
  a=Vector(POLY[i])+Vector((cx,cy));b=Vector(POLY[(i+1)%8])+Vector((cx,cy));u=b-a;n=Vector((u.y,-u.x)).normalized()
  count=max(1,int(u.length/4))
  for k in range(count):
   p=a+u*((k+.4)/count)+n*random.uniform(.6,1.4)
   rock('Burial_Rubble',(p.x,p.y,.35),(random.uniform(.8,1.8),random.uniform(.7,1.5),random.uniform(.4,1.1)),'dust',1)
  # Closed, shallow irregular skirt strip.
  if i%3!=1:
   # Variable bank height and toe extent, triangulated closed skirt sinking below ground.
   vs=[];steps=6
   for row in range(3):
    for j in range(steps):
     t=j/(steps-1);p=a+u*t+n*(.15 if row==0 else random.uniform(1.6,2.7) if row==1 else random.uniform(3.2,5.3))
     z=(random.uniform(.8,2.9) if row==0 else random.uniform(.1,.65) if row==1 else -.74)
     if j in [0,steps-1]:z=min(z,.45)
     vs.append((p.x,p.y,z))
   fs=[]
   for row in range(2):
    for j in range(steps-1):
     k=row*steps+j;fs.extend([(k,k+1,k+steps),(k+1,k+steps+1,k+steps)])
   boundary=list(range(steps))+[steps*2-1,steps*3-1]+list(range(steps*3-2,steps*2-1,-1))+[steps]
   bottom=[]
   for k in boundary:bottom.append(len(vs));vs.append((vs[k][0],vs[k][1],-.9))
   fs.append(tuple(reversed(bottom)))
   for j in range(len(boundary)):fs.append((boundary[j],boundary[(j+1)%len(boundary)],bottom[(j+1)%len(bottom)],bottom[j]))
   mesh('Localized_DustBank',vs,fs,'dust',1)
for k in range(45):
 x=random.uniform(-37,37);y=random.uniform(-34,32)
 if abs(x)<31 and -30<y<22:continue
 rock('Scatter_Basalt',(x,y,.15),(random.uniform(.25,1.1),random.uniform(.3,1),random.uniform(.3,1.0)),'rock',0)
# Render-only ground and lighting.
group('PRESENTATION')
ground=box('Presentation_Ground',(0,0,-.72),(240,240,.15),'dust',0)
gm=bpy.data.materials.new('Presentation_LunarGround');gm.use_nodes=True;bs=gm.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.98
basepath=OUT.parents[2]/'materials/lunar-terrain/bold-v3/rough-pass'
tc=gm.node_tree.nodes.new('ShaderNodeTexCoord');mp=gm.node_tree.nodes.new('ShaderNodeVectorMath');mp.operation='SCALE';mp.inputs[3].default_value=.12;gm.node_tree.links.new(tc.outputs['Object'],mp.inputs[0])
for suffix,socket in [('color','Base Color'),('roughness','Roughness')]:
 path=basepath/('bedrock_'+suffix+'.png')
 if path.exists():
  tx=gm.node_tree.nodes.new('ShaderNodeTexImage');tx.image=bpy.data.images.load(str(path));tx.image.pack()
  if suffix!='color':tx.image.colorspace_settings.name='Non-Color'
  gm.node_tree.links.new(mp.outputs[0],tx.inputs[0]);gm.node_tree.links.new(tx.outputs['Color'],bs.inputs[socket])
ground.data.materials.clear();ground.data.materials.append(gm)
def area(name,p,power,color,size,target):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('Sky_fill',(-20,-35,60),17000,(.66,.78,1),50,(0,0,0));area('Warm_rim',(20,35,45),21000,(1,.77,.48),35,(0,0,5))
for name,(cx,cy),doors in ROOMS:area(name+'_InteriorLight',(cx,cy,9),950,(1,.82,.55),9,(cx,cy,.8))
d=bpy.data.lights.new('Sun','SUN');d.energy=2.8;d.angle=.11;o=bpy.data.objects.new('Sun',d);COL.objects.link(o);o.rotation_euler=(.5,-.55,-.5)
def cam(name,p,target,scale):
 d=bpy.data.cameras.new(name);d.type='ORTHO';d.ortho_scale=scale;d.clip_end=500;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
hero=cam('Hero',(-83,-112,79),(0,0,7),100);reverse=cam('Reverse',(87,94,70),(0,0,8),104);cut=cam('Cutaway',(2,-48,111),(0,0,1),90);detail=cam('Interior',(-18,-35,14),(-20,-7,3.5),30)
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=20;scene.cycles.use_denoising=True;scene.cycles.max_bounces=4
scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.resolution_x=1440;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.10,.13,.17,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.4
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.unit_settings.system='NONE';scene.camera=hero
scene['Unit contract']='1 Blender unit = 1 intended Roblox stud; Z up; origin ground center'
scene['Roof instructions']='ART_*_Roof_Removable collections can be hidden or detached; solar damage is intentional'
def selection(objects):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.hide_set(False);o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0] if objects else None
def realize(objects):
 for o in list(objects):
  if o.type!='MESH':selection([o]);bpy.ops.object.convert(target='MESH')
 bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
 for o in list(objects):
  if o.modifiers:
   data=bpy.data.meshes.new_from_object(o.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
   o.modifiers.clear();o.data=data
  # Converted font/curves need the same material swatch atlas UV.
  if not o.data.uv_layers:
   uv=o.data.uv_layers.new(name='PaletteUV');name=o.data.materials[0].name.replace('FU_','');idx=list(COLORS).index(name)
   for dat in uv.data:dat.uv=((idx+.5)/16,.5)
  # Consistent outward normals on solid geometry; sheet normals preserved.
  if len(o.data.polygons)>4:
   bm=bmesh.new();bm.from_mesh(o.data)
   bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001)
   bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.000001)
   bmesh.ops.triangulate(bm,faces=list(bm.faces))
   bad=[f for f in bm.faces if f.calc_area()<1e-10]
   if bad:bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY')
   bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
realize(ART)
def export(objects,name,fbx=False):
 selection(objects)
 if fbx:bpy.ops.export_scene.fbx(filepath=str(OUT/(name+'.fbx')),use_selection=True,object_types={'MESH'},apply_unit_scale=False,global_scale=1,axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,use_mesh_modifiers=True,add_leaf_bones=False)
 else:bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')),use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT')
def tri_count(objects):return sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in objects if o.type=='MESH')
export(ART,'buried-research-habitat-near');export(ART,'buried-research-habitat-near',True)
stats={'near':{'objects':len(ART),'triangles':tri_count(ART)}}
for level,ratio in [(1,.65),(2,.28)]:
 group('LOD'+str(level)+'_Hidden');copies=[]
 for o in ART:
  if o.get('lod',2)<level:continue
  if level==2 and any(x in o.name for x in ['FloorTile','Rubble','Localized_Dust','Scatter','Bunk','Seat','Cabinet','Monitor','SupplyCase','Table','Rack','Research','Fallen','Vent','Handrail','RailFoot']):continue
  ob=o.copy();ob.data=o.data.copy();COL.objects.link(ob);ob.name='LOD%d_'%level+o.name;copies.append(ob)
  if len(ob.data.polygons)>15:
   dec=ob.modifiers.new('LOD silhouette reduction','DECIMATE');dec.ratio=ratio
 realize(copies);export(copies,'buried-research-habitat-lod'+str(level));stats['lod'+str(level)]={'objects':len(copies),'triangles':tri_count(copies)}
 for ob in copies:ob.hide_render=True;ob.hide_set(True)
# Export separate open-route collision walls and furnishing primitives, no spanning hull.
group('COLLISION_Hidden');colliders=[]
for data in COLL:
 o=box('COL_'+data['name'],data['center'],data['size'],'dark',0,2,data['rotation_z']);colliders.append(o)
# Floor proxies and ramp surfaces are separate from blocking walls.
for name,(cx,cy),doors in ROOMS:
 ob=slab('COL_'+name+'_Floor',[(cx+x,cy+y) for x,y in POLY],-.4,.8,'dark');colliders.append(ob)
for cx in [-20,20]:
 ob=mesh('COL_EntryRamp',[(cx-4.8,-32,0),(cx+4.8,-32,0),(cx+4.8,-24,.8),(cx-4.8,-24,.8)],[(0,1,2,3)],'dark');colliders.append(ob)
for name,c,angle in [('AB',(-10,-2),math.pi/4),('BC',(10,-2),-math.pi/4)]:
 ob=box('COL_'+name+'_PassageFloor',(c[0],c[1],.69),(5.7,9.4,.22),'dark',0,2,angle);colliders.append(ob)
realize(colliders);export(colliders,'buried-research-habitat-collision')
for ob in colliders:ob.hide_render=True;ob.hide_set(True)
(OUT/'colliders.json').write_text(json.dumps({'units':'stud','up_axis':'Z','boxes':COLL,'floor_meshes':'See collision GLB; floors and ramps are separate walkable surfaces.'},indent=2))
# Clearance audit: 3-stud-wide, 6-stud-tall character along route samples.
routes={'A_to_B':[(-20,-32),(-20,-24),(-20,-12),(-18.5,-8),(-13,-6.5),(-10,-2),(-5,3),(0,4)],'C_to_B':[(20,-32),(20,-24),(20,-12),(18.5,-8),(13,-6.5),(10,-2),(4.5,2.5),(0,4)]}
failures=[];sample_count=0
for name,points in routes.items():
 for a,b in zip(points,points[1:]):
  a,b=Vector(a),Vector(b)
  for k in range(21):
   pt=a.lerp(b,k/20);sample_count+=1
   for d in COLL:
    x,y,z=d['center'];sx,sy,sz=d['size']
    if z+sz/2<=.85 or z-sz/2>=6.8:continue
    dx,dy=pt.x-x,pt.y-y;ang=d['rotation_z'];lx=math.cos(ang)*dx+math.sin(ang)*dy;ly=-math.sin(ang)*dx+math.cos(ang)*dy
    dist=math.hypot(max(abs(lx)-sx/2,0),max(abs(ly)-sy/2,0))
    if dist<1.5:failures.append({'route':name,'point':list(pt),'collider':d['name']})
manifest={'units':'1 Blender unit = 1 intended Roblox stud','up_axis':'Z','origin':[0,0,0],'footprint_polygon':[[-39,-34],[39,-34],[39,35],[-39,35]],'entrances':[{'name':'Crew approach','position':[-20,-24,.8],'width':8.8,'height':9.2},{'name':'Breached store approach','position':[20,-24,.8],'width':8.8,'height':9.2}],'connected_routes':routes,'roof_collections':[c.name for c in bpy.data.collections if 'Roof_Removable' in c.name]}
(OUT/'markers-footprint.json').write_text(json.dumps(manifest,indent=2));stats['route_audit']={'agent_width':3,'agent_height':6,'samples':sample_count,'collisions':failures}
(OUT/'mesh-report.json').write_text(json.dumps(stats,indent=2))
selection([]);scene.camera=hero;bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Buried_Research_Habitat.blend'))
print('BUILD_SAVED',json.dumps(stats),flush=True)
if '--skip-renders' not in sys.argv:
 for name,camera,hide in [('hero',hero,False),('reverse',reverse,False),('cutaway',cut,True),('interior',detail,True)]:
  for o in ROOFS:o.hide_render=hide
  scene.camera=camera;scene.render.filepath=str(OUT/('preview-'+name+'.png'));bpy.ops.render.render(write_still=True);print('RENDER_READY',name,flush=True)
 for o in ROOFS:o.hide_render=False
 scene.camera=hero
print('BUILD_COMPLETE',flush=True)
exec(compile((OUT/'batch_exports.py').read_text(),str(OUT/'batch_exports.py'),'exec'))
if '--validate' in sys.argv:exec(compile((OUT/'validate.py').read_text(),str(OUT/'validate.py'),'exec'))

