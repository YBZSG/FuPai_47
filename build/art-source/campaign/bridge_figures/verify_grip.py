"""Check the exported left/right hands against a Godot Skeleton3D recording."""
import gzip
import json
import sys
from itertools import combinations
from pathlib import Path

import numpy as np
from embreex.mesh_construction import TriangleMesh
from embreex.rtcore_scene import EmbreeScene

from reduce_figures import accessor, load_glb

DIGITS = ("Thumb", "Index", "Middle", "Ring", "Little")


def matrices(rows):
    upper = np.array(rows).reshape(-1, 3, 4)
    transforms = np.tile(np.eye(4), (len(upper), 1, 1))
    transforms[:, :3] = upper
    return transforms


def triangle_edges(faces):
    pairs = np.concatenate((faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]))
    return np.unique(np.sort(pairs, axis=1), axis=0)


def crossed(scene, vertices, edges):
    start, end = vertices[edges].transpose(1, 0, 2)
    length = np.linalg.norm(end - start, axis=1)
    forward = (end - start) / length[:, None]
    # Exclude endpoint contacts on the common web of two digits.
    inset = .00025
    result = scene.run(np.ascontiguousarray(start + forward * inset, dtype="f"),
                       np.ascontiguousarray(forward, dtype="f"), query="INTERSECT", output=1)
    return np.any((result["primID"] >= 0) & (result["tfar"] < length - 2 * inset))


def verify(role, recording):
    folder = Path(__file__).resolve().parent
    game = folder.parents[3] / "assets/world/bridge_figures"
    doc, buffer = load_glb(game / (role.title() + ".glb"))
    take = json.loads(recording.read_bytes() if recording.suffix == ".json" else gzip.decompress(recording.read_bytes()))
    names = take["names"]
    rest = matrices(take["rest"])
    inverse = np.linalg.inv(rest)
    assert take["frames"], "Empty Godot recording"
    assert rest[names.index("Hand.L"), 0, 3] < rest[names.index("Hand.R"), 0, 3]
    for side in ("L", "R"):
        arm = next(node for node in doc["nodes"] if node["name"] == "Arm_" + side)
        mesh, = doc["meshes"][arm["mesh"]]["primitives"]
        attr = mesh["attributes"]
        vertices = accessor(doc, buffer, attr["POSITION"])
        homogeneous = np.c_[vertices, np.ones(len(vertices))]
        triangles = accessor(doc, buffer, mesh["indices"]).reshape(-1, 3)
        bones = doc["skins"][arm["skin"]]["joints"]
        remap = np.array([names.index(doc["nodes"][j]["name"]) for j in bones])
        joints = remap[accessor(doc, buffer, attr["JOINTS_0"])]
        weights = accessor(doc, buffer, attr["WEIGHTS_0"])
        knuckles = np.array([rest[names.index(d + "1." + side), :3, 3] for d in DIGITS[1:]])
        distal = knuckles.mean(0) - rest[names.index("Hand." + side), :3, 3]
        across = knuckles[0] - knuckles[-1]
        inward = np.cross(distal, across) * (1 if side == "L" else -1)
        holding_pole = role == "carrier" and side == "L"
        if holding_pole:
            yoke, bamboo_buffer = load_glb(game / "Yoke.glb")
            bamboo_node = next(node for node in yoke["nodes"] if node["name"] == "Bamboo")
            bamboo, = yoke["meshes"][bamboo_node["mesh"]]["primitives"]
            bamboo_vertices = accessor(yoke, bamboo_buffer, bamboo["attributes"]["POSITION"])
            bamboo_faces = accessor(yoke, bamboo_buffer, bamboo["indices"]).reshape(-1, 3)
            bamboo_edges = triangle_edges(bamboo_faces)
            hand_edges = triangle_edges(triangles)
            bamboo_scene = EmbreeScene()
            bamboo_geometry = TriangleMesh(bamboo_scene, np.ascontiguousarray(bamboo_vertices, dtype="f"),
                                           np.ascontiguousarray(bamboo_faces, dtype=np.int32))
        patches = {}
        for digit in DIGITS:
            ids = [names.index(digit + str(k) + "." + side) for k in (1, 2, 3)]
            influence = (weights * np.isin(joints, ids)).sum(1)
            faces = triangles[influence[triangles].min(1) > .51]
            patches[digit] = faces, triangle_edges(faces)
            tips = vertices[(weights * (joints == ids[-1])).sum(1) > .65]
            tip = tips.mean(0)
            if digit == "Thumb":
                assert (tip - knuckles.mean(0)) @ across > 0, f"{role} {side} thumb crosses the radial edge"
            else:
                assert (tip - rest[ids[0], :3, 3]) @ inward > 0, f"{role} {side} {digit} curls away from the palm"
        for frame, poses in enumerate(take["frames"]):
            pose = matrices(poses)
            if holding_pole:
                pole = np.array(take["equipment"][frame]["transform"]).reshape(3, 4)
                shaft = pole[:, 2] / np.linalg.norm(pole[:, 2])
                center = np.array(take["props"][frame])
                # The first phalanx of the pinky must wrap from the same side
                # as the ring finger. A reversed hook can still pass collision tests.
                sweep = []
                for digit in ("Ring", "Little"):
                    chain = pose[[names.index(digit + str(n) + ".L") for n in (1, 2)], :3, 3] - center
                    radial = chain - np.outer(chain @ shaft, shaft)
                    sweep.append(shaft @ np.cross(radial[0], radial[1]))
                if sweep[0]*sweep[1] <= 0:
                    raise ValueError(f"carrier L frame {frame}: pinky starts to curl against the ring finger")
            deformation = pose @ inverse
            points = np.einsum("vijk,vk,vi->vj", deformation[joints, :3], homogeneous, weights, optimize=True)
            points = np.ascontiguousarray(points, dtype="f")
            if holding_pole:
                local = np.ascontiguousarray(np.linalg.solve(pole[:, :3], (points - pole[:, 3]).T).T, dtype="f")
                hand_scene = EmbreeScene()
                hand_geometry = TriangleMesh(hand_scene, local, np.ascontiguousarray(triangles, dtype=np.int32))
                if crossed(bamboo_scene, local, hand_edges) or crossed(hand_scene, bamboo_vertices, bamboo_edges):
                    raise ValueError(f"carrier L frame {frame}: hand mesh intersects the bamboo")
            surfaces = {}
            for digit, (faces, edges) in patches.items():
                scene = EmbreeScene()
                geometry = TriangleMesh(scene, points, np.ascontiguousarray(faces, dtype=np.int32))
                surfaces[digit] = scene, geometry
            for first, second in combinations(DIGITS, 2):
                if crossed(surfaces[first][0], points, patches[second][1]) or crossed(surfaces[second][0], points, patches[first][1]):
                    raise ValueError(f"{role} {side} frame {frame}: {first} intersects {second}")
        checks = "thumb orientation and ten finger pairs"
        if holding_pole:
            checks += ", pinky wrap and bamboo clearance"
        print(f"{role} {side}: {checks} passed on {len(take['frames'])} frames")


if __name__ == "__main__":
    role = sys.argv[1]
    recording = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).with_name(role.title() + "Motion.json.gz")
    verify(role, recording)
