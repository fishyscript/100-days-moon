"""Opt-in, calibrated four-view visual hulls for rigid alien meshes.

The loft API is independent of this module. Numeric carving uses numpy only;
surface remeshing and decimation use Blender. Original references are never
modified. Explicit spatial overrides are recorded alongside measured output.
"""
from collections import Counter, defaultdict
import json
import math
import numpy as np
from geometry import Mesh, write_json, mesh_stats
from refs import BASES, read_png, write_png
from paint import merge_small_islands


def dilate(mask, radius):
    radius = int(radius)
    if radius < 0 or radius > 2:
        raise ValueError('reference dilation must be 0, 1 or 2 pixels')
    h, w = mask.shape
    padded = np.pad(mask, radius)
    return np.logical_or.reduce([padded[y:y+h, x:x+w]
                                for y in range(2*radius+1) for x in range(2*radius+1)])


def in_box(points, box):
    lo, hi = np.asarray(box, float)
    return ((points >= lo) & (points <= hi)).all(axis=1)


def reference_bounds(references):
    lows = np.full(3, np.inf); highs = np.full(3, -np.inf)
    for view, ref in references.items():
        right, up, _ = np.array(BASES[view])
        x0,y0,x1,y1 = ref.bbox
        for vector, interval, origin in ((right, (x0,x1), ref.origin_px[0]),
                                         (-up, (y0,y1), ref.origin_px[1])):
            axis = int(np.argmax(abs(vector)))
            values = (np.array(interval)-origin)*ref.studs_per_pixel/vector[axis]
            lows[axis] = min(lows[axis], values.min())
            highs[axis] = max(highs[axis], values.max())
    return np.array([lows, highs])


def voxel_hull(references, settings):
    step = float(settings.get('voxel_size', .025))
    bounds = np.asarray(settings.get('bounds', reference_bounds(references)), float)
    if step <= 0 or not np.isfinite(bounds).all() or np.any(bounds[1] <= bounds[0]):
        raise ValueError('invalid hull bounds or voxel size')
    origin = np.floor(bounds[0]/step)*step
    shape = np.ceil((bounds[1]-origin)/step).astype(int)
    if np.prod(shape) > 100_000_000:
        raise ValueError('hull exceeds 100 million voxel safety limit')
    masks = {v:dilate(r.mask, settings.get('dilation', {}).get(v, 0)) for v,r in references.items()}
    overrides = settings.get('overrides', [])
    for override in overrides:
        if not override.get('reason') or set(override['ignore'])-set(references):
            raise ValueError('view overrides require a reason and valid view names')
    solid = np.zeros(shape, bool)
    xx, yy = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing='ij')
    xy = origin[:2] + (np.column_stack((xx.ravel(),yy.ravel()))+.5)*step
    for iz in range(shape[2]):
        points = np.column_stack((xy, np.full(len(xy), origin[2]+(iz+.5)*step)))
        keep = np.ones(len(points), bool)
        regions = [(o, in_box(points,o['box'])) for o in overrides]
        for view, ref in references.items():
            coords = np.floor(ref.project(points)[:,:2]).astype(int)
            x,y = coords.T; h,w = ref.mask.shape
            valid = (x>=0)&(x<w)&(y>=0)&(y<h)
            inside = np.zeros(len(points), bool)
            inside[valid] = masks[view][y[valid],x[valid]]
            for override, region in regions:
                if view in override['ignore']: inside |= region
            keep &= inside
        solid[:,:,iz] = keep.reshape(tuple(shape[:2]))
    return origin, solid


def assign_labels(points, bones):
    """Nearest finite bone segment, with hard anatomical clip boxes."""
    labels = np.full(len(points), -1, np.int16)
    best = np.full(len(points), np.inf)
    for index, bone in enumerate(bones):
        a,b = np.array(bone['start']),np.array(bone['end']); direction = b-a
        t = np.clip((points-a)@direction/max(float(direction@direction),1e-12),0,1)
        distance = np.sum((points-a-t[:,None]*direction)**2,axis=1)/float(bone.get('weight',1))**2
        allowed = in_box(points,bone['box']) if 'box' in bone else np.ones(len(points),bool)
        closer = allowed & (distance < best)
        labels[closer] = index; best[closer] = distance[closer]
    if np.any(labels < 0):
        missing=points[labels<0]
        raise ValueError(f'{len(missing)} hull voxels outside every anatomical clip box: {missing.min(axis=0)} to {missing.max(axis=0)}')
    return labels


