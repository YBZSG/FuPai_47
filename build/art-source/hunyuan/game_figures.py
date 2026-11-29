"""Fit the simplified Hunyuan meshes to the markers used by the playable encounters.

Run game_mesh.py in Blender first, then run this file with the intermediate directory.
The original weapons, fan morph, stirrups and marker transforms come from the game GLBs.
"""
import copy
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation


ROOT = Path(__file__).resolve().parents[3]
CAMPAIGN = ROOT / "assets/world/campaign"
OUTPUT = ROOT / "assets/world/hunyuan"
ROLES = {"hero": ("road_traveler", "road"), "hermit": ("creek_scholar", "creek_scholar"),
         "rider": ("harbour_general", None)}
DTYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_glb(path):
    raw = path.read_bytes()
    length = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20:20+length]), raw[28+length:]


def array(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = np.dtype(DTYPES[acc["componentType"]])
    width = WIDTH[acc["type"]]
    return np.ndarray((acc["count"], width), dtype, buffer=blob,
                      offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                      strides=(view.get("byteStride", width*dtype.itemsize), dtype.itemsize)).copy()


def transforms(doc):
    nodes = doc["nodes"]
    parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
    def world(i):
        node = nodes[i]
        mat = np.eye(4)
        mat[:3, :3] = Rotation.from_quat(node.get("rotation", [0, 0, 0, 1])).as_matrix() @ np.diag(node.get("scale", [1]*3))
        mat[:3, 3] = node.get("translation", [0]*3)
        return world(parents[i]) @ mat if i in parents else mat
    return parents, [world(i) for i in range(len(nodes))]


def smooth(lo, hi, value):
    u = np.clip((value-lo)/(hi-lo), 0, 1)
    return u*u*(3-2*u)


def unit(v):
    return v / np.linalg.norm(v)


def segment(points, a, b, start, end, thickness):
    axis, goal = unit(b-a), unit(end-start)
    cross = np.cross(axis, goal)
    rotation = Rotation.from_rotvec(unit(cross)*np.arctan2(np.linalg.norm(cross), axis@goal)).as_matrix() if np.linalg.norm(cross)>1e-7 else np.eye(3)
    along = (points-a) @ axis
    radial = points-a-along[:, None]*axis
    return start + along[:, None]*(end-start)/np.linalg.norm(b-a) + thickness*radial@rotation.T


class GameGLB:
    def __init__(self):
        self.doc = {"asset": {"version": "2.0", "generator": "Fupai Hunyuan game fit"}, "scene": 0,
                    "scenes": [{"nodes": [0]}], "nodes": [], "meshes": [], "skins": [],
                    "accessors": [], "bufferViews": []}
        self.binary = bytearray()

    def accessor(self, data, kind, component=5126):
        data = np.ascontiguousarray(data, dtype=DTYPES[component]).reshape(-1, WIDTH[kind])
        self.binary.extend(b"\0"*((-len(self.binary))%4))
        views = self.doc["bufferViews"]
        view = {"buffer": 0, "byteOffset": len(self.binary), "byteLength": data.nbytes}
        self.binary.extend(data.tobytes())
        acc = {"bufferView": len(views), "componentType": component, "type": kind, "count": len(data)}
        if kind != "MAT4":
            acc.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
        views.append(view)
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"])-1

    def node(self, name, parent=None, **fields):
        nodes = self.doc["nodes"]
        index = len(nodes)
        nodes.append({"name": name, **fields})
        if parent is not None:
            nodes[parent].setdefault("children", []).append(index)
        return index

    def mesh(self, name, primitive):
        meshes = self.doc["meshes"]
        meshes.append({"name": name, "primitives": [primitive]})
        return len(meshes)-1

    def write(self, path):
        self.doc["buffers"] = [{"byteLength": len(self.binary)}]
        header = json.dumps(self.doc, ensure_ascii=False, separators=(",", ":")).encode()
        header += b" "*((-len(header))%4)
        self.binary.extend(b"\0"*((-len(self.binary))%4))
        path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28+len(header)+len(self.binary)) +
                         struct.pack("<I4s", len(header), b"JSON")+header +
                         struct.pack("<I4s", len(self.binary), b"BIN\0")+self.binary)


