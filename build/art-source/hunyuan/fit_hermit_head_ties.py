"""Bind the two scanned head ties to the creek scholar's cloth atlas."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from game_figures import DTYPES, GameGLB, array, read_glb, smooth, transforms


def bind_ties(source, output):
    doc, original = read_glb(source / "hermit.glb")
    cloth = json.loads((source / "hermit_cloth.json").read_bytes())
    head = next(node for node in doc["nodes"] if node["name"] == "InkPartHead")
    prim = doc["meshes"][head["mesh"]]["primitives"][0]
    attrs = prim["attributes"]
    pos = array(doc, original, attrs["POSITION"])
    triangles = array(doc, original, prim["indices"]).reshape(-1, 3)
    points, welded = np.unique(pos.round(5), axis=0, return_inverse=True)
    edges = welded[triangles[:, [0, 1, 1, 2, 2, 0]]].reshape(-1, 2)

    # Below the bun, the two inner strips and the forked outer strip are
    # disconnected from the scalp. Welding UV seams restores each strip.
    below_knot = (points[:, 1] < 1.65) & ((points[:, 2] > .07) | (points[:, 0] > .075))
    ids = np.flatnonzero(below_knot)
    edges = np.searchsorted(ids, edges[below_knot[edges].all(axis=1)])
    graph = coo_matrix((np.ones(len(edges)), edges.T), shape=(len(ids), len(ids)))
    count, labels = connected_components(graph, directed=False)
    tails = [ids[labels == i] for i in range(count) if points[ids[labels == i], 1].min() < 1.35]
    if len(tails) != 3:
        raise ValueError(f"Expected three free strips below the scholar's knot, found {len(tails)}")
    tails.sort(key=lambda strip: points[strip, 0].mean())

    coords = array(doc, original, attrs["TEXCOORD_1"])
    color = array(doc, original, attrs["COLOR_0"])
    joints = array(doc, original, attrs["JOINTS_0"])
    weights = array(doc, original, attrs["WEIGHTS_0"])
    bones = [doc["nodes"][i]["name"] for i in doc["skins"][head["skin"]]["joints"]]
    _, matrices = transforms(doc)
    head_id = next(i for i, node in enumerate(doc["nodes"]) if node["name"] == "Head")
    head_inverse = np.linalg.inv(matrices[head_id])
    strips = {"ScarfL": np.concatenate(tails[:2]), "ScarfR": tails[2]}

    row_start = 0
    for patch in cloth["patches"]:
        rows, cols = patch["rows"], patch["cols"]
        if patch["name"] in strips:
            strip = strips[patch["name"]]
            vertices = np.isin(welded, strip)
            p = points[strip]
            # Slice the real triangles so the three control columns fit the
            # width and the existing zigzag of the ribbons at every height.
            faces = triangles[vertices[triangles].all(axis=1)]
            edge = pos[faces[:, [0, 1, 1, 2, 2, 0]]].reshape(-1, 2, 3)
            ceiling, tip = float(p[:, 1].max()), float(p[:, 1].min())
            levels = np.linspace(ceiling - .001, tip + .001, rows)
            grid = []
            for y in levels:
                lo, hi = edge[:, 0], edge[:, 1]
                cut = ((lo[:, 1] < y) != (hi[:, 1] < y))
                u = (y - lo[cut, 1]) / (hi[cut, 1] - lo[cut, 1])
                cross = lo[cut] + u[:, None] * (hi[cut] - lo[cut])
                left, right = cross[cross[:, 0].argmin()], cross[cross[:, 0].argmax()]
                grid.append(np.linspace(left, right, cols))
            grid = np.asarray(grid)
            patch["anchor"] = "Head"
            patch["points"] = (grid.reshape(-1, 3) @ head_inverse[:3, :3].T + head_inverse[:3, 3]).round(6).tolist()
            patch["max_slack"] = .15
            patch["parts"] = ["InkPartHead"]
            y = pos[vertices, 1]
            along = np.clip((levels[0] - y) / (levels[0] - levels[-1]), 0., 1.)
            x_min = np.interp(y, levels[::-1], grid[::-1, 0, 0])
            x_max = np.interp(y, levels[::-1], grid[::-1, -1, 0])
            across = np.clip((pos[vertices, 0] - x_min) / np.maximum(x_max - x_min, .003), 0., 1.)
            coords[vertices, 0] = (.5 + across * (cols - 1)) / 8.
            coords[vertices, 1] = row_start + .5 + along * (rows - 1)
            color[vertices, 3] = smooth(0., .20, along)
            joints[vertices] = [bones.index("ClothHead"), 0, 0, 0]
            weights[vertices] = [1., 0., 0., 0.]
        row_start += rows + 1

    # The pin is welded to the bun. Mark the triangles of its two projecting ends.
    # Free ribbon vertices already have positive simulation rows. The pinned
    # ribbon knot and pin can use unused U coordinates without changing cloth motion.
    pin_tips = (np.abs(pos[:, 0]) > .076) & (np.abs(pos[:, 1]-1.698) < .022)
    pin = np.unique(triangles[np.any(pin_tips[triangles], axis=1)])
    uv = array(doc, original, attrs["TEXCOORD_0"]) - [4., 0.]
    dye = np.asarray(Image.open(Path(__file__).resolve().parents[3] / "assets/world/cast_dyes/hermit_dye.jpg"))
    texel = np.clip((uv * [dye.shape[1], dye.shape[0]]).astype(int), [0, 0], [dye.shape[1]-1, dye.shape[0]-1])
    # The source atlas distinguishes the tan knot from the adjacent black hair.
    knot = ((coords[:, 1] == 0.) & (pos[:, 1] > 1.636) & (pos[:, 1] < 1.69) &
            (pos[:, 2] > .058) & (dye[texel[:, 1], texel[:, 0], 0] > 85))
    assert not np.any(color[pin, 3]) and not np.any(color[knot, 3])
    coords[pin, 0] = 2.
    coords[knot, 0] = 3.
    game = GameGLB()
    game.doc = doc
    game.binary = bytearray(original)
    for key, data in [("TEXCOORD_1", coords), ("COLOR_0", color), ("JOINTS_0", joints), ("WEIGHTS_0", weights)]:
        acc = doc["accessors"][attrs[key]]
        view = doc["bufferViews"][acc["bufferView"]]
        dtype = np.dtype(DTYPES[acc["componentType"]])
        target = np.ndarray(data.shape, dtype, buffer=game.binary,
                            offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                            strides=(view.get("byteStride", data.shape[1] * dtype.itemsize), dtype.itemsize))
        target[:] = data
        acc.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
    output.mkdir(parents=True, exist_ok=True)
    game.write(output / "hermit.glb")
    (output / "hermit_cloth.json").write_text(json.dumps(cloth, separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    bind_ties(args.source, args.output)
