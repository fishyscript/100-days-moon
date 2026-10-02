"""Final deliverable audit. Reads real GLB containers and independent import reports."""
from pathlib import Path
import json,struct,hashlib,datetime
ROOT=Path(__file__).resolve().parent
assets=json.loads((ROOT/'asset-index.json').read_text())
failures=[];glbs={};files=[]
def check(ok,detail):
 if not ok:failures.append(detail)
def read(folder,name):return json.loads((ROOT/folder/name).read_text())
for asset in assets:
 directory=ROOT/asset['folder']
 for file in [asset['blend'],asset['glb'],asset['fbx'],'build.py','README.md']+[v[1] for v in asset['views']]:
  check((directory/file).is_file(),asset['folder']+'/'+file+' missing')
for path in sorted(ROOT.rglob('*.glb')):
 data=path.read_bytes();magic,version,length=struct.unpack_from('<4sII',data)
 check(magic==b'glTF' and version==2 and length==len(data),str(path)+' invalid GLB header')
 chunk_size,chunk_type=struct.unpack_from('<II',data,12)
 check(chunk_type==0x4E4F534A,str(path)+' missing JSON chunk')
 doc=json.loads(data[20:20+chunk_size]);triangles=0;max_primitive=0
 for mesh in doc.get('meshes',[]):
  for primitive in mesh['primitives']:
   check(primitive.get('mode',4)==4,str(path)+' non-triangle geometry')
   accessor=doc['accessors'][primitive['indices']] if 'indices' in primitive else doc['accessors'][primitive['attributes']['POSITION']]
   count=accessor['count'];check(count%3==0,str(path)+' partial triangle')
   triangles+=count//3;max_primitive=max(max_primitive,count//3)
 for image in doc.get('images',[]):check('bufferView' in image,str(path)+' external texture image')
 glbs[path.relative_to(ROOT).as_posix()]={'meshes':len(doc.get('meshes',[])),'triangles':triangles,'largestPrimitiveTriangles':max_primitive,'embeddedImages':len(doc.get('images',[]))}
hab=read('buried-research-habitat','export-validation.json');check(hab.get('status')=='PASS' and not hab.get('failures'),'Habitat independent import audit')
relay=read('broken-ridge-relay','export-validation.json');check(relay.get('pass') is True,'Relay independent import audit')
for key,value in relay.items():
 if isinstance(value,dict) and key.endswith(('.glb','.fbx')):
  check(value.get('sha256')==hashlib.sha256((ROOT/'broken-ridge-relay'/key).read_bytes()).hexdigest(),key+' validation stale')
contain=read('crimson-containment-site','validation.json');check(contain.get('status')=='PASS' and not contain.get('failures'),'Containment independent import audit')
mass=read('broken-mass-driver','roundtrip-validation.json')
check(mass.get('status')=='PASS' and not mass.get('failures'),'Mass driver independent import audit')
check(bool(mass.get('checks')) and all(mass['checks'].values()),'Mass driver checks')
for key,value in mass.items():
 if isinstance(value,dict) and key.endswith(('.glb','.fbx')):
  check(value.get('sha256')==hashlib.sha256((ROOT/'broken-mass-driver'/key).read_bytes()).hexdigest(),key+' validation stale')
  check(value.get('finite_geometry') and value.get('zero_area_triangles',-1)==0,key+' geometry')
  if 'Collision' not in key:check(not value.get('missing_uv') and value.get('images'),key+' UV/materials')
out=read('buried-expedition-outcrops','export-validation.json');fit=read('buried-expedition-outcrops','ground-fit-validation.json')
families=['Landing_Basin','Ejecta_Fields','Fracture_Belt','Shattered_Highlands','Deep_Frontier']
for family in families:
 for stage in ('Intact','Exposed','Spent'):
  key=family+'_'+stage;r=out.get(key,{})
  check(bool(r),key+' missing import report')
  if not r:continue
  check(r['nonfinite_vertices']==0 and not r['missing_uv'] and not r['missing_material'] and r['zero_area_faces']==0 and not r['topology_issues'] and not r['host_12stud_uv_errors'] and r['root_anchor_max_abs']<.00001,key+' integrity')
  check('buried-expedition-outcrops/'+key+'.glb' in glbs,key+' missing standalone GLB')
check(out.get('status')=='PASS' and not out.get('failures'),'Outcrop independent import audit')
check(fit.get('all_pass') is True and len(fit['cases'])==15 and sum(len(c['stages']) for c in fit['cases'])==45,'Outcrop 45 stage checks across 15 shared-anchor ground fits')
for r in out['stage_continuity']:check(not r['mismatched_retained_meshes'] and r['payload_meshes_removed_in_spent'],r['biome']+' excavation continuity')
check(out['fbx_glb_bounds_difference']<.01,'Outcrop cross-format bounds')
for folder,prefix in [('buried-research-habitat','buried-research-habitat-'),('broken-ridge-relay','Broken_Ridge_Relay'),('crimson-containment-site','Crimson_Containment'),('broken-mass-driver','Broken_Mass_Driver')]:
 paths=list((ROOT/folder).glob('*.glb'))
 check(len(paths)==4,folder+' needs near/mid/far/collision GLBs')
check(not any('excavator' in p.name.lower() for p in ROOT.iterdir()),'Rejected excavator included')
check(len(glbs)==32,'Expected 32 GLB files')
check(len(list(ROOT.rglob('*.blend')))==5,'Expected five editable Blender sources')
check(len(list(ROOT.rglob('*.fbx')))==5,'Expected five FBX exports')
check((ROOT/'README.md').is_file() and (ROOT/'gallery.html').is_file(),'Pack index and gallery required')
for path in sorted(ROOT.rglob('*')):
 if not path.is_file() or path.suffix.lower() in ('.log','.blend1','.zip','.pyc') or path.name in ('completion-audit.json','delivery-manifest.json'):continue
 files.append({'path':path.relative_to(ROOT).as_posix(),'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
report={'status':'PASS' if not failures else 'FAIL','failures':failures,'scope':'Four approved POI Blender models plus five regional outcrop families in three excavation states. Offline asset authoring and export review only.','poiCount':4,'outcropFamilies':5,'outcropStages':15,'groundFitCases':45,'glbFiles':glbs,'review':'Parent inspected all POI hero/reverse/layout/detail views, fresh near imports, LOD views, all outcrop stage/biome/ground-fit/player-height views; recorded concrete fixes in each README.','runtimeIntegration':'Not performed; no Studio import, gameplay registration, LOD switching, loot/mining behavior, mobile performance or publication claimed.'}
(ROOT/'completion-audit.json').write_text(json.dumps(report,indent=2))
(ROOT/'delivery-manifest.json').write_text(json.dumps({'createdUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'files':files},indent=2))
print(json.dumps({'status':report['status'],'failures':failures,'glbFiles':len(glbs),'deliveryFiles':len(files),'outcropStages':15}))
if failures:raise SystemExit(1)
