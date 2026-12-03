"""Compare posed tunic, trouser and belt surfaces to the cloud sculpt at rest.

Run from the project with an author directory and a guard_qa/GuardReview.tscn
recording. Cloud source colours identify the pieces even when the final dye changes.
"""
import json
import os
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates

sys.path.insert(0, str(Path(os.environ["TEMP"]) / "fupai-contact-python-deps"))
import trimesh
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "build/art-source/hunyuan"))
from game_figures import read_glb, array

author, recording = map(Path, sys.argv[1:])
document, binary = read_glb(author / "candidate/stockade_guard.glb")
body = next(node for node in document["nodes"] if node["name"].endswith("InkPartTunic"))
primitive = document["meshes"][body["mesh"]]["primitives"][0]
attributes = {name: array(document, binary, index) for name, index in primitive["attributes"].items()}
vertices = attributes["POSITION"]
faces = array(document, binary, primitive["indices"]).reshape(-1, 3)
centre = vertices[faces].mean(axis=1)

# The source texture distinguishes the green tunic from the brown belt and trousers.
dye = np.asarray(Image.open(author / "guard_dye.jpg").convert("RGB"))
height, width = dye.shape[:2]
uv = attributes["TEXCOORD_0"][faces].mean(axis=1) - [4., 0.]
x, y = np.floor(uv * [width, height]).astype(int).T
red, green, blue = dye[y.clip(0, height-1), x.clip(0, width-1)].astype(float).T
tunic = (green > red + 5) & (blue > red + 1) & (centre[:, 1] > .60) & (centre[:, 1] < .915)
underneath = (red > green + 2) & (green > blue) & (abs(centre[:, 0]) < .205)
underneath &= (centre[:, 1] > .205) & (centre[:, 1] < .805)

bones = [document["nodes"][joint]["name"] for joint in document["skins"][body["skin"]]["joints"]]
weights, joints = attributes["WEIGHTS_0"], attributes["JOINTS_0"]
arm_joints = [i for i, name in enumerate(bones) if any(part in name for part in ("Wrist", "Elbow", "SleeveCap", "Shoulder"))]
arm_weight = (np.isin(joints, arm_joints) * weights).sum(axis=1)
tunic &= arm_weight[faces].mean(axis=1) < .10
underneath &= arm_weight[faces].mean(axis=1) < .10

ids = np.unique(faces[tunic | underneath])
tunic_faces = np.searchsorted(ids, faces[tunic])
under_faces = np.searchsorted(ids, faces[underneath])
rest = vertices[ids]
homogeneous = np.c_[rest, np.ones(len(ids))]
weights, joints = weights[ids], joints[ids]
motion_uv = attributes["TEXCOORD_1"][ids]
atlas_coords = [motion_uv[:, 1]-.5, motion_uv[:, 0]*8.-.5]
alpha = attributes["COLOR_0"][ids, 3:4]

def intersections(positions):
    cloth = trimesh.Trimesh(positions, tunic_faces, process=False)
    other = trimesh.Trimesh(positions, under_faces, process=False)
    manager = trimesh.collision.CollisionManager()
    manager.add_object("tunic", cloth)
    _, contacts = manager.in_collision_single(other, return_data=True)
    return {(contact.index("tunic"), contact.index("__external")) for contact in contacts}

static = intersections(rest)
print("rest", len(static), "shirt", len(tunic_faces), "trousers and rope", len(under_faces))
for sample in json.loads(recording.read_text(encoding="utf8")):
    matrices = np.array([sample["bones"][name] for name in bones]).reshape(-1, 3, 4)
    posed = np.einsum("vj,vjai,vi->va", weights, matrices[joints], homogeneous)
    grid = np.asarray(sample["cloth"]).reshape(-1, 8, 3)
    motion = np.stack([map_coordinates(grid[:, :, axis], atlas_coords, order=1,
                                       mode="nearest", prefilter=False) for axis in range(3)], axis=1)
    posed += motion * alpha * (alpha > .003)
    current = intersections(posed)
    fresh = current - static
    apart = []
    for top, bottom in fresh:
        left = rest[tunic_faces[top]]
        right = rest[under_faces[bottom]]
        if np.linalg.norm(left[:,None,:] - right[None,:,:], axis=2).min() > .008:
            apart.append(top)
    print(sample["ms"], len(current), len(fresh), "originally apart >8mm", len(apart),
          "unique tunic tris", len(set(apart)))
