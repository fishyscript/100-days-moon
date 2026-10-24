"""PNG silhouettes and orthographic calibration, with top-down image rows.

Pixel coordinates denote edges: pixel (column,row) has centre (col+.5,row+.5).
For an upright view, bbox bottom edge is z=0 and bbox height is height studs.
The top view has no ground/height axis: it requires studs_per_pixel or an
explicit span_studs (depth of mask), with origin_px or center_y_px locating y=0.

Camera right = forward cross up. Front forward +Y, up +Z => right +X;
back forward -Y => right -X. Left camera sits at -X, forward +X => right +Y,
so a character facing -Y faces image LEFT. Top forward -Z, up +Y => right +X;
the character's front -Y is image bottom. These are projection bases, not
the Roblox axis conversion (which lives in anim.py).
"""
from collections import deque
from dataclasses import dataclass
from pathlib import Path
import struct
import zlib
import numpy as np

BASES = {
    'front': ((1,0,0),(0,0,1),(0,1,0)),
    'back': ((-1,0,0),(0,0,1),(0,-1,0)),
    'left': ((0,1,0),(0,0,1),(1,0,0)),
    'right': ((0,-1,0),(0,0,1),(-1,0,0)),
    'top': ((1,0,0),(0,1,0),(0,0,-1)),
}


def read_png(path):
    """Read common 8-bit non-interlaced PNGs without external imaging libraries."""
    data = Path(path).read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(f'not PNG: {path}')
    pos=8; payload=[]; palette=None; alpha=None
    while pos < len(data):
        n = struct.unpack('>I',data[pos:pos+4])[0]
        tag,chunk = data[pos+4:pos+8],data[pos+8:pos+8+n]
        if zlib.crc32(tag+chunk)&0xffffffff != struct.unpack('>I',data[pos+8+n:pos+12+n])[0]:
            raise ValueError('PNG CRC mismatch')
        if tag==b'IHDR':
            w,h,bits,kind,_,_,interlace=struct.unpack('>IIBBBBB',chunk)
        elif tag==b'IDAT': payload.append(chunk)
        elif tag==b'PLTE': palette=np.frombuffer(chunk,np.uint8).reshape(-1,3)
        elif tag==b'tRNS': alpha=np.frombuffer(chunk,np.uint8)
        pos += n+12
        if tag==b'IEND': break
    if bits!=8 or interlace:
        # bpy supports PNG variants beyond the deliberately small reader.
        import bpy
        img=bpy.data.images.load(str(Path(path).resolve()),check_existing=False)
        try:
            # Non-Color avoids linearizing the PNG's numeric sRGB values.
            img.colorspace_settings.name='Non-Color'
            a=np.array(img.pixels[:]).reshape(img.size[1],img.size[0],4)[::-1]
            return np.clip(a[:,:,:3]*a[:,:,3:]+(220/255)*(1-a[:,:,3:]),0,1).__mul__(255).round().astype(np.uint8)
        finally: bpy.data.images.remove(img)
    channels={0:1,2:3,3:1,4:2,6:4}.get(kind)
    if not channels: raise ValueError('unsupported PNG colour type')
    raw=np.frombuffer(zlib.decompress(b''.join(payload)),np.uint8).reshape(h,w*channels+1)
    out=np.zeros((h,w*channels),np.uint8)
    for y in range(h):
        filt=int(raw[y,0]); row=raw[y,1:]
        if filt==0: out[y]=row; continue
        for x in range(w*channels):
            a=int(out[y,x-channels]) if x>=channels else 0
            b=int(out[y-1,x]) if y else 0
            c=int(out[y-1,x-channels]) if y and x>=channels else 0
            if filt==1: pred=a
            elif filt==2: pred=b
            elif filt==3: pred=(a+b)//2
            elif filt==4:
                p=a+b-c; distances=[abs(p-a),abs(p-b),abs(p-c)]
                pred=[a,b,c][distances.index(min(distances))]
            else: raise ValueError('invalid PNG filter')
            out[y,x]=(int(row[x])+pred)&255
    out=out.reshape(h,w,channels)
    if kind==3:
        rgb=palette[out[:,:,0]]
        if alpha is not None:
            table=np.full(len(palette),255,np.uint8);table[:len(alpha)]=alpha
            a=table[out[:,:,0]][:,:,None]/255
            rgb=np.rint(rgb*a+220*(1-a)).astype(np.uint8)
        return rgb
    rgb=np.repeat(out[:,:,:1],3,axis=2) if kind in (0,4) else out[:,:,:3]
    if kind in (4,6):
        a=out[:,:,-1:]/255
        rgb=np.rint(rgb*a+220*(1-a)).astype(np.uint8)
    return rgb


