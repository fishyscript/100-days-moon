"""Fixed-scale reference diagnostics; never rescales a pose to its bounding box."""
import json
import numpy as np
import posefit as p
from refs import _components


def main():
    config=json.loads((p.F/'body.json').read_text())
    result={}
    for view in ('front','left'):
        spec=config['refs'][view]
        r=p.Reference.load(p.F/spec['image'],view,**{k:v for k,v in spec.items() if k!='image'})
        # Only the first 170 rows of the head silhouette: a taller crop would
        # accidentally include the extended T-pose arm or raised aim cannon.
        def width(ref):
            mask=ref.mask[:ref.bbox[1]+170]
            components=[c for c in _components(mask) if min(y for y,x in c)<=ref.bbox[1]+10]
            head=max(components,key=len);x=[x for y,x in head]
            return max(x)-min(x)+1
        rest_width=width(r)
        result[view]={'studs_per_pixel':r.studs_per_pixel,'turnaround_head_crown_width_px':rest_width,'poses':{}}
        for name in p.NAMES:
            d=json.loads((p.OUT/'baseline'/f'{name}.json').read_text())
            for rs in d['refs']:
                if rs['view']!=view:continue
                q=p.load_reference(rs);w=width(q)
                result[view]['poses'][rs['image']]={'head_crown_width_px':w,'ratio_to_turnaround':w/rest_width}
    result['interpretation']='Head crown envelopes are a scale sanity check, not an estimator: rotation, drawn proportions and partial occlusion change their widths. The reference montage also compares torso proportions. Every fit retains the exact turnaround scale; no crouched or airborne image is stretched to standing height.'
    result['visual_torso_check']='Turnaround, idle and aim show a similar neck-to-pelvis span at this scale; walk/crouch/fall foreshortening and independent drawing differences remain. These are not calibrated multiview photographs.'
    p.write_json(p.OUT/'scale-diagnostics.json',result)
    print(json.dumps(result,indent=2))


if __name__=='__main__':main()