def overlap_labels(points, labels, bones, joints, radii):
    names = [b['part'] for b in bones]
    original = {part:np.isin(labels,[i for i,n in enumerate(names) if n==part]) for part in dict.fromkeys(names)}
    result = {part:mask.copy() for part,mask in original.items()}
    for name,joint in joints.items():
        parent,child = joint['part0'],joint['part1']
        radius = float(radii.get(name,0))
        if radius > 0 and parent in original and child in original:
            sphere = np.sum((points-np.array(joint['position']))**2,axis=1) <= radius**2
            result[child] |= sphere & original[parent]
    return result


def voxel_surface(solid, origin, step, part):
    """Outward quad boundary; deduplicate integer corners before world conversion."""
    padded = np.pad(solid,1)
    corners = []
    # Corner winding is outward along the named normal.
    patterns = [((1,0,0),[(1,0,0),(1,1,0),(1,1,1),(1,0,1)]),
                ((-1,0,0),[(0,0,0),(0,0,1),(0,1,1),(0,1,0)]),
                ((0,1,0),[(0,1,0),(0,1,1),(1,1,1),(1,1,0)]),
                ((0,-1,0),[(0,0,0),(1,0,0),(1,0,1),(0,0,1)]),
                ((0,0,1),[(0,0,1),(1,0,1),(1,1,1),(0,1,1)]),
                ((0,0,-1),[(0,0,0),(0,1,0),(1,1,0),(1,0,0)])]
    for delta, offsets in patterns:
        neighbor = padded[tuple(slice(1+d,1+d+n) for d,n in zip(delta,solid.shape))]
        indices = np.argwhere(solid & ~neighbor)
        corners.append(indices[:,None,:]+np.array(offsets)[None,:,:])
    corners = np.concatenate(corners)
    vertices, inverse = np.unique(corners.reshape(-1,3),axis=0,return_inverse=True)
    return Mesh(np.asarray(origin)+vertices*step, inverse.reshape(-1,4).tolist(), part, 'Chitin')


def positive_components(mesh):
    """Discard closed zero-volume fragments made by collapse/dissolve, in pairs."""
    owners=defaultdict(list)
    for i,face in enumerate(mesh.faces):
        for vertex in face:owners[vertex].append(i)
    pending=set(range(len(mesh.faces)));keep=[]
    while pending:
        seed=pending.pop();stack=[seed];component=[seed]
        while stack:
            i=stack.pop()
            for vertex in mesh.faces[i]:
                for j in owners[vertex]:
                    if j in pending:pending.remove(j);stack.append(j);component.append(j)
        tri=mesh.vertices[np.array([mesh.faces[i] for i in component])]
        volume=abs(float(np.einsum('ij,ij->i',tri[:,0],np.cross(tri[:,1],tri[:,2])).sum()/6))
        if len(component)>=4 and volume>1e-8:keep.extend(component)
    if not keep:return None
    faces=np.array([mesh.faces[i] for i in keep]);used=np.unique(faces)
    mapping=np.full(len(mesh.vertices),-1,int);mapping[used]=np.arange(len(used))
    return Mesh(mesh.vertices[used],mapping[faces].tolist(),mesh.part,mesh.colour)


