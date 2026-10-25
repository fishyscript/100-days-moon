"""Opt-in bone-aligned organic surfaces; never changes the loft/carve algorithms.

Input paths, clipping windows, per-part budgets and plate regions are authored in
surface.json. All coordinates are rest-world Blender studs. Only union/faceting
requires bpy; sampling, family paint, closed relief and details use numpy.
"""
from collections import Counter, defaultdict
import json
import math
import numpy as np
from geometry import Mesh, ring_mesh, mesh_stats, write_json
from refs import BASES
from paint import merge_small_islands
from carve import adjacency, facet_surface, group_materials


def unit(vector):
    vector=np.asarray(vector,float)
    length=np.linalg.norm(vector,axis=-1,keepdims=True)
    if np.any(length<1e-10): raise ValueError('zero length surface direction')
    return vector/length


def path_frames(path, spacing=.05, u=(1,0,0)):
    """Arc-length stations and a transported, right-handed perpendicular frame."""
    path=np.asarray(path,float)
    if path.ndim!=2 or path.shape[1]!=3 or len(path)<2 or not np.isfinite(path).all():
        raise ValueError('path requires at least two finite 3D points')
    lengths=np.linalg.norm(np.diff(path,axis=0),axis=1)
    if np.any(lengths<1e-8) or not .001<=spacing<=1: raise ValueError('invalid path spacing/edge')
    distances=np.r_[0,np.cumsum(lengths)]
    stations=np.linspace(0,distances[-1],int(math.ceil(distances[-1]/spacing))+1)
    centers=np.column_stack([np.interp(stations,distances,path[:,axis]) for axis in range(3)])
    tangents=unit(np.gradient(centers,axis=0))
    axes=[];previous=unit(u)
    for tangent in tangents:
        projected=previous-tangent*np.dot(tangent,previous)
        if np.linalg.norm(projected)<1e-7:
            candidate=np.eye(3)[np.argmin(abs(tangent))]
            projected=candidate-tangent*np.dot(candidate,tangent)
        previous=unit(projected);axes.append(previous.copy())
    axes=np.array(axes)
    return centers,tangents,axes,unit(np.cross(tangents,axes))


def sample_extent(ref,center,direction,clip=None,reach=3,polygon=None):
    """Trace a cross-section in image space and select the nearest solid interval.

    Visible clip axes exclude adjacent anatomy. Invisible clip axes deliberately
    do not reject a whole ray (left-leg X clips have no meaning in a side view).
    Sampling is at half a reference pixel in projected distance.
    """
    right,up,_=np.asarray(BASES[ref.view],float)
    projected=math.hypot(direction@right,direction@up)
    if projected<.15: raise ValueError(f'{ref.view}: cross-section direction is invisible')
    step=ref.studs_per_pixel/(projected*2)
    distances=np.arange(-reach,reach+step*.5,step)
    points=center+distances[:,None]*direction
    xy=np.floor(ref.project(points)[:,:2]).astype(int);x,y=xy.T;h,w=ref.mask.shape
    valid=(x>=0)&(x<w)&(y>=0)&(y<h)
    inside=np.zeros(len(points),bool);inside[valid]=ref.mask[y[valid],x[valid]]
    for axis,(lo,hi) in (clip or {}).items():
        i='xyz'.index(axis)
        if abs(right[i])+abs(up[i])>.5:inside &= (points[:,i]>=lo)&(points[:,i]<=hi)
    if polygon:
        axes=['xyz'.index(a) for a in polygon['plane']]
        inside &= inside_polygon(points[:,axes],polygon['outline'])
    indices=np.flatnonzero(inside)
    if not len(indices):return None
    groups=np.split(indices,np.flatnonzero(np.diff(indices)>1)+1)
    selected=min(groups,key=lambda g:np.min(abs(distances[g])))
    return np.array([distances[selected[0]]-step/2,distances[selected[-1]]+step/2])


