"""Project face centres into the most opposing camera and snap sRGB palette colours.

Camera vectors point INTO the scene. Right-side paint mirrors the left reference
through world X=0; its sampling uses the left image with a -X camera direction.
Colour pieces keep rest-world vertices and rigid part ownership.
"""
import json
from pathlib import Path
from collections import defaultdict,Counter
import numpy as np
from geometry import Mesh
from refs import BASES


def load_palette(path):
    data=json.loads(Path(path).read_text(encoding='utf8'))
    # The alien palette intentionally selects only its own six family colours.
    specs=data.get('materials',data)
    rgb={name:[int(spec['srgb_hex'].lstrip('#')[i:i+2],16) for i in (0,2,4)] for name,spec in specs.items()}
    return rgb,specs


def nearest_colour(rgb,palette):
    """Redmean weighted RGB distance: stable perceptual-ish palette quantization."""
    names=list(palette);p=np.array([palette[n] for n in names],float);c=np.asarray(rgb,float)
    mean=(p[:,0]+c[0])/2;d=p-c
    distance=(2+mean/256)*d[:,0]**2+4*d[:,1]**2+(2+(255-mean)/256)*d[:,2]**2
    return names[int(np.argmin(distance))]


def merge_small_islands(faces,colours,min_faces=3):
    """Merge small edge-connected colour islands to their strongest boundary neighbour."""
    neighbours=[set() for _ in faces];edges=defaultdict(list)
    for i,f in enumerate(faces):
        for a,b in zip(f,f[1:]+f[:1]): edges[tuple(sorted((a,b)))].append(i)
    for indices in edges.values():
        for i in indices: neighbours[i].update(j for j in indices if i!=j)
    result=list(colours)
    # Each pass merges only into an equal/larger component, preventing oscillation.
    for _ in range(len(faces)):
        seen=set();components=[];owner={}
        for seed in range(len(faces)):
            if seed in seen: continue
            stack=[seed];seen.add(seed);component=[]
            while stack:
                i=stack.pop();component.append(i)
                for j in neighbours[i]:
                    if j not in seen and result[j]==result[i]: seen.add(j);stack.append(j)
            ci=len(components)
            for i in component: owner[i]=ci
            components.append(component)
        changed=False
        for ci,component in sorted(enumerate(components),key=lambda pair:len(pair[1])):
            if len(component)>=min_faces: continue
            votes=Counter(owner[j] for i in component for j in neighbours[i] if owner[j]!=ci and len(components[owner[j]])>=len(component))
            if not votes: continue
            target=max(votes,key=lambda k:(votes[k],len(components[k]),-k))
            colour=result[components[target][0]]
            if colour==result[component[0]]: continue
            for i in component: result[i]=colour
            changed=True
            break
        if not changed: break
    return result


def paint_segment(mesh,references,palette,spec=None):
    spec=spec or {}
    if spec.get('paint',True) is False: return [mesh]
    centers,normals,_=mesh.face_geometry()
    candidates=[(view,ref,np.array(BASES[view][2],float)) for view,ref in references.items()]
    if 'left' in references and 'right' not in references:
        candidates.append(('mirrored_left',references['left'],np.array([-1,0,0])))
    colours=[]
    for center,normal in zip(centers,normals):
        sampled=None
        for view,ref,direction in sorted(candidates,key=lambda item:float(normal@item[2])):
            # Oblique or hidden views are only a fallback if the preferred image
            # has no foreground at this face centre (never sample the background).
            point=center.copy()
            if view=='mirrored_left': point[0]*=-1
            sampled=ref.sample_colour(point,int(spec.get('paint_radius',1)))
            if sampled is not None: break
        colours.append(nearest_colour(sampled,palette) if sampled is not None else mesh.colour)
    colours=merge_small_islands(mesh.faces,colours,int(spec.get('min_island_faces',3)))
    result=[]
    stem=mesh.name.rsplit('_',1)[0]
    for colour in sorted(set(colours)):
        faces=[f for f,c in zip(mesh.faces,colours) if c==colour]
        used=sorted({i for face in faces for i in face});remap={v:i for i,v in enumerate(used)}
        result.append(Mesh(mesh.vertices[used],[tuple(remap[i] for i in f) for f in faces],mesh.part,colour,f'{stem}_{colour}'))
    return result
