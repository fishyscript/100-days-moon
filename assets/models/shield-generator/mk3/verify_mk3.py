"""Independent artifact audit and comparison background composition, confined to mk3/."""
import hashlib
import json
import math
import struct
import zlib
from pathlib import Path

HERE=Path(__file__).resolve().parent
def read(name):
    return json.loads((HERE/name).read_text(encoding="utf8"))
report=read("mesh-report.json")
pivots=read("pivots.json")
comparison=read("compare.json")
def read_kit_png(path):
    """Read the filter-zero RGB PNGs emitted by the shared gen_kit writer."""
    blob=path.read_bytes()
    width,height=struct.unpack_from(">II",blob,16)
    assert blob[24:26]==bytes((8,2)),path
    offset=8
    compressed=[]
    while offset<len(blob):
        n=struct.unpack_from(">I",blob,offset)[0]
        if blob[offset+4:offset+8]==b"IDAT":
            compressed.append(blob[offset+8:offset+8+n])
        offset+=n+12
    raw=zlib.decompress(b"".join(compressed))
    stride=width*3+1
    assert all(raw[y*stride]==0 for y in range(height)),path
    return width,height,[bytearray(raw[y*stride+1:(y+1)*stride]) for y in range(height)]

def write_kit_png(path,width,height,rows):
    def chunk(kind,data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)
    pixels=b"".join(b"\0"+row for row in rows)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+
        chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,2,0,0,0))+
        chunk(b"IDAT",zlib.compress(pixels,6))+chunk(b"IEND",b""))