def facet_surface(mesh, step, target, settings, retry=0):
    import bpy
    data = bpy.data.meshes.new('CarveTemporary');data.from_pydata(mesh.vertices.tolist(),[],mesh.faces);data.update()
    obj = bpy.data.objects.new('CarveTemporary',data);bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active=obj;obj.select_set(True)
    def apply(modifier):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    try:
        remesh=obj.modifiers.new('Manifold voxel surface','REMESH');remesh.mode='VOXEL'
        remesh.voxel_size=step*float(settings.get('remesh_factor',1.7))
        remesh.use_smooth_shade=False;apply(remesh)
        smooth=obj.modifiers.new('Remove grid steps','SMOOTH');smooth.factor=.65
        smooth.iterations=int(settings.get('smooth_iterations',3));apply(smooth)
        obj.data.calc_loop_triangles();before=len(obj.data.loop_triangles)
        decimate=obj.modifiers.new('Area allocated facets','DECIMATE');decimate.decimate_type='COLLAPSE'
        decimate.ratio=min(1,float(target)/max(before,1));decimate.use_collapse_triangulate=True;apply(decimate)
        planar=obj.modifiers.new('Clean coplanar facets','DECIMATE');planar.decimate_type='DISSOLVE'
        planar.angle_limit=math.radians(float(settings.get('planar_degrees',3))) if retry==0 else 0;apply(planar)
        # Planar dissolve leaves collinear ngon corners. Clean after triangulation
        # so FBX receives closed, positive-area triangles rather than slivers.
        import bmesh
        bm=bmesh.new();bm.from_mesh(obj.data)
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        bmesh.ops.dissolve_degenerate(bm,dist=1e-5,edges=list(bm.edges))
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(obj.data);bm.free();obj.data.update()
        obj.data.calc_loop_triangles()
        result=Mesh([v.co[:] for v in obj.data.vertices],[tuple(t.vertices) for t in obj.data.loop_triangles],mesh.part,'Chitin')
        result=positive_components(result)
        if result is None:
            if retry<2:
                return facet_surface(mesh,step,target*(2 if retry else 1),settings,retry+1)
            raise ValueError(f'{mesh.part}: collapse removed the part volume')
        stats=mesh_stats(result)
        duplicates=len(result.faces)-len({tuple(sorted(f)) for f in result.faces})
        if stats['nonmanifold_edges'] or stats['boundary_edges'] or stats['zero_area_triangles'] or duplicates or stats['signed_volume']<=0:
            if retry<2:return facet_surface(mesh,step,target,settings,retry+1)
            raise ValueError(f'{mesh.part}: remesh is not a closed clean surface: {stats}')
        return result
    finally:
        mesh_data=obj.data;bpy.data.objects.remove(obj,do_unlink=True)
        if mesh_data.users==0:bpy.data.meshes.remove(mesh_data)
        if data!=mesh_data and data.users==0:bpy.data.meshes.remove(data)


def lab(rgb):
    c=np.asarray(rgb,float)/255
    linear=np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
    xyz=linear@np.array([[.4124564,.3575761,.1804375],[.2126729,.7151522,.0721750],[.0193339,.1191920,.9503041]]).T
    xyz/=np.array([.95047,1,1.08883])
    f=np.where(xyz>(6/29)**3,np.cbrt(xyz),xyz/(3*(6/29)**2)+4/29)
    return np.column_stack((116*f[...,1]-16,500*(f[...,0]-f[...,1]),200*(f[...,1]-f[...,2])))


def colour_families(rgb):
    rgb=np.atleast_2d(rgb).astype(float);r,g,b=rgb.T
    saturation=(rgb.max(axis=1)-rgb.min(axis=1))/np.maximum(rgb.max(axis=1),1)
    family=np.full(len(rgb),'Chitin',dtype='<U12')
    family[(saturation>.34)&(r>g*1.38)]='Flesh'
    family[(g>r*.82)&(g>b*1.04)&(r>b*1.04)&(r>10)]='Bone'
    family[(r>g*2.8)&(r>b*2.1)]='Crimson'
    return family


def adjacency(faces):
    edges=defaultdict(list);neighbors=[set() for _ in faces]
    for i,face in enumerate(faces):
        for a,b in zip(face,face[1:]+face[:1]):edges[tuple(sorted((a,b)))].append(i)
    for indices in edges.values():
        for i in indices:neighbors[i].update(j for j in indices if j!=i)
    return neighbors