def smooth5(values):
    padded=np.pad(values,((2,2),(0,0)),mode='edge')
    return sum(weight*padded[i:i+len(values)] for i,weight in enumerate([1,2,3,2,1]))/9


def dense_loft(spec,references):
    spacing=float(spec.get('spacing',.05));sides=int(spec.get('sides',16))
    exponent=float(spec.get('exponent',2.4))
    if sides<12 or sides>20 or sides%4 or not 1.5<=exponent<=4:raise ValueError('invalid dense loft section')
    centers,tangents,u,v=path_frames(spec['path'],spacing,spec.get('u',[1,0,0]))
    offsets=np.zeros_like(centers);radii=[];missing={}
    for index,directions in enumerate((u,v)):
        view=spec['views'][index];ref=references[view]
        clip=spec.get('clips',{}).get(view,spec.get('clip',{}))
        polygon=spec.get('clip_polygons',{}).get(view)
        samples=[sample_extent(ref,c,d,clip,float(spec.get('reach',3)),polygon) for c,d in zip(centers,directions)]
        valid=[i for i,sample in enumerate(samples) if sample is not None]
        if not valid:raise ValueError(f"{spec['name']}: no foreground in {view}")
        missing[view]=len(samples)-len(valid)
        samples=np.array([s if s is not None else samples[min(valid,key=lambda j:abs(i-j))] for i,s in enumerate(samples)])
        samples=smooth5(samples)
        # A bone slightly outside its drawn mass is legal; translate that section
        # within its own plane instead of inverting one radius.
        shift=np.where(samples[:,0]>-.008,samples[:,0]-.008,0)+np.where(samples[:,1]<.008,samples[:,1]+.008,0)
        if spec.get('center_sections',False):shift=samples.mean(axis=1)
        offsets+=directions*shift[:,None];samples-=shift[:,None]
        radii.append(np.column_stack((np.maximum(samples[:,1],.008),np.maximum(-samples[:,0],.008))))
    factors=np.asarray(spec.get('radius_scale',[1,1]),float)
    # Optional measured profile landmarks resolve overlapping/contradictory views
    # explicitly. Stored four radii remain editable; station density is unchanged.
    if spec.get('profile'):
        profile=np.asarray(spec['profile'],float);t=np.linspace(0,1,len(centers))
        radii=[np.column_stack([np.interp(t,profile[:,0],profile[:,c]) for c in columns])
               for columns in ((1,2),(3,4))]
        offsets[:]=0
    angle=np.arange(sides)*2*np.pi/sides
    cos=np.sign(np.cos(angle))*np.abs(np.cos(angle))**(2/exponent)
    sin=np.sign(np.sin(angle))*np.abs(np.sin(angle))**(2/exponent)
    rings=centers[:,None,:]+offsets[:,None,:]
    rings=rings+u[:,None,:]*(cos[None,:,None]*np.where(cos[None,:]>=0,radii[0][:,0,None],radii[0][:,1,None])[:,:,None])*factors[0]
    rings=rings+v[:,None,:]*(sin[None,:,None]*np.where(sin[None,:]>=0,radii[1][:,0,None],radii[1][:,1,None])[:,:,None])*factors[1]
    rings+=np.asarray(spec.get('offset',[0,0,0]))
    mesh=ring_mesh(rings,spec['part'],spec.get('colour','Flesh'),f"ALN_{spec['part']}{spec['name']}_Flesh")
    record={'name':spec['name'],'part':spec['part'],'stations':len(centers),'sides':sides,
            'max_station_spacing':float(np.linalg.norm(np.diff(centers,axis=0),axis=1).max()),
            'missing_stations_filled':missing,'path':spec['path'],'views':spec['views'],'exponent':exponent}
    return mesh,record


def concatenate(meshes,part,colour='Flesh'):
    vertices=[];faces=[]
    for mesh in meshes:
        offset=len(vertices);vertices.extend(mesh.vertices)
        faces.extend(tuple(i+offset for i in face) for face in mesh.faces)
    return Mesh(vertices,faces,part,colour)