# An exactly level beauty camera leaves transparent black above the floor.
# Composite every comparison's model background to MK1's neutral 196 gray,
# using the saved model masks. Object pixels and IoU masks are unchanged.
for view in comparison["views"]:
    mask_width,size,masks=read_kit_png(HERE/f"mask-{view}.png")
    width,height,rows=read_kit_png(HERE/f"compare-{view}.png")
    assert mask_width==size*2
    model_x,overlay_x=size+16,2*(size+16)
    for y in range(size):
        row=rows[y+52]
        mask=masks[y]
        for x in range(size):
            b=(model_x+x)*3
            if mask[(size+x)*3]<=127:
                row[b:b+3]=bytes((196,196,196))
            a=x*3
            o=(overlay_x+x)*3
            row[o:o+3]=bytes((row[a+i]+row[b+i])//2 for i in range(3))
    write_kit_png(HERE/f"compare-{view}.png",width,height,rows)

data=(HERE/"Shield_Generator_MK3.glb").read_bytes()
magic,version,length=struct.unpack_from("<4sII",data)
json_length,json_type=struct.unpack_from("<II",data,12)
gltf=json.loads(data[20:20+json_length])
bin_header=20+json_length
bin_length,bin_type=struct.unpack_from("<II",data,bin_header)
binary=data[bin_header+8:bin_header+8+bin_length]
def accessor(index):
    a=gltf["accessors"][index]
    v=gltf["bufferViews"][a["bufferView"]]
    fmt={5126:"f",5125:"I",5123:"H",5121:"B"}[a["componentType"]]
    count={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    size=struct.calcsize("<"+fmt*count)
    offset=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",size)
    return [struct.unpack_from("<"+fmt*count,binary,offset+i*stride) for i in range(a["count"])]

meshes={m["name"]:m for m in gltf["meshes"]}
def component_count(name):
    primitive=meshes[name]["primitives"][0]
    positions=accessor(primitive["attributes"]["POSITION"])
    indices=[v[0] for v in accessor(primitive["indices"])]
    unique={}
    welded=[]
    for position in positions:
        key=tuple(round(v,5) for v in position)
        welded.append(unique.setdefault(key,len(unique)))
    parent=list(range(len(unique)))
    def root(i):
        while parent[i]!=i:
            parent[i]=parent[parent[i]]
            i=parent[i]
        return i
    for start in range(0,len(indices),3):
        a,b,c=[welded[v] for v in indices[start:start+3]]
        parent[root(b)]=root(a)
        parent[root(c)]=root(a)
    return len({root(v) for v in welded})

component_expectations={
    "GEN_FootBolts_Yellow":4,"GEN_Guards_Yellow":2,
    "GEN_VentSlots_Recess":6,"GEN_ServicePanels_Sage":2,
    "GEN_Anim_Ring_1_Metal":4,"GEN_HoseCollars_Metal":2,
    "GEN_Anim_Core_Neon":1,"GEN_IndicatorPanel_Charcoal":1,
    **{f"GEN_Anim_Clamp_{i}_Yellow":1 for i in range(1,5)},
    **{f"GEN_Anim_Clamp_{i}_Metal":2 for i in range(1,5)},
    **{f"GEN_Anim_Hose_{i}_Charcoal":1 for i in (1,2)},
    **{f"GEN_Anim_Clamp_{i}_Collars":1 for i in (3,4)}
}
components={name:{"expected":count,"actual":component_count(name)} for name,count in component_expectations.items()}

def mask_iou(path):
    blob=path.read_bytes()
    width,height=struct.unpack_from(">II",blob,16)
    offset=8
    chunks=[]
    while offset<len(blob):
        n=struct.unpack_from(">I",blob,offset)[0]
        if blob[offset+4:offset+8]==b"IDAT": chunks.append(blob[offset+8:offset+8+n])
        offset+=n+12
    raw=zlib.decompress(b"".join(chunks))
    stride=1+width*3
    intersection=union=0
    for y in range(height):
        row=y*stride
        assert raw[row]==0
        for x in range(width//2):
            a=raw[row+1+x*3]>127
            b=raw[row+1+(x+width//2)*3]>127
            intersection+=a and b
            union+=a or b
    return intersection/union

checks={
    "glb_header":magic==b"glTF" and version==2 and length==len(data),
    "budget":report["triangles"]<=12000,
    "height":abs(report["dimensions"][2]-11.03)<1e-5,
    "ground":report["bounds_min"][2]>=-1e-6,
    "no_degenerate_triangles":all(r["zero_area_triangles"]==0 for r in report["objects"]),
    "single_material_meshes":all(len(m["primitives"])==1 for m in gltf["meshes"]),
    "names":{n["name"] for n in gltf["nodes"] if "mesh" in n}=={o["name"] for o in report["objects"]},
    "object_count":len(meshes)==report["object_count"],
    "triangles":sum(gltf["accessors"][p["indices"]]["count"]//3 for m in meshes.values() for p in m["primitives"])==report["triangles"],
    "no_textures":not gltf.get("textures") and not gltf.get("images"),
    "no_animation":not gltf.get("animations"),
    "fbx_binary":(HERE/"Shield_Generator_MK3.fbx").read_bytes().startswith(b"Kaydara FBX Binary"),
    "source_hashes":all(hashlib.sha256((HERE/name).read_bytes()).hexdigest()==digest for name,digest in report["source_sha256"].items()),
    "comparison_source":comparison["source_sha256"]==report["source_sha256"],
    "full_resolution":comparison["build_parameters"]["resolution"]==1000,
    "roundtrips":all(all(r["checks"].values()) for r in report["export_roundtrips"].values()),
    "saved_rest":all(report["saved_rest_checks"].values()),
    "independent_component_counts":all(r["actual"]==r["expected"] for r in components.values()),
    "mask_iou_recomputed":all(abs(mask_iou(HERE/f"mask-{n}.png")-r["silhouette_iou"])<.00000051 for n,r in comparison["views"].items()),
    "all_six_views":set(comparison["views"])=={"front","back","left","right","top","three-quarter"},
    "all_cameras_unclipped":all(r["render_not_clipped"] for r in comparison["views"].values()),
    "four_demo_frames":[r["frame"] for r in pivots["rendered_animation_demo"]]==[1,9,17,25],
    "sampled_ring_flap_clearance":all(min(r["sampled_clearances_studs"].values())>0 for r in pivots["rendered_animation_demo"]),
    "hose_endpoints":all(max(e["upper_endpoint_error_studs"],e["lower_endpoint_error_studs"])<1e-5 for r in pivots["rendered_animation_demo"] for e in r["hose_endpoint_errors"]),
    "indicator_sequence":[[v>0 for v in r["bar_emission"]] for r in pivots["rendered_animation_demo"]]==[[False,False,False],[True,False,False],[True,True,False],[True,True,True]],
}
palette=json.loads((HERE.parent/"palette.json").read_text(encoding="utf8"))["materials"]
expected_materials={r["RobloxMaterial"]+"_"+name:r for name,r in palette.items()}
def linear(v):
    return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
checks["exact_mk1_palette"]=all(
    m["name"] in expected_materials and all(abs(a-b)<1e-6 for a,b in zip(
        m["pbrMetallicRoughness"]["baseColorFactor"][:3],
        [linear(int(expected_materials[m["name"]]["srgb_hex"][i:i+2],16)/255) for i in (1,3,5)]))
    for m in gltf["materials"])
required=["build_mk3.py","run_mk3.py","kit_mk3.py","Shield_Generator_MK3.blend","Shield_Generator_MK3.fbx",
          "Shield_Generator_MK3.glb","mk3-three-quarter.png","mk3-sheet.png","anim-check.png",
          "pivots.json","mesh-report.json","compare.json","README.md"]
required.extend("compare-"+n+".png" for n in comparison["views"])
visual_review=[
    "The master render remains wider and shorter in projection, with different near-foot positions, ring ellipse and crystal framing.",
    "The crystal is paler and flatter than the reference: top facets have weaker contrast, the lower point is darker, and the six overhead triangular facets are largely washed out.",
    "The ring's luminous band/top strip, connector silhouettes and bolt profiles do not exactly match the reference thicknesses.",
    "Clamp beams and feet are broader/simpler; yellow hooks read as flatter top bars rather than the reference's thicker angled caps. Rear-arm overlap and shallow marks differ.",
    "The central seat has a simpler profile and fewer visible interior facet details.",
    "Hose bases, bend shapes and coupling orientations differ, especially in the side and top views.",
    "Foot-lug pocket outlines, slopes, bevels and anchor seating differ.",
    "Intake opening proportions, canopy corners, sill/lip profile and guard thickness differ; the guards read narrower.",
    "Indicator placement, fastener appearance and bar highlights differ. Part of the indicator remains visible overhead.",
    "Vent plate angles/placement, rim segmentation, panel seams and small fastener positions do not register exactly.",
    "The orange stripe reads lower/darker in some views; the overall lighting, neon saturation, gloss, bevel highlights and shadows differ.",
    "Overhead, the ring/core assembly occupies less area relative to the base; the model footprint and stretched six-sided crystal differ from the top reference."
]
comparison["final_visual_review"]=visual_review
comparison["method"]["comparison_background"]="Saved model mask composites model background to neutral RGB 196; object pixels, reference pixels and IoU masks unchanged."
(HERE/"compare.json").write_text(json.dumps(comparison,indent=2)+"\n",encoding="utf8")
audit_marker="\n## Independent artifact audit\n"
readme=(HERE/"README.md").read_text(encoding="utf8").split(audit_marker)[0]
readme+=audit_marker+"""
Run after rebuilding:

```powershell
python -B assets/models/shield-generator/mk3/verify_mk3.py
```

This checks exported binary geometry, MK1 palette values, part-component counts,
all source hashes, saved rest transforms, sampled motion clearances and independent
IoU recounts. `verification-mk3.json` keeps technical acceptance separate from
the failed visual acceptance gate. It also composites only the comparison model
backgrounds to neutral gray using the saved masks; object pixels and mask scores
are unchanged.

Hose animation rotates and stretches each hose along its endpoint chord. Connection
centres were checked at the four rendered demo frames; continuous tangent alignment
and physically flexible deformation were not verified.

The additional headless camera search in `camera-fit/cpu-results.json` did not
find a camera-only solution at 0.92. Its low-resolution projection scores are
diagnostics, not replacements for the six final full-resolution comparison scores.
"""
readme+="\n### Final visual review\n\n"+"\n".join("- "+item for item in visual_review)+"\n"
(HERE/"README.md").write_text(readme,encoding="utf8")
artifacts={}
for name in required:
    blob=(HERE/name).read_bytes()
    artifacts[name]={"bytes":len(blob),"sha256":hashlib.sha256(blob).hexdigest()}
    if name.endswith(".png"):
        artifacts[name]["dimensions"]=struct.unpack_from(">II",blob,16)
checks["required_files"]=all(v["bytes"]>0 for v in artifacts.values())
checks["hero_size"]=artifacts["mk3-three-quarter.png"]["dimensions"]==(1000,1000)
result={"technical_checks":checks,"all_technical_checks_pass":all(checks.values()),
        "independent_mesh_component_counts":components,
        "all_iou_gates_pass":comparison["all_iou_gates_pass"],
        "exact_reference_match":False,
        "iou_by_view":{n:r["silhouette_iou"] for n,r in comparison["views"].items()},
        "artifacts":artifacts}
(HERE/"verification-mk3.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf8")
print(json.dumps({k:v for k,v in result.items() if k not in ("artifacts","independent_mesh_component_counts")},indent=2))
assert all(checks.values()),[k for k,v in checks.items() if not v]
