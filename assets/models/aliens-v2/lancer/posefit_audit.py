"""Read final lancer exports and write a scoped, evidence-based delivery report."""
import json
import math
import bisect
import io
import unittest
import xml.etree.ElementTree as ET
import numpy as np
import posefit as p
from anim import validate_xml, walk_slide, rotation_lerp, M


class XmlMotion:
    """Offline shortest-rotation reconstruction of this linear baked XML."""
    def __init__(self, path, clip):
        self.data=clip.data;self.duration=clip.duration;self.times=[];self.states=[]
        part_joint={part:joint for joint,(_,part) in p.JOINTS.items()}
        for frame in ET.parse(path).findall(".//Item[@class='Keyframe']"):
            self.times.append(float(frame.findtext("Properties/float[@name='Time']")));state={}
            for item in frame.findall(".//Item[@class='Pose']"):
                props=item.find('Properties');name=props.findtext("string[@name='Name']")
                if name not in part_joint:continue
                if props.findtext("token[@name='EasingStyle']")!='0':raise ValueError('XML motion reconstruction expects linear samples')
                cf=props.find("CoordinateFrame[@name='CFrame']")
                r=np.array([[float(cf.findtext(f'R{i}{j}')) for j in range(3)] for i in range(3)])
                pos=np.array([float(cf.findtext(k)) for k in ('X','Y','Z')])
                state[part_joint[name]]=(M.T@r@M,M.T@pos)
            self.states.append(state)

    def sample_times(self,fps=30):return sorted({*np.arange(0,self.duration,1/fps).tolist(),self.duration})

    def pose(self,t):
        left=max(0,bisect.bisect_right(self.times,t)-1);right=min(left+1,len(self.times)-1)
        u=0 if left==right else (t-self.times[left])/(self.times[right]-self.times[left]);pose={}
        for joint,(r,a) in self.states[left].items():
            rr,b=self.states[right][joint];angles=p.matrix_euler(rotation_lerp(r,rr,u))
            pose[joint]={'rot':angles,'pos':(a*(1-u)+b*u).tolist()} if joint=='Root' else angles
        return pose