def fit_silhouettes(meshes,references,iterations=3,max_step=.12):
    """Small continuous vertex corrections, not voxel extrusion or mask editing.

    Useful after adding plate thickness. Every mesh remains camera independent.
    Corrections and distances are reported; this cannot add missing anatomy.
    """
    records=[]
    for mesh in meshes:
        # The fit bends polygon planes; lock valid triangulation beforehand.
        mesh.faces=[tuple(f) for f in mesh.triangles()]
        before=mesh.vertices.copy();vertices=mesh.vertices.copy()
        for _ in range(iterations):
            for view,ref in references.items():
                right,up,_=np.array(BASES[view]);xy=np.floor(ref.project(vertices)[:,:2]).astype(int)
                h,w=ref.mask.shape;x,y=xy.T;valid=(x>=0)&(x<w)&(y>=0)&(y<h)
                inside=np.zeros(len(vertices),bool);inside[valid]=ref.mask[y[valid],x[valid]]
                for index in np.flatnonzero(~inside):
                    px,py=xy[index];radius=100
                    x0=max(0,px-radius);x1=min(w,px+radius+1);y0=max(0,py-radius);y1=min(h,py+radius+1)
                    if x0>=x1 or y0>=y1:continue
                    yy,xx=np.nonzero(ref.mask[y0:y1,x0:x1]);xx+=x0;yy+=y0
                    if not len(xx):continue
                    nearest=np.argmin((xx-px)**2+(yy-py)**2)
                    delta=((xx[nearest]-px)*right-(yy[nearest]-py)*up)*ref.studs_per_pixel
                    length=np.linalg.norm(delta)
                    if length>max_step:delta*=max_step/length
                    vertices[index]+=delta*.92
        mesh.vertices=vertices
        shift=np.linalg.norm(vertices-before,axis=1)
        records.append({'mesh':mesh.name,'moved_vertices':int((shift>1e-6).sum()),'max_shift':float(shift.max()),'mean_shift':float(shift.mean())})
    return records


def classify_family(rgb):
    """Chroma family before luminance: ivory shadows cannot become flesh."""
    rgb=np.atleast_2d(rgb).astype(float);r,g,b=rgb.T
    mx=rgb.max(axis=1);mn=rgb.min(axis=1);s=(mx-mn)/np.maximum(mx,1)
    family=np.full(len(rgb),'Chitin',dtype='<U12')
    flesh=(r>g*1.40)&(r>b*1.12)&(s>.32)
    bone=(g>r*.80)&(g>b*1.035)&(r>b*1.05)&(s>.055)
    glow=(r>g*2.6)&(r>b*2.05)&(r>105)
    light=(~flesh)&(~bone)&(~glow)&(.2126*r+.7152*g+.0722*b>80)
    family[light]='ChitinLight';family[flesh]='Flesh';family[bone]='Bone';family[glow]='Crimson'
    return family


def inside_polygon(points,polygon):
    points=np.asarray(points);polygon=np.asarray(polygon);result=np.zeros(len(points),bool)
    for a,b in zip(polygon,np.roll(polygon,-1,axis=0)):
        crosses=(a[1]>points[:,1])!=(b[1]>points[:,1])
        x=(b[0]-a[0])*(points[:,1]-a[1])/(b[1]-a[1]+1e-30)+a[0]
        result ^= crosses & (points[:,0]<x)
    return result


