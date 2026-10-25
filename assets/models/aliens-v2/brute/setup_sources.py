"""Measured reference calibration and rigid segment cuts. Writes only this folder."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
S = 7.6 / 1000
def x(px): return round((px - 997) * S, 6)
def z(py): return round((1072 - py) * S, 6)
def save(name, data): (HERE / name).write_text(json.dumps(data, indent=2) + '\n')

body = dict(name='BruteAlien', body='Brute', importModelName='Alien_Brute',
            displayName='BRUTE ALIEN', height=7.6,
            root=dict(center=[0,0,z(690)],size=[2,1,2]),palette='../../aliens/palette.json',
            refs={})
for view, center in [('front',997),('back',1001),('left',1017)]:
    body['refs'][view] = dict(image=f'refs/{view}.png',studs_per_pixel=S,
                              origin_px=[center,1072],threshold=65)
body['refs']['top']=dict(image='refs/top.png',studs_per_pixel=S,origin_px=[997,600],threshold=65)
save('body.json',body)

segments=[]
def seg(part,axis,span,clip,colour,rings=9,sides=12):
    segments.append(dict(name=part,part=part,axis=axis,range=span,clip=clip,
        rings=rings,sides=sides,exponent=2.2,width_view='front',
        depth_view='left' if axis=='z' else 'top',colour=colour,paint=False,cap=['start','end']))
seg('Head','z',[z(333),z(155)],{'x':[x(915),x(1080)],'y':[-2.3,-.78]},'ChitinLight',10)
seg('UpperTorso','z',[z(624),z(164)],{'x':[x(800),x(1194)],'y':[-1.7,1.6]},'Chitin',12)
seg('LowerTorso','z',[z(770),z(610)],{'x':[x(891),x(1103)],'y':[-1.45,1.02]},'Flesh',8)
for side,cols in [('Right',(826,602,296,148)),('Left',(1167,1390,1688,1807))]:
    sh,el,wr,tip=cols
    for part,a,b,colour,rings in [('UpperArm',sh,el,'Flesh',9),('LowerArm',el,wr,'Flesh',12),('Hand',wr,tip,'Flesh',6)]:
        seg(side+part,'x',sorted([x(a),x(b)]),{'z':[z(470),z(205)],'y':[-.9,1.65]},colour,rings,8)
for side,span in [('Right',(710,969)),('Left',(1028,1282))]:
    for part,lo,hi,rings in [('UpperLeg',805,632,9),('LowerLeg',958,805,10),('Foot',1071,958,8)]:
        seg(side+part,'z',[0 if lo==1071 else z(lo),z(hi)],
            {'x':[x(span[0]),x(span[1])],'y':[-1.55,.80] if part=='Foot' else [-1.1,.85]},
            'Chitin' if part!='UpperLeg' else 'Flesh',rings,8)
save('segments.json',segments)
joints={'Root':body['root']['center'],'Waist':[0,0,z(624)],'Neck':[0,-.95,z(354)]}
for side,sh,el,wr,hip,knee,ankle in [('Right',826,602,296,878,856,817),('Left',1167,1390,1688,1114,1136,1175)]:
    for name,xx,yy,zz in [('Shoulder',sh,0,365),('Elbow',el,0,379),('Wrist',wr,0,385),
                           ('Hip',hip,0,690),('Knee',knee,-.53,805),('Ankle',ankle,.02,957)]:
        joints[side+name]=[x(xx),yy,z(zz)]
save('joints.json',joints)
