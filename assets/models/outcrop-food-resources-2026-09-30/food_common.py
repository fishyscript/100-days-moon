"""Shared Blender-only authoring helpers for sealed expedition foods."""
import bpy, bmesh, math
from pathlib import Path
from mathutils import Vector

OUT=Path(__file__).resolve().parent
COLORS={
 'ivory':(.72,.70,.60),'sage':(.30,.39,.29),'sand':(.56,.45,.29),
 'orange':(.79,.29,.085),'yellow':(.83,.60,.19),'cyan':(.13,.55,.60),
 'blue':(.17,.31,.39),'steel':(.35,.40,.41),'charcoal':(.09,.12,.13),
 'ink':(.035,.048,.049),'foil':(.64,.67,.65),'brown':(.32,.16,.075),
 'cream':(.85,.76,.53),'red':(.58,.16,.12),
}
M={}; ROOT=None; COL=None; ITEMS={}

def setup():
 global M
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for col in list(bpy.data.collections):bpy.data.collections.remove(col)
 pal=bpy.data.images.new('FoodPalette',width=256,height=16)
 vals=list(COLORS.values())
 pal.pixels=[v for y in range(16) for x in range(256) for v in (*vals[min(x//16,len(vals)-1)],1)]
 pal.filepath_raw=str(OUT/'FoodPalette.png');pal.file_format='PNG';pal.save();pal.pack()
 for name,rgb in COLORS.items():
  m=bpy.data.materials.new('Food_'+name);m.use_nodes=True;m.diffuse_color=(*rgb,1)
  bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.66
  if name in ('foil','steel'):bs.inputs['Metallic'].default_value=.65;bs.inputs['Roughness'].default_value=.38
  tx=m.node_tree.nodes.new('ShaderNodeTexImage');tx.image=pal;tx.interpolation='Closest'
  m.node_tree.links.new(tx.outputs['Color'],bs.inputs['Base Color']);M[name]=m

def start_item(name):
 global ROOT,COL
 COL=bpy.data.collections.new('ART_'+name);bpy.context.scene.collection.children.link(COL)
 ROOT=bpy.data.objects.new(name+'_Root',None);COL.objects.link(ROOT);ROOT.empty_display_size=.2
 ROOT['asset_id']=name;ROOT['ground_anchor']='bottom center';ITEMS[name]={'root':ROOT,'collection':COL}
 return ROOT

def finish(o,name,material):
 o.name=ROOT['asset_id']+'__'+name
 for c in list(o.users_collection):c.objects.unlink(o)
 COL.objects.link(o);o.parent=ROOT
 o.data.materials.append(M[material])
 if o.type=='MESH':
  for layer in list(o.data.uv_layers):o.data.uv_layers.remove(layer)
  uv=o.data.uv_layers.new(name='PaletteUV')
  o.data.uv_layers.active=uv;uv.active_render=True
  idx=list(COLORS).index(material)
  for p in uv.data:p.uv=((idx+.5)/16,.5)
 return o

def box(name,loc,dims,material,bevel=.025,rot=(0,0,0)):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.dimensions=dims
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.rotation_euler=rot
 finish(o,name,material)
 if bevel:
  mod=o.modifiers.new('Soft manufactured edges','BEVEL');mod.width=min(bevel,min(dims)*.19);mod.segments=1
  mod.affect='EDGES'
 return o

def cyl(name,loc,radius,depth,material,vertices=24,rot=(0,0,0)):
 bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=depth,end_fill_type='NGON',location=loc,rotation=rot)
 return finish(bpy.context.object,name,material)

def mesh(name,verts,faces,material):
 data=bpy.data.meshes.new(name);data.from_pydata(verts,[],faces);data.update()
 o=bpy.data.objects.new(name,data);bpy.context.scene.collection.objects.link(o)
 return finish(o,name,material)

def line(name,points,radius,material,sides=6):
 obs=[]
 for i,(a,b) in enumerate(zip(points,points[1:])):
  v=Vector(b)-Vector(a)
  o=cyl(name+'_'+str(i),(Vector(a)+Vector(b))*.5,radius,v.length,material,vertices=sides)
  o.rotation_euler=v.to_track_quat('Z','Y').to_euler();obs.append(o)
 return obs

def ring(name,loc,major,minor,material,rot=(0,0,0),segments=24):
 bpy.ops.mesh.primitive_torus_add(major_segments=segments,minor_segments=4,location=loc,rotation=rot,major_radius=major,minor_radius=minor)
 return finish(bpy.context.object,name,material)

def text(body,loc,size,material='ink',rot=(0,0,0)):
 cu=bpy.data.curves.new('Print_'+body,'FONT');cu.body=body;cu.size=size;cu.align_x='CENTER';cu.align_y='CENTER'
 cu.extrude=.001;cu.resolution_u=1
 o=bpy.data.objects.new('Print_'+body,cu);bpy.context.scene.collection.objects.link(o);o.location=loc;o.rotation_euler=rot
 select([o]);bpy.ops.object.convert(target='MESH');o=bpy.context.object
 bm=bmesh.new();bm.from_mesh(o.data)
 bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6)
 bmesh.ops.triangulate(bm,faces=list(bm.faces))
 bmesh.ops.delete(bm,geom=[f for f in bm.faces if ((f.verts[1].co-f.verts[0].co).cross(f.verts[2].co-f.verts[0].co)).length*.5<1e-8],context='FACES_ONLY')
 bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
 bm.to_mesh(o.data);bm.free();o.data.update()
 return finish(o,'Print_'+body,material)

def select(objects):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.hide_set(False);o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0] if objects else None

def bounds(objects):
 ps=[o.matrix_world@Vector(p) for o in objects for p in o.bound_box]
 return {'min':[min(p[i] for p in ps) for i in range(3)],'max':[max(p[i] for p in ps) for i in range(3)]}