def write_png(path,rgb):
    """Write uint8 RGB/RGBA, top-down rows, no colour-management ambiguity."""
    a=np.asarray(rgb,np.uint8)
    if a.ndim==2: a=np.repeat(a[:,:,None],3,axis=2)
    h,w,c=a.shape
    if c not in (3,4): raise ValueError('expected RGB/RGBA')
    def chunk(tag,payload):
        return struct.pack('>I',len(payload))+tag+payload+struct.pack('>I',zlib.crc32(tag+payload)&0xffffffff)
    raw=b''.join(b'\0'+row.tobytes() for row in a)
    result=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2 if c==3 else 6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    Path(path).write_bytes(result)


def _components(mask):
    seen=np.zeros_like(mask); h,w=mask.shape
    for y,x in zip(*np.nonzero(mask)):
        if seen[y,x]: continue
        queue=deque([(int(y),int(x))]);seen[y,x]=True;component=[]
        while queue:
            yy,xx=queue.popleft();component.append((yy,xx))
            for dy,dx in ((1,0),(-1,0),(0,1),(0,-1)):
                ny,nx=yy+dy,xx+dx
                if 0<=ny<h and 0<=nx<w and mask[ny,nx] and not seen[ny,nx]:
                    seen[ny,nx]=True;queue.append((ny,nx))
        yield component


def foreground_mask(rgb,threshold=28):
    """Median border background, largest 4-connected component, fill enclosed holes."""
    a=np.asarray(rgb)[:,:,:3].astype(float)
    border=np.concatenate([a[0],a[-1],a[:,0],a[:,-1]])
    background=np.median(border,axis=0)
    mask=np.linalg.norm(a-background,axis=2)>threshold
    component=max(_components(mask),key=len,default=[])
    if not component: raise ValueError('reference has no foreground')
    mask[:]=False
    yy,xx=zip(*component);mask[yy,xx]=True
    # Flood the outside of a padded inverse; remaining inverse pixels are holes.
    inv=np.pad(~mask,1,constant_values=True)
    outside=np.zeros_like(inv);outside[0,0]=True;queue=deque([(0,0)])
    h,w=inv.shape
    while queue:
        y,x=queue.popleft()
        for dy,dx in ((1,0),(-1,0),(0,1),(0,-1)):
            ny,nx=y+dy,x+dx
            if 0<=ny<h and 0<=nx<w and inv[ny,nx] and not outside[ny,nx]:
                outside[ny,nx]=True;queue.append((ny,nx))
    mask=~outside[1:-1,1:-1]
    yy,xx=np.nonzero(mask)
    return mask,(int(xx.min()),int(yy.min()),int(xx.max()+1),int(yy.max()+1))


