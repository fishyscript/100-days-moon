"""Brute-only surface authoring; preserves calibration, rig and clip sources."""
import hashlib
import json
from pathlib import Path
import shutil

F = Path(__file__).resolve().parent
B = F / '.runtime/surface-baseline'
B.mkdir(parents=True, exist_ok=True)
if not (B / 'manifest.json').exists():
    protected = [F/'body.json', F/'joints.json', F/'segments.json', F/'carve.json']
    protected += list((F/'refs').glob('*.png'))
    protected += [p for p in (F/'anims').glob('*.json') if not p.name.endswith('-report.json')]
    manifest = {}
    for p in protected:
        relative = p.relative_to(F)
        dest = B/relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, dest)
        manifest[str(relative)] = hashlib.sha256(p.read_bytes()).hexdigest()
    for name in ['Alien_Brute.blend','compare-master.png','compare.json','mesh-report-Brute.json','rig-Brute.json']:
        shutil.copy2(F/name, B/name)
    (B/'manifest.json').write_text(json.dumps(manifest,indent=2))

base = json.loads((F/'carve.json').read_text())
segments = json.loads((F/'segments.json').read_text())
settings = {'schema':'alien-surface-1','voxel_size':.03,'rig':base['rig'],
            'master':base['master'],'detail_builder':'surface_details.py',
            'fit_silhouettes':False,'lofts':[],'parts':{}}

def add(name, part, path, u, views, clip, **options):
    settings['lofts'].append(dict(name=name,part=part,path=path,u=u,views=views,
        clip=clip,spacing=.05,sides=16,exponent=2.3,**options))

for spec in segments:
    part=spec['part'];lo,hi=spec['range'];clip=spec['clip']
    if part=='Head':continue
    if part=='UpperTorso':
        add('Trunk',part,[[0,-.05,lo],[0,-.05,5.65]],[1,0,0],['front','left'],clip,
            center_sections=True,radius_scale=[.98,.97])
        add('DomedCarapace',part,[[0,.48,4.65],[0,.44,5.8],[0,.15,6.85],[0,.05,7.1]],
            [1,0,0],['front','left'],{'x':[-1.48,1.48],'y':[-.4,1.6]},
            profile=[[0,1.25,1.25,1.30,.90],[.35,1.40,1.40,1.36,.88],
                     [.65,1.12,1.12,.86,1.2],[.88,.65,.65,.55,.95],[1,.27,.27,.22,.75]],
            profile_source='Master rounded dorsal shell; measured side/front body extents excluding skull and dorsal tips.')
        add('Neck',part,[[0,-.95,5.15],[0,-1.17,5.8],[0,-1.21,6.45]],
            [1,0,0],['front','left'],{'x':[-.65,.65],'y':[-1.8,-.65]},
            profile=[[0,.54,.54,.52,.38],[.5,.49,.49,.45,.36],[1,.44,.44,.32,.3]],
            profile_source='Master thick forward neck under skull and above chest.')
    elif spec['axis']=='x':
        path=[[lo,0,5.28],[hi,0,5.28]]
        add(part,part,path,[0,0,1],['front','top'],clip,center_sections=True,radius_scale=[.97,.97])
        if part.endswith('Hand'):
            settings['lofts'][-1]['profile']=[[0,.35,.34,.36,.36],[.5,.43,.40,.48,.48],[1,.3,.3,.35,.35]]
            settings['lofts'][-1]['profile_source']='Separate the fist from the overlapping club in front/top projections.'
    elif part.endswith(('UpperLeg','LowerLeg','Foot')):
        s=1 if part.startswith('Left') else -1
        if part.endswith('UpperLeg'):path=[[s*1.06,-.53,lo],[s*.9,0,hi]]
        elif part.endswith('LowerLeg'):path=[[s*1.36,.02,lo],[s*1.06,-.53,hi]]
        else:path=[[s*1.36,-.53,.17],[s*1.36,.02,hi]]
        add(part,part,path,[1,0,0],['front','left'],clip,center_sections=True,radius_scale=[.97,.97])
    else:
        add(part,part,[[0,0,lo],[0,0,hi]],[1,0,0],['front','left'],clip,center_sections=True,radius_scale=[.98,.98])
    budget=180
    if part.endswith('Hand'):budget=120
    if part.endswith('UpperArm'):budget=250
    if part.endswith('LowerArm'):budget=250
    if part=='UpperTorso':budget=560
    if part=='LowerTorso':budget=200
    settings['parts'][part]={'budget':budget,'relief_depth':.045,'no_sample_bone':True,'no_sample_glow':True}

add('Skull','Head',[[0,-.8,7.08],[0,-1.18,6.85],[0,-1.7,6.54],[0,-2.12,6.35]],
    [1,0,0],['top','left'],{'x':[-.64,.64],'y':[-2.2,-.78],'z':[6.17,7.08]},
    profile=[[0,.10,.10,.04,.04],[.25,.53,.53,.25,.25],[.65,.61,.61,.25,.22],[1,.46,.46,.065,.065]],
    profile_source='Broad low crown measured from the front and side images, excluding tusks.')
add('Jaw','Head',[[0,-1.68,5.65],[0,-1.63,6.05],[0,-1.55,6.40]],
    [1,0,0],['front','left'],{'x':[-.55,.55],'y':[-2.1,-.85]},
    profile=[[0,.28,.28,.24,.26],[.5,.46,.46,.35,.42],[1,.5,.5,.30,.4]],
    profile_source='Jaw volume under the brow, independent of neck and tusks.')
settings['parts']['Head']={'budget':360,'relief':False,'colour':'ChitinLight'}

# Author coherent front plate boundaries on the sampled muscle surfaces.
# Automatic colour-family relief remains on side/back faces.
for part,options in settings['parts'].items():
    if part in ('UpperTorso','LowerTorso') or part.endswith(('UpperArm','LowerArm','UpperLeg','LowerLeg','Hand')):
        options['regions']=[{'name':'FrontSkin','plane':'xz','colour':'Flesh',
            'outline':[[-10,0],[10,0],[10,9],[-10,9]],'normal':[0,-1,0],'facing':.45}]
settings['parts']['UpperTorso']['regions'].append({'name':'NeckFlesh','plane':'yz','colour':'Flesh',
    'outline':[[-2.1,5.35],[-.65,5.35],[-.65,6.65],[-2.1,6.65]]})
for part,options in settings['parts'].items():
    options['relief']=False
    options['budget']=int(options['budget']*.69)
settings['parts']['UpperTorso']['budget']=470
settings['parts']['Head']['budget']=300
(F/'surface.json').write_text(json.dumps(settings,indent=2)+'\n')
body=json.loads((F/'body.json').read_text());body.pop('carve',None);body['surface']='surface.json'
(F/'body.json').write_text(json.dumps(body,indent=2)+'\n')
print('BRUTE surface inputs authored; original rig, references and clip sources preserved.')
