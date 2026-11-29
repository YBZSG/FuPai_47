from collections import defaultdict
from math import sqrt
from pathlib import Path
import json
import struct
import sys

# Only normals change. Positions, indices, colors and the collision/footing stay
# at their authored coordinates. Split glTF vertices on each painted face
# share the local normal across the slope, with sharp cuts preserved on shelves.
width = {
    "InkMountain": 1.0,
    "PineLanding": .73,
    "LowerLedge": .69,
    "FallsFace": .59,
    "FallsShelf": .68,
    "ListeningRock": .71,
    "PavilionIsle": .64,
}
source, output = map(Path, sys.argv[1:])
data = bytearray(source.read_bytes())
magic, version, size, json_size, json_kind = struct.unpack_from("<4s4I", data)
assert magic == b"glTF" and version == 2 and size == len(data) and json_kind == 0x4E4F534A
glb = json.loads(data[20:20 + json_size])
bin_at = 20 + json_size + 8

def vec3_accessor(index):
    accessor = glb["accessors"][index]
    view = glb["bufferViews"][accessor["bufferView"]]
    assert accessor["componentType"] == 5126 and accessor["type"] == "VEC3" and view["buffer"] == 0
    stride = view.get("byteStride", 12)
    start = bin_at + view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    return [start + i * stride for i in range(accessor["count"])]

for node in glb["nodes"]:
    name = node.get("name", "")
    if name not in width:
        continue
    touched = 0
    for surface in glb["meshes"][node["mesh"]]["primitives"]:
        attrs = surface["attributes"]
        vp, vn = vec3_accessor(attrs["POSITION"]), vec3_accessor(attrs["NORMAL"])
        assert len(vp) == len(vn)
        positions = defaultdict(list)
        normals = [struct.unpack_from("<3f", data, p) for p in vn]
        for i, p in enumerate(vp):
            positions[struct.unpack_from("<3f", data, p)].append(i)
        for group in positions.values():
            if len(group) < 2:
                continue
            for i in group:
                orig = normals[i]
                compatible = [normals[j] for j in group if sum(a*b for a,b in zip(orig, normals[j])) >= (.05 if name == "InkMountain" else .42)]
                center = tuple(sum(n[k] for n in compatible) for k in range(3))
                center_length = sqrt(sum(v*v for v in center))
                mix = width[name]
                normal = tuple(a*(1.-mix)+b/center_length*mix for a,b in zip(orig, center))
                length = sqrt(sum(v*v for v in normal))
                struct.pack_into("<3f", data, vn[i], *(v/length for v in normal))
                touched += 1
    print(f"{name}: {touched} normals")
output.write_bytes(data)
