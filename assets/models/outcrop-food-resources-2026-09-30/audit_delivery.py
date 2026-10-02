"""Final local inventory/link/hash audit following independent Blender imports."""
from pathlib import Path
from html.parser import HTMLParser
import json,hashlib
ROOT=Path(__file__).resolve().parent
failures=[]
def check(ok,message):
 if not ok:failures.append(message)
report=json.loads((ROOT/'mesh-report.json').read_text())
validation=json.loads((ROOT/'validation.json').read_text())
check(validation.get('status')=='PASS' and not validation.get('failures'),'Fresh Blender imports must pass')
for name in report['items']:
 for ext in ('.glb','.fbx','.png'):check((ROOT/(name+ext)).is_file(),name+ext+' missing')
check(len(list(ROOT.glob('*.glb')))==7,'Seven GLBs required')
check(len(list(ROOT.glob('*.fbx')))==6,'Six FBXs required')
for name in ['Outcrop_Food_Resources.blend','FoodPalette.png','README.md','gallery.html','preview-lineup.png','preview-reverse.png','preview-top.png','preview-reimport.png']:
 check((ROOT/name).is_file(),name+' missing')
for relative,wanted in validation.get('hashes_sha256',{}).items():
 p=ROOT/relative
 check(p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest()==wanted,relative+' changed since import validation')
class Links(HTMLParser):
 def handle_starttag(self,tag,attrs):
  for key,value in attrs:
   if key in ('href','src') and value and '://' not in value and not value.startswith('#'):
    check((ROOT/value).is_file(),'Broken gallery link: '+value)
Links().feed((ROOT/'gallery.html').read_text(encoding='utf-8'))
files=[]
for path in sorted(ROOT.rglob('*')):
 if not path.is_file() or path.suffix in ('.log','.blend1','.pyc') or path.name in ('delivery-manifest.json','completion-audit.json'):continue
 files.append({'path':path.relative_to(ROOT).as_posix(),'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
result={'status':'PASS' if not failures else 'FAIL','failures':failures,'food_models':len(report['items']),'triangles':report['total_triangles'],'editable_component_meshes':sum(x['editable_parts'] for x in report['items'].values()),'gallery_images':10,'scope':'Blender models and offline export/visual review; no Studio integration'}
(ROOT/'completion-audit.json').write_text(json.dumps(result,indent=2))
(ROOT/'delivery-manifest.json').write_text(json.dumps({'files':files},indent=2))
print(json.dumps(result))
if failures:raise SystemExit(1)
