"""Reusable, dependency-free Blender 4.4 generator kit. One unit is one stud.

Mesh primitives, single-material assemblies, pivots, render comparisons and
PNG contact sheets. Only Blender's bundled NumPy is required.
"""
import bpy
import bmesh
import math
import json
import struct
import zlib
from pathlib import Path
from collections import deque
import numpy as np
from mathutils import Vector, Matrix


def write_json(path, value):
    Path(path).write_text(json.dumps(value, indent=2) + '\n', encoding='utf8')


def srgb_linear(c):
    return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4


def material(name, hex_color, roblox, emission=0):
    rgb = [int(hex_color[i:i+2], 16) / 255 for i in (1, 3, 5)]
    rgba = (*[srgb_linear(v) for v in rgb], 1)
    m = bpy.data.materials.new(roblox + '_' + name)
    m.diffuse_color = rgba
    m.use_nodes = True
    bs = m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = rgba
    bs.inputs['Roughness'].default_value = .47 if roblox != 'Metal' else .30
    bs.inputs['Metallic'].default_value = .60 if roblox == 'Metal' else 0
    if emission:
        bs.inputs['Emission Color'].default_value = rgba
        bs.inputs['Emission Strength'].default_value = emission
        bs.inputs['Roughness'].default_value = .22
    m['RobloxMaterial'] = roblox
    m['sRGBHex'] = hex_color
    return m


def make_collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def chamfer_outline(x0, x1, y0, y1, c):
    return [(x0+c,y0),(x1-c,y0),(x1,y0+c),(x1,y1-c),
            (x1-c,y1),(x0+c,y1),(x0,y1-c),(x0,y0+c)]


