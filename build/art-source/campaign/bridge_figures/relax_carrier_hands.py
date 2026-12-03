"""Fit the porter's supporting fingers to the bamboo and relax his free hand."""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "hunyuan"))
from game_figures import array, read_glb, transforms, unit

DIGITS = ("Thumb", "Index", "Middle", "Ring", "Little")
POLE_RADIUS = .023


def turns_toward(links, directions):
    parent = Rotation.identity()
    turns = []
    for link, direction in zip(links, directions):
        start = unit(parent.apply(link))
        target = unit(direction)
        axis = np.cross(start, target)
        swing = Rotation.from_rotvec(unit(axis) * np.arctan2(np.linalg.norm(axis), start @ target))
        following = swing * parent
        turns.append(parent.inv() * following)
        parent = following
    return Rotation.concatenate(turns)


def wrap_targets(chain, finger, center, basis):
    if finger == 0:
        # The thumb comes across the pole towards the other pads.
        return center + np.array([[-.039, -.016, .040], [-.025, .006, .033], [-.008, .026, .022]]) @ basis
    start = chain[0].copy()
    axial = ((start - center) @ basis.T)[2]
    targets = []
    for i, length in enumerate(np.linalg.norm(np.diff(chain, axis=0), axis=1)):
        x, y, z = (start - center) @ basis.T
        next_z = axial - (.002 * (i + 1) / 3 if finger >= 3 else 0.)
        radius = (.033, .032, .029)[i]
        span = np.hypot(x, y)
        cosine = (span**2 + radius**2 + (z - next_z)**2 - length**2) / (2 * span * radius)
        angle = np.arctan2(y, x) + np.arccos(np.clip(cosine, -.995, .995))
        start = center + np.array([radius * np.cos(angle), radius * np.sin(angle), next_z]) @ basis
        targets.append(start)
    return np.asarray(targets)


def fit_pads(chain, vertices, weights, edges, goals, center, basis):
    links = np.diff(chain, axis=0)
    directions = []
    root = chain[0].copy()
    for link, target in zip(links, goals):
        direction = unit(target - root)
        directions.append(direction)
        root += direction * np.linalg.norm(link)
    initial = turns_toward(links, directions)
    distal = weights[:, 2] > .72
    fixed = vertices * (1 - weights.sum(axis=1))[:, None]

    def residual(angles):
        turns = initial * Rotation.from_rotvec(angles.reshape(3, 3))
        origin = chain[0].copy()
        parent = Rotation.identity()
        surface = fixed.copy()
        joints = []
        for i, link in enumerate(links):
            parent = parent * turns[i]
            surface += weights[:, i, None] * (origin + parent.apply(vertices - chain[i]))
            origin += parent.apply(link)
            joints.append(origin.copy())
        offsets = (surface - center) @ basis.T
        radial = offsets[:, :2]
        gap = np.linalg.norm(radial, axis=1) - POLE_RADIUS
        start, end = radial[edges[:, 0]], radial[edges[:, 1]]
        delta = end - start
        along = np.clip(-(start * delta).sum(1) / np.maximum((delta * delta).sum(1), 1e-14), 0., 1.)
        edge_gap = np.linalg.norm(start + along[:, None] * delta, axis=1) - POLE_RADIUS
        return np.r_[5. * np.minimum(0., edge_gap - .0018), 1.5 * (gap[distal].min() - .0017),
                     .55 * (joints - goals).ravel(), .0025 * angles]

    solved = least_squares(residual, np.zeros(9), bounds=(-.65, .65), max_nfev=90)
    return initial * Rotation.from_rotvec(solved.x.reshape(3, 3))


def fit_hands(asset, grip):
    doc, buffer = read_glb(asset)
    _, world = transforms(doc)
    nodes = {n["name"]: i for i, n in enumerate(doc["nodes"])}
    for side in ("L", "R"):
        pose = grip[side]
        distal = np.asarray(pose["distal"])
        across = np.asarray(pose["across"])
        inward = unit(np.cross(distal, across)) * (1 if side == "L" else -1)
        mesh = doc["nodes"][nodes["Arm_" + side]]
        prim, = doc["meshes"][mesh["mesh"]]["primitives"]
        triangles = array(doc, buffer, prim["indices"]).reshape(-1, 3)
        attr = prim["attributes"]
        vertices = array(doc, buffer, attr["POSITION"]).astype(float)
        joint_ids = array(doc, buffer, attr["JOINTS_0"])
        skin_weights = array(doc, buffer, attr["WEIGHTS_0"]).astype(float)
        skin = doc["skins"][mesh["skin"]]["joints"]
        if side == "L":
            knuckles = [world[nodes[d + "1.L"]][:3, 3] for d in DIGITS[1:]]
            center = np.mean(knuckles, axis=0) + inward * .041 - distal * .013
            shaft = unit(.966 * across - .259 * distal)
            basis = np.array([unit(distal - shaft * (distal @ shaft)), inward, shaft])
            pose["center"] = (center - world[nodes["Hand.L"]][:3, 3]).round(8).tolist()
            pose["shaft"] = shaft.round(8).tolist()
            output = pose["turns"]
        else:
            output = pose["rest_turns"] = {}
        for finger, digit in enumerate(DIGITS):
            keys = [digit + str(i) for i in (1, 2, 3)]
            bones = [nodes[key + "." + side] for key in keys]
            weights = np.column_stack([(skin_weights * (joint_ids == skin.index(b))).sum(1) for b in bones])
            chain = np.array([world[b][:3, 3] for b in bones])
            pads = vertices[weights[:, 2] > .7]
            tip = pads[np.argmax((pads - chain[-1]) @ unit(chain[-1] - chain[-2]))]
            chain = np.vstack([chain, tip])
            if side == "L":
                faces = triangles[(weights.sum(1)[triangles] > .32).any(axis=1)]
                selected, local_faces = np.unique(faces, return_inverse=True)
                local_faces = local_faces.reshape(-1, 3)
                edges = np.vstack([local_faces[:, pair] for pair in ([0, 1], [1, 2], [2, 0])])
                edges = np.unique(np.sort(edges, axis=1), axis=0)
                goals = wrap_targets(chain, finger, center, basis)
                result = fit_pads(chain, vertices[selected], weights[selected], edges, goals, center, basis)
            else:
                if finger:
                    angles = np.deg2rad([[15,31,42], [17,36,50], [21,43,58], [27,52,68]][finger-1])
                    spread = [.065, .02, -.025, -.045][finger-1]
                    directions = [distal * np.cos(a) + inward * np.sin(a) + across * spread for a in angles]
                else:
                    directions = [distal*d + across*a + inward*b for d,a,b in
                                  ((.69,.60,.29), (.78,.40,.39), (.89,.17,.43))]
                result = turns_toward(np.diff(chain, axis=0), directions)
            output.update(zip(keys, result.as_quat().round(8).tolist()))
    return grip


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("glb", "grip", "output"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    result = fit_hands(args.glb, json.loads(args.grip.read_bytes()))
    args.output.write_text(json.dumps(result, separators=(",", ":")) + "\n", encoding="utf8")
