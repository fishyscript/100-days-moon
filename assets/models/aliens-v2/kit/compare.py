"""Orthographic triangle rasterization for rest/posed silhouette and palette checks.

Image arrays are top-down; sample centres are col+.5,row+.5. Camera forward
points into the scene and the smallest forward depth wins. No Blender render
engine is involved. Poses deform rest-world vertices about rig joint pivots.
"""
from dataclasses import dataclass
from pathlib import Path
import numpy as np
from geometry import transform_points,write_json
from refs import BASES,write_png
from rig import pose_matrices


@dataclass
class Camera:
    width: int
    height: int
    right: np.ndarray
    up: np.ndarray
    forward: np.ndarray
    studs_per_pixel: float
    origin_px: np.ndarray
    target: np.ndarray

    @classmethod
    def from_spec(cls,spec):
        if 'view' in spec:
            right,up,forward=np.array(BASES[spec['view']],float)
        else:
            forward=np.array(spec['direction'],float);forward/=np.linalg.norm(forward)
            up=np.array(spec.get('up',[0,0,1]),float)
            right=np.cross(forward,up);right/=np.linalg.norm(right);up=np.cross(right,forward)
        w,h=int(spec.get('width',800)),int(spec.get('height',800))
        scale=float(spec['studs_per_pixel'])
        if w<=0 or h<=0 or scale<=0 or not np.isfinite([*right,*up,*forward,scale]).all(): raise ValueError('invalid camera')
        return cls(w,h,right,up,forward,scale,np.array(spec.get('origin_px',[w/2,h/2]),float),np.array(spec.get('target',[0,0,0]),float))

    @classmethod
    def from_reference(cls,ref):
        right,up,forward=np.array(BASES[ref.view],float)
        h,w=ref.mask.shape
        return cls(w,h,right,up,forward,ref.studs_per_pixel,ref.origin_px.copy(),np.zeros(3))

    def project(self,vertices):
        p=np.asarray(vertices)-self.target
        return np.column_stack((self.origin_px[0]+p@self.right/self.studs_per_pixel,
                                self.origin_px[1]-p@self.up/self.studs_per_pixel,p@self.forward))


def posed_vertices(mesh,pose,rig):
    if not pose: return mesh.vertices
    matrices=pose_matrices(rig['joints'],pose)
    part=mesh.part
    if part not in matrices:
        e=rig.get('equipment')
        if not e or part!=e['handleName']: raise ValueError(f'unowned pose mesh {mesh.name}')
        part=e['limb']
    return transform_points(mesh.vertices,matrices[part])


def rasterize(meshes,camera,palette,pose=None,rig=None,background=(220,220,220)):
    """Return (mask, RGB); accepts Camera, Reference, or a camera spec dictionary."""
    if isinstance(camera,dict): camera=Camera.from_spec(camera)
    elif not isinstance(camera,Camera): camera=Camera.from_reference(camera)
    w,h=camera.width,camera.height
    depth=np.full((h,w),np.inf)
    rgb=np.empty((h,w,3),np.uint8);rgb[:]=background
    for mesh in meshes:
        projected=camera.project(posed_vertices(mesh,pose,rig))
        colour=np.array(palette[mesh.colour],np.uint8)
        for tri in mesh.triangles():
            a,b,c=projected[tri]
            x0=max(0,int(np.floor(min(a[0],b[0],c[0]))));x1=min(w,int(np.ceil(max(a[0],b[0],c[0]))))
            y0=max(0,int(np.floor(min(a[1],b[1],c[1]))));y1=min(h,int(np.ceil(max(a[1],b[1],c[1]))))
            if x0>=x1 or y0>=y1: continue
            denom=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(denom)<1e-12: continue
            yy,xx=np.mgrid[y0:y1,x0:x1];xx=xx+.5;yy=yy+.5
            wa=((b[1]-c[1])*(xx-c[0])+(c[0]-b[0])*(yy-c[1]))/denom
            wb=((c[1]-a[1])*(xx-c[0])+(a[0]-c[0])*(yy-c[1]))/denom
            wc=1-wa-wb;z=wa*a[2]+wb*b[2]+wc*c[2]
            inside=(wa>=-1e-9)&(wb>=-1e-9)&(wc>=-1e-9)
            target=depth[y0:y1,x0:x1];visible=inside&(z<target)
            target[visible]=z[visible];rgb[y0:y1,x0:x1][visible]=colour
    return np.isfinite(depth),rgb


def comparison(ref,build_mask,build_rgb,folder,tag):
    folder=Path(folder);folder.mkdir(parents=True,exist_ok=True)
    if ref.mask.shape!=build_mask.shape: raise ValueError('comparison resolution mismatch')
    intersection=int((ref.mask&build_mask).sum());union=int((ref.mask|build_mask).sum())
    overlay=np.full((*ref.mask.shape,3),220,np.uint8)
    overlay[ref.mask&~build_mask]=[240,55,55]
    overlay[build_mask&~ref.mask]=[0,220,240]
    overlay[build_mask&ref.mask]=[110,110,110]
    write_png(folder/f'overlay-{tag}.png',overlay)
    write_png(folder/f'compare-{tag}.png',np.concatenate([ref.rgb,build_rgb],axis=1))
    return {'iou':intersection/union if union else 0,'intersection_pixels':intersection,'union_pixels':union,
            'reference_pixels':int(ref.mask.sum()),'build_pixels':int(build_mask.sum()),'calibration':ref.calibration()}


def compare_views(meshes,references,palette,folder,pose=None,rig=None):
    results={}
    for view,ref in references.items():
        mask,rgb=rasterize(meshes,ref,palette,pose,rig)
        results[view]=comparison(ref,mask,rgb,folder,view)
    write_json(Path(folder)/'compare.json',{'views':results})
    return results


def contact_sheet(images,path,columns=2):
    """Tile already-rendered RGB images without rescaling their pixels."""
    h=max(a.shape[0] for a in images);w=max(a.shape[1] for a in images)
    out=np.full((((len(images)+columns-1)//columns)*h,columns*w,3),220,np.uint8)
    for i,a in enumerate(images):
        y,x=(i//columns)*h,(i%columns)*w
        out[y:y+a.shape[0],x:x+a.shape[1]]=a[:,:,:3]
    write_png(path,out)
