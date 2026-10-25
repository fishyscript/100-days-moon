"""Local reference fitting; fast GDI triangle masks, never a replacement gate.

The kit's full-resolution numpy renderer produces the final reported IoUs.
Windows GDI rasterizes into a private memory bitmap; no app/window is opened.
"""
import ctypes as C
import json,math,sys,time
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from rig import pose_matrices
from geometry import transform_points
from refs import Reference,read_png,write_png
from anim import Clip

g=C.WinDLL('gdi32');g.CreateCompatibleDC.restype=C.c_void_p;g.CreateDIBSection.restype=C.c_void_p
g.CreateDIBSection.argtypes=[C.c_void_p,C.c_void_p,C.c_uint,C.POINTER(C.c_void_p),C.c_void_p,C.c_uint]
g.SelectObject.argtypes=[C.c_void_p,C.c_void_p];g.SelectObject.restype=C.c_void_p
g.CreateSolidBrush.argtypes=[C.c_uint];g.CreateSolidBrush.restype=C.c_void_p
g.GetStockObject.argtypes=[C.c_int];g.GetStockObject.restype=C.c_void_p
g.SetPolyFillMode.argtypes=[C.c_void_p,C.c_int]
g.PolyPolygon.argtypes=[C.c_void_p,C.c_void_p,C.c_void_p,C.c_int]
class Header(C.Structure):
    _fields_=[('size',C.c_uint),('width',C.c_int),('height',C.c_int),('planes',C.c_ushort),('bits',C.c_ushort),('compression',C.c_uint),('image_size',C.c_uint),('xppm',C.c_int),('yppm',C.c_int),('used',C.c_uint),('important',C.c_uint)]
class MaskRaster:
    def __init__(self,size=256):
        self.size=size;self.dc=g.CreateCompatibleDC(None);p=C.c_void_p()
        h=Header(C.sizeof(Header),size,-size,1,32,0,size*size*4,0,0,0,0)
        self.bmp=g.CreateDIBSection(self.dc,C.byref(h),0,C.byref(p),None,0)
        if not self.bmp:raise RuntimeError('GDI bitmap unavailable')
        g.SelectObject(self.dc,self.bmp);g.SelectObject(self.dc,g.CreateSolidBrush(0xFFFFFF));g.SelectObject(self.dc,g.GetStockObject(8));g.SetPolyFillMode(self.dc,2)
        self.a=np.ctypeslib.as_array((C.c_ubyte*(size*size*4)).from_address(p.value)).reshape(size,size,4)
    def draw(self,triangles):
        self.a[:]=0
        pts=np.rint(triangles).astype(np.int32)
        area=(pts[:,1,0]-pts[:,0,0])*(pts[:,2,1]-pts[:,0,1])-(pts[:,1,1]-pts[:,0,1])*(pts[:,2,0]-pts[:,0,0])
        pts[area<0]=pts[area<0,::-1]
        pts=np.ascontiguousarray(pts);counts=np.full(len(pts),3,np.int32)
        g.PolyPolygon(self.dc,pts.ctypes.data,counts.ctypes.data,len(pts))
        g.GdiFlush()
        return self.a[:,:,0]>0
    def polygons(self,polygons):
        self.a[:]=0
        polys=[np.rint(p).astype(np.int32) for p in polygons if len(p)>2]
        pts=np.ascontiguousarray(np.concatenate(polys));counts=np.array([len(p) for p in polys],np.int32)
        g.PolyPolygon(self.dc,pts.ctypes.data,counts.ctypes.data,len(polys));g.GdiFlush()
        return self.a[:,:,0]>0

