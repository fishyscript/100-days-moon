"""Five regional salvage outcrops x three excavation states. Blender 4.4."""
import bpy,bmesh,math,random,json,sys
from pathlib import Path
from mathutils import Vector,Quaternion
OUT=Path(__file__).resolve().parent;MAPS=OUT.parents[2]/'materials/lunar-terrain/bold-v3/rough-pass'
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections):bpy.data.collections.remove(c)
M={}
for rock in ['regolith','bedrock','basalt']:
 m=bpy.data.materials.new('Lunar_'+rock);m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Metallic'].default_value=0
 for suffix,socket in [('color','Base Color'),('roughness','Roughness'),('normal','Normal')]:
  tx=m.node_tree.nodes.new('ShaderNodeTexImage');tx.image=bpy.data.images.load(str(MAPS/(rock+'_'+suffix+'.png')));tx.image.pack()
  if suffix!='color':tx.image.colorspace_settings.name='Non-Color'
  if suffix=='normal':
   nm=m.node_tree.nodes.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.55;m.node_tree.links.new(tx.outputs['Color'],nm.inputs['Color']);m.node_tree.links.new(nm.outputs['Normal'],bs.inputs[socket])
  else:m.node_tree.links.new(tx.outputs['Color'],bs.inputs[socket])
 M[rock]=m
