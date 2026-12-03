"""Reduce the complete stitched outfit, then separate its original pieces again.

Run prepare() in the system Python and reduce() in background Blender. Keeping
the pieces stitched during the collapse gives each cut one shared boundary.
"""
from pathlib import Path
import json
import struct
import sys
import numpy as np

PARTS = {
    "thrower": ["Sleeve_R", "Sleeve_L", "PouchCordFront", "CrossedJacket", "Trousers", "Arm_R",
                "Face", "Wrap_L", "Shoe_L", "HairTie", "Wrap_R", "Arm_L", "Headband",
                "Hair", "Shoe_R", "PouchCordBack", "LapelAndSash"],
    "carrier": ["Hair", "Headband", "Face", "Lapel", "Jacket", "Sleeve_R", "Sleeve_L", "Cuff_R",
                "Cuff_L", "Arm_R", "Arm_L", "Sash", "WaistRope", "JacketHem", "Trousers",
                "Wrap_R", "Wrap_L", "Shoe_R", "Shoe_L"]
}
BUDGET = {"thrower": 19800, "carrier": 14800}
def load_glb(path):
    raw = path.read_bytes()
    length, = struct.unpack_from("<I", raw, 12)
    return json.loads(raw[20:20+length]), memoryview(raw)[28+length:]

def accessor(doc, data, index):
    accessor = doc["accessors"][index]
    view = doc["bufferViews"][accessor["bufferView"]]
    count = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[accessor["type"]]
    dtype = np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[accessor["componentType"]])
    offset = view.get("byteOffset",0) + accessor.get("byteOffset",0)
    return np.ndarray((accessor["count"],count), dtype, buffer=data, offset=offset,
                      strides=(view.get("byteStride",dtype.itemsize*count),dtype.itemsize))

def prepare(role, path, work):
    from PIL import Image
    from io import BytesIO
    doc, data = load_glb(path)
    vertices, faces, uvs, labels = [], [], [], []
    total = 0
    for i, mesh in enumerate(doc["meshes"]):
        primitive, = mesh["primitives"]
        xyz = accessor(doc,data,primitive["attributes"]["POSITION"])
        uv = accessor(doc,data,primitive["attributes"]["TEXCOORD_0"])
        tris = accessor(doc,data,primitive["indices"]).reshape(-1,3)
        vertices.append(xyz)
        faces.append(tris.astype(np.int32)+total)
        uvs.append(uv[tris].astype(np.float32))
        labels.append(np.full(len(tris),i,dtype=np.int32))
        total += len(xyz)
    vertices = np.concatenate(vertices)
    faces = np.concatenate(faces)
    assert len(labels) == len(PARTS[role])
    _, indices, inverse = np.unique(np.rint(vertices*1e6).astype(np.int32),axis=0,return_index=True,return_inverse=True)
    xyz = vertices[indices]
    faces = inverse[faces].astype(np.int32)
    keep = np.all(faces != np.roll(faces,1,axis=1),axis=1)
    # Work in source glTF coordinates until reduction; retain UV seams as loops.
    np.savez(work/(role+"-high.npz"), xyz=xyz, faces=faces[keep], uvs=np.concatenate(uvs)[keep],
             parts=np.concatenate(labels)[keep])
    mat=doc["materials"][0]["pbrMetallicRoughness"]
    image=doc["images"][doc["textures"][mat["baseColorTexture"]["index"]]["source"]]
    view=doc["bufferViews"][image["bufferView"]]
    start=view.get("byteOffset",0)
    dye=Image.open(BytesIO(data[start:start+view["byteLength"]])).convert("RGB")
    dye.thumbnail((1024,1024),Image.Resampling.LANCZOS)
    dye.save(work/(role+"-dye.jpg"),quality=91,subsampling=0)
    print(role, "source",len(faces),"triangles",len(xyz),"stitched vertices",flush=True)

def reduce(role,work):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    inp=np.load(work/(role+"-high.npz"))
    xyz,faces,uvs,parts=inp["xyz"],inp["faces"],inp["uvs"],inp["parts"]
    mesh=bpy.data.meshes.new(role)
    mesh.vertices.add(len(xyz));mesh.vertices.foreach_set("co",xyz.ravel())
    mesh.loops.add(faces.size);mesh.loops.foreach_set("vertex_index",faces.ravel())
    mesh.polygons.add(len(faces));mesh.polygons.foreach_set("loop_start",np.arange(0,faces.size,3,dtype=np.int32))
    for name in PARTS[role]:mesh.materials.append(bpy.data.materials.new(name))
    mesh.polygons.foreach_set("material_index",parts)
    mesh.update(calc_edges=True)
    uv=mesh.uv_layers.new(name="DyeAtlas");uv.data.foreach_set("uv",uvs.ravel())
    obj=bpy.data.objects.new(role,mesh);bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active=obj
    dec=obj.modifiers.new("Preserve the silhouette and common seams","DECIMATE")
    dec.ratio=BUDGET[role]/len(faces);dec.use_collapse_triangulate=True
    bpy.ops.object.modifier_apply(modifier=dec.name)
    mesh=obj.data;mesh.calc_loop_triangles()
    n=len(mesh.vertices);m=len(mesh.polygons)
    pos=np.empty(n*3,dtype=np.float32);mesh.vertices.foreach_get("co",pos)
    faces=np.empty(m*3,dtype=np.int32);mesh.loops.foreach_get("vertex_index",faces)
    uvs=np.empty(m*6,dtype=np.float32);mesh.uv_layers.active.data.foreach_get("uv",uvs)
    parts=np.empty(m,dtype=np.int32);mesh.polygons.foreach_get("material_index",parts)
    np.savez(work/(role+"-fit.npz"),xyz=pos.reshape(-1,3),faces=faces.reshape(-1,3),
             uv=uvs.reshape(-1,3,2),parts=parts)
    print("REDUCED",role,m,n,np.bincount(parts).tolist(),flush=True)

if __name__=="__main__":
    args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else sys.argv[1:]
    mode, role, working, *other=args
    if mode=="prepare":prepare(role,Path(other[0]),Path(working))
    else:reduce(role,Path(working))