def hull(points):
    p=np.unique(np.round(points,4),axis=0)
    if len(p)<3:return p
    def cross(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
    lo=[];hi=[]
    for a in p:
        while len(lo)>=2 and cross(lo[-2],lo[-1],a)<=0:lo.pop()
        lo.append(a)
    for a in p[::-1]:
        while len(hi)>=2 and cross(hi[-2],hi[-1],a)<=0:hi.pop()
        hi.append(a)
    return np.array(lo[:-1]+hi[:-1])

class Fitter:
    def __init__(self):
        self.rig=json.loads((F/'rig-Lancer.json').read_text())
        self.meshes=json.loads((F/'.runtime/mesh-cache.json').read_text())
        self.groups={}
        for m in self.meshes:
            p='RightLowerArm' if m['part']=='CannonHandle' else m['part']
            self.groups.setdefault(p,[]).append(np.array(m['vertices'])[np.array(m['faces'])])
        self.groups={p:np.concatenate(v) for p,v in self.groups.items()}
        self.components=[]
        for m in self.meshes:
            v=np.array(m['vertices']);parents=list(range(len(v)))
            def root(x):
                while parents[x]!=x:parents[x]=parents[parents[x]];x=parents[x]
                return x
            for a,b,c in m['faces']:
                ra=root(a);parents[root(b)]=ra;parents[root(c)]=ra
            comp={}
            for i in range(len(v)):comp.setdefault(root(i),[]).append(i)
            for ids in comp.values():
                if len(ids)>2:self.components.append(('RightLowerArm' if m['part']=='CannonHandle' else m['part'],v[ids]))
        self.raster=MaskRaster(256)
    def reference(self,spec):
        name=Path(spec['image']).stem;path=F/'.runtime'/f'{name}-mask.npy'
        if path.exists():mask=np.load(path)
        else:
            rgb=read_png(F/'anims'/spec['image'])[::6,::6]
            r=Reference.from_rgb(rgb,spec['view'],studs_per_pixel=spec['studs_per_pixel']*6,origin_px=np.array(spec['origin_px'])/6,threshold=spec.get('threshold',55))
            mask=r.mask;np.save(path,mask)
        return mask
    def draw(self,pose,spec):
        matrices=pose_matrices(self.rig['joints'],pose);polys=[]
        for part,v in self.components:
            pts=transform_points(v,matrices[part])
            a=0 if spec['view']=='front' else 1
            polys.append(hull(np.stack((spec['origin_px'][0]+pts[:,a]/spec['studs_per_pixel'],spec['origin_px'][1]-pts[:,2]/spec['studs_per_pixel']),axis=1)/6))
        return self.raster.polygons(polys)
    def score(self,p,specs,masks):
        scores=[]
        for spec,m in zip(specs,masks):
            b=self.draw(p,spec);scores.append(float(np.sum(b&m)/max(1,np.sum(b|m))))
        return float(np.mean(scores)),scores

def optimize(fit,pose,specs,params,rounds=5):
    masks=[fit.reference(s) for s in specs];p=json.loads(json.dumps(pose))
    best,scores=fit.score(p,specs,masks);print('initial',best,scores,flush=True)
    def get(name,axis):
        if name=='origin':return [s['origin_px'][axis] for s in specs]
        if name=='RootPos':return p['Root']['pos'][axis]
        if name=='Root':return p['Root']['rot'][axis]
        return p.setdefault(name,[0,0,0])[axis]
    def setv(name,axis,v):
        if name=='origin':
            for s,x in zip(specs,v):s['origin_px'][axis]=x
        elif name=='RootPos':p['Root']['pos'][axis]=v
        elif name=='Root':p['Root']['rot'][axis]=v
        else:p[name][axis]=v
    for scale in [1,.5,.25,.12][:rounds]:
        for sweep in range(3):
            changed=False
            for name,axis,step in params:
                old=get(name,axis);value=old
                for sign in [-1,1]:
                    new=[v+sign*step*scale for v in old] if name=='origin' else old+sign*step*scale
                    setv(name,axis,new);score,ss=fit.score(p,specs,masks)
                    if score>best+.0001:best=score;value=new;scores=ss;changed=True
                setv(name,axis,value)
            print('fit',scale,sweep,round(best,5),scores,flush=True)
            if not changed:break
    return p,specs,scores

if __name__=='__main__':
    fit=Fitter();names=sys.argv[1:] or ['idle','attack','jump','fall','toolHold']
    output=json.loads((F/'pose-fits.json').read_text()) if (F/'pose-fits.json').exists() else {}
    for name in names:
        data=json.loads((F/'anims'/f'{name}.json').read_text());clip=Clip(data)
        # Each observed pose gets its own fitted rigid state. Export timing and
        # layering are reconciled by apply_fits.py, not by this score helper.
        batches=[data['refs']] if name in ('idle','toolHold') else [[r] for r in data['refs']]
        for batch in batches:
            pose=clip.pose(batch[0]['time'])
            params=[('origin',0,45),('Root',0,8),('RootPos',2,.18),('Waist',0,8),('Neck',0,8),
                ('RightShoulder',1,12),('RightShoulder',2,12),('RightElbow',1,12),
                ('LeftShoulder',1,12),('LeftShoulder',2,15),('LeftElbow',1,15),('LeftElbow',2,12),('LeftWrist',0,15)]
            if name not in ('idle','toolHold'):
                params += [(s+j,0,12) for s in ['Left','Right'] for j in ['Hip','Knee','Ankle']]
            if name=='toolHold':params=[x for x in params if x[0] not in ['Root','RootPos']]
            p,rs,sc=optimize(fit,pose,batch,params)
            tag=f"{name}-{batch[0]['time']}";output[tag]={'clip':name,'time':batch[0]['time'],'pose':p,'refs':rs,'approximate_ious':sc}
            for i,s in enumerate(rs):
                m=fit.reference(s);b=fit.draw(p,s);im=np.full((256,256,3),220,np.uint8);im[m&b]=110;im[m&~b]=[240,55,55];im[b&~m]=[0,220,240]
                write_png(F/'.runtime'/f'fit-{tag}-{i}.png',im)
            (F/'pose-fits.json').write_text(json.dumps(output,indent=2)+'\n')
            print('DONE',tag,sc,flush=True)