COLORS={'ivory':(.59,.57,.48),'orange':(.64,.22,.065),'steel':(.20,.23,.24),'dark':(.055,.075,.083),'fabric':(.28,.32,.25),'yellow':(.70,.45,.12),'blue':(.055,.13,.20)}
pal=bpy.data.images.new('ExpeditionSalvagePalette',width=128,height=8);pal.pixels=[v for y in range(8) for x in range(128) for v in (*list(COLORS.values())[min(x//16,6)],1)];pal.filepath_raw=str(OUT/'salvage-palette.png');pal.file_format='PNG';pal.save();pal.pack()
for name,col in COLORS.items():
 m=bpy.data.materials.new('Salvage_'+name);m.use_nodes=True;m.diffuse_color=(*col,1);bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.8;bs.inputs['Metallic'].default_value=.5 if name in ['steel','dark'] else .05
 tx=m.node_tree.nodes.new('ShaderNodeTexImage');tx.image=pal;tx.interpolation='Closest';m.node_tree.links.new(tx.outputs['Color'],bs.inputs['Base Color']);M[name]=m
def collection(name):
 c=bpy.data.collections.new(name);bpy.context.scene.collection.children.link(c);return c
COL=collection('AuthoredOutcrops');ROOT=None;GROUPS={};CONTACTS={}
def mesh(name,verts,faces,mat,parent=True,bevel=0):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);COL.objects.link(o);o.data.materials.append(M[mat])
 if parent and ROOT:o.parent=ROOT
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
 uv=me.uv_layers.new(name='WorldProjected12Studs' if mat in ['regolith','bedrock','basalt'] else 'PaletteUV')
 for p in me.polygons:
  axis=max(range(3),key=lambda i:abs(p.normal[i]))
  for li in p.loop_indices:
   v=me.vertices[me.loops[li].vertex_index].co
   if mat in ['regolith','bedrock','basalt']:
    a,b=(v.y,v.z) if axis==0 else (v.x,v.z) if axis==1 else (v.x,v.y);uv.data[li].uv=(.5+a/12,.5+b/12)
   else:uv.data[li].uv=((list(COLORS).index(mat)+.5)/8,.5)
 if bevel:
  mod=o.modifiers.new('Worn edge','BEVEL');mod.width=bevel;mod.segments=1
 return o
def box(name,p,s,mat,angle=0,bevel=.04):
 vs=[(p[0]+x*s[0]/2,p[1]+y*s[1]/2,p[2]+z*s[2]/2) for x,y,z in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 if angle:
  vs=[(p[0]+math.cos(angle)*(x-p[0])-math.sin(angle)*(y-p[1]),p[1]+math.sin(angle)*(x-p[0])+math.cos(angle)*(y-p[1]),z) for x,y,z in vs]
 return mesh(name,vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat,bevel=min(bevel,min(s)*.2))
def beam(name,a,b,w,mat):
 a,b=Vector(a),Vector(b);axis=(b-a).normalized();u=axis.cross(Vector((0,0,1)))
 if u.length<.01:u=Vector((1,0,0))
 u.normalize();v=axis.cross(u)
 vs=[tuple(p+u*x*w/2+v*y*w/2) for p in [a,b] for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]]
 return mesh(name,vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat,bevel=w*.15)
def tube(name,a,b,r,mat,n=16):
 a,b=Vector(a),Vector(b);axis=(b-a).normalized();u=axis.cross(Vector((0,0,1)))
 if u.length<.01:u=Vector((1,0,0))
 u.normalize();v=axis.cross(u);vs=[]
 for p in [a,b]:
  for k in range(n):vs.append(tuple(p+r*(u*math.cos(k*math.tau/n)+v*math.sin(k*math.tau/n))))
 return mesh(name,vs,[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],mat)
BIOMES=[('Landing_Basin',6.4,4.5,1.85,'regolith',.3),('Ejecta_Fields',6.0,4.8,2.1,'regolith',1.4),('Fracture_Belt',7.0,4.2,1.75,'bedrock',2.2),('Shattered_Highlands',6.2,5.0,2.2,'basalt',3.3),('Deep_Frontier',6.8,4.6,2.0,'bedrock',4.2)]
STAGES=['Intact','Exposed','Spent'];N=48
def mound(biome,stage):
 name,rx,ry,h,mat,phase=biome;idx=STAGES.index(stage);verts=[];rings=[1,1,.84,.63,.40,.18]
 contact=[]
 for k,rad in enumerate(rings):
  for j in range(N):
   a=j*math.tau/N;wav=1+.06*math.sin(3*a+phase)+.045*math.sin(7*a-phase)+.025*math.cos(11*a)
   x=rx*rad*wav*math.cos(a);y=ry*rad*wav*math.sin(a)
   if k==0:z=-1.0
   elif k==1:z=-.17
   else:
    crown=(1-rad**1.6)**1.4;z=h*crown*[1,.46,.30][idx]
    z+=.065*math.sin(a*5+phase+k)*math.sin(rad*math.pi)
    if idx==2:z-=.20*math.exp(-((x-.4)**2+(y+.2)**2)/4)
   verts.append((x,y,z))
   if k==1:contact.append([x,y,z])
 centerz=h*[.98,.43,.20][idx];verts.append((.18*math.sin(phase),.25*math.cos(phase),centerz));center=len(verts)-1
 faces=[tuple(reversed(range(N)))]
 for k in range(len(rings)-1):
  for j in range(N):
   a=k*N+j;b=k*N+(j+1)%N;c=(k+1)*N+(j+1)%N;d=(k+1)*N+j
   faces.extend([(a,b,d),(b,c,d)])
 for j in range(N):faces.append(((len(rings)-1)*N+j,(len(rings)-1)*N+(j+1)%N,center))
 o=mesh(name+'_'+stage+'_RegolithHost',verts,faces,mat);CONTACTS[name+'_'+stage]=contact
 return o
def salvage(biome,stage):
 name,rx,ry,h,mat,phase=biome;spent=stage=='Spent';pfx=name+'_'+stage+'_'
 # Every retained scrap uses identical local coordinates in all states.
 if name=='Landing_Basin':
  if not spent:
   box(pfx+'RationPouch',(-.15,-.5,.85),(2.5,1.8,.55),'fabric',-.19,.12)
   box(pfx+'FoldedPouchFlap',(-.15,-.65,1.16),(2.1,.45,.10),'ivory',-.19)
   box(pfx+'MissionPatch',(-.2,-.62,1.23),(.65,.4,.04),'orange',-.19)
  for y in [-1.1,.15]:beam(pfx+'CargoStrap',(-1.6,y,.28),(1.65,y,1.55),.12,'yellow')
  beam(pfx+'BrokenTie',(1.65,.15,1.55),(1.8,.6,1.84),.1,'dark')
 elif name=='Ejecta_Fields':
  # Bent hull plate is a clue, not a chest-shaped reward.
  vs=[(-1.9,-1.2,.3),(1.6,-1.2,.5),(1.9,.2,1.4),(.4,1.1,1.63),(-1.6,.7,.62)]
  if not spent:
   ob=mesh(pfx+'BentHabitatPanel',vs,[(0,1,2,3,4)],'ivory');s=ob.modifiers.new('Sheet thickness','SOLIDIFY');s.thickness=.09
   beam(pfx+'OrangeStripe',(-1.5,-.6,.52),(1.7,-.6,.88),.13,'orange')
  beam(pfx+'ExposedPanelRib',(-2,-.8,.20),(1.7,.65,1.9),.18,'steel')
  beam(pfx+'SnappedRib',(1.7,.65,1.9),(2.2,.45,1.62),.15,'dark')
 elif name=='Fracture_Belt':
  if not spent:
   tube(pfx+'OxygenPipe',(-1.8,-.35,.48),(1.2,.05,1.12),.45,'ivory')
   for i in range(8):
    t=i/8;p=Vector((-1.8,-.35,.48)).lerp(Vector((1.2,.05,1.12)),t)
    tube(pfx+'PipeClamp',p,p+Vector((.08,.011,.017)),.48,'steel')
  beam(pfx+'PipeBracket',(1.2,-.65,.25),(1.6,-.65,1.8),.17,'orange')
  beam(pfx+'BrokenBracket',(1.6,-.65,1.8),(2,-.3,1.95),.17,'steel')
  box(pfx+'BracketFoot',(1.4,-.65,.3),(1,.55,.17),'dark',.15)
 elif name=='Shattered_Highlands':
  if not spent:
   box(pfx+'CrushedCommsModule',(-.3,-.4,.85),(2.6,1.9,.65),'ivory',.2,.12)
   box(pfx+'RecessedHeatSink',(-.35,-.45,1.21),(1.7,1.2,.10),'dark',.2)
   for x in [-.9,-.55,-.2,.15,.5]:beam(pfx+'CoolingFin',(x,-.9,1.26),(x,.1,1.26),.10,'steel')
  beam(pfx+'AntennaStub',(1,.3,.32),(1.6,.3,2.12),.12,'yellow')
  beam(pfx+'BentAntenna',(1.6,.3,2.12),(2.25,.1,2.25),.09,'steel')
  box(pfx+'DetachedMount',(-1.8,-.4,.22),(.65,1.1,.17),'dark',-.4)
 else:
  if not spent:
   tube(pfx+'SurveyCore',(-1.5,-.3,.65),(1.15,-.3,.65),.63,'blue')
   tube(pfx+'CoreEndCap',(1.10,-.3,.65),(1.28,-.3,.65),.7,'steel')
   beam(pfx+'WarningBand',(-.8,-.91,.65),(-.8,-.30,1.29),.13,'orange')
  beam(pfx+'TornShieldStrap',(-1.8,.4,.20),(.8,.5,1.85),.16,'ivory')
  beam(pfx+'StrapBend',(.8,.5,1.85),(1.5,.1,1.55),.15,'orange')
 # Few material chips on the outside make excavation marks irregular.
 rng=random.Random(901+BIOMES.index(biome))
 for j in range(5):
  a=j*math.tau/5+phase;r=.78
  x=rx*r*math.cos(a);y=ry*r*math.sin(a)
  vs=[(x-.35,y-.15,.04),(x+.35,y-.18,.02),(x+.13,y+.35,.07),(x,y,.28), (x,y,-.10)]
  mesh(pfx+'ScatterShard',vs,[(0,1,3),(1,2,3),(2,0,3),(1,0,4),(2,1,4),(0,2,4)],'basalt' if name!='Landing_Basin' else 'regolith')
for bi,biome in enumerate(BIOMES):
 for si,stage in enumerate(STAGES):
  name=biome[0]+'_'+stage;ROOT=bpy.data.objects.new(name,None);COL.objects.link(ROOT);ROOT.location=((bi-2)*17,(1-si)*15,0);ROOT['ground_anchor']=[0,0,0];ROOT['biome']=biome[0];ROOT['stage']=stage
  mound(biome,stage);salvage(biome,stage);GROUPS[name]=ROOT
def realize(objects):
 bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
 for o in objects:
  if o.type!='MESH':continue
  if o.modifiers:o.data=bpy.data.meshes.new_from_object(o.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps);o.modifiers.clear()
  bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6);bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=1e-6);bmesh.ops.triangulate(bm,faces=list(bm.faces));bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
ART=list(COL.objects);realize(ART)
def select(objs):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objs:o.hide_set(False);o.select_set(True)
 bpy.context.view_layer.objects.active=objs[0] if objs else None
def export(objs,path,fbx=False):
 select(objs)
 if fbx:bpy.ops.export_scene.fbx(filepath=str(OUT/(path+'.fbx')),use_selection=True,object_types={'EMPTY','MESH'},apply_unit_scale=False,global_scale=1,axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,add_leaf_bones=False)
 else:bpy.ops.export_scene.gltf(filepath=str(OUT/(path+'.glb')),use_selection=True,export_format='GLB',export_yup=True,export_apply=True)
export(ART,'buried-expedition-outcrops');export(ART,'buried-expedition-outcrops',True)
manifest={'units':'1 Blender unit = 1 intended Roblox stud','up_axis':'Z','terrain_uv_tile_studs':12,'stages':STAGES,'anchor_policy':'Each standalone root is at the common local ground anchor. Combined/source gallery offsets are presentation only. Shared fit is computed across every stage contact ring.','models':[]}
for name,root in GROUPS.items():
 loc=root.location.copy();root.location=(0,0,0);export([root]+list(root.children),name);root.location=loc
 manifest['models'].append({'name':name,'biome':root['biome'],'stage':root['stage'],'file':name+'.glb','local_anchor':[0,0,0],'gallery_offset':list(loc),'contact_ring':CONTACTS[name],'buried_skirt_depth':1.0,'salvage_continuity':'Retained scraps have identical local coordinates; payload meshes removed in Spent.','triangles':sum(len(o.data.polygons) for o in root.children if o.type=='MESH')})
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2))
# Actual authored contact points are fitted together for all three stages.
def surface(kind,x,y):
 if kind=='flat':return 0
 if kind=='slope':return .20*x+.06*y
 return .11*x+.13*math.sin(.45*x)*math.cos(.52*y)
