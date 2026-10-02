"""Round-trip both core/optional FBX and GLB, check the source walking aisle.

Run: blender --background --threads 4 --python verify_exports.py
No saved source or exported mesh is overwritten. Renders an imported-GLB proof.
"""
import bpy
import bmesh
import json
import math
import traceback
from pathlib import Path
from mathutils import Vector

OUT=Path(__file__).resolve().parent
REPORT=json.loads((OUT/"mesh-report.json").read_text(encoding="utf-8"))
RESULTS={"asset":REPORT["asset"],"blender":bpy.app.version_string,"status":"running","formats":{},"source_access":{},"preview":{}}
def save():
    (OUT/"validation.json").write_text(json.dumps(RESULTS,indent=2),encoding="utf-8")
def require(ok,message):
    if not ok:raise AssertionError(message)
def import_file(stem,fmt):
    path=OUT/(stem+"."+fmt.lower())
    require(path.is_file(),f"Missing {path}")
    if fmt=="FBX":bpy.ops.import_scene.fbx(filepath=str(path),use_image_search=True)
    else:bpy.ops.import_scene.gltf(filepath=str(path))
def linked_images(socket,seen=None):
    seen=set() if seen is None else seen
    found=[]
    for link in socket.links:
        node=link.from_node
        if node.as_pointer() in seen:continue
        seen.add(node.as_pointer())
        if node.type=="TEX_IMAGE":found.append(node.image)
        else:
            for inp in node.inputs:
                if inp.is_linked:found.extend(linked_images(inp,seen))
    return found

def normal_evidence(data,weld=False):
    """Validate signed volume of closed components, leaving open sheets alone.

    GLB can split vertices along hard normals. Positional welding on a disposable
    mesh restores those seams for topology checks without changing the export.
    """
    bm=bmesh.new();bm.from_mesh(data)
    if weld:bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001)
    unseen=set(bm.faces);closed=0;open_count=0;volumes=[]
    while unseen:
        seed=unseen.pop();faces={seed};pending=[seed]
        while pending:
            face=pending.pop()
            for edge in face.edges:
                for neighbor in edge.link_faces:
                    if neighbor in unseen:
                        unseen.remove(neighbor);faces.add(neighbor);pending.append(neighbor)
        if not all(edge.is_manifold for face in faces for edge in face.edges):
            open_count+=1;continue
        origin=seed.verts[0].co.copy();volume=0.
        for face in faces:
            verts=[v.co-origin for v in face.verts]
            for i in range(1,len(verts)-1):volume+=verts[0].dot(verts[i].cross(verts[i+1]))/6
        require(volume>=-1e-8,f"{data.name}: inward closed component, signed volume={volume}")
        volumes.append(volume);closed+=1
    bm.free()
    return {"closed_components_outward":closed,"open_or_nonmanifold_components_skipped":open_count,"minimum_signed_volume":min(volumes) if volumes else None,"inspection_weld_tolerance":.000001 if weld else 0}
def verify_scene(expected,fmt):
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    require(len(meshes)==expected["mesh_modules"],f"{fmt}: wrong mesh count")
    require({o.name for o in meshes}==set(expected["modules"]),f"{fmt}: wrong assembly names")
    require(not [o for o in bpy.context.scene.objects if o.type in {"CAMERA","LIGHT"}],"Presentation object leaked into export")
    modules={};coords=[]
    for obj in meshes:
        data=obj.data;data.calc_loop_triangles()
        tris=len(data.loop_triangles)
        require(tris==expected["modules"][obj.name]["triangles"],f"{fmt}/{obj.name}: triangle mismatch")
        require(len(data.uv_layers)==1,f"{obj.name}: expected one UV layer")
        require(all(math.isfinite(v) for uv in data.uv_layers[0].data for v in uv.uv),"Invalid UV")
        require(all(math.isfinite(v) for vertex in data.vertices for v in vertex.co),"Invalid vertex")
        require(len(data.materials)==1,f"{obj.name}: expected one shared palette material")
        material=data.materials[0]
        require(material and material.use_nodes,"Missing material graph")
        principled=[n for n in material.node_tree.nodes if n.type=="BSDF_PRINCIPLED"]
        require(principled,"Missing shader")
        images=[i for node in principled for i in linked_images(node.inputs["Base Color"])]
        require(images,"Palette is not linked to base color")
        evidence=[]
        for image in images:
            require(image is not None,"Empty image node")
            packed=bool(image.packed_file) or bool(image.packed_files)
            path=Path(bpy.path.abspath(image.filepath)) if image.filepath else None
            require(packed or (path is not None and path.is_file()),"Unresolved palette")
            require(list(image.size)==[128,128],"Palette dimensions changed")
            require(len(image.pixels)>0 and math.isfinite(image.pixels[0]),"Unreadable image pixels")
            evidence.append({"image":image.name,"packed":packed,"size":list(image.size)})
        modules[obj.name]={"triangles":tris,"uv_layer":data.uv_layers[0].name,"palette":evidence,"normal_checks":normal_evidence(data,weld=True)}
        coords.extend(obj.matrix_world@Vector(c) for c in obj.bound_box)
    bounds={a:[min(v[i] for v in coords),max(v[i] for v in coords)] for i,a in enumerate("XYZ")}
    for axis in "XYZ":
        require(all(abs(a-b)<.002 for a,b in zip(bounds[axis],expected["bounds_blender_z_up"][axis])),f"{fmt}: {axis} bounds drift")
    result={"status":"passed","mesh_modules":len(meshes),"triangles":sum(m["triangles"] for m in modules.values()),"bounds_blender_z_up":bounds,"modules":modules}
    if "Cave_Optional" in expected["stem"]:
        deps=bpy.context.evaluated_depsgraph_get()
        rays=0
        for dx in (-1.75,0,1.75):
            for z in (.3,1.,2.,3.,4.2):
                hit,*rest=bpy.context.scene.ray_cast(deps,Vector((13.45+dx,7.,z)),Vector((0,1,0)),distance=10.)
                require(not hit,f"{fmt}: optional portal blocked at x offset {dx}, z {z}")
                rays+=1
        result["portal_through_opening"]={"status":"passed","rays":rays,"width_source_units":3.5,"height_samples_to_source_units":4.2,"depth_source_units":10.,"presentation_backing_absent":True,"limits":"Sampled artwork geometry only; Studio collision and existing socket/cave fit remain pending."}
    return result

