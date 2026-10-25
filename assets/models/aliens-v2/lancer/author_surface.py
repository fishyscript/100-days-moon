"""Lancer-only surface inputs; measured fixed-calibration T views and master."""
import hashlib
import json
from pathlib import Path
import shutil

F = Path(__file__).resolve().parent
base = json.loads((F / 'carve.json').read_text())
segments = json.loads((F / 'segments.json').read_text())
baseline = F / '.runtime/surface-baseline'
if not baseline.exists():
    baseline.mkdir(parents=True)
    hashes = {}
    for name in ['body.json', 'build.py', 'segments.json', 'joints.json', 'rig-Lancer.json', 'compare.json', 'mesh-report-Lancer.json']:
        shutil.copy2(F / name, baseline / name)
        hashes[name] = hashlib.sha256((F / name).read_bytes()).hexdigest()
    for directory in ['refs', 'anims']:
        for p in sorted((F / directory).glob('*')):
            if not p.is_file():
                continue
            if directory == 'anims' and p.suffix == '.json' and json.loads(p.read_text()).get('schema') != 'alien-anim-1':
                continue
            if directory == 'anims' and p.suffix != '.json':
                continue
            hashes[p.relative_to(F).as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
    (baseline / 'hashes.json').write_text(json.dumps(hashes, indent=2) + '\n')

S = 7.2 / 1280
def X(p): return (p - 766) * S
def Y(p): return (p - 770) * S
def Z(p): return (1440 - p) * S

settings = {'schema': 'alien-surface-1', 'voxel_size': .03, 'rig': base['rig'],
            'master': base['master'], 'detail_builder': 'surface_details.py',
            'lofts': [], 'parts': {}, 'fit_silhouettes': False}

def add(name, part, path, u, views, clip=None, **kw):
    spec = dict(name=name, part=part, path=path, u=u, views=views,
                spacing=.05, sides=16, exponent=2.4)
    if clip: spec['clip'] = clip
    spec.update(kw)
    settings['lofts'].append(spec)

for spec in segments:
    name, part = spec['name'], spec['part']
    lo, hi = spec['range']
    clip = dict(spec['clip'])
    if name == 'Head':
        continue
    if name == 'UpperTorsoNeck':
        add(name, part, [[0,Y(738),Z(451)],[0,Y(743),Z(385)],[0,Y(733),Z(305)]],
            [1,0,0], ['front','left'], clip, radius_scale=[.98,.98])
        continue
    if spec['axis'] == 'x':
        path = [[lo,.10,5.43],[hi,.10,5.43]]
        if part == 'CannonHandle':
            # Meet the back face of the muzzle-cap, which is owned by RightHand.
            path = [[X(116),Y(750),Z(497)],[hi,Y(750),Z(497)]]
        add(name, part, path, [0,0,1], ['front','top'], clip,
            radius_scale=[.78,.78] if part == 'CannonHandle' else [.97,.97])
    elif part.endswith(('UpperLeg','LowerLeg','Foot')):
        side = -1 if part.startswith('Right') else 1
        if part.endswith('UpperLeg'):
            path = [[side*.58,-.062,lo],[side*.55,0,(lo+hi)/2],[side*.44,0,hi]]
        elif part.endswith('LowerLeg'):
            path = [[side*.799,.298,lo],[side*.68,.23,(lo+hi)/2],[side*.58,-.062,hi]]
        else:
            path = [[side*.82,.0,lo],[side*.80,.24,.85],[side*.799,.298,hi]]
        add(name,part,path,[1,0,0],['front','left'],clip,radius_scale=[.97,.97])
    else:
        if part == 'UpperTorso': clip['y'] = [-.68,.36]
        add(name,part,[[0,-.08,lo],[0,-.10,hi]],[1,0,0],['front','left'],clip,radius_scale=[.97,.97])
    budget = 140 if part.endswith(('UpperLeg','LowerLeg','Foot')) else 110
    if part == 'UpperTorso': budget = 390
    if part == 'LowerTorso': budget = 150
    if part == 'CannonHandle': budget = 180
    settings['parts'][part] = dict(budget=budget, relief_depth=.045, no_sample_bone=True, no_sample_glow=True)
    if part.endswith(('UpperLeg','LowerLeg','Foot')):
        settings['parts'][part]['relief']=False
    if part.endswith(('UpperArm','LowerArm','Hand')):
        settings['parts'][part].update(colour='Flesh',relief=False)
    if part == 'CannonHandle':
        settings['parts'][part].update(colour='Chitin',relief=False)
    if part in ('UpperTorso','LowerTorso'):
        settings['parts'][part]['regions'] = [dict(name='FrontSkin',plane='xz',colour='Flesh',
            outline=[[-2,3],[2,3],[2,6.5],[-2,6.5]],normal=[0,-1,0],facing=.2)]

# Crest flows along -Y, not stacked vertical slabs. Its two tapered sweeps
# follow the left crown envelope and front width; the top disagrees at the nose.
add('MainCrown','Head',[[-.425,Y(868),Z(161)],[-.23,Y(810),Z(182)],
    [.02,Y(720),Z(223)],[.08,Y(640),Z(267)],[.10,Y(606),Z(279)]],
    [1,0,0],['top','left'],{'x':[-.55,.55],'z':[Z(300),Z(158)]},
    profile=[[0,.015,.015,.012,.012],[.22,.20,.20,.08,.08],
             [.55,.39,.39,.14,.14],[.82,.43,.43,.12,.12],[1,.24,.24,.04,.04]],
    profile_source='Isolated crown envelope: left rows 160-279; front crown width, master swept taper.')
add('SecondaryCrown','Head',[[-.62,Y(930),Z(178)],[-.34,Y(810),Z(223)],[-.11,Y(720),Z(270)]],
    [1,0,0],['top','left'],{'z':[Z(292),Z(175)]},
    profile=[[0,.012,.012,.012,.012],[.45,.17,.17,.085,.085],[1,.27,.27,.12,.12]],
    profile_source='Second swept point visible in master and side T view.')
add('Jaw','Head',[[0,Y(750),Z(277)],[0,Y(681),Z(293)],[0,Y(626),Z(323)]],
    [1,0,0],['front','left'],{'x':[-.40,.40],'z':[Z(333),Z(270)]},
    profile=[[0,.28,.28,.16,.16],[.5,.32,.32,.13,.13],[1,.025,.025,.025,.025]],
    profile_source='Closed pointed jaw, separate from long neck, no scythe teeth.')
settings['parts']['Head'] = dict(budget=340,relief=False,colour='ChitinLight')
settings['parts']['UpperTorso']['regions'].append(dict(name='Neck',plane='xz',colour='Flesh',
    outline=[[-.42,5.55],[.42,5.55],[.42,6.45],[-.42,6.45]]))
(F / 'surface.json').write_text(json.dumps(settings,indent=2)+'\n')
body = json.loads((F/'body.json').read_text()); body['surface']='surface.json'
(F/'body.json').write_text(json.dumps(body,indent=2)+'\n')
print('Lancer surface inputs authored; baseline preserved; joints, calibration and clips unchanged.')