def paint_labels(mesh,references,settings):
    centers,normals,_=mesh.face_geometry();tri=mesh.vertices[mesh.triangles()]
    bary=np.array([[a/6,b/6,1-(a+b)/6] for a in range(1,6) for b in range(1,6-a)]+[[1/3]*3])
    samples=np.einsum('sk,fkj->fsj',bary,tri)
    names=['Flesh','Chitin','ChitinLight','Bone','Crimson'];votes=np.zeros((len(tri),len(names)))
    candidates=[(name,ref,np.array(BASES[name][2])) for name,ref in references.items()]
    if 'left' in references:candidates.append(('mirrored_left',references['left'],np.array([-1,0,0])))
    for view,ref,direction in candidates:
        facing=np.maximum(0,-normals@direction)**6
        coords=np.floor(ref.project(samples.reshape(-1,3))[:,:2]).astype(int)
        x,y=coords.T;h,w=ref.mask.shape;valid=(x>=0)&(x<w)&(y>=0)&(y<h)
        x=np.clip(x,0,w-1);y=np.clip(y,0,h-1);valid &= ref.mask[y,x]
        labels=classify_family(ref.rgb[y,x]);weights=np.repeat(facing,len(bary))*valid
        for i,name in enumerate(names):votes[:,i]+=(weights*(labels==name)).reshape(len(tri),-1).sum(axis=1)
    labels=np.argmax(votes,axis=1);near=adjacency(mesh.faces)
    for _ in range(int(settings.get('paint_smoothing',3))):
        result=labels.copy()
        for i,neighbors in enumerate(near):
            if not neighbors:continue
            chosen,count=Counter(labels[j] for j in neighbors).most_common(1)[0]
            if count>=2 and count>sum(labels[j]==labels[i] for j in neighbors):result[i]=chosen
        labels=result
    colours=merge_small_islands(mesh.faces,[names[i] for i in labels],4)
    if settings.get('no_sample_bone',True):colours=['ChitinLight' if c=='Bone' else c for c in colours]
    if settings.get('no_sample_glow',True):colours=['Flesh' if c=='Crimson' else c for c in colours]
    if settings.get('colour'):colours=[settings['colour']]*len(colours)
    if settings.get('authored_regions_only'):colours=['Flesh']*len(colours)
    regions=['surface']*len(colours)
    for rule in settings.get('regions',[]):
        axes=['xyz'.index(c) for c in rule.get('plane','xz')]
        selected=inside_polygon(centers[:,axes],rule['outline'])
        if 'normal' in rule:selected &= normals@unit(rule['normal'])>rule.get('facing',.1)
        for index in np.flatnonzero(selected):
            colours[index]=rule.get('colour','Chitin');regions[index]=rule['name']
    return colours,regions


def split_colours(mesh,colours,region=''):
    pieces=[]
    for colour in sorted(set(colours)):
        faces=[f for f,c in zip(mesh.faces,colours) if c==colour]
        used=sorted({i for f in faces for i in f});mapping={v:i for i,v in enumerate(used)}
        pieces.append(Mesh(mesh.vertices[used],[tuple(mapping[i] for i in f) for f in faces],mesh.part,colour,
                           f'ALN_{mesh.part}{region}_{colour}'))
    return pieces