class Mesh:
    def __init__(self, name, mat, collection):
        self.name, self.mat, self.collection = name, mat, collection
        self.v, self.f, self.smooth = [], [], []

    def add(self, verts, faces, smooth=False):
        n = len(self.v)
        self.v.extend([tuple(v) for v in verts])
        self.f.extend([tuple(n+i for i in face) for face in faces])
        self.smooth.extend([smooth] * len(faces))

    def loft(self, rings, cap=True, smooth=False):
        n, k = len(rings[0]), len(rings)
        faces = []
        for j in range(k-1):
            for i in range(n):
                q = (i+1) % n
                faces.append((j*n+i,j*n+q,(j+1)*n+q,(j+1)*n+i))
        if cap:
            faces.extend([tuple(reversed(range(n))),tuple((k-1)*n+i for i in range(n))])
        self.add([p for ring in rings for p in ring], faces, smooth)

    def box(self, center, size, bevel=.025, basis=None, segments=1):
        """Applied chamfer; large hardware explicitly requests two segments."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            v.co.x *= size[0]
            v.co.y *= size[1]
            v.co.z *= size[2]
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel,min(size)*.45),
                            segments=segments, profile=.5, affect='EDGES', clamp_overlap=True)
        bm.verts.ensure_lookup_table()
        bm.verts.index_update()
        transform = Matrix.Identity(3) if basis is None else Matrix(basis).transposed()
        verts = [Vector(center)+transform@v.co for v in bm.verts]
        self.add(verts, [tuple(v.index for v in f.verts) for f in bm.faces])
        bm.free()

    def prism(self, outline, start, end, axis='Z'):
        def xyz(p, z):
            if axis == 'Z': return (p[0], p[1], z)
            if axis == 'Y': return (p[0], z, p[1])
            return (z, p[0], p[1])
        self.loft([[xyz(p,z) for p in outline] for z in (start,end)])

    def bevel_edges(self, width, segments=2):
        """Chamfer geometry already added, before adding separately detailed trim."""
        data=bpy.data.meshes.new(self.name+'_chamfer_work')
        data.from_pydata(self.v,[],self.f)
        bm=bmesh.new(); bm.from_mesh(data)
        bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bmesh.ops.bevel(bm,geom=list(bm.edges),offset=width,segments=segments,
                        profile=.5,affect='EDGES',clamp_overlap=True)
        bm.verts.ensure_lookup_table(); bm.verts.index_update()
        self.v=[tuple(v.co) for v in bm.verts]
        self.f=[tuple(v.index for v in f.verts) for f in bm.faces]
        self.smooth=[False]*len(self.f)
        bm.free(); bpy.data.meshes.remove(data)

    def chamfered_prism(self, layers):
        """layers: (z, x half-width, y minimum, y maximum, corner chamfer)."""
        self.loft([[(x,y,z) for x,y in chamfer_outline(-w,w,y0,y1,c)]
                   for z,w,y0,y1,c in layers])

    def cylinder(self, center, radius, length, axis=(0,0,1), sides=12, bevel=0, smooth=False, bevel_back=True):
        axis = Vector(axis).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u).normalized()
        c = Vector(center)
        shape = [(-length/2,radius),(length/2,radius)]
        if bevel:
            shape = [(-length/2,radius-bevel),(-length/2+bevel,radius),
                     (length/2-bevel,radius),(length/2,radius-bevel)]
            if not bevel_back:
                # The embedded end of a panel fastener needs no hidden chamfer.
                shape = [(-length/2,radius),*shape[2:]]
        self.loft([[c + axis*z + r*(math.cos(i*math.tau/sides)*u+math.sin(i*math.tau/sides)*v)
                    for i in range(sides)] for z,r in shape], smooth=smooth)

    def ring(self, center, profile, basis, sides=48, smooth=False):
        """Closed radial cross-section: profile is (radius, axial depth)."""
        u,v,n = map(Vector,basis)
        c = Vector(center)
        rings = [[c+r*(u*math.cos(i*math.tau/sides)+v*math.sin(i*math.tau/sides))+n*d
                  for i in range(sides)] for r,d in profile]
        self.loft(rings+[rings[0]],cap=False,smooth=smooth)

    def dome(self, center, radius, depth, basis, sides=48, rings=7):
        u,v,n = map(Vector,basis)
        c = Vector(center)
        rows=[]
        for j in range(rings):
            t = (j/(rings-1))*(math.pi/2-.015)
            rows.append([c+radius*math.cos(t)*(u*math.cos(i*math.tau/sides)+v*math.sin(i*math.tau/sides))
                         +n*depth*math.sin(t) for i in range(sides)])
        self.loft(rows,cap=True,smooth=True)

    def hose(self, points, radius, sides=10):
        points = list(map(Vector,points))
        rows=[]
        prev=None
        for i,p in enumerate(points):
            t = (points[min(i+1,len(points)-1)]-points[max(0,i-1)]).normalized()
            u = Vector((0,1,0))
            u = (u-t*u.dot(t)).normalized()
            v = t.cross(u).normalized()
            rows.append([p+radius*(u*math.cos(j*math.tau/sides)+v*math.sin(j*math.tau/sides))
                         for j in range(sides)])
        self.loft(rows,smooth=True)

    def finish(self, pivot=(0,0,0), basis=None, scale=1):
        basis = Matrix.Identity(3) if basis is None else Matrix(basis).transposed()
        inv = basis.inverted()
        vertices = [(inv@(Vector(p)-Vector(pivot)))*scale for p in self.v]
        data = bpy.data.meshes.new(self.name)
        data.from_pydata(vertices, [], self.f)
        data.materials.append(self.mat)
        data.update()
        for i,poly in enumerate(data.polygons):
            poly.use_smooth = self.smooth[i]
        bm = bmesh.new()
        bm.from_mesh(data)
        # Weld shared loft/panel boundaries so the edge bevel crosses the actual
        # assembly, rather than chamfering disconnected face islands.
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(data)
        bm.free()
        obj = bpy.data.objects.new(self.name,data)
        self.collection.objects.link(obj)
        obj.location = Vector(pivot)*scale
        obj.rotation_mode='XYZ'
        obj.rotation_euler = basis.to_euler()
        obj['RobloxMaterial'] = self.mat['RobloxMaterial']
        obj['sRGBHex'] = self.mat['sRGBHex']
        return obj


def cubic_bezier(p0,p1,p2,p3,segments=16):
    p0,p1,p2,p3=map(Vector,(p0,p1,p2,p3))
    return [(1-t)**3*p0+3*(1-t)**2*t*p1+3*(1-t)*t*t*p2+t**3*p3
            for t in np.linspace(0,1,segments+1)]


def object_report(objects):
    rows=[]
    for obj in sorted(objects,key=lambda o:o.name):
        obj.data.calc_loop_triangles()
        points = np.array([obj.matrix_world@v.co for v in obj.data.vertices])
        triangles = len(obj.data.loop_triangles)
        areas = [float((obj.data.vertices[t.vertices[1]].co-obj.data.vertices[t.vertices[0]].co).cross(
                       obj.data.vertices[t.vertices[2]].co-obj.data.vertices[t.vertices[0]].co).length*.5)
                 for t in obj.data.loop_triangles]
        rows.append({'name':obj.name,'triangles':triangles,'vertices':len(obj.data.vertices),
                     'materials':[m.name for m in obj.data.materials],
                     'bounds_min':points.min(axis=0).round(6).tolist(),
                     'bounds_max':points.max(axis=0).round(6).tolist(),
                     'origin':list(obj.matrix_world.translation),
                     'zero_area_triangles':sum(a<1e-10 for a in areas)})
    lo=np.min([r['bounds_min'] for r in rows],axis=0)
    hi=np.max([r['bounds_max'] for r in rows],axis=0)
    return {'object_count':len(rows),'triangles':sum(r['triangles'] for r in rows),
            'bounds_min':lo.tolist(),'bounds_max':hi.tolist(),'dimensions':(hi-lo).round(6).tolist(),
            'objects':rows}


def pivot_record(obj, motion):
    m=obj.matrix_world
    return {'name':obj.name,'pivot_studs':[round(v,6) for v in m.translation],
            'local_axes_world':{a:[round(v,9) for v in m.to_3x3().col[i].normalized()]
                                for i,a in enumerate(('X','Y','Z'))},
            'suggested_motion':motion,
            'rest_transform':{'matrix_world':[[round(v,9) for v in row] for row in m],
                              'location':list(obj.location),'rotation_euler_radians':list(obj.rotation_euler),
                              'scale':list(obj.scale)}}


def aim(obj, target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()


def camera(collection, name, target, azimuth, elevation, ortho_scale, resolution=900):
    data=bpy.data.cameras.new('GEN_Camera_'+name)
    obj=bpy.data.objects.new(data.name,data)
    collection.objects.link(obj)
    az,el=math.radians(azimuth),math.radians(elevation)
    obj.location=Vector(target)+Vector((math.sin(az)*math.cos(el),-math.cos(az)*math.cos(el),math.sin(el)))*40
    aim(obj,target)
    data.type='ORTHO'
    data.ortho_scale=ortho_scale
    bpy.context.scene.camera=obj
    return obj


def load_image(path):
    img=bpy.data.images.load(str(path),check_existing=False)
    a=np.empty(img.size[0]*img.size[1]*4,dtype=np.float32)
    img.pixels.foreach_get(a)
    a=a.reshape(img.size[1],img.size[0],4)[::-1].copy()
    bpy.data.images.remove(img)
    return np.uint8(np.clip(a*255+.5,0,255))


def save_png(path,a):
    a=np.ascontiguousarray(a,dtype=np.uint8)
    h,w,c=a.shape
    assert c in (3,4)
    def chunk(typ,data):
        return struct.pack('>I',len(data))+typ+data+struct.pack('>I',zlib.crc32(typ+data)&0xffffffff)
    rows=b''.join(b'\0'+row.tobytes() for row in a)
    Path(path).write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6 if c==4 else 2,0,0,0))+
                           chunk(b'IDAT',zlib.compress(rows,6))+chunk(b'IEND',b''))


def resize(a,w,h):
    ys=np.linspace(0,a.shape[0]-1,h)
    xs=np.linspace(0,a.shape[1]-1,w)
    y0=ys.astype(int); x0=xs.astype(int)
    y1=np.minimum(y0+1,a.shape[0]-1); x1=np.minimum(x0+1,a.shape[1]-1)
    fy=(ys-y0)[:,None,None]; fx=(xs-x0)[None,:,None]
    out=(a[y0[:,None],x0]*(1-fx)+a[y0[:,None],x1]*fx)*(1-fy)+(a[y1[:,None],x0]*(1-fx)+a[y1[:,None],x1]*fx)*fy
    return np.uint8(np.clip(out+.5,0,255))


def fill_holes(mask):
    """Scanline flood fill background; excludes soft disconnected shadows."""
    h,w=mask.shape
    seen=np.zeros_like(mask)
    q=deque([(0,0)])
    while q:
        y,x=q.pop()
        if y<0 or y>=h or x<0 or x>=w or mask[y,x] or seen[y,x]: continue
        l=x
        while l>0 and not mask[y,l-1] and not seen[y,l-1]: l-=1
        r=x
        while r+1<w and not mask[y,r+1] and not seen[y,r+1]: r+=1
        seen[y,l:r+1]=True
        for yy in (y-1,y+1):
            if 0<=yy<h:
                row=~(mask[yy,l:r+1]|seen[yy,l:r+1])
                starts=np.where(row & ~np.r_[False,row[:-1]])[0]
                q.extend((yy,l+int(xx)) for xx in starts)
    return ~seen


def reference_mask(a, saturation=.09, dark=112):
    rgb=a[:,:,:3].astype(float)
    mx=rgb.max(2); mn=rgb.min(2)
    mask=((mx-mn)/np.maximum(mx,1)>saturation)|(mx<dark)
    # Fill small missed neutral highlights (bolt faces), but preserve the much
    # larger real air holes enclosed between the arched hoses and the casing.
    holes=fill_holes(mask)&~mask
    h,w=holes.shape
    seen=np.zeros_like(mask)
    for yy,xx in zip(*np.where(holes)):
        if seen[yy,xx]: continue
        stack=[(int(yy),int(xx))]; component=[]; seen[yy,xx]=True
        while stack:
            y,x=stack.pop(); component.append((y,x))
            for ny,nx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)):
                if 0<=ny<h and 0<=nx<w and holes[ny,nx] and not seen[ny,nx]:
                    seen[ny,nx]=True; stack.append((ny,nx))
        if len(component)<=1000:
            ys,xs=zip(*component); mask[ys,xs]=True
    return mask


def bounds2(mask):
    y,x=np.where(mask)
    return [int(x.min()),int(y.min()),int(x.max()+1),int(y.max()+1)]


def aligned(a, mask, target_size=640, fit='uniform'):
    x0,y0,x1,y1=bounds2(mask)
    crop=a[y0:y1,x0:x1,:3]
    m=mask[y0:y1,x0:x1]
    space=target_size-32
    if fit=='height': ratio=space/(y1-y0)
    else: ratio=space/max(x1-x0,y1-y0)
    w,h=round((x1-x0)*ratio),round((y1-y0)*ratio)
    out=np.full((target_size,target_size,3),196,np.uint8)
    om=np.zeros((target_size,target_size),bool)
    xx=(target_size-w)//2; yy=(target_size-h)//2
    cr=resize(crop,w,h); mr=resize(np.repeat(m[:,:,None],3,2)*255,w,h)[:,:,0]>127
    out[yy:yy+h,xx:xx+w]=cr
    om[yy:yy+h,xx:xx+w]=mr
    return out,om,ratio


FONT={
 'A':['01110','10001','10001','11111','10001','10001','10001'],
 'B':['11110','10001','10001','11110','10001','10001','11110'],
 'C':['01111','10000','10000','10000','10000','10000','01111'],
 'D':['11110','10001','10001','10001','10001','10001','11110'],
 'E':['11111','10000','10000','11110','10000','10000','11111'],
 'F':['11111','10000','10000','11110','10000','10000','10000'],
 'G':['01111','10000','10000','10111','10001','10001','01110'],
 'H':['10001','10001','10001','11111','10001','10001','10001'],
 'I':['11111','00100','00100','00100','00100','00100','11111'],
 'J':['00111','00010','00010','00010','10010','10010','01100'],
 'K':['10001','10010','10100','11000','10100','10010','10001'],
 'L':['10000','10000','10000','10000','10000','10000','11111'],
 'M':['10001','11011','10101','10101','10001','10001','10001'],
 'N':['10001','11001','10101','10011','10001','10001','10001'],
 'O':['01110','10001','10001','10001','10001','10001','01110'],
 'P':['11110','10001','10001','11110','10000','10000','10000'],
 'Q':['01110','10001','10001','10001','10101','10010','01101'],
 'R':['11110','10001','10001','11110','10100','10010','10001'],
 'S':['01111','10000','10000','01110','00001','00001','11110'],
 'T':['11111','00100','00100','00100','00100','00100','00100'],
 'U':['10001','10001','10001','10001','10001','10001','01110'],
 'V':['10001','10001','10001','10001','10001','01010','00100'],
 'W':['10001','10001','10001','10101','10101','10101','01010'],
 'X':['10001','10001','01010','00100','01010','10001','10001'],
 'Y':['10001','10001','01010','00100','00100','00100','00100'],
 'Z':['11111','00001','00010','00100','01000','10000','11111'],
 '0':['01110','10001','10011','10101','11001','10001','01110'],
 '1':['00100','01100','00100','00100','00100','00100','01110'],
 '2':['01110','10001','00001','00010','00100','01000','11111'],
 '3':['11110','00001','00001','01110','00001','00001','11110'],
 '4':['00010','00110','01010','10010','11111','00010','00010'],
 '5':['11111','10000','10000','11110','00001','00001','11110'],
 '6':['01110','10000','10000','11110','10001','10001','01110'],
 '7':['11111','00001','00010','00100','01000','01000','01000'],
 '8':['01110','10001','10001','01110','10001','10001','01110'],
 '9':['01110','10001','10001','01111','00001','00001','01110'],
 '-':['00000','00000','00000','11111','00000','00000','00000'],
 '.':['00000','00000','00000','00000','00000','00110','00110'],
 '/':['00001','00010','00010','00100','01000','01000','10000'],
 ':':['00000','00110','00110','00000','00110','00110','00000'],
 '%':['11001','11010','00010','00100','01000','01011','10011'],
}


def label(a,text,x,y,scale=3,color=(43,51,54)):
    for char in text.upper():
        rows=FONT.get(char)
        if rows:
            for j,row in enumerate(rows):
                for i,v in enumerate(row):
                    if v=='1': a[y+j*scale:y+(j+1)*scale,x+i*scale:x+(i+1)*scale]=color
        x+=6*scale


def compare(reference, rendered, output, view, size=640, mask_path=None):
    ref=load_image(reference); ren=load_image(rendered)
    rm=reference_mask(ref); mm=(load_image(mask_path) if mask_path else ren)[:,:,3]>127
    # Uniform scaling only: independently fit longest silhouette dimension.
    # No anisotropic warping, contour fitting, camera cropping or mask dilation.
    a,am,ar=aligned(ref,rm,size); b,bm,br=aligned(ren,mm,size)
    iou=float(np.count_nonzero(am&bm)/np.count_nonzero(am|bm))
    # Persist the actual masks so the score can be audited independently.
    masks=np.zeros((size,size*2,3),np.uint8)
    masks[:,:size]=np.repeat(am[:,:,None],3,2)*255
    masks[:,size:]=np.repeat(bm[:,:,None],3,2)*255
    save_png(Path(output).with_name('mask-'+view+'.png'),masks)
    if mask_path is None: b[~bm]=196
    ov=np.uint8((a.astype(float)+b.astype(float))*.5)
    canvas=np.full((size+80,size*3+32,3),224,np.uint8)
    for i,(im,title) in enumerate(((a,'REFERENCE'),(b,'MODEL'),(ov,'50% OVERLAY'))):
        xx=i*(size+16)
        canvas[52:52+size,xx:xx+size]=im
        label(canvas,title,xx+16,18,3)
    label(canvas,view+' IOU '+format(iou,'.4f'),18,size+60,2)
    save_png(output,canvas)
    return {'silhouette_iou':round(iou,6),'passes_0_92':iou>=.92,
            'reference_bounds_px':bounds2(rm),'render_bounds_px':bounds2(mm),
            'reference_alignment_scale':ar,'render_alignment_scale':br,
            'reference_silhouette_pixels':int(rm.sum()),'render_silhouette_pixels':int(mm.sum()),
            'render_not_clipped':not (mm[0].any() or mm[-1].any() or mm[:,0].any() or mm[:,-1].any())}
