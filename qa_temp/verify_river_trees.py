"""Audit baked GLB geometry with NumPy, SciPy and Shapely 2 (offline only)."""
from pathlib import Path
import json
import struct

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import shapely

PACKS = Path(__file__).resolve().parents[1] / "assets/world/campaign"


def triangles(path, *, names=False):
    data = path.read_bytes()
    json_size = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + json_size])
    binary = memoryview(data)[28 + json_size:]

    def array(index):
        access = gltf["accessors"][index]
        view = gltf["bufferViews"][access["bufferView"]]
        width = {"SCALAR": 1, "VEC3": 3}[access["type"]]
        dtype = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[access["componentType"]])
        offset = view.get("byteOffset", 0) + access.get("byteOffset", 0)
        stride = view.get("byteStride", dtype.itemsize * width)
        return np.ndarray((access["count"], width), dtype, binary, offset, (stride, dtype.itemsize))

    # Both environment exporters bake world positions into mesh vertices.
    for i in gltf["scenes"][gltf["scene"]]["nodes"]:
        node = gltf["nodes"][i]
        if "mesh" not in node:
            continue
        assert not {"matrix", "translation", "scale", "rotation", "children"} & node.keys(), node["name"]
        prefix, kind = node["name"].rsplit("__",1)
        if names and not prefix.startswith(("FortShore_","FortParade","FortApproach")):
            continue
        if not names and kind not in {"Bark","WillowSpray","BroadSpray","PineSpray","Roof","Wall","Floor","DyedCloth","Earth","Riverbank"}:
            continue
        for primitive in gltf["meshes"][node["mesh"]]["primitives"]:
            yield node["name"] if names else kind, array(primitive["attributes"]["POSITION"]), array(primitive["indices"]).reshape(-1,3)


def bark_islands(vertices, faces):
    # Welding the UV/normal seams recovers each original trunk, branch and spreading root.
    positions, remap = np.unique(vertices.round(5), axis=0, return_inverse=True)
    edges = remap[faces].reshape(-1,3)
    graph = coo_matrix((np.ones(edges.size), (edges.ravel(), np.roll(edges,1,axis=1).ravel())),
                       (len(positions), len(positions))).tocsr()
    count, labels = connected_components(graph, directed=False)
    for i in range(count):
        yield positions[labels == i]


def audit(paths, water_height):
    roofs, plants, ground, roots = [], [], [], []
    for path in paths:
        for kind, vertices, faces in triangles(PACKS / (path + ".glb")):
            if kind in {"Earth", "Riverbank"}:
                ground.append(vertices[faces])
            elif kind == "Bark":
                for island in bark_islands(vertices, faces):
                    plants.append(shapely.MultiPoint(island[:,[0,2]]).convex_hull)
                    if len(island) == 40 and np.ptp(island[:,1]) > 2.7:
                        roots.append(island[np.argsort(island[:,1])[:8]].mean(axis=0))
            else:
                target = roofs if kind in {"Roof","Wall","Floor","DyedCloth"} else plants
                flat = vertices[faces][:,:,[0,2]]
                target.extend(shapely.convex_hull(shapely.multipoints(flat)))
    structure = shapely.STRtree(roofs)
    _, gap = structure.query_nearest(plants, return_distance=True, all_matches=False)
    land = np.concatenate(ground).astype(np.float64)
    land_index = shapely.STRtree(shapely.polygons(land[:,:,[0,2]]))
    unsupported = 0
    for x, y, z in roots:
        hits = land[land_index.query(shapely.Point(float(x),float(z)), predicate="intersects")]
        normals = np.cross(hits[:,1] - hits[:,0], hits[:,2] - hits[:,0])
        slope_ok = np.abs(normals[:,1]) > .64 * np.linalg.norm(normals,axis=1)
        normals = normals[slope_ok]
        a = hits[slope_ok,0]
        height = a[:,1] - (normals[:,0]*(x-a[:,0]) + normals[:,2]*(z-a[:,2]))/normals[:,1]
        if not np.any((height>water_height+.13) & (np.abs(height-y-.10)<.025)):
            print("root", (x,y,z), "nearby ground offsets", height-y, flush=True)
            unsupported += 1
    result = {"packs":paths, "trunks":len(roots), "unsupported":unsupported, "clashing_components":int((gap<.001).sum()),
              "minimum_clearance_m":round(float(gap.min()),3), "maximum_shader_sway_m":.035}
    print(json.dumps(result), flush=True)
    assert roots and not unsupported and gap.min() >= .80, result


def audit_quay():
    roofs, bases, gate, ground = {}, {}, [], []
    for name, vertices, faces in triangles(PACKS / "harbour.glb", names=True):
        group, kind = name.rsplit("__",1)
        flat = vertices[faces][:,:,[0,2]].astype(float)
        if group.startswith("FortShore_"):
            if kind == "Roof":
                roofs[group] = shapely.union_all(shapely.polygons(flat), grid_size=.001)
            elif kind == "Stone":
                foot = vertices[vertices[:,1] < vertices[:,1].min()+.002]
                bases[group] = shapely.MultiPoint(foot[:,[0,2]]).convex_hull
        elif group == "FortParade" and kind in ("Roof","Stone"):
            gate.extend(shapely.polygons(flat))
        elif group == "FortApproach" and kind in ("Earth","Stone"):
            ground.extend(shapely.polygons(flat))
    assert len(roofs) == len(bases) == 4
    def footprint(polys):
        return shapely.union_all([p for p in polys if p.area > .00001],grid_size=.001)
    gate = footprint(gate)
    ground = footprint(ground).buffer(.003)
    adjacent = min(a.distance(b) for n,a in roofs.items() for m,b in roofs.items() if n<m)
    wall_gap = min(r.distance(gate) for r in roofs.values())
    overhang = sum(base.difference(ground).area for base in bases.values())
    print(json.dumps({"houses":len(roofs),"eave_gap_m":round(adjacent,3),"gate_gap_m":round(wall_gap,3),
                      "unsupported_foundation_m2":round(overhang,3)}),flush=True)
    assert adjacent > .50 and wall_gap > .80 and overhang < .01


if __name__ == "__main__":
    audit(["bridge_village","bridge_banks"],-10.6)
    audit(["harbour"],-10.5)
    audit_quay()