def fit(biome,kind):
 name=biome[0];e=.01;dx=(surface(kind,e,0)-surface(kind,-e,0))/(2*e);dy=(surface(kind,0,e)-surface(kind,0,-e))/(2*e);q=Vector((0,0,1)).rotation_difference(Vector((-dx,-dy,1)).normalized())
 ring=[q@Vector(p) for stage in STAGES for p in CONTACTS[name+'_'+stage]]
 dz=min(surface(kind,p.x,p.y)-p.z for p in ring)-.015
 return q,dz
fits=[]
for biome in BIOMES:
 for kind in ['flat','slope','uneven']:
  q,dz=fit(biome,kind);st=[]
  for stage in STAGES:
   name=biome[0]+'_'+stage;points=[q@Vector(p)+Vector((0,0,dz)) for p in CONTACTS[name]];gaps=[p.z-surface(kind,p.x,p.y) for p in points]
   host=next(o for o in GROUPS[name].children if 'RegolithHost' in o.name);tops=[q@v.co+Vector((0,0,dz)) for v in host.data.vertices];exposure=max(p.z-surface(kind,p.x,p.y) for p in tops)
   st.append({'stage':stage,'contact_samples':len(points),'max_contact_gap':max(gaps),'min_contact_gap':min(gaps),'max_host_exposure':exposure,'passes':max(gaps)<=.0001 and exposure>.12})
  fits.append({'biome':biome[0],'surface':kind,'shared_quaternion_wxyz':list(q),'shared_anchor_z':dz,'stages':st})