def visible_samples(points,direction,visibility):
    origin,step,depths=visibility
    axis=int(np.argmax(abs(direction)));sign=1 if direction[axis]>0 else -1
    indices=np.floor((points-origin)/step).astype(int)
    visible_axes=[i for i in range(3) if i!=axis]
    depth=depths[(axis,sign)];a,b=indices[:,visible_axes].T
    inside=(a>=0)&(a<depth.shape[0])&(b>=0)&(b<depth.shape[1])
    nearest=np.full(len(a),np.nan)
    nearest[inside]=origin[axis]+(depth[a[inside],b[inside]]+.5)*step
    return inside & (sign*(points[:,axis]-nearest)<step*3.5)


def paint_surface(mesh,references,palette,settings,visibility=None):
    centers,normals,areas=mesh.face_geometry();tri=mesh.vertices[mesh.triangles()]
    bary=np.array([[1/3]*3,[.6,.2,.2],[.2,.6,.2],[.2,.2,.6],[.8,.1,.1],[.1,.8,.1],[.1,.1,.8]])
    samples=np.einsum('sk,fkj->fsj',bary,tri)
    names=list(palette);votes=np.zeros((len(tri),len(names)))
    candidates=[(v,r,np.array(BASES[v][2])) for v,r in references.items()]
    if 'left' in references:candidates.append(('mirrored_left',references['left'],np.array([-1,0,0])))
    for view,ref,direction in candidates:
        facing=np.maximum(0,-normals@direction)**4
        coords=np.floor(ref.project(samples.reshape(-1,3))[:,:2]).astype(int)
        x,y=coords.T;h,w=ref.mask.shape
        valid=(x>=0)&(x<w)&(y>=0)&(y<h);x=np.clip(x,0,w-1);y=np.clip(y,0,h-1)
        valid &= ref.mask[y,x]
        rgb=ref.rgb[y,x];family=colour_families(rgb);lightness=lab(rgb)[:,0]
        # Local broad illumination baseline avoids assigning warm lit chitin to flesh.
        surrounding=[]
        for dx,dy in ((-18,0),(18,0),(0,-18),(0,18)):
            sx=np.clip(x+dx,0,w-1);sy=np.clip(y+dy,0,h-1)
            values=lab(ref.rgb[sy,sx])[:,0];values[~ref.mask[sy,sx]]=lightness[~ref.mask[sy,sx]];surrounding.append(values)
        local=np.median(surrounding,axis=0)
        light=(family=='Chitin') & (lightness>np.nan_to_num(local,nan=30)+float(settings.get('light_contrast',3)))
        family[light]='ChitinLight'
        family[(family=='Crimson')&(rgb[:,0]<110)]='CrimsonDark'
        if visibility is not None:
            valid &= visible_samples(samples.reshape(-1,3),direction,visibility)
        weights=np.repeat(facing,len(bary))*valid
        for i,name in enumerate(names):votes[:,i]+=(weights*(family==name)).reshape(len(tri),-1).sum(axis=1)
    labels=np.argmax(votes,axis=1);neighbours=adjacency(mesh.faces)
    for _ in range(int(settings.get('paint_smoothing',3))):
        updated=labels.copy()
        for i,near in enumerate(neighbours):
            if not near:continue
            counts=Counter(labels[j] for j in near)
            chosen,count=counts.most_common(1)[0]
            if count>=2 and count>counts.get(labels[i],0):updated[i]=chosen
        labels=updated
    colours=merge_small_islands(mesh.faces,[names[i] for i in labels],int(settings.get('min_island_faces',4)))
    # Bound material splits deterministically; small low-contrast islands collapse
    # in Lab, while the largest colour of each meaningful family is preferred.
    weights=Counter()
    for colour,area in zip(colours,areas):weights[colour]+=area
    limit=int(settings.get('max_colours_per_part',4))
    keep=sorted(weights,key=lambda c:(weights[c],c),reverse=True)[:limit]
    palette_lab={n:lab([c])[0] for n,c in palette.items()}
    colours=[c if c in keep else min(keep,key=lambda n:np.linalg.norm(palette_lab[c]-palette_lab[n])) for c in colours]
    pieces=[]
    for colour in sorted(set(colours)):
        faces=[f for f,c in zip(mesh.faces,colours) if c==colour]
        used=sorted({v for f in faces for v in f});mapping={v:i for i,v in enumerate(used)}
        pieces.append(Mesh(mesh.vertices[used],[tuple(mapping[i] for i in f) for f in faces],mesh.part,colour))
    return pieces


