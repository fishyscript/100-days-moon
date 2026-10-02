from pathlib import Path
import bpy,json
p=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(p/'Crimson_Containment_Site.blend'))
fixes={'Loot_Central':(2,-5,.4),'Enemy_01':(-20,-7,1.8)}
for name,loc in fixes.items():bpy.data.objects[name].location=loc
r=json.loads((p/'mesh-report.json').read_text())
for marker in r['markers']:
 if marker['name'] in fixes:marker['position']=fixes[marker['name']]
(p/'mesh-report.json').write_text(json.dumps(r,indent=2))
bpy.ops.wm.save_as_mainfile(filepath=str(p/'Crimson_Containment_Site.blend'))
print('MARKERS_ALIGNED',fixes)
