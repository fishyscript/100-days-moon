"""Measure raw hull coverage at fixed calibration before mesh simplification."""
import json
from pathlib import Path
import sys
import numpy as np
from refs import load_references,BASES
from carve import voxel_hull
from geometry import write_json


def hull_ious(solid,origin,step,references):
    result={}
    for view,ref in references.items():
        right,up,forward=np.array(BASES[view]);axis=int(np.argmax(abs(forward)))
        projection=solid.any(axis=axis);visible=[a for a in range(3) if a!=axis]
        h,w=ref.mask.shape;yy,xx=np.mgrid[:h,:w]
        p=(xx[:,:,None]+.5-ref.origin_px[0])*ref.studs_per_pixel*right+(ref.origin_px[1]-yy[:,:,None]-.5)*ref.studs_per_pixel*up
        indices=np.floor((p-origin)/step).astype(int);a,b=indices[:,:,visible].transpose(2,0,1)
        valid=(a>=0)&(a<projection.shape[0])&(b>=0)&(b<projection.shape[1]);mask=np.zeros((h,w),bool)
        mask[valid]=projection[a[valid],b[valid]]
        result[view]=float((mask&ref.mask).sum()/(mask|ref.mask).sum())
    return result


if __name__=='__main__':
    root=Path(__file__).resolve().parent.parent
    for slug in sys.argv[1:] or ['scythe','brute','lancer']:
        folder=root/slug;config=json.loads((folder/'body.json').read_text());settings=json.loads((folder/'carve.json').read_text())
        refs=load_references(folder,config['refs'],config['height']);results={}
        for radius in (0,1,2):
            trial={**settings,'dilation':dict.fromkeys(refs,radius)}
            origin,solid=voxel_hull(refs,trial)
            results[str(radius)]=hull_ious(solid,origin,settings['voxel_size'],refs)
            print('RAW HULL',slug,radius,results[str(radius)],flush=True)
        write_json(folder/'carve-hull-analysis.json',{'voxel_size':settings['voxel_size'],
            'stage':'raw hull before remesh, details and palette splitting',
            'fixed_reference_raw_hull_ious_by_dilation_px':results})