def source_access():
    bpy.ops.wm.open_mainfile(filepath=str(OUT/"Borealis_Drill_03.blend"))
    scene=bpy.context.scene;deps=bpy.context.evaluated_depsgraph_get()
    require(bpy.data.collections.get("EXPORT_TEMP") is None,"Saved source contains joined export copies")
    count=sum(1 for o in scene.objects if o.type in {"MESH","CURVE","FONT"} and not any(c.name.startswith("Presentation_") for c in o.users_collection))
    require(count>150,"Editable source unexpectedly flattened")
    normal_checks={obj.name:normal_evidence(obj.data) for obj in scene.objects if obj.type=="MESH" and not any(c.name.startswith("Presentation_") for c in obj.users_collection)}
    samples=[]
    for x in (-11.75,-10.,-8.25):
        for y in (-9.7,-8.4,-7.2,-6.5,-5.,-3.,-1.5):
            hit,loc,normal,index,obj,matrix=scene.ray_cast(deps,Vector((x,y,4.8)),Vector((0,0,-1)),distance=5)
            require(hit,f"No walking surface at {x},{y}")
            expected=.09+(y+10.3)/3.44*.46 if y< -6.86 else .55
            require(abs(loc.z-expected)<.06,f"Aisle obstruction or absent ramp at {x},{y}: {loc.z}, expected {expected}")
            samples.append({"x":x,"y":y,"walking_surface_z":round(loc.z,4),"object":obj.name})
    return {"status":"passed","editable_art_objects":count,"walkway_downward_rays":len(samples),"tested_lane_width_source_units":3.5,"tested_clear_to_source_z":4.8,"samples":samples,"source_mesh_normal_checks":{"meshes_checked":len(normal_checks),"closed_components_outward":sum(c["closed_components_outward"] for c in normal_checks.values()),"open_or_nonmanifold_components_skipped":sum(c["open_or_nonmanifold_components_skipped"] for c in normal_checks.values())},"limits":"Source geometry only. Not Roblox collision, avatar traversal, cave layout, or live runtime validation."}

def render_round_trip():
    scene=bpy.context.scene
    for obj in list(scene.objects):
        if not any(col.name.startswith("Presentation_") for col in obj.users_collection):
            bpy.data.objects.remove(obj,do_unlink=True)
    for expected in REPORT["exports"].values():import_file(expected["stem"],"GLB")
    scene.camera=bpy.data.objects["01 HERO"]
    scene.render.engine="CYCLES";scene.cycles.samples=16;scene.cycles.use_denoising=True
    scene.render.threads_mode="FIXED";scene.render.threads=4
    scene.render.resolution_x=1400;scene.render.resolution_y=1089
    scene.render.filepath=str(OUT/"preview-export.png")
    bpy.ops.render.render(write_still=True)
    require((OUT/"preview-export.png").is_file(),"Imported preview missing")
    return {"status":"rendered","file":"preview-export.png","source":"Reimported core and optional GLB exports","includes_optional_cave":True,"saved_blend_modified":False}

save()
try:
    for key,expected in REPORT["exports"].items():
        for fmt in ("FBX","GLB"):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            import_file(expected["stem"],fmt)
            RESULTS["formats"][key+"_"+fmt]=verify_scene(expected,fmt)
            print(key+"_"+fmt+"_PASSED",flush=True);save()
    RESULTS["source_access"]=source_access();save()
    RESULTS["preview"]=render_round_trip()
    RESULTS["status"]="passed";save()
    print("ALL_VALIDATION_PASSED",flush=True)
except Exception as exc:
    RESULTS["status"]="failed";RESULTS["error"]=str(exc);RESULTS["traceback"]=traceback.format_exc();save();raise
