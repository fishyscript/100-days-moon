"""Independent capsule-reference fixture and end-to-end kit acceptance runner.

Usage: python -B kit/selftest.py [--quick] [--fixtures-only]. Reference geometry
is generated here without calling loft.py; build.py subsequently receives only
PNGs, segment ranges/clips, camera calibration and rig pivots (never vertices).
World axes: +X right, -Y forward, +Z up. All authored values are in studs.
"""
import argparse
import json
import math
from pathlib import Path
import subprocess
import sys
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))


def fixture():
    import numpy as np
    from geometry import Mesh,write_json
    from compare import Camera,rasterize
    from refs import write_png,Reference
    from rig import JOINTS
    folder=HERE.parent/'_selftest';(folder/'refs').mkdir(parents=True,exist_ok=True)
    (folder/'anims').mkdir(exist_ok=True)
    palette={'Chitin':[43,35,38]}
    # Each tuple: part, long axis, limits, other-axis centre, cross radii, cap length.
    shapes=[('LowerTorso','z',[2.75,3.95],[0,0],[.7,.4],.25),
            ('UpperTorso','z',[3.55,5.55],[0,0],[.8,.42],.3),
            ('Head','z',[5.3,6.5],[0,0],[.5,.42],.35)]
    pivots={'Root':[0,0,3.2],'Waist':[0,0,3.65],'Neck':[0,0,5.4]}
    for side,sign in [('Left',-1),('Right',1)]:
        for label,limits,radii in [('UpperArm',[.65,1.9],[.24,.24]),('LowerArm',[1.6,2.8],[.22,.22]),('Hand',[2.55,3.25],[.24,.21])]:
            shapes.append((side+label,'x',sorted([sign*v for v in limits]),[0,4.9],radii,.18))
        for label,limits,radii,cap,cy in [('UpperLeg',[1.55,3.15],[.29,.32],.2,0),('LowerLeg',[.3,1.85],[.27,.28],.18,0),('Foot',[0,.6],[.3,.46],.16,-.14)]:
            shapes.append((side+label,'z',limits,[sign*.43,cy],radii,cap))
        pivots.update({side+'Shoulder':[sign*.73,0,4.9],side+'Elbow':[sign*1.75,0,4.9],side+'Wrist':[sign*2.65,0,4.9],
                       side+'Hip':[sign*.43,0,3.0],side+'Knee':[sign*.43,0,1.7],side+'Ankle':[sign*.43,0,.45]})
    joints={name:{'part0':p0,'part1':p1,'position':pivots[name]} for name,(p0,p1) in JOINTS.items()}
    source=[];segments=[]
    # Dense elliptical capsules; cap profile is analytic, independent of image lofts.
    for part,axis,limits,center,radii,cap in shapes:
        start,end=limits;long='xyz'.index(axis);cross=[0,1] if axis=='z' else [1,2]
        stations=np.unique(np.r_[np.linspace(start,start+cap,13)[1:],np.linspace(start+cap,end-cap,9),np.linspace(end-cap,end,13)[:-1]])
        sides=40;verts=[]
        for value in stations:
            factor=1.
            if value<start+cap:factor=math.sqrt(max(0,1-((value-start-cap)/cap)**2))
            elif value>end-cap:factor=math.sqrt(max(0,1-((value-end+cap)/cap)**2))
            for angle in np.arange(sides)*2*np.pi/sides:
                p=np.zeros(3);p[long]=value;p[cross]=np.array(center)+np.array(radii)*[math.cos(angle)*factor,math.sin(angle)*factor];verts.append(p)
        faces=[]
        for j in range(len(stations)-1):
            for i in range(sides):k=(i+1)%sides;faces.append((j*sides+i,j*sides+k,(j+1)*sides+k,(j+1)*sides+i))
        for end_value,ring,last in [(start,0,False),(end,len(stations)-1,True)]:
            p=np.zeros(3);p[long]=end_value;p[cross]=center;pole=len(verts);verts.append(p)
            for i in range(sides):
                a,b=ring*sides+i,ring*sides+(i+1)%sides
                faces.append((a,b,pole) if last else (b,a,pole))
        source.append(Mesh(verts,faces,part,'Chitin',f'Fixture_{part}'))
        if axis=='z':clip={'x':[center[0]-radii[0],center[0]+radii[0]]}
        else:clip={'z':[center[1]-radii[1],center[1]+radii[1]],'y':[-radii[0],radii[0]]}
        segments.append({'name':part,'part':part,'axis':axis,'range':limits,'rings':13,'sides':12,'exponent':2,
                         'width_view':'front','depth_view':'left' if axis=='z' else 'top','clip':clip,
                         'offset':[0,0,0],'colour':'Chitin','cap':['start','end']})
    refs={}
    for view in ('front','back','left','top'):
        origin=[200,200] if view=='top' else [200,370]
        camera=Camera.from_spec({'view':view,'width':400,'height':400,'studs_per_pixel':.02,'origin_px':origin})
        mask,rgb=rasterize(source,camera,palette)
        write_png(folder/'refs'/f'{view}.png',rgb)
        refs[view]={'image':f'refs/{view}.png','center_px':200}
        if view=='top':refs[view].update(studs_per_pixel=.02,origin_px=origin)
    metadata={'name':'SyntheticAlien','body':'Selftest','importModelName':'Alien_Selftest','displayName':'SYNTHETIC MANNEQUIN','height':6.5,
              'root':{'center':[0,0,3.2],'size':[1,.7,1]},'refs':refs,'palette':'../../aliens/palette.json'}
    write_json(folder/'body.json',metadata);write_json(folder/'segments.json',segments);write_json(folder/'joints.json',pivots)
    (folder/'build.py').write_text('''"""Image-only self-test reconstruction. No reference mesh is imported."""
import json


def build(ctx):
    ctx.loft_segments()
    joints = json.loads((ctx.folder / 'joints.json').read_text())
    for name, position in joints.items():
        ctx.joint(name, position)
''',encoding='utf8')
    # The attack pose uses several joints and root translation, and has a marker
    # between authored key times. Reference pixels are independently posed below.
    attack_pose={'Root':{'rot':[0,0,0],'pos':[0,-.05,-.08]},'Waist':[12,0,0],
                 'RightShoulder':[20,55,0],'RightElbow':[0,35,0],'LeftShoulder':[-10,-25,0],'Neck':[-12,0,0]}
    # A separate explicit hierarchy implementation is intentional in the fixture:
    # a sign/order mistake in rig.pose_matrices must not change both test sides.
    def fixture_matrix(rot):
        x,y,z=np.radians(rot)
        rx=np.array([[1,0,0],[0,math.cos(x),-math.sin(x)],[0,math.sin(x),math.cos(x)]])
        ry=np.array([[math.cos(y),0,math.sin(y)],[0,1,0],[-math.sin(y),0,math.cos(y)]])
        rz=np.array([[math.cos(z),-math.sin(z),0],[math.sin(z),math.cos(z),0],[0,0,1]])
        return rz@ry@rx
    transforms={'HumanoidRootPart':(np.eye(3),np.zeros(3))};posed=[]
    for name,(p0,p1) in JOINTS.items():
        value=attack_pose.get(name,[0,0,0]);rot=value.get('rot',[0,0,0]) if isinstance(value,dict) else value
        offset=np.array(value.get('pos',[0,0,0])) if isinstance(value,dict) else np.zeros(3)
        parent_r,parent_t=transforms[p0];local=fixture_matrix(rot);pivot=np.array(pivots[name])
        transforms[p1]=(parent_r@local,parent_t+parent_r@(pivot+offset-local@pivot))
    for mesh in source:
        rot,offset=transforms[mesh.part]
        posed.append(Mesh(mesh.vertices@rot.T+offset,mesh.faces,mesh.part,mesh.colour,mesh.name))
    cam=Camera.from_spec({'view':'left','width':400,'height':400,'studs_per_pixel':.02,'origin_px':[200,370]})
    _,rgb=rasterize(posed,cam,palette);write_png(folder/'refs'/'attack-left.png',rgb)
    attack={'schema':'alien-anim-1','body':'Selftest','clip':'attack','loop':False,'priority':'Action',
            'keyframes':[{'time':0.,'easing':'Cubic','direction':'InOut','joints':{}},
                         {'time':.4,'easing':'Linear','direction':'InOut','joints':attack_pose},
                         {'time':.6,'easing':'Linear','direction':'InOut','joints':attack_pose},
                         {'time':1.,'easing':'Cubic','direction':'Out','joints':{name:([0,0,0] if name!='Root' else {'rot':[0,0,0],'pos':[0,0,0]}) for name in attack_pose}}],
            'markers':[{'name':'Strike','time':.42}],
            'refs':[{'time':.42,'image':'../refs/attack-left.png','view':'left','studs_per_pixel':.02,'origin_px':[200,370]}]}
    write_json(folder/'anims'/'attack.json',attack)
    # Actual cyclic two-foot gait: solve a two-link chain to keep each planted
    # ankle moving +Y relative to the root while world travel is -Y. Swing lifts
    # the other foot. Dense keys avoid interpolation-dependent slip in the fixture.
    speed=.6;duration=1.;keys=[]
    l1,l2=1.3,1.25;hip_z=2.9;ankle_z=.45
    for t in np.linspace(0,duration,61):
        pose={'Root':{'rot':[0,0,0],'pos':[0,0,hip_z-3.]}}
        for side,phase in [('Left',0.),('Right',.5)]:
            p=(t+phase)%1.
            if p<.5:y=-speed*.25+speed*p;lift=0.
            else:
                q=(p-.5)*2;y=speed*.25-speed*.5*q;lift=.28*math.sin(math.pi*q)
            # Coordinates down from the hip: y=l1*sin(h)+l2*sin(h+k).
            down=hip_z-(ankle_z+lift)
            cosine=np.clip((y*y+down*down-l1*l1-l2*l2)/(2*l1*l2),-1,1)
            knee=math.acos(float(cosine));hip=math.atan2(y,down)-math.atan2(l2*math.sin(knee),l1+l2*math.cos(knee))
            pose[side+'Hip']=[math.degrees(hip),0,0];pose[side+'Knee']=[math.degrees(knee),0,0]
            pose[side+'Ankle']=[-math.degrees(hip+knee),0,0]
            # Mild arm swing (about Z because arms extend along X in the rest pose).
            pose[side+'Shoulder']=[0,0,10*math.sin(2*math.pi*(t+phase))]
        keys.append({'time':float(t),'easing':'Linear','direction':'InOut','joints':pose})
    walk={'schema':'alien-anim-1','body':'Selftest','clip':'walk','loop':True,'priority':'Movement','walkSpeed':speed,
          'stanceHeight':.06,'keyframes':keys,'markers':[]}
    write_json(folder/'anims'/'walk.json',walk)
    write_json(folder/'fixture-manifest.json',{'reference_generator':'kit/selftest.py analytic capsule generator; no loft calls',
        'reference_triangles':sum(len(m.triangles()) for m in source),'parts':len(source),
        'images_only_reconstruction':True,'attack_pose_time':.42,'walk_speed':speed})
    print('SYNTHETIC FIXTURES READY',folder,flush=True)


