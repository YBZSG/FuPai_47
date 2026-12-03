"""Split the pole fighter's existing skirt and sash along the sewn panels, retaining the dye and waist anchors."""
import argparse
import json
from pathlib import Path
import sys

import numpy as np
from scipy.interpolate import RegularGridInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hunyuan"))
from game_figures import GameGLB, array, read_glb, transforms


def fit(source, destination):
    doc, blob = read_glb(source)
    model = GameGLB()
    model.doc, model.binary = doc, bytearray(blob)
    names = {node["name"]: i for i, node in enumerate(doc["nodes"])}
    pelvis = names["pole__Pelvis"]
    _, world = transforms(doc)
    waist = world[pelvis][:3, 3]
    garment = doc["nodes"][names["pole__FittedGarments"]]
    primitive, = doc["meshes"][garment["mesh"]]["primitives"]
    attrs = primitive["attributes"]
    coords = array(doc, blob, attrs["POSITION"])
    uv = array(doc, blob, attrs["TEXCOORD_0"])
    joints = array(doc, blob, attrs["JOINTS_0"])
    weights = array(doc, blob, attrs["WEIGHTS_0"])
    bones = [doc["nodes"][i]["name"] for i in doc["skins"][garment["skin"]]["joints"]]
    faces = array(doc, blob, primitive["indices"]).reshape(-1, 3)
    edges = faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    graph = coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(len(coords), len(coords)))
    count, islands = connected_components(graph, directed=False)
    fabric = {"patches": [], "colliders": []}
    for side in "LR":
        fabric["colliders"].append({"name": "Thigh"+side, "a_joint": "Thigh"+side, "a": [0,-.028,0],
                                  "b_joint": "Shin"+side, "b": [0,.03,0], "radius": .145})
        fabric["colliders"].append({"name": "Calf"+side, "a_joint": "Shin"+side, "a": [0,0,0],
                                  "b_joint": "Shin"+side, "b": [0,-.22,0], "radius": .12})
    # The trousers meet the sash at the fixed pelvis. A thigh-only waistband rises
    # through the pinned skirt at the deepest pole lunge.
    kept = np.ones(len(faces), dtype=bool)
    for island in range(count):
        verts = np.nonzero(islands == island)[0]
        influencing = {bones[k] for k in joints[verts][weights[verts] > 0]}
        side = next((s for s in "LR" if "ClothCoat"+s in influencing), None)
        if side is None:
            if any(influencing == {"ClothThigh"+s,"ClothShin"+s} for s in "LR"):
                rows = verts[coords[verts, 1] > .625]
                t = np.clip((coords[rows, 1]-.625)/.17, 0., 1.)
                waist_weight = t*t*(3.-2.*t)
                empty = np.argmin(weights[rows], axis=1)
                if (weights[rows,empty] != 0).any():
                    raise ValueError("Trouser waistband has no free pelvis influence")
                weights[rows] *= (1.-waist_weight[:,None])
                weights[rows,empty] = waist_weight
                joints[rows,empty] = bones.index("ClothPelvis")
            continue
        skirt = "ClothThigh"+side in influencing
        name = ("WrapPanel" if skirt else "SashTail") + side
        mask = islands[faces[:, 0]] == island
        kept[mask] = False
        # Rip only the original sewing islands, reusing the rendered vertices, normals and pigments.
        local = coords[verts] - waist
        patch_uv = uv[verts].copy()
        patch_uv[:, 1] = (uv[verts, 1].max() - uv[verts, 1]) / np.ptp(uv[verts, 1])
        attributes = {}
        for key in ("POSITION", "NORMAL", "TEXCOORD_0", "COLOR_0"):
            acc = doc["accessors"][attrs[key]]
            values = local if key == "POSITION" else array(doc, blob, attrs[key])[verts]
            new = model.accessor(values, acc["type"], acc["componentType"])
            if acc.get("normalized"):
                doc["accessors"][new]["normalized"] = True
            attributes[key] = new
        attributes["TEXCOORD_1"] = model.accessor(patch_uv, "VEC2")
        sub = {"attributes": attributes,
               "indices": model.accessor(np.searchsorted(verts, faces[mask]), "SCALAR", 5123)}
        model.node("pole__"+name, parent=pelvis, mesh=model.mesh(name, sub))

        # Sample the regular sewn mesh in its own UV coordinates.
        u, ui = np.unique(patch_uv[:,0].round(5), return_inverse=True)
        v, vi = np.unique(patch_uv[:,1].round(5), return_inverse=True)
        grid = np.full((len(v), len(u), 3), np.nan)
        grid[vi,ui] = local
        if not np.isfinite(grid).all():
            raise ValueError(f"Incomplete sewing grid in {name}")
        cols, rows = (8, 8) if skirt else (3, 4)
        vv, uu = np.meshgrid(np.linspace(v[0],v[-1],rows), np.linspace(u[0],u[-1],cols), indexing="ij")
        points = RegularGridInterpolator((v,u), grid)(np.stack((vv,uu),axis=-1)).reshape(-1,3)
        fabric["patches"].append({"name":name,"parts":[name],"anchor":"Pelvis","cols":cols,"rows":rows,
            "points":points.round(6).tolist(),"inv_mass":[0] * cols + [1] * (cols*(rows-1)),
            "pin_targets":{},"ground_contact":True,"hem_joints":["ShinL","AnkleL","ShinR","AnkleR"],
            "colliders":["ThighL","ThighR","CalfL","CalfR"],"max_slack":.034 if skirt else .025})
    if len(fabric["patches"]) != 4:
        raise ValueError("Expected two split skirt and two sash panels")
    for key, values in (("JOINTS_0", joints), ("WEIGHTS_0", weights)):
        acc = doc["accessors"][attrs[key]]
        attrs[key] = model.accessor(values, acc["type"], acc["componentType"])
    primitive["indices"] = model.accessor(faces[kept], "SCALAR", 5123)
    model.write(destination/"pole.glb")
    (destination/"pole_cloth.json").write_text(json.dumps(fabric, separators=(",",":")), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source",type=Path)
    parser.add_argument("destination",type=Path)
    args = parser.parse_args()
    fit(args.source, args.destination)

