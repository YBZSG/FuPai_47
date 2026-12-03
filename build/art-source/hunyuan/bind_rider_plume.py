"""Bind the supplied commander's horsehair plume to the existing cloth atlas."""
import json
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from game_figures import GameGLB, array, read_glb, smooth, transforms


def bind(folder):
    mesh_path = folder / "rider.glb"
    pattern_path = folder / "rider_cloth.json"
    doc, blob = read_glb(mesh_path)
    pattern = json.loads(pattern_path.read_text("utf-8"))
    body = next(n for n in doc["nodes"] if n["name"] == "general__InkPartTunic")
    primitive = doc["meshes"][body["mesh"]]["primitives"][0]
    attributes = primitive["attributes"]
    verts = array(doc, blob, attributes["POSITION"])
    vertices, welded = np.unique(verts.round(5), axis=0, return_inverse=True)
    triangles = welded[array(doc, blob, primitive["indices"]).reshape(-1, 3)]
    edges = np.concatenate([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]])
    edges = np.unique(np.sort(edges, axis=1), axis=0)
    graph = coo_matrix((np.ones(len(edges), dtype=bool), (edges[:, 0], edges[:, 1])),
                       shape=(len(vertices), len(vertices))).tocsr()

    # Cut the narrow socket only. Connectivity keeps the separate hanging tips
    # and excludes the helmet even where its silhouette overlaps the horsehair.
    y, z = vertices[:, 1], vertices[:, 2]
    free = np.flatnonzero(~((y >= 1.692) & (y <= 1.714) & (z < .001)))
    _, islands = connected_components(graph[free, :][:, free], directed=False)
    plume = free[islands == islands[np.argmax(y[free])]]
    points = vertices[plume]
    root = (points[:, 1] < 1.727) & (points[:, 2] < 0) & (points[:, 2] > -.072) & (abs(points[:, 0]) < .055)
    # Strands sliding across each other must share a displacement at the same
    # station, including the sculpted core hidden between them.
    socket = points[root].mean(0)
    direction = points[np.argmax(np.linalg.norm(points-socket, axis=1))] - socket
    direction[1] = 0.
    distance = (points-socket) @ direction
    fraction = np.clip(distance / distance.max(), 0., 1.)
    rows, cols = 8, 3
    stations = np.linspace(0., 1., rows)
    centre = np.asarray([np.median(points[abs(fraction-t) <= .58/(rows-1)], axis=0) for t in stations])
    side = np.array([centre[-1, 2]-centre[0, 2], 0., centre[0, 0]-centre[-1, 0]])
    side /= np.linalg.norm(side)
    widths = np.array([.007, .013, .021, .024, .025, .022, .016, .009])
    _, world = transforms(doc)
    head = next(m for n, m in zip(doc["nodes"], world) if n["name"] == "general__Head")
    local = (centre[:, None, :] + widths[:, None, None]*np.array([-1., 0., 1.])[None, :, None]*side - head[:3, 3]) @ np.linalg.inv(head[:3, :3]).T

    pattern["patches"] = [p for p in pattern["patches"] if p["name"] != "Horsehair"]
    start = sum(p["rows"] + 1 for p in pattern["patches"])
    pattern["patches"].append({
        "name": "Horsehair", "anchor": "Head", "rows": rows, "cols": cols,
        "points": local.reshape(-1, 3).round(6).tolist(), "inv_mass": [0.]*(2*cols) + [1.]*(cols*(rows-2)),
        "colliders": ["Helmet"], "pin_targets": {}, "parts": [], "max_slack": .085,
    })
    pattern["colliders"] = [c for c in pattern["colliders"] if c["name"] != "Helmet"]
    pattern["colliders"].append({"name": "Helmet", "a_joint": "Head", "b_joint": "Head",
                                 "a": [0., .067, -.028], "b": [0., .083, -.023], "radius": .094})

    # Modify just the UV2 cloth coordinates and motion weight on the original vertices.
    output = GameGLB()
    output.doc, output.binary = doc, bytearray(blob)
    mask = np.isin(welded, plume)
    geo_ids = np.searchsorted(plume, welded[mask])
    progress = fraction[geo_ids]
    spine = np.stack([np.interp(progress, stations, centre[:, i]) for i in range(3)], axis=1)
    across = np.clip(((verts[mask]-spine) @ side) / np.interp(progress, stations, widths), -1., 1.)
    for key in ("TEXCOORD_1", "COLOR_0"):
        acc = doc["accessors"][attributes[key]]
        view = doc["bufferViews"][acc["bufferView"]]
        values = array(doc, blob, attributes[key])
        if key == "TEXCOORD_1":
            values[mask, 0] = (1.5 + across) / 8
            values[mask, 1] = start + .5 + progress*(rows-1)
        else:
            values[mask, 3] = .85*smooth(.08, .38, progress)
        start_byte = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        dest = np.ndarray(values.shape, dtype=values.dtype, buffer=output.binary, offset=start_byte,
                          strides=(view.get("byteStride", values.strides[0]), values.itemsize))
        dest[:] = values
        acc.update(min=values.min(0).tolist(), max=values.max(0).tolist())
        del dest
    output.write(mesh_path)
    pattern_path.write_text(json.dumps(pattern, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Bound {mask.sum()} plume vertices, {len(plume)} welded points, {rows} rows")


if __name__ == "__main__":
    bind(Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[3] / "assets/world/hunyuan")

