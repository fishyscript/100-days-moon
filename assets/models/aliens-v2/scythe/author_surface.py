"""Rerunnable organic build inputs. Source: master and fixed calibrated T views."""
import json
from pathlib import Path
F=Path(__file__).resolve().parent
base=json.loads((F/'carve.json').read_text())
segments=json.loads((F/'segments.json').read_text())
settings={'schema':'alien-surface-1','voxel_size':.03,'rig':base['rig'],'master':base['master'],
          'detail_builder':'surface_details.py','lofts':[],'parts':{},'master_camera_direction':[.55,1,-.18]}
settings['fit_silhouettes']=False

def add(name,part,path,u,views,clip=None,**kwargs):
    spec={'name':name,'part':part,'path':path,'u':u,'views':views,'spacing':.05,'sides':16,'exponent':2.4}
    if clip:spec['clip']=clip
    spec.update(kwargs);settings['lofts'].append(spec)

for spec in segments:
    part=spec['part'];name=spec['name'];lo,hi=spec['range']
    if name=='Head':continue
    if name=='HeadNeck':
        add(name,part,[[0,-.04,5.03],[0,-.23,5.47],[0,-.49,5.95]],[1,0,0],['front','left'],
            {'x':[-.32,.32],'y':[-.59,.30],'z':[5.02,5.96]},radius_scale=[.93,.94])
        continue
    if spec['axis']=='x':
        s=1 if part.startswith('Left') else -1
        path=[[lo,.035,5.05],[hi,.035,5.05]]
        if part.endswith('Hand'):path=[[lo,-.005,4.98],[hi,-.005,4.98]]
        add(name,part,path,[0,0,1],['front','top'],spec['clip'],radius_scale=[.95,.96])
        if part=='RightHand':
            settings['lofts'][-1]['path']=[[lo,.14,4.62],[hi,.14,4.78]]
            settings['lofts'][-1]['profile']=[[0,.10,.10,.10,.10],[.5,.14,.12,.14,.14],[1,.12,.12,.12,.12]]
            settings['lofts'][-1]['profile_source']='Tucked right hand below the overlapping blade in front reference; blade must not inflate hand sampling.'
    elif part.endswith('UpperLeg') or part.endswith('LowerLeg') or part.endswith('Foot'):
        s=1 if part.startswith('Left') else -1
        if part.endswith('UpperLeg'):path=[[s*.60,-.12,lo],[s*.46,.01,3.0],[s*.33,0,hi]]
        elif part.endswith('LowerLeg'):path=[[s*.642,.587,lo],[s*.61,.32,1.95],[s*.605,-.117,hi]]
        else:path=[[s*.72,-.05,.28],[s*.69,.24,.83],[s*.642,.587,hi]]
        add(name,part,path,[1,0,0],['front','left'],spec['clip'],radius_scale=[.91,.91])
    else:
        add(name,part,[[0,-.02,lo],[0,-.09,hi]],[1,0,0],['front','left'],spec['clip'],radius_scale=[.97,.98])
    budget=230 if part.endswith('UpperLeg') else 200 if part.endswith('Foot') else 190
    if part.endswith('Hand'):budget=110
    if part=='UpperTorso':budget=420
    if part=='LowerTorso':budget=180
    settings['parts'][part]={'budget':int(budget*.58),'no_sample_bone':True,'no_sample_glow':True,'relief_depth':.045}

add('Crest','Head',[[0,.23,6.57],[0,-.3,6.40],[0,-.82,6.18],[0,-1.30,5.98],[0,-1.61,5.84]],
    [1,0,0],['top','left'],{'x':[-.40,.40],'y':[-1.66,.25],'z':[5.76,6.61]},
    clip_polygons={'left':{'plane':'yz','outline':[[.26,6.61],[-.30,6.57],[-.85,6.39],[-1.35,6.12],[-1.65,5.9],[-1.6,5.76],[-1.2,5.77],[-.75,5.9],[-.2,6.16],[.23,6.56]]},
                   'top':{'plane':'xy','outline':[[0,.26],[-.19,0],[-.34,-.5],[-.37,-1],[-.32,-1.4],[-.18,-1.61],[.18,-1.61],[.32,-1.4],[.37,-1],[.34,-.5],[.19,0]]}})
settings['lofts'][-1]['profile']=[[0,.012,.012,.012,.012],[.15,.18,.18,.10,.1],[.4,.33,.33,.19,.19],
                                  [.65,.36,.36,.18,.18],[.85,.24,.24,.12,.12],[1,.09,.09,.052,.052]]