def carve_parts(context,path='carve.json'):
    settings=json.loads((context.folder/path).read_text(encoding='utf8'))
    rig=settings['rig'];context.joints=rig['joints'];context.equipment=rig['equipment'];context.attachments=rig['attachments']
    step=float(settings['voxel_size'])
    origin,solid=voxel_hull(context.references,settings)
    depths={}
    for axis in range(3):
        exists=solid.any(axis=axis)
        near=solid.argmax(axis=axis).astype(float)
        far=solid.shape[axis]-1-np.flip(solid,axis=axis).argmax(axis=axis).astype(float)
        near[~exists]=np.nan;far[~exists]=np.nan
        depths[(axis,1)]=near;depths[(axis,-1)]=far
    visibility=(origin,step,depths)
    indices=np.argwhere(solid);points=origin+(indices+.5)*step
    print('CARVE HULL',context.metadata['body'],solid.shape,len(points),flush=True)
    bones=settings['bones'];labels=assign_labels(points,bones)
    ownership=overlap_labels(points,labels,bones,context.joints,settings['joint_radii'])
    surfaces=[];label_counts={}
    for part,mask in ownership.items():
        if not mask.any():raise ValueError(f'empty carved part {part}')
        grid=np.zeros_like(solid);grid[tuple(indices[mask].T)]=True
        surface=voxel_surface(grid,origin,step,part);surfaces.append(surface);label_counts[part]=int(mask.sum())
    surface_areas=[sum(surface.face_geometry()[2]) for surface in surfaces]
    detail_specs=json.loads((context.folder/settings['details']).read_text())['details'] if settings.get('details') else []
    detail_triangles=sum(len(Mesh(d['vertices'],d['faces'],d['part'],d['colour']).triangles()) for d in detail_specs)
    target=int(settings.get('triangle_target',6800))-detail_triangles;remaining=target-48*len(surfaces)
    if remaining<0:raise ValueError('detail budget leaves fewer than 48 triangles per part')
    allocations=[48+int(remaining*area/sum(surface_areas)) for area in surface_areas]
    stats=[];facets={}
    for surface,allocation in zip(surfaces,allocations):
        facet=facet_surface(surface,step,allocation,settings)
        facets[surface.part]=facet
        stats.append(mesh_stats(facet))
        for mesh in paint_surface(facet,context.references,context.palette,settings,visibility):context.add(mesh)
        print('CARVE PART',surface.part,len(facet.faces),'target',allocation,flush=True)
    detail_record=add_details(context,facets,detail_specs)
    group_materials(context)
    report={'method':'four-view visual hull','voxel_size':step,'grid_shape':list(map(int,solid.shape)),
            'solid_voxels':len(points),'label_voxels_with_overlap':label_counts,'settings':settings,
            'closed_surfaces':stats,'triangle_allocations':dict(zip(ownership,allocations)), 'details':detail_record}
    write_json(context.folder/'carve-report.json',report)