def plate_relief(mesh,colours,regions=None,depth=.055,inset=.008):
    if not .04<=depth<=.08:raise ValueError('plate relief must be .04-.08 studs')
    regions=regions or ['surface']*len(colours);neighbors=adjacency(mesh.faces)
    remaining={i for i,c in enumerate(colours) if c in ('Chitin','ChitinLight')};components=[]
    while remaining:
        seed=min(remaining);remaining.remove(seed);stack=[seed];component=[seed]
        while stack:
            current=stack.pop()
            for j in sorted(neighbors[current]):
                if j in remaining and regions[j]==regions[seed]:remaining.remove(j);stack.append(j);component.append(j)
        components.append(component)
    base_colours=['Flesh' if c in ('Chitin','ChitinLight') else c for c in colours]
    pieces=split_colours(mesh,base_colours,'Underbody');record=[]
    centers,normals,areas=mesh.face_geometry()
    for ci,component in enumerate(components):
        if len(component)<4:
            # Small edge fragments are flesh gaps, never isolated armour confetti.
            continue
        faces=[mesh.faces[i] for i in component];used=sorted({v for f in faces for v in f});mapping={v:i for i,v in enumerate(used)}
        local=[list(mapping[i] for i in f) for f in faces];vertices=mesh.vertices[used].tolist()
        # A selected region can touch itself at a single vertex. Split incident
        # fans there before extruding, otherwise four rim faces share one edge.
        for vertex in range(len(used)):
            incident={i for i,f in enumerate(local) if vertex in f};fans=[]
            while incident:
                seed=incident.pop();stack=[seed];fan=[seed]
                while stack:
                    current=stack.pop()
                    adjacent=[j for j in incident if len(set(local[current])&set(local[j]))>=2]
                    for j in adjacent:incident.remove(j);stack.append(j);fan.append(j)
                fans.append(fan)
            for fan in fans[1:]:
                duplicate=len(vertices);vertices.append(vertices[vertex].copy())
                for i in fan:local[i]=[duplicate if v==vertex else v for v in local[i]]
        local=[tuple(f) for f in local];vertices=np.array(vertices);vn=np.zeros_like(vertices)
        for i,face in zip(component,local):
            for v in face:vn[v]+=normals[i]*areas[i]
        lengths=np.linalg.norm(vn,axis=1);vn/=np.maximum(lengths[:,None],1e-12)
        edges=Counter(tuple(sorted((a,b))) for f in local for a,b in zip(f,f[1:]+f[:1]))
        boundary=[(a,b) for f in local for a,b in zip(f,f[1:]+f[:1]) if edges[tuple(sorted((a,b)))]==1]
        center=np.average(centers[component],axis=0,weights=areas[component])
        # A tiny tangential border inset exposes flesh while retaining the measured
        # shape and avoiding cracks between triangles inside a plate.
        for index in {v for e in boundary for v in e}:
            inward=center-vertices[index];inward-=vn[index]*np.dot(inward,vn[index])
            length=np.linalg.norm(inward)
            if length>1e-8:vertices[index]+=inward/length*min(inset,length*.05)
        n=len(vertices);top=vertices+vn*depth;bottom=vertices+vn*.004
        shell_faces=list(local)+[tuple(i+n for i in reversed(f)) for f in local]
        shell_faces += [(b,a,a+n,b+n) for a,b in boundary]
        colour=Counter(colours[i] for i in component).most_common(1)[0][0]
        plate=Mesh(np.vstack((top,bottom)),shell_faces,mesh.part,colour,f'ALN_{mesh.part}Plate{ci}_{colour}')
        face_colours=[colours[i] for i in component]+[colour]*(len(shell_faces)-len(component))
        pieces.extend(split_colours(plate,face_colours,f'Plate{ci}'))
        record.append({'part':mesh.part,'region':regions[component[0]],'faces':len(component),'depth':depth,'colours':sorted(set(face_colours))})
    return pieces,record


def tapered_detail(path,radii,*,part,colour='Bone',region='Detail',sides=8,spacing=.12,u=(1,0,0),flatten=1):
    centers,_,ax,ay=path_frames(path,spacing,u)
    distances=np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.array(path),axis=0),axis=1))]
    r=np.interp(np.linspace(0,distances[-1],len(centers)),distances,radii)
    angle=np.arange(sides)*2*np.pi/sides
    rings=centers[:,None,:]+r[:,None,None]*(ax[:,None,:]*np.cos(angle)[None,:,None]+ay[:,None,:]*np.sin(angle)[None,:,None]*flatten)
    return ring_mesh(rings,part,colour,f'ALN_{part}{region}_{colour}')