settings['lofts'][-1]['profile_source']='Main crown silhouette isolated from jaw/neck in left and measured front widths; top nose length contradicts left; master governs crown volume.'
settings['parts']['Head']={'budget':480,'relief':False,'no_sample_bone':True,'no_sample_glow':True}
# Explicit anatomy regions split the projected colour families at the master's
# paired chest and guards. Other painted armour stays regional by connectivity.
for side,s in [('Right',-1),('Left',1)]:
    for part in (side+'UpperArm',side+'LowerArm',side+'Hand'):
        settings['parts'][part]['regions']=[]
    def region(part,name,outline,colour='Chitin',plane='xz',normal=[0,-1,0]):
        settings['parts'][part].setdefault('regions',[]).append({'name':name,'plane':plane,
            'outline':[[s*x,z] for x,z in outline],'normal':normal,'facing':.05,'colour':colour})
    settings['parts'][side+'UpperArm']['authored_regions_only']=True
    region(side+'UpperArm','Pauldron',[[.55,5.02],[.6,5.6],[1.15,5.65],[1.55,5.28],[1.19,4.99]])
    region(side+'UpperArm','PauldronTop',[[.55,-.38],[1.5,-.38],[1.5,.38],[.55,.38]],plane='xy',normal=[0,0,1])
    settings['parts'][side+'LowerArm']['authored_regions_only']=True
    region(side+'LowerArm','ForearmGuard',[[1.98,5.18],[2.3,5.43],[3.34,5.16],[3.24,4.95],[2.58,4.77],[2.03,4.81]])
    region(side+'LowerArm','DorsalGuard',[[2.05,-.25],[3.36,-.18],[3.3,.19],[2.12,.33]],plane='xy',normal=[0,0,1])
    region(side+'UpperLeg','ThighGuard',[[.48,3.7],[.28,3.31],[.49,2.48],[.78,2.38],[.96,3.11],[.72,3.65]])
    region(side+'LowerLeg','ShinGuard',[[.40,2.4],[.38,2.15],[.51,1.5],[.82,1.49],[.87,2.16],[.72,2.46]])
    region(side+'Hand','HandPlate',[[3.3,5.25],[3.8,5.26],[3.90,4.99],[3.65,4.70],[3.35,4.83]])
settings['parts']['UpperTorso']['regions']=[]
for s in [-1,1]:
    settings['parts']['UpperTorso']['regions'].append({'name':'ChestLeft' if s>0 else 'ChestRight','plane':'xz',
        'outline':[[s*x,z] for x,z in [[.055,4.94],[.42,5.23],[.78,5.05],[.72,4.66],[.31,4.53],[.13,4.64]]],
        'normal':[0,-1,0],'facing':.05,'colour':'Chitin'})
settings['parts']['UpperTorso']['authored_regions_only']=True
for part,options in settings['parts'].items():
    if part=='Head':continue
    options['budget']=int(options['budget']*1.28)
    options['colour']='Flesh';options['regions']=[];options['relief']=False
settings['parts']['Head']['colour']='Flesh'
settings['parts']['Head']['regions']=[{'name':'Crown','plane':'yz','colour':'Chitin',
    'outline':[[.3,6.7],[-1.7,6.7],[-1.7,5.78],[-1.18,5.79],[-.65,5.96],[-.1,6.17],[.3,6.48]]}]
settings['parts']['Head']['regions'].append(dict(settings['parts']['Head']['regions'][0],
    name='CrownUpper',colour='ChitinLight',normal=[0,0,1],facing=.45))
settings['authored_plate_boundaries']=True
for s in [-1,1]:
    add('NeckShoulder'+str(s),'UpperTorso',[[s*.55,.06,5.10],[s*.40,.02,5.34],[s*.22,-.08,5.70]],
        [0,1,0],['left','front'],{'x':[-.70,.70],'y':[-.35,.35],'z':[5.05,5.74]},
        profile=[[0,.19,.19,.17,.17],[.45,.17,.17,.16,.16],[1,.11,.11,.09,.09]],
        profile_source='Master neck-to-shoulder tendons; front T-pose collar silhouette')
for part,options in settings['parts'].items():
    if part.endswith('UpperLeg') or part.endswith('Foot'):
        options.pop('colour',None);options.pop('authored_regions_only',None);options['relief']=True
        options['budget']=int(options['budget']*.85)
for part in ['UpperTorso','LowerTorso']:
    options=settings['parts'][part]
    options.pop('colour',None);options.pop('authored_regions_only',None)
    options['relief']=True
    options['regions']=[{'name':'FrontSkin','plane':'xz','colour':'Flesh',
        'outline':[[-2,3],[2,3],[2,5.8],[-2,5.8]],'normal':[0,-1,0],'facing':.55}]
settings['parts']['UpperTorso']['regions'].append({'name':'NeckMuscle','plane':'xz','colour':'Flesh',
    'outline':[[-2,5.05],[2,5.05],[2,6],[-2,6]]})
from refinement_settings import apply_refinement
apply_refinement(settings)
(F/'surface.json').write_text(json.dumps(settings,indent=2)+'\n')
body=json.loads((F/'body.json').read_text());body['surface']='surface.json'
(F/'body.json').write_text(json.dumps(body,indent=2)+'\n')
print('Surface inputs authored; original segment/joint/clip inputs unchanged.')