def main():
    scene = p.Scene()
    manifest = json.loads((p.OUT / 'baseline-manifest.json').read_text())
    protected = {name: p.sha(p.F / name) == digest for name, digest in manifest.items()
                 if not name.replace('\\','/').startswith('anims/')}
    rows, clips = [], {}
    for name in p.NAMES:
        data = json.loads((p.F / 'anims' / f'{name}.json').read_text())
        clip = p.Clip(data)
        report = json.loads((p.F / 'anims' / f'{name}-report.json').read_text())
        before = json.loads((p.OUT / 'baseline' / f'{name}-report.json').read_text())
        xml = validate_xml(p.F / 'anims' / f'{name}.rbxmx', clip)
        loop_error = max(float(np.max(abs(a-b))) for a,b in zip(clip.states[0].values(),clip.states[-1].values()))
        feet = []
        for t in np.linspace(0,clip.duration,round(clip.duration*120)+1):
            pose = clip.pose(t)
            feet.append([scene.foot(pose,side)[0] for side in ('Left','Right')])
        clips[name] = {'duration':clip.duration, 'loop':data['loop'],
                       'loop_seam_error':loop_error if data['loop'] else None,
                       'markers':data.get('markers',[]), 'source_keys':len(data['keyframes']),
                       'active_joints':sorted(clip.active), 'xml_validation':xml,
                       'blender_action_validation':report['blender_action_validation'],
                       'minimum_foot_z':float(np.min(feet)),
                       'walk_slide':walk_slide(scene.meshes,scene.rig,clip,120) if name=='walk' else report['walk_slide']}
        if name=='walk':
            clips[name]['xml_reconstructed_slide_300hz']=walk_slide(scene.meshes,scene.rig,XmlMotion(p.F/'anims/walk.rbxmx',clip),300)
        for i,(spec,result,old) in enumerate(zip(data['refs'],report['pose_references'],before['pose_references'])):
            row = {'clip':name,'time':spec['time'],'view':spec['view'],'image':spec['image'],
                   'before_iou':old['iou'],'after_iou':result['iou'],
                   'pass':result['iou']>=.75,'studs_per_pixel':spec['studs_per_pixel'],
                   'origin_px':spec['origin_px'],
                   'overlay':f'../overlay-{name}-pose-{i}-{spec["view"]}.png'}
            if name=='toolHold':
                ref=p.load_reference(spec)
                mask,_=p.rasterize(scene.meshes,ref,scene.palette,clip.pose(spec['time']),scene.rig)
                baseline=json.loads((p.OUT/'baseline'/f'{name}.json').read_text())
                oldref=p.load_reference(baseline['refs'][i])
                oldmask,_=p.rasterize(scene.meshes,oldref,scene.palette,p.Clip(baseline).pose(0),scene.rig)
                row['upper_body_before_iou']=p.iou(oldmask[:810],oldref.mask[:810])
                row['upper_body_after_iou']=p.iou(mask[:810],ref.mask[:810])
                row['upper_body_region']='Original image rows 0:810; full-body score remains the primary reported score.'
            if not row['pass']:
                row['limitation'] = ('Upper-body-only overlay cannot reproduce the side sheet\'s braced legs. Root and all leg channels remain unkeyed.'
                                     if name=='toolHold' else
                                     'Best final constrained fit remained below 0.75. Walk front depicts a raised foot while the simultaneous side contact sheet depicts two grounded feet; exact constant-speed stance adds another constraint.'
                                     if name=='walk' else
                                     'Stable planted feet are shared across all attack extremes. The reference changes stance and cannon silhouette; permitting independent sole spins raised IoU but caused a 145-degree planted-foot twist, so that candidate was rejected.' if name=='attack' else 'Best final rigid, fixed-scale anatomical fit remained below 0.75; residual shape/pose disagreement is visible in the linked overlay.')
            rows.append(row)
    hold = p.Clip(json.loads((p.F/'anims/toolHold.json').read_text()))
    hold_tree=ET.parse(p.F/'anims/toolHold.rbxmx')
    inactive_parts={'HumanoidRootPart','LowerTorso','LeftUpperLeg','RightUpperLeg','LeftLowerLeg','RightLowerLeg','LeftFoot','RightFoot'}
    bad_weights=[]
    for item in hold_tree.iter('Item'):
        if item.get('class')!='Pose':continue
        props=item.find('Properties');name=props.find("string[@name='Name']").text
        if name in inactive_parts and float(props.find("float[@name='Weight']").text)!=0:bad_weights.append(name)
    import posefit_motion_checks
    regression_output=io.StringIO()
    regression=unittest.TextTestRunner(stream=regression_output).run(unittest.defaultTestLoader.loadTestsFromModule(posefit_motion_checks))
    regression_result={'pass':regression.wasSuccessful(),'tests_run':regression.testsRun,'output':regression_output.getvalue()}
    technical = (all(protected.values()) and set(hold.active)==set(p.UPPER) and not bad_weights
                 and regression.wasSuccessful()
                 and all(c['xml_validation']['pass'] and c['blender_action_validation']['pass'] for c in clips.values())
                 and all(c['loop_seam_error']==0 for c in clips.values() if c['loop'])
                 and clips['attack']['duration']==.75 and clips['attack']['markers']==[{'name':'Fire','time':.4}]
                 and clips['walk']['walk_slide']['pass'] and clips['walk']['walk_slide']['max_studs_per_second']<.3
                 and clips['walk']['xml_reconstructed_slide_300hz']['max_studs_per_second']<.3)
    audit={'technical_pass':technical,'visual_pass':all(r['pass'] for r in rows),
           'motion_regressions':regression_result,
           'protected_existing_root_files_unchanged':protected,'toolHold_inactive_weight_violations':bad_weights,
           'clips':clips,'poses':rows,
           'scope':'Only lancer/anims and new lancer/posefit*.py helpers. No Studio, uploads, commit, or model edits.',
           'scale':'Fixed turnaround calibration 7.2/1280 = 0.005625 studs/pixel. Independent image placement and Root offset fitted; no per-pose rescale.',
           'evidence_limit':'Offline XML, Blender evaluated actions and sampled numerical motion checks; native playback and mobile acceptance untested.'}
    p.write_json(p.OUT/'delivery.json',audit)
    text=['# Lancer fitted animation clips','',f'Technical delivery: **{technical}**. All full-body pose IoUs >= 0.75: **{audit["visual_pass"]}**.',
          '', 'Current `../Alien_Lancer.blend` and `../rig-Lancer.json` were used unchanged. This README lives in `anims/` to honor the narrower edit boundary; the existing body README was not edited.',
          '', '| Clip | Seconds | Loop | Marker | XML / evaluated Blender action |','|---|---:|---|---|---|']
    for name,c in clips.items():
        marker=', '.join(f'{m["name"]} @ {m["time"]:.2f}s' for m in c['markers']) or '-'
        text.append(f'| {name} | {c["duration"]:.2f} | {c["loop"]} | {marker} | {c["xml_validation"]["pass"]} / {c["blender_action_validation"]["pass"]} |')
    text += ['', '| Reference | Before IoU | Final IoU | >= 0.75 |','|---|---:|---:|---|']
    for row in rows:text.append(f'| {row["clip"]} {row["time"]:g}s {row["view"]} | {row["before_iou"]:.4f} | {row["after_iou"]:.4f} | {row["pass"]} |')
    slide=clips['walk']['walk_slide']
    xml_slide=clips['walk']['xml_reconstructed_slide_300hz']
    text+=['',f'Walk: 10 studs/s, {clips["walk"]["duration"]:.2f}s cycle. At 120 Hz, mean slide {slide["average_studs_per_second"]:.6f} studs/s, peak {slide["max_studs_per_second"]:.6f}; {slide["stance_samples"]} stance intervals. See `walk-report.json` for the independent kit 30 Hz check.',
           '',f'Reconstructed exported XML at 300 Hz: mean slide {xml_slide["average_studs_per_second"]:.6f} studs/s, peak {xml_slide["max_studs_per_second"]:.6f}; {xml_slide["stance_samples"]} stance intervals. Both are below 0.3 studs/s.',
           '', 'All loop endpoints are identical. `toolHold` authors only Waist, Neck, shoulders, elbows and wrists; the Root and six leg poses have zero exported weight.',
           '', '## Remaining visual differences','']
    for row in rows:
        if not row['pass']:text.append(f'- {row["clip"]} {row["time"]:g}s {row["view"]}: {row["limitation"]}')
    for row in rows:
        if row['clip']=='toolHold':text.append(f'- Aim {row["view"]}, separately measured upper body (rows 0:810): {row["upper_body_before_iou"]:.4f} -> {row["upper_body_after_iou"]:.4f}. This does not replace the full-body IoU.')
    text += ['', '## Replay and evidence','',
             'Use Blender 4.4 bundled Python with `-B`: `../posefit.py prepare`, `../posefit.py fit`, optional `fit --clip <name> --time <seconds> --resume --grounded` for contact refinement, then `../posefit_polish.py`, `../posefit_place.py`, `../posefit.py export`, and `../posefit_audit.py`. The export wrapper calls the unchanged `run_anim.py lancer all` and redirects its runtime/log writes into `anims/posefit/`.',
             '', f'The current {regression.testsRun} regression checks in `../posefit_motion_checks.py` passed: **{regression.wasSuccessful()}**. These run inside this audit. Fit checkpoints, initial sources, landmark restarts, calibration diagnostics and final audit are in `posefit/`. `posefit/delivery.json` is the machine-readable record. Overlays and both strips for every clip are in this folder.',
             '', 'The coupled gait checkpoint is `posefit/walk-gait-fit.json`, read by `../posefit_polish.py`. Its optional refitting helper is `../posefit_walk.py`; `upper` refines only upper-body channels after the full-cycle gait passes. See [final overlays](posefit/final-overlays.png) and [visual review](posefit/visual-review.md) for the remaining differences.',
             '', audit['evidence_limit']]
    (p.F/'anims/README-Lancer.md').write_text('\n'.join(text)+'\n',encoding='utf8')
    print(json.dumps({'technical_pass':technical,'visual_pass':audit['visual_pass'],'poses':rows,'walk_slide_120hz':slide},indent=2))
    if not technical:raise SystemExit(2)


if __name__=='__main__':main()
