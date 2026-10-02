import bpy,json
bpy.ops.wm.open_mainfile(filepath=r'C:/Users/sreek/100-days-moon/assets/models/late-game-expedition-2026-09-30/crimson-containment-site/Crimson_Containment_Site.blend')
def deg(o):
 d=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); d.calc_loop_triangles(); n=sum(1 for t in d.loop_triangles if (d.vertices[t.vertices[1]].co-d.vertices[t.vertices[0]].co).cross(d.vertices[t.vertices[2]].co-d.vertices[t.vertices[0]].co).length<1e-9);bpy.data.meshes.remove(d);return n
out=[]
for o in bpy.context.scene.objects:
 if o.type!='MESH' or not any(m.type=='BEVEL' for m in o.modifiers):continue
 before=deg(o)
 if not before:continue
 dims=[max(v.co[i] for v in o.data.vertices)-min(v.co[i] for v in o.data.vertices) for i in range(3)]
 for m in o.modifiers:
  if m.type=='BEVEL':m.width=min(m.width,min(dims)*.2)
 bpy.context.view_layer.update();out.append({'object':o.name,'before':before,'after':deg(o)})
print('BEVEL_PROBE',json.dumps(out))