def raised_patch(surface,outline,*,colour='Chitin',region='Plate',depth=.06,normal=(0,-1,0),references=None):
    """Trace a coherent master plate boundary, conform it to skin, then add relief.

    Separate boundary and inner rings retain the authored contour at modest
    budgets. Unlike selecting coarse triangle centres, the border does not zigzag.
    """
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree=BVHTree.FromPolygons(surface.vertices.tolist(),surface.faces,all_triangles=True)
    outline=np.asarray(outline,float);center=outline.mean(axis=0);direction=unit(normal)
    points=np.vstack((outline,outline*.48+center*.52,center));n=len(outline)
    for i,point in enumerate(points):
        origin=point+direction*4
        hit,_,_,_=tree.ray_cast(Vector(origin),Vector(-direction),8)
        if hit is None:
            hit,_,_,_=tree.find_nearest(Vector(point))
            # A guard tip may deliberately overhang the skin. Use the nearby
            # depth, retaining its traced image-plane contour instead of pulling
            # that tip sideways into the body.
            if hit is not None:hit=point+direction*np.dot(np.array(hit)-point,direction)
        if hit is not None:points[i]=np.array(hit)+direction*.005
    faces=[]
    for i in range(n):
        j=(i+1)%n;faces.extend([(i,j,n+j),(i,n+j,n+i),(n+i,n+j,2*n)])
    mesh=Mesh(points,faces,surface.part,colour)
    if np.mean(mesh.face_geometry()[1]@direction)<0:mesh.faces=[tuple(reversed(f)) for f in mesh.faces]
    colours=[colour]*len(faces)
    if references is not None:
        sampled,_=paint_labels(mesh,references,{})
        colours=[c if c in ('Chitin','ChitinLight') else colour for c in sampled]
    pieces,record=plate_relief(mesh,colours,[region]*len(faces),depth,.004)
    # The caller already owns a complete flesh skin. The open duplicate beneath
    # the patch would add coplanar geometry and consume triangles without relief.
    pieces=[m for m in pieces if m.colour!='Flesh']
    for m in pieces:m.name=f'ALN_{m.part}{region}_{m.colour}'
    return pieces,record


def surface_parts(context,path='surface.json'):
    settings=json.loads((context.folder/path).read_text(encoding='utf8'))
    contract=settings['rig'];context.joints=contract['joints'];context.equipment=contract['equipment'];context.attachments=contract.get('attachments',[])
    groups=defaultdict(list);lofts=[]
    for spec in settings['lofts']:
        mesh,record=dense_loft(spec,context.references);groups[spec['part']].append(mesh);lofts.append(record)
    surfaces={};plate_records=[];stats=[]
    for part,pieces in groups.items():
        options=settings['parts'][part]
        joined=concatenate(pieces,part)
        surface=facet_surface(joined,float(settings.get('voxel_size',.03)),int(options['budget']),
                              {'remesh_factor':1,'smooth_iterations':3,'planar_degrees':0})
        surfaces[part]=surface;stats.append(mesh_stats(surface))
        colours,regions=paint_labels(surface,context.references,options)
        if options.get('relief',True):
            painted,record=plate_relief(surface,colours,regions,float(options.get('relief_depth',.055)))
            plate_records.extend(record)
        else:painted=split_colours(surface,colours)
        for mesh in painted:context.add(mesh)
        print('SURFACE PART',part,len(surface.faces),'triangles',flush=True)
    if settings.get('detail_builder'):
        import importlib.util
        module_path=(context.folder/settings['detail_builder']).resolve()
        if module_path.parent!=context.folder.resolve():raise ValueError('detail builder must be body-local')
        loader=importlib.util.spec_from_file_location('alien_surface_details',module_path)
        module=importlib.util.module_from_spec(loader);loader.loader.exec_module(module)
        detail_record=module.add_details(context,surfaces,settings)
    else:detail_record=[]
    fit_record=fit_silhouettes(context.meshes,context.references) if settings.get('fit_silhouettes') else []
    group_materials(context)
    write_json(context.folder/'surface-report.json',{'method':'bone-aligned dense asymmetric loft / voxel union / family paint / closed plate relief',
               'voxel_size':settings.get('voxel_size',.03),'lofts':lofts,'closed_surfaces':stats,'plates':plate_records,'details':detail_record,'silhouette_fit':fit_record})
