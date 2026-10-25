"""Reproducible Lancer calibration and image-loft definitions; writes only here."""
import json
from pathlib import Path

F = Path(__file__).resolve().parent
S = 7.2 / 1280
def x(px): return (px - 766) * S
def z(row): return (1440 - row) * S
def y(px): return (px - 770) * S
def save(name, data): (F / name).write_text(json.dumps(data, indent=2) + '\n')

save('body.json', {
    'name':'RifleAlien','body':'Lancer','importModelName':'Alien_Lancer',
    'displayName':'LANCER','height':7.2,
    'root':{'center':[0,0,z(745)],'size':[2,1,2]},
    'palette':'../../aliens/palette.json',
    'refs':{v:{'image':f'refs/tpose-{v}.png', 'studs_per_pixel':S,
               'origin_px':([766,780] if v=='top' else [770 if v=='left' else (770 if v=='back' else 766),1440]),
               'threshold':55} for v in ['front','back','left','top']}
})
segments=[]
def seg(part, axis, low, high, clip, rings=12, sides=12, region='', colour='Chitin'):
    segments.append(dict(name=part+region,part=part,region=region,axis=axis,range=[low,high],
        clip=clip,rings=max(5,round(rings*.48)),sides=sides,exponent=2.5,width_view='front',
        depth_view='left' if axis=='z' else 'top',colour=colour,paint=True,
        min_island_faces=2,cap=['start','end']))
seg('Head','z',z(331),z(260),{'x':[x(640),x(860)]},12,12)
segments[-1]['exponent']=1.65
seg('UpperTorso','z',z(455),z(306),{'x':[x(704),x(825)],'y':[y(680),y(816)]},12,12,'Neck','Flesh')
seg('UpperTorso','z',z(648),z(450),{'x':[x(642),x(897)],'y':[y(652),y(939)]},18,12)
seg('LowerTorso','z',z(796),z(640),{'x':[x(675),x(851)],'y':[y(681),y(835)]},13,12)
for side,lo,hi in [('Right',610,740),('Left',789,921)]:
    seg(side+'UpperLeg','z',z(966),z(730),{'x':[x(lo),x(hi)],'y':[y(692),y(848)]},16,12)
for side,lo,hi in [('Right',590,716),('Left',808,938)]:
    seg(side+'LowerLeg','z',z(1155),z(949),{'x':[x(lo),x(hi)],'y':[y(724),y(900)]},15,12)
for side,lo,hi in [('Right',526,698),('Left',824,999)]:
    seg(side+'Foot','z',z(1390),z(1155),{'x':[x(lo),x(hi)],'y':[y(675),y(896)]},17,12)
seg('RightUpperArm','x',x(435),x(655),{'z':[z(515),z(400)],'y':[y(710),y(865)]},12,12,colour='Flesh')
seg('LeftUpperArm','x',x(882),x(1075),{'z':[z(515),z(400)],'y':[y(710),y(865)]},12,12,colour='Flesh')
seg('LeftLowerArm','x',x(1065),x(1225),{'z':[z(525),z(430)],'y':[y(713),y(865)]},11,12)
seg('LeftHand','x',x(1220),x(1318),{'z':[z(537),z(432)],'y':[y(718),y(871)]},8,12)
seg('RightLowerArm','x',x(350),x(440),{'z':[z(550),z(430)],'y':[y(713),y(870)]},7,12,colour='Flesh')
seg('CannonHandle','x',x(131),x(431),{'z':[z(590),z(391)],'y':[y(675),y(911)]},19,12)
for spec in segments:
    if spec['axis']=='x':spec['clip'].pop('y',None)
save('segments.json',segments)
j={'Root':[0,0,z(745)],'Waist':[0,y(752),z(650)],'Neck':[x(766),y(733),z(310)]}
for side,sgn,sp,ep,wp,hp,kp,ap in [('Right',-1,644,435,113,687,659,624),('Left',1,887,1075,1223,843,864,908)]:
    j[side+'Shoulder']=[x(sp),y(791),z(472)]
    j[side+'Elbow']=[x(ep),y(787),z(477)]
    j[side+'Wrist']=[x(wp),y(790),z(500 if side=='Right' else 473)]
    j[side+'Hip']=[x(hp),y(770),z(745)]
    j[side+'Knee']=[x(kp),y(759),z(960)]
    j[side+'Ankle']=[x(ap),y(823),z(1155)]
save('joints.json',j)
save('anatomy.json',{'source':'assets/concepts/aliens-2026-10-24/lancer/notes.md and master.png',
    'left_hand_claws':5,'forward_toe_claws_per_foot':3,'dominant_crown_points':2,
    'smaller_nape_points':6,'nape_note':'Three visible points mirrored as three pairs; hidden-side topology is inferred.','bone_dorsal_spines':0,'visor_eyes':2,'back_sac_assemblies':1,
    'cannon_ribs':5,'muzzles':1,'ankle_note':'Raised hock at row 1155; low row 1324 landmark is the toe-knuckle/instep end. Foot includes metatarsal.',
    'scale_studs_per_pixel':S,'top_origin_note':'Top origin row 780; depth 435 pixels uses same 0.005625 scale as front span 1339. Side elevation wins where top-depth contours conflict.'})