def add_details(context,facets,specs):
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    trees={p:BVHTree.FromPolygons(m.vertices.tolist(),m.faces,all_triangles=True) for p,m in facets.items()}
    masks={v:dilate(ref.mask,2) for v,ref in context.references.items()}
    records=[]
    for spec in specs:
        vertices=np.array(spec['vertices'],float)
        # Triangulate the authored, still-planar polygons before fitting relief.
        faces=[tuple(f) for f in Mesh(vertices,spec['faces'],spec['part'],spec['colour']).triangles()]
        if spec.get('conform'):
            # Follow the actual carved part instead of floating the old detail over
            # a different loft. Keep a shallow relief and the exact traced outline.
            back=('Back' in spec['name'] or 'Sac' in spec['name'] or 'DorsalRoot' in spec['name'])
            direction=Vector((0,-1 if back else 1,0));start=20 if back else -20
            median=float(np.median(vertices[:,1]));valid=[]
            for v in vertices:
                hit,_,_,_=trees[spec['part']].ray_cast(Vector((v[0],start,v[2])),direction,40)
                valid.append(hit is not None)
                if hit is not None:v[1]=hit.y+np.clip((v[1]-median)*.35,-.065,.065)+(.018 if back else -.018)
            faces=[f for f in faces if all(valid[i] for i in f)]
            if not faces:
                records.append({'name':spec['name'],'status':'no intersection with carved surface'});continue
        # Preserve the measured silhouettes when old thin primitives extend beyond
        # the calibrated hull. Nearest-surface fitting retains a real 3D detail;
        # it never scales a reference or substitutes per-camera geometry.
        outside=np.zeros(len(vertices),bool)
        for view,ref in context.references.items():
            xy=np.floor(ref.project(vertices)[:,:2]).astype(int);x,y=xy.T;h,w=ref.mask.shape
            valid=(x>=0)&(x<w)&(y>=0)&(y<h);inside=np.zeros(len(vertices),bool)
            inside[valid]=masks[view][y[valid],x[valid]]
            outside |= ~inside
        for index in np.flatnonzero(outside):
            hit,normal,_,_=trees[spec['part']].find_nearest(Vector(vertices[index]))
            if hit is not None:vertices[index]=hit-normal*.001
        mesh=Mesh(vertices,faces,spec['part'],spec['colour'],spec['name'])
        # Projecting thick solid detail side walls can collapse a face. Remove only
        # zero-area triangles; these are decorative patches, not collision leaders.
        triangles=mesh.triangles();p=vertices[triangles]
        area=np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)/2
        keep=area>=1e-10
        # Vertex fitting alone can bridge a concave claw gap. Test interior
        # sub-triangle samples too, so a detail cannot web over empty silhouette.
        bary=np.array([[1/3]*3,[.6,.2,.2],[.2,.6,.2],[.2,.2,.6]])
        samples=np.einsum('sk,fkj->fsj',bary,p).reshape(-1,3)
        for view,ref in context.references.items():
            xy=np.floor(ref.project(samples)[:,:2]).astype(int);x,y=xy.T;h,w=ref.mask.shape
            valid=(x>=0)&(x<w)&(y>=0)&(y<h);inside=np.zeros(len(samples),bool)
            inside[valid]=masks[view][y[valid],x[valid]]
            keep &= inside.reshape(-1,len(bary)).all(axis=1)
        triangles=triangles[keep]
        if not len(triangles):continue
        used=np.unique(triangles);mapping=np.full(len(vertices),-1,int);mapping[used]=np.arange(len(used))
        mesh=Mesh(vertices[used],mapping[triangles].tolist(),mesh.part,mesh.colour,mesh.name)
        context.add(mesh);records.append({'name':mesh.name,'status':'retained','triangles':len(triangles)})
    return records


def group_materials(context):
    groups=defaultdict(list)
    for mesh in context.meshes:groups[(mesh.part,mesh.colour)].append(mesh)
    context.meshes=[]
    for (part,colour),pieces in groups.items():
        vertices=[];faces=[]
        for piece in pieces:
            offset=len(vertices);vertices.extend(piece.vertices)
            faces.extend(tuple(i+offset for i in face) for face in piece.faces)
        context.add(Mesh(vertices,faces,part,colour))


def prefer_chitin_leaders(rig,meshes):
    stats={m.name:mesh_stats(m) for m in meshes}
    for part in rig['parts'].values():
        candidates=[n for n in part['members'] if stats[n]['colour']=='Chitin'] or part['members']
        leader=max(candidates,key=lambda n:stats[n]['surface_area'])
        part.update(leader=leader,center=stats[leader]['center'],size=stats[leader]['size'])