(OUT/'ground-fit-validation.json').write_text(json.dumps({'scope':'Offline analytic terrains sampled at actual authored stage contact vertices; all stages use one transform. Not Studio Terrain evidence.','cases':fits,'all_pass':all(s['passes'] for f in fits for s in f['stages'])},indent=2))
# Presentation is deliberately outside art selection.
ROOT=None;COL=collection('PRESENTATION')
mesh('GalleryGround',[(-90,-70,-.015),(90,-70,-.015),(90,70,-.015),(-90,70,-.015)],[(0,1,2,3)],'regolith',False)
gallerytiles=[]
for bi,biome in enumerate(BIOMES):
 for si,stage in enumerate(STAGES):
  tile=mesh('MatchingTerrain_'+biome[0]+'_'+stage,[(-8.3,-6.7,-.005),(8.3,-6.7,-.005),(8.3,6.7,-.005),(-8.3,6.7,-.005)],[(0,1,2,3)],biome[4],False);tile.location=((bi-2)*17,(1-si)*15,0);gallerytiles.append(tile)
labelmat=bpy.data.materials.new('PresentationLabel');labelmat.use_nodes=True;lbs=labelmat.node_tree.nodes.get('Principled BSDF');lbs.inputs['Base Color'].default_value=(.8,.84,.83,1);lbs.inputs['Emission Color'].default_value=(.8,.84,.83,1);lbs.inputs['Emission Strength'].default_value=.35
def label(body,p,size=1):
 cu=bpy.data.curves.new(body,'FONT');cu.body=body;cu.size=size;cu.align_x='CENTER';ob=bpy.data.objects.new(body,cu);COL.objects.link(ob);ob.location=p;ob.data.materials.append(labelmat);return ob
