"""Combine approved collision metadata and normalized native visual contracts."""
import json, math
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"
ART = ROOT / "assets/models/late-game-expedition-2026-09-30"
def read(path): return json.loads(path.read_text())
def rz(a):
    c,s = math.cos(a),math.sin(a)
    return [[c,-s,0],[s,c,0],[0,0,1]]
def box(name,center,size,rotation=None,kind="Part"):
    return dict(name=name,center=center,size=size,rotation=rotation or rz(0),kind=kind)
def ramp(name,a,b,width):
    dx,dy,dz = [b[i]-a[i] for i in range(3)]
    length = math.sqrt(dx*dx+dy*dy+dz*dz)
    flat = math.hypot(dx,dy)
    u = [dx/length,dy/length,dz/length]
    v = [-dy/flat,dx/flat,0]
    n = [-dz*dx/(length*flat),-dz*dy/(length*flat),flat/length]
    return box(name,[(a[i]+b[i])/2-n[i]*.1 for i in range(3)], [length,width,.2], [[u[i],v[i],n[i]] for i in range(3)])
pois = {}
hab = read(ART/'buried-research-habitat/colliders.json')
colliders = [box(x['name'],x['center'],x['size'],rz(x['rotation_z'])) for x in hab['boxes']]
for label,cx,cy in [('Living',-20,-12),('Lab',0,8),('Stores',20,-12)]:
    colliders += [box(label+'_FloorX',[cx,cy,.2],[24,10,1.2]),box(label+'_FloorY',[cx,cy,.2],[10,24,1.2])]
    for sx in [-1,1]:
        for sy in [-1,1]:
            colliders.append(box(f'{label}_FloorCorner_{sx}_{sy}',[cx+sx*8.5,cy+sy*8.5,.2],
                [1.2,7,7],[[0,sx,0],[0,0,-sy],[-sx*sy,0,0]],'WedgePart'))
for cx in [-20,20]: colliders.append(ramp('EntranceRamp',[cx,-32,0],[cx,-24,.8],9.6))
for name,x,angle in [('AB',-10,math.pi/4),('BC',10,-math.pi/4)]:
    colliders.append(box(name+'_PassageFloor',[x,-2,.69],[5.7,9.4,.22],rz(angle)))
pois['BuriedResearchHabitat'] = dict(footprint=[80,72],colliders=colliders,
    entrances=[[-20,-30,.3],[20,-30,.3]],enemies=[[-20,-18,.8],[0,2,.8],[20,-15,.8]],
    loot=[[-20,-5,3.95],[3,10,3.35],[20,-5,1]])
relay=read(ART/'broken-ridge-relay/markers-and-collision.json')
# Euler rotations in the source collision metadata are XYZ.
def euler(e):
    a,b,c=e;ca,sa,cb,sb,cc,sc=math.cos(a),math.sin(a),math.cos(b),math.sin(b),math.cos(c),math.sin(c)
    return [[cc*cb,cc*sb*sa-sc*ca,cc*sb*ca+sc*sa],[sc*cb,sc*sb*sa+cc*ca,sc*sb*ca-cc*sa],[-sb,cb*sa,cb*ca]]
pois['BrokenRidgeRelay']=dict(footprint=[80,82],
    colliders=[box(x['name'],x['center'],x['dimensions'],euler(x['rotation_euler'])) for x in relay['colliders']],
    entrances=[[0,-37,.5],[-35,-30,.3]],enemies=[[0,-12,2.3],[-23,-15,2.4],[-20,4,2.4]],
    loot=[[0,-6,2.3],[-20,4,2.5],[-33,7,2.4]])
crimson=read(ART/'crimson-containment-site/collision-manifest.json')
pois['CrimsonContainmentSite']=dict(footprint=[108,100],
    colliders=[box(x['name'],[x['matrix'][i][3] for i in range(3)],x['size'],[row[:3] for row in x['matrix'][:3]]) for x in crimson['boxes']],
    entrances=[[-32,21.3,1.8],[34,-25.7,1.8]],enemies=[[-20,-7,1.8],[21,10,1.8],[-30,26,1.9],[34,-22,1.8]],
    loot=[[-26.4,25.2,3.8],[39.6,-21.8,3.8],[2,-5,1.5]])
mass=read(ART/'broken-mass-driver/collision-proxies.json')
colliders=[box(x['name'],x['center_z_up'],x['size']) for x in mass['boxes']]
for x in mass['ramps']:
    if x.get('axis')=='Y': a,b=[x['x'],x['y0'],x['z0']],[x['x'],x['y1'],x['z1']]
    else:a,b=[x['x0'],x['y'],x['z0']],[x['x1'],x['y'],x['z1']]
    colliders.append(ramp(x['name'],a,b,x['width']))
pois['BrokenMassDriver']=dict(footprint=[120,60],colliders=colliders,
    entrances=[[-52,-17,.03],[52,-17,.03]],enemies=[[-35,-17,1.3],[25,-17,1.3],[-48,7,.55],[44,7,.3]],
    loot=[[-5,-7,1.5],[-48,7,.55],[-30,17,.3]])
spec=dict(pois=pois,manifest=read(OUT/'import-manifest.json'),normalization=read(OUT/'normalization.json'),
          textures=read(OUT/'texture-contract.json'),textureIds=read(OUT/'uploaded-textures.json'))
roughness_ids=read(OUT/'uploaded-roughness.json')
spec['roughnessIds']={a:roughness_ids['http://127.0.0.1:8766/'+b] for a,b in read(OUT/'roughness-conversion.json').items()}
(OUT/'install-spec.json').write_text(json.dumps(spec,separators=(',',':'))+'\n')
print({k:len(v['colliders']) for k,v in pois.items()})