def build(role, path, atlas, tile):
    donor, pattern = ROLES[role]
    old, old_blob = read_glb(CAMPAIGN / (donor + ".glb"))
    src, binary = read_glb(path)
    tool, game = GameGLB(), {}
    _, world = transforms(old)
    _, source_world = transforms(src)
    face = np.array([-1, 1, -1])
    source = {n["name"]: m[:3, 3]*face for n, m in zip(src["nodes"], source_world)}
    seen = {}
    def copy_accessor(index):
        if index not in seen:
            a = old["accessors"][index]
            seen[index] = tool.accessor(array(old, old_blob, index), a["type"], a["componentType"])
            if a.get("normalized"):
                tool.doc["accessors"][seen[index]]["normalized"] = True
        return seen[index]

    # Accessories retain their original mesh space, sharp edge and fan blend shape.
    def controls(i, parent=None, prop=False):
        n = old["nodes"][i]
        name = n["name"].split("__")[-1]
        if name == "TrouserRig":
            return
        prop = prop or name in {"ScabbardMount", "SwordGrip", "PaperFan", "StirrupL", "StirrupR"}
        if "mesh" in n and not prop:
            return
        fields = {k: v for k, v in n.items() if k in ("translation", "rotation", "scale")}
        dest = tool.node(n["name"], parent, **fields)
        game[name] = (dest, world[i])
        if "mesh" in n:
            mesh = copy.deepcopy(old["meshes"][n["mesh"]])
            for prim in mesh["primitives"]:
                for attributes in [prim["attributes"], *prim.get("targets", [])]:
                    for key, acc in attributes.items():
                        if key == "POSITION" and name in ("StirrupL", "StirrupR"):
                            # The fitted boot sole sits 6 mm below the donor boot's tread.
                            iron = array(old, old_blob, acc)
                            iron[:, 1] -= .006
                            attributes[key] = tool.accessor(iron, "VEC3")
                        else:
                            attributes[key] = copy_accessor(acc)
                prim["indices"] = copy_accessor(prim["indices"])
            tool.doc["nodes"][dest]["mesh"] = len(tool.doc["meshes"])
            tool.doc["meshes"].append(mesh)
        for child in n.get("children", []):
            controls(child, dest, prop)
    controls(old["scenes"][0]["nodes"][0])
    prefix = "general__" if role == "rider" else ""
    target = {name: v[1][:3, 3] for name, v in game.items()}
    primitive = src["meshes"][0]["primitives"][0]
    attrs = {key: array(src, binary, i) for key, i in primitive["attributes"].items()}
    p = attrs["POSITION"]*face
    faces = array(src, binary, primitive["indices"]).reshape(-1, 3)
    names = [src["nodes"][i]["name"] for i in src["skins"][0]["joints"]]
    joints, weights = attrs["JOINTS_0"], attrs["WEIGHTS_0"]
    dst = np.zeros_like(p)
    body_weights = {}
    categories = {k: np.zeros(len(p)) for k in ("Hem", "Sleeve", "Ribbon")}
    h = p[:, 1].max()
    scale = .84 if role == "rider" else .92
    torso = p*scale
    torso[:, 1] = np.interp(p[:, 1], [0, source["Hips"][1], source["UpperArm.R"][1], h],
                           [-.055, target["Pelvis"][1], target["ShoulderR"][1],
                            target["ShoulderR"][1]+(h-source["UpperArm.R"][1])*scale])
    hem = torso.copy()
    side_mix = smooth(-.065, .065, p[:, 0])
    soles = -.04 if role == "rider" else -.055
    def assign(key, w):
        if key not in body_weights:
            body_weights[key] = np.zeros(len(p))
        body_weights[key] += w

    # Make the ankle pivot the working shoe pivot, with the sole at the IK height.
    for side in ("L", "R"):
        share = side_mix if side == "R" else 1-side_mix
        ankle = source["Foot."+side].copy()
        ankle[1] = -soles/scale
        source["Foot."+side] = ankle
        lo, hi = ankle[1], source["Thigh."+side][1]
        t = smooth(lo, hi, p[:, 1])[:, None]
        offset = (1-t)*(target["Ankle"+side]-ankle*scale)+t*(target["Thigh"+side]-source["Thigh."+side]*scale)
        hem[:, [0, 2]] += share[:, None]*offset[:, [0, 2]]

    for j, name in enumerate(names):
        w = np.where(joints == j, weights, 0).sum(axis=1)
        if not w.any():
            continue
        side = name[-1]
        coord, dest = torso, "Torso"
        if name == "Hips":
            dest = "Pelvis"
        elif name in ("Head", "Neck"):
            dest = "Head" if name == "Head" else "Torso"
        elif name.startswith(("UpperArm.", "Forearm.", "Thigh.", "Shin.")):
            first, last, a, b = {
                "UpperArm": ("UpperArm", "Forearm", "Shoulder", "Elbow"),
                "Forearm": ("Forearm", "Hand", "Elbow", "Wrist"),
                "Thigh": ("Thigh", "Shin", "Thigh", "Shin"),
                "Shin": ("Shin", "Foot", "Shin", "Ankle"),
            }[name.split(".")[0]]
            dest = a+side
            coord = segment(p, source[first+"."+side], source[last+"."+side], target[dest], target[b+side], scale)
        elif name.startswith(("Hand.", "Thumb", "Index", "Middle", "Ring", "Little")):
            dest = "Wrist"+side
            wrist = source["Hand."+side]
            knuckle = source["Grip."+side]
            inward = -1 if side == "R" else 1
            center = knuckle + np.array([inward*.023, -.014, 0])
            if side == "R":
                prop = "PaperFan" if role == "hermit" else "SwordGrip"
                matrix = game[prop][1]
                contact = target[prop] - matrix[:3, 2]*(.012 if role == "rider" else .029)
            elif role == "rider":
                contact = target[dest]+np.array([0, -.091, -.016])
            else:
                contact = target[dest]+np.array([inward*.008, -.092, -.017])
            coord = segment(p, wrist, center, target[dest], contact, scale*.85)
        elif name.startswith("Foot."):
            dest = "Ankle"+side
            coord = target[dest] + (p-source[name])*scale
        elif name.startswith("Hem"):
            categories["Hem"] += w
            coord = hem
            # A divided riding coat stays on the outside of each raised thigh.
            for leg, share in (("L", 1-side_mix), ("R", side_mix)):
                calf = 1-smooth(.19, .36, p[:, 1]/h)
                assign("Thigh"+leg, w*share*(1-calf))
                assign("Shin"+leg, w*share*calf)
            dst += w[:, None]*coord
            continue
        elif name.startswith("Sleeve"):
            categories["Sleeve"] += w
            dest = "Elbow"+side
            coord = target[dest]+(p-source["Forearm."+side])*scale
        elif name.startswith("Ribbon"):
            categories["Ribbon"] += w
            dest = "Head" if role != "hero" else "Torso"
        assign(dest, w)
        dst += w[:, None]*coord

    if role != "hermit":
        # Shape the inside of the closed hand around the wooden grip. The contact
        # surface follows the handle when the existing combat IK turns the wrist.
        grip = game["SwordGrip"][1]
        local = (dst-grip[:3, 3]) @ grip[:3, :3]
        radius = np.linalg.norm(local[:, :2], axis=1)
        palm = smooth(.66, .96, body_weights["WristR"])*(1-smooth(.064, .090, np.abs(local[:, 2])))
        lift = .002*np.logaddexp(0, (.015-radius)/.002)*palm
        local[:, :2] *= (1+lift/np.maximum(radius, .0001))[:, None]
        dst = local @ grip[:3, :3].T + grip[:3, 3]

    # Map each physical panel to its sewn grid. The alpha channel blends the simulation
    # into the weighted body at the waist, sleeve opening, and scarf knot.
    grid_uv = np.zeros((len(p), 2))
    cloth_mass = np.zeros(len(p))
    if pattern:
        document = json.loads((CAMPAIGN / (pattern+"_cloth.json")).read_text())
        patch_ids = np.full(len(p), "", dtype="U8")
        dominant = np.maximum.reduce(list(categories.values()))
        for part, mass in categories.items():
            mask = (mass == dominant) & (mass > .025)
            cloth_mass[mask] = mass[mask]
            side = np.where(dst[:, 0] > 0, "R", "L")
            if part == "Hem":
                front = dst[:, 2] < np.interp(p[:, 1], [0, .48*h], [.035, 0])
                patch_ids[mask] = np.char.add(np.where(front, "Front", "Back"), side)[mask]
            elif part == "Ribbon":
                patch_ids[mask] = np.where(p[:, 1] > source["RibbonTip"][1], "ScarfL", "ScarfR")[mask]
            else:
                patch_ids[mask] = np.char.add("Sleeve", side)[mask]
        # Remove the previous skin contribution only where this solver supplies motion.
        # Keep the native forearm on the sleeve slit, and the leg beneath the front split.
        for key in body_weights:
            body_weights[key] *= 1-cloth_mass
        row = 0
        for patch in document["patches"]:
            mask = patch_ids == patch["name"]
            cols, rows = patch["cols"], patch["rows"]
            if mask.any():
                points = np.asarray(patch["points"]).reshape(rows, cols, 3)+target[patch["anchor"]]
                # Closest point on the continuous bilinear surface, not closest grid node.
                v, u = np.mgrid[0:rows-1:complex(0, 1+(rows-1)*12), 0:cols-1:complex(0, 1+(cols-1)*12)]
                y, x = np.minimum(v.astype(int), rows-2), np.minimum(u.astype(int), cols-2)
                fy, fx = (v-y)[:, :, None], (u-x)[:, :, None]
                samples = (1-fy)*((1-fx)*points[y, x]+fx*points[y, x+1])+fy*((1-fx)*points[y+1, x]+fx*points[y+1, x+1])
                _, nearest = cKDTree(samples.reshape(-1, 3)).query(dst[mask])
                grid_uv[mask, 0] = (u.ravel()[nearest]+.5)/8.
                grid_uv[mask, 1] = row+v.ravel()[nearest]+.5
                add = np.zeros(len(p))
                add[mask] = cloth_mass[mask]
                assign(patch["anchor"], add)
            row += rows+1

    bone_names = list(body_weights)
    w = np.column_stack(list(body_weights.values()))
    order = np.argsort(w, axis=1)[:, -4:][:, ::-1]
    mass = np.take_along_axis(w, order, axis=1)
    mass /= mass.sum(axis=1)[:, None]
    # Average normals across UV seams after changing limb lengths and the neutral stance.
    if role in ("hero", "hermit"):
        crown = dst[np.argmax(dst[:, 1])]-target["Head"]
        tool.node("CrownTop", game["Head"][0], translation=crown.tolist())
    if role == "rider":
        wrist_node, wrist = game["WristL"]
        fixed = body_weights["WristL"] > .999
        palm = (dst[fixed]-wrist[:3, 3]) @ wrist[:3, :3]
        for side, x in (("L", -.013), ("R", .013)):
            pad = np.argmin(np.linalg.norm(palm-[x, -.091, -.016], axis=1))
            tool.node(prefix+"ReinGrip"+side, wrist_node, translation=palm[pad].tolist())
    triangles = dst[faces]
    area = np.cross(triangles[:, 1]-triangles[:, 0], triangles[:, 2]-triangles[:, 0])
    _, merged = np.unique(np.round(p, 5), axis=0, return_inverse=True)
    normal = np.zeros((merged.max()+1, 3))
    for corner in range(3):
        np.add.at(normal, merged[faces[:, corner]], area)
    normal = normal[merged]
    normal /= np.maximum(1e-12, np.linalg.norm(normal, axis=1, keepdims=True))
    uv = (attrs["TEXCOORD_0"]+tile)*.5
    uv[:, 0] += 4  # game costume region, above the legacy hand-painted UV ranges
    color = np.ones((len(p), 4))
    color[:, 3] = cloth_mass
    # A continuous boot surface provides the actual contact mesh queried by the foot IK.
    remaining = np.ones(len(faces), bool)
    rig_node = tool.node(prefix+"TrouserRig", 0)
    joint_ids = []
    for key in bone_names:
        joint_ids.append(tool.node("Cloth"+key, rig_node, translation=target[key].tolist()))
    matrices = np.array([np.linalg.inv(game[k][1]).T for k in bone_names])
    tool.doc["skins"].append({"name": prefix+"TrouserRig", "joints": joint_ids,
                              "inverseBindMatrices": tool.accessor(matrices, "MAT4")})
    for part in ("L", "R", "body"):
        if part == "body":
            mask = remaining
        else:
            ankle = "Ankle"+part
            rigid = (order[:, 0] == bone_names.index(ankle)) & (mass[:, 0] > .999)
            mask = rigid[faces].all(axis=1)
            remaining &= ~mask
            if not mask.any() and role == "hermit":
                continue
            if not mask.any():
                raise ValueError(f"{role} has no rigid boot surface on {part}")
        verts, indices = np.unique(faces[mask], return_inverse=True)
        xyz = dst[verts] if part == "body" else dst[verts]-target[ankle]
        attr = {"POSITION": tool.accessor(xyz, "VEC3"), "NORMAL": tool.accessor(normal[verts], "VEC3"),
                "TEXCOORD_0": tool.accessor(uv[verts], "VEC2"), "TEXCOORD_1": tool.accessor(grid_uv[verts], "VEC2"),
                "COLOR_0": tool.accessor(color[verts], "VEC4")}
        if part == "body":
            attr["JOINTS_0"] = tool.accessor(order[verts], "VEC4", 5121)
            attr["WEIGHTS_0"] = tool.accessor(mass[verts], "VEC4")
        piece = "InkFigure" if part == "body" else ("Shoe"+part if role == "rider" else "Soft boot "+part)
        mesh = tool.mesh(piece, {"attributes": attr, "indices": tool.accessor(indices.ravel(), "SCALAR", 5123)})
        parent = rig_node if part == "body" else game[ankle][0]
        tool.node(prefix+piece, parent, mesh=mesh, **({"skin": 0} if part == "body" else {}))

    view = src["bufferViews"][src["images"][0]["bufferView"]]
    offset = view.get("byteOffset", 0)
    paint = Image.open(io.BytesIO(binary[offset:offset+view["byteLength"]])).convert("RGB")
    atlas.paste(paint.resize((1024, 1024), Image.Resampling.LANCZOS), tuple(tile*1024))
    tool.write(OUTPUT/(role+".glb"))
    print(role, len(faces), "body triangles,", len(bone_names), "moving joints,", int((cloth_mass>.1).sum()), "cloth vertices")


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    atlas = Image.new("RGB", (2048, 2048), (50, 46, 42))
    for i, role in enumerate(ROLES):
        build(role, Path(sys.argv[1])/(role+".glb"), atlas, np.array([i%2, i//2]))
    atlas.save(OUTPUT/"figures.png", optimize=True)