labels=[]
for bi,biome in enumerate(BIOMES):labels.append(label(biome[0].replace('_',' ').upper(),((bi-2)*17,-7,.05),.88))
for si,stage in enumerate(STAGES):labels.append(label(stage.upper(),(-44,(1-si)*15,.05),1))
def area(name,p,power,color,size,target):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('BroadSky',(-20,-30,55),14000,(.74,.83,1),45,(0,0,0));area('Rim',(25,25,40),11000,(1,.82,.64),35,(0,0,0))
d=bpy.data.lights.new('Sun','SUN');d.energy=2.0;d.angle=.13;o=bpy.data.objects.new('Sun',d);COL.objects.link(o);o.rotation_euler=(.5,-.5,-.4)
def cam(name,p,target,scale):
 d=bpy.data.cameras.new(name);d.type='ORTHO';d.ortho_scale=scale;o=bpy.data.objects.new(name,d);COL.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
hero=cam('BiomeLineup',(8,-60,54),(0,-1,0),91);stages=cam('StageLineup',(6,-70,105),(0,0,0),98)
scene=bpy.context.scene;scene.camera=stages;scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.resolution_x=1680;scene.render.resolution_y=1100;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.16,.19,.23,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
select([]);bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Buried_Expedition_Outcrops.blend'))
def render(name,camera):scene.camera=camera;scene.render.filepath=str(OUT/name);bpy.ops.render.render(write_still=True);print('RENDER_READY',name,flush=True)
render('preview-stage-lineup.png',stages)
for name,root in GROUPS.items():
 if not name.endswith('Exposed'):
  for o in root.children:o.hide_render=True
for ob in gallerytiles:ob.hide_render=not ob.name.endswith('Exposed')
for l in labels:
 if l.name in ['INTACT','EXPOSED','SPENT']:l.hide_render=True
scene.render.resolution_x=1800;scene.render.resolution_y=650
render('preview-biome-lineup.png',hero)
scene.render.resolution_x=1440;scene.render.resolution_y=1000
for name,root in GROUPS.items():
 for o in root.children:o.hide_render=(name!='Landing_Basin_Exposed')
for ob in gallerytiles:ob.hide_render=True
for l in labels:l.hide_render=True
# Low player-height camera: visible human clue, feathered mound edge and material match.
close=cam('PlayerHeightHero',(-43,-13,7.0),(-34,-.2,.8),18)
render('preview-player-height.png',close)
for o in ART:o.hide_render=True
for l in labels:l.hide_render=True
bpy.data.objects['GalleryGround'].hide_render=True
# Nine actual fitted stage instances on three distinct terrain samples.
fitobjs=[]
for ci,kind in enumerate(['flat','slope','uneven']):
 q,dz=fit(BIOMES[2],kind)
 for si,stage in enumerate(STAGES):
  offset=Vector(((ci-1)*23,(1-si)*18,0));src=GROUPS['Fracture_Belt_'+stage]
  for old in src.children:
   ob=old.copy();ob.data=old.data.copy();ob.parent=None;COL.objects.link(ob);ob.hide_render=False;ob.rotation_mode='QUATERNION';ob.rotation_quaternion=q;ob.location=offset+Vector((0,0,dz));fitobjs.append(ob)
  vs=[];faces=[];grid=20
  for yi in range(grid+1):
   for xi in range(grid+1):
    x=-10.5+21*xi/grid;y=-8+16*yi/grid;vs.append((offset.x+x,offset.y+y,surface(kind,x,y)))
  for yi in range(grid):
   for xi in range(grid):
    k=yi*(grid+1)+xi;faces.extend([(k,k+1,k+grid+1),(k+1,k+grid+2,k+grid+1)])
  fitobjs.append(mesh('Terrain_'+kind+'_'+stage,vs,faces,'bedrock',False))
 label(kind.upper(),((ci-1)*23,-29,.05),1.2)
scene.render.resolution_x=1680;scene.render.resolution_y=1100
fitcam=cam('GroundFit',(5,-70,90),(0,0,0),88);render('preview-ground-fit.png',fitcam)
print('BUILD_COMPLETE',flush=True)