def main():
    from run import launch
    parser=argparse.ArgumentParser();parser.add_argument('--quick',action='store_true');parser.add_argument('--fixtures-only',action='store_true')
    opts=parser.parse_args();folder=HERE.parent/'_selftest';folder.mkdir(parents=True,exist_ok=True)
    code=launch(__file__,folder,['--inside-fixture'],'fixture.log')
    if code or opts.fixtures_only:return code
    cmds=[[sys.executable,'-B',str(HERE/'run.py'),'_selftest',*(['--quick'] if opts.quick else [])],
          [sys.executable,'-B',str(HERE/'run_anim.py'),'_selftest','all']]
    results=[launch(HERE/'test_blender.py',folder,[],'blender-regressions.log')]
    for cmd in cmds: results.append(subprocess.run(cmd).returncode)
    # Run artifact assertions in Blender's bundled Python (host numpy is optional).
    py=Path(r'C:\Program Files\Blender Foundation\Blender 4.4\4.4\python\bin\python.exe')
    with (folder/'tests.log').open('w',encoding='utf8') as log:
        result=subprocess.run([str(py),'-B','-m','unittest','discover','-s',str(HERE),'-p','test_*.py','-v'],stdout=log,stderr=subprocess.STDOUT)
    print((folder/'tests.log').read_text(encoding='utf8'))
    results.append(result.returncode)
    report={'pass':not any(results),'exit_codes':results}
    for filename,key in [('compare.json','comparison'),('mesh-report-Selftest.json','mesh'),('anims/walk-report.json','walk'),('anims/attack-report.json','attack')]:
        path=folder/filename
        if path.exists():report[key]=json.loads(path.read_text())
    (folder/'selftest-results.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf8')
    print('SELFTEST', 'PASS' if report['pass'] else 'FAIL',flush=True)
    return 0 if report['pass'] else 1


if __name__=='__main__':
    if '--inside-fixture' in sys.argv:fixture()
    else:sys.exit(main())
