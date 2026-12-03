"""Extract the chapter-six hull without its stationary landing. Run from the project root."""
import json
import struct
from pathlib import Path

import numpy as np

assets = Path("assets/world/campaign")
with (assets / "harbour.glb").open("rb") as source:
    source.seek(12)
    length, _ = struct.unpack("<II", source.read(8))
    scene = json.loads(source.read(length))
    source.read(8)
    data = source.read()

nodes = {node["name"]: node for node in scene["nodes"]}
yaw = json.loads((assets / "harbour_path.json").read_text())["samples"][-1][2]
c, s = np.cos(yaw), np.sin(yaw)
basis = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
origin = nodes["FerryDeck"]["translation"] - basis @ [1.33, .206, -.35]
output = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": []}],
          "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": []}
buffer = bytearray()

def read(index):
    accessor = scene["accessors"][index]
    view = scene["bufferViews"][accessor["bufferView"]]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[accessor["type"]]
    dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[accessor["componentType"]]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    return np.frombuffer(data, dtype, accessor["count"] * width, start).reshape(-1, width)

def append(array, source_index):
    original = scene["accessors"][source_index]
    array = np.ascontiguousarray(array, dtype=read(source_index).dtype)
    buffer.extend(bytes(-len(buffer) % 4))
    index = len(output["bufferViews"])
    output["bufferViews"].append({"buffer": 0, "byteOffset": len(buffer), "byteLength": array.nbytes})
    accessor = {k: original[k] for k in ("type", "normalized", "componentType") if k in original}
    accessor.update(bufferView=index, count=len(array))
    if "min" in original:
        accessor.update(min=array.min(0).tolist(), max=array.max(0).tolist())
    output["accessors"].append(accessor)
    buffer.extend(array.tobytes())
    return index

for kind in ("Wood", "DarkWood", "Wicker", "Sack", "Rope", "Floor"):
    src = scene["meshes"][nodes["ReturningFerry__" + kind]["mesh"]]["primitives"][0]
    attributes = {key: read(index) for key, index in src["attributes"].items()}
    positions = (attributes["POSITION"] - origin) @ basis
    attributes.update(POSITION=positions, NORMAL=attributes["NORMAL"] @ basis)
    faces = read(src["indices"]).reshape(-1, 3)
    # The piles are shoreward of the port gunwale. The two stationary steps
    # share the Floor material with the raised stern, but are above that deck.
    if kind == "Wood":
        faces = faces[positions[faces, 2].mean(1) > -1.08]
    if kind == "Floor":
        faces = faces[positions[faces, 1].mean(1) < .30]
    used, indices = np.unique(faces.reshape(-1), return_inverse=True)
    attrs = {key: append(array[used], src["attributes"][key]) for key, array in attributes.items()}
    primitive = {"attributes": attrs, "indices": append(indices.reshape(-1, 1), src["indices"])}
    index = len(output["meshes"])
    output["meshes"].append({"primitives": [primitive]})
    output["nodes"].append({"name": kind, "mesh": index})
    output["scenes"][0]["nodes"].append(index)

buffer.extend(bytes(-len(buffer) % 4))
output["buffers"].append({"byteLength": len(buffer)})
header = json.dumps(output, separators=(",", ":")).encode()
header += b" " * (-len(header) % 4)
with (assets / "watch_ferry.glb").open("wb") as out:
    out.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(header) + len(buffer), len(header), 0x4E4F534A))
    out.write(header)
    out.write(struct.pack("<II", len(buffer), 0x004E4942))
    out.write(buffer)