@dataclass
class Reference:
    view: str
    rgb: np.ndarray
    mask: np.ndarray
    bbox: tuple
    studs_per_pixel: float
    origin_px: np.ndarray

    @classmethod
    def from_rgb(cls,rgb,view,height=None,center_px=None,studs_per_pixel=None,origin_px=None,span_studs=None,center_y_px=None,threshold=28):
        if view not in BASES: raise ValueError(f'unknown view {view}')
        mask,bbox=foreground_mask(rgb,threshold)
        x0,y0,x1,y1=bbox
        if view=='top':
            if studs_per_pixel is None and span_studs is None:
                raise ValueError('top needs studs_per_pixel or span_studs; height is not visible')
            scale=studs_per_pixel if studs_per_pixel is not None else span_studs/(y1-y0)
            origin=[(x0+x1)/2 if center_px is None else center_px, (y0+y1)/2 if center_y_px is None else center_y_px]
        else:
            if studs_per_pixel is None and (height is None or height<=0): raise ValueError('positive height required')
            scale=studs_per_pixel if studs_per_pixel is not None else height/(y1-y0)
            origin=[(x0+x1)/2 if center_px is None else center_px,y1]
        if origin_px is not None: origin=origin_px
        if not np.isfinite(scale) or scale<=0 or not np.isfinite(origin).all(): raise ValueError('invalid calibration')
        return cls(view,np.asarray(rgb,np.uint8),mask,bbox,float(scale),np.array(origin,float))

    @classmethod
    def load(cls,path,view,**calibration):
        ref=cls.from_rgb(read_png(path),view,**calibration)
        print('CALIBRATION',view,ref.calibration(),flush=True)
        return ref

    def calibration(self):
        x0,y0,x1,y1=self.bbox
        return {'studs_per_pixel':self.studs_per_pixel,'origin_px':self.origin_px.tolist(),
                'bbox':list(self.bbox),'implied_horizontal_studs':(x1-x0)*self.studs_per_pixel,
                'implied_vertical_studs':(y1-y0)*self.studs_per_pixel}

    def project(self,vertices):
        right,up,forward=np.array(BASES[self.view],float)
        p=np.atleast_2d(vertices)
        return np.column_stack((self.origin_px[0]+p@right/self.studs_per_pixel,
                                self.origin_px[1]-p@up/self.studs_per_pixel,p@forward))

    def extent(self,axis,coordinate,clip=None):
        """Foreground extent along the other visible axis; clip is world-axis bounds."""
        ai='xyz'.index(axis);right,up,_=np.array(BASES[self.view])
        visible=[int(np.argmax(abs(right))),int(np.argmax(abs(up)))]
        if ai not in visible: raise ValueError(f'{axis} is not visible in {self.view}')
        horizontal=(ai==visible[0]); sign=right[ai] if horizontal else -up[ai]
        origin=self.origin_px[0 if horizontal else 1]
        index=int(np.floor(origin+coordinate*sign/self.studs_per_pixel))
        size=self.mask.shape[1 if horizontal else 0]
        if index<0 or index>=size: return None
        line=self.mask[:,index] if horizontal else self.mask[index,:]
        other=visible[1 if horizontal else 0]
        other_sign=-up[other] if horizontal else right[other]
        other_origin=self.origin_px[1 if horizontal else 0]
        coords=(np.arange(len(line))+.5-other_origin)*self.studs_per_pixel/other_sign
        valid=line.copy()
        clip=clip or {}
        if axis in clip and not clip[axis][0]<=coordinate<=clip[axis][1]: return None
        key='xyz'[other]
        if key in clip: valid &= (coords>=clip[key][0])&(coords<=clip[key][1])
        if not valid.any(): return None
        lo=float(coords[valid].min()-self.studs_per_pixel/2)
        hi=float(coords[valid].max()+self.studs_per_pixel/2)
        if key in clip: lo=max(lo,clip[key][0]);hi=min(hi,clip[key][1])
        return lo,hi

    def sample_colour(self,point,radius=1):
        x,y=self.project([point])[0,:2]
        ix,iy=int(np.floor(x)),int(np.floor(y));h,w=self.mask.shape
        if not (0<=ix<w and 0<=iy<h): return None
        x0,x1=max(0,ix-radius),min(w,ix+radius+1)
        y0,y1=max(0,iy-radius),min(h,iy+radius+1)
        pixels=self.rgb[y0:y1,x0:x1][self.mask[y0:y1,x0:x1]]
        return np.median(pixels,axis=0) if len(pixels) else None


def load_references(folder,config,height):
    return {view:Reference.load(Path(folder)/spec['image'],view,height=height,**{k:v for k,v in spec.items() if k!='image'}) for view,spec in config.items()}
