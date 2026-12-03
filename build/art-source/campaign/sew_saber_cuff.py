"""Join the short swordsman's fitted hand to the inside of its scanned sleeve."""
import argparse
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hunyuan"))
from game_figures import GameGLB, array, read_glb, transforms


def sew(source, target):
    doc, blob = read_glb(source)
    nodes = {n["name"]: n for n in doc["nodes"]}
    skin = doc["meshes"][nodes["InkPartTunic"]["mesh"]]["primitives"][0]
    positions = array(doc, blob, skin["attributes"]["POSITION"])
    triangles = array(doc, blob, skin["indices"]).reshape(-1, 3)
    v, weld = np.unique(positions.round(6), axis=0, return_inverse=True)
    f = weld[triangles]
    edges = np.unique(np.sort(np.concatenate((f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]])), axis=1), axis=0)
    graph = coo_matrix((np.ones(len(edges), dtype=bool), edges.T), shape=(len(v), len(v))).tocsr()
    # Below this section the skin and surrounding sleeve are separate branches.
    lower = np.flatnonzero((v[:, 0] > .155) & (v[:, 1] > .70) & (v[:, 1] < 1.02))
    _, islands = connected_components(graph[lower, :][:, lower], directed=False)
    seed = np.argmin(np.linalg.norm(v[lower] - [.228, .822, -.024], axis=1))
    arm = lower[islands == islands[seed]]
    arm_faces = np.isin(f, arm).all(1)
    # Some long scan triangles span more than 10 cm. Leaving the ones that
    # cross the cut creates a thin spike beside the wrist during a strike.
    remove = np.isin(f, arm).any(1)

    hand_node = nodes["Anatomical hand R"]
    hand = doc["meshes"][hand_node["mesh"]]["primitives"][0]
    att = hand["attributes"]
    palm = array(doc, blob, att["POSITION"])
    faces = array(doc, blob, hand["indices"]).reshape(-1, 3)
    oriented = np.concatenate((faces[:, [0,1]], faces[:, [1,2]], faces[:, [2,0]]))
    _, first, count = np.unique(np.sort(oriented, axis=1), axis=0, return_index=True, return_counts=True)
    rim_edges = oriented[first[count == 1]]
    rim, edge_ids = np.unique(rim_edges, return_inverse=True)
    edge_ids = edge_ids.reshape(-1, 2)
    if len(rim) != 20 or palm[rim, 1].min() < .035:
        raise ValueError("Expected the fitted hand's open 20-point forearm rim")

    _, world = transforms(doc)
    wrist = next(m for n, m in zip(doc["nodes"], world) if n is hand_node)
    scan = (positions[triangles[arm_faces]] - wrist[:3, 3]) @ np.linalg.inv(wrist[:3, :3]).T
    sides = np.roll(scan, -1, axis=1)
    sections = [palm[rim]]
    center = (palm[rim][:, [0,2]].min(0) + palm[rim][:, [0,2]].max(0))*.5
    radii = np.ptp(palm[rim][:, [0,2]], axis=0)*.5
    cross = (palm[rim][:, [0,2]] - center)/radii
    # Keep the artist's wrist ring. Blend into the breadth of the actual scanned arm,
    # then continue behind the sleeve opening so the wrist can flex without a gap.
    for height, blend in [(.056, .22), (.071, .52), (.088, .80), (.107, 1.), (.126, 1.)]:
        sample = min(height, .126)
        hit = (scan[:, :, 1] < sample) != (sides[:, :, 1] < sample)
        a, b = scan[hit], sides[hit]
        outline = a + ((sample-a[:, 1])/(b[:, 1]-a[:, 1]))[:, None]*(b-a)
        lo, hi = outline[:, [0,2]].min(0), outline[:, [0,2]].max(0)
        shape = center*(1-blend) + .5*(lo+hi)*blend + cross*(radii*(1-blend) + .5*(hi-lo)*blend)
        sections.append(np.column_stack((shape[:, 0], np.full(len(rim), height), shape[:, 1])))

    # The wrist shader unwinds the entire wrist rotation above 45 mm. At
    # 56 mm a ring skinned to ElbowR is coincident through the full stroke.
    indices = np.arange(len(palm), len(palm) + len(rim))
    a, b = edge_ids.T
    new_hand = np.concatenate([palm, sections[1]])
    hand_faces = np.concatenate([faces, np.column_stack((rim[b], rim[a], indices[a])),
                                 np.column_stack((rim[b], indices[a], indices[b]))])
    normal = np.zeros_like(new_hand)
    a, b, c = new_hand[hand_faces].transpose(1, 0, 2)
    for ids in hand_faces.T:
        np.add.at(normal, ids, np.cross(b-a, c-a))
    normal /= np.maximum(np.linalg.norm(normal, axis=1)[:, None], 1e-12)
    fixed = np.setdiff1d(np.arange(len(palm)), rim)
    normal[fixed] = array(doc, blob, att["NORMAL"])[fixed]

    # Reuse the exact scan boundary and its bone weights. Its uneven opening
    # moves with the upper arm beneath the sleeve, even on a pronated slash.
    def boundary(faces):
        edges = np.sort(np.concatenate((faces[:, [0,1]], faces[:, [1,2]], faces[:, [2,0]])), axis=1)
        edges, count = np.unique(edges, axis=0, return_counts=True)
        return {tuple(e) for e in edges[count==1]}
    seam = sorted(boundary(f[remove]) & boundary(f[~remove]))
    adjacent = {}
    for a, b in seam:
        adjacent.setdefault(a, []).append(b)
        adjacent.setdefault(b, []).append(a)
    cuff = [next(iter(adjacent))]
    for _ in range(len(adjacent)-1):
        cuff.append(next(i for i in adjacent[cuff[-1]] if i not in cuff))
    cuff = np.array(cuff)
    _, representative = np.unique(weld, return_index=True)
    original = representative[cuff]
    cc = v[cuff] - wrist[:3,3]
    final_ring = sections[-1]
    def angles(points):
        across = points[:, [0,2]] - points[:, [0,2]].mean(0)
        return np.arctan2(across[:,1], across[:,0])
    bottom = np.argsort(angles(final_ring))
    angle = angles(cc)
    if np.unwrap(np.r_[angle,angle[0]])[-1] < angle[0]:
        cuff, original, cc, angle = cuff[::-1], original[::-1], cc[::-1], angle[::-1]
    first = np.argmin(abs(np.angle(np.exp(1j*(angle-angles(final_ring)[bottom[0]])))))
    original, cc = np.roll(original,-first), np.roll(cc,-first,axis=0)

    arm_sections = np.concatenate(sections[1:])
    added = np.concatenate([arm_sections @ wrist[:3,:3].T + wrist[:3,3], positions[original]])
    bands = len(positions) + np.arange(len(arm_sections)).reshape(-1,len(rim))
    bank = len(positions) + len(arm_sections) + np.arange(len(original))
    strips = []
    for near, far in zip(bands,bands[1:]):
        a,b = edge_ids.T
        strips.extend((np.column_stack((near[b],near[a],far[a])),
                       np.column_stack((near[b],far[a],far[b]))))
    # Stitch rings with different vertex counts by advancing along their
    # circumferences. Every boundary edge receives one incident triangle.
    ring = bands[-1][bottom]
    l1 = np.linalg.norm(np.roll(final_ring[bottom][:,[0,2]],-1,axis=0) - final_ring[bottom][:,[0,2]],axis=1)
    l2 = np.linalg.norm(np.roll(cc[:,[0,2]],-1,axis=0)-cc[:,[0,2]],axis=1)
    t1, t2 = np.cumsum(l1)/l1.sum(), np.cumsum(l2)/l2.sum()
    i = j = 0
    join = []
    while i<len(ring) or j<len(bank):
        low, high = ring[i%len(ring)], bank[j%len(bank)]
        if j==len(bank) or (i<len(ring) and t1[i]<=t2[j]):
            i+=1
            join.append([low,high,ring[i%len(ring)]])
        else:
            j+=1
            join.append([low,high,bank[j%len(bank)]])
    strips.append(np.array(join))
    stitched = np.concatenate(strips)
    a,b,c = added[stitched-len(positions)].transpose(1,0,2)
    area = np.cross(b-a,c-a)
    radial = (a+b+c)/3 - (wrist[:3,3] + np.array([0.,.12,.01]))
    radial[:,1]=0.
    wrong = (radial*area).sum(1)<0.
    stitched[wrong] = stitched[wrong][:,[0,2,1]]
    area[wrong] *= -1.
    skin_normal = np.zeros_like(added)
    for ids in stitched.T:
        np.add.at(skin_normal, ids-len(positions),area)
    skin_normal /= np.maximum(np.linalg.norm(skin_normal,axis=1)[:,None], 1e-12)
    skin_normal[:len(rim)] = normal[indices] @ wrist[:3,:3].T

    out = GameGLB()
    out.doc, out.binary = doc, bytearray(blob)
    forearm = next(i for i, node in enumerate(doc["skins"][nodes["InkPartTunic"]["skin"]]["joints"])
                   if doc["nodes"][node]["name"] == "ClothElbowR")
    material = doc["materials"][skin["material"]]["pbrMetallicRoughness"]
    dye = doc["images"][doc["textures"][material["baseColorTexture"]["index"]]["source"]]
    view = doc["bufferViews"][dye["bufferView"]]
    start = view.get("byteOffset", 0)
    image = np.asarray(Image.open(io.BytesIO(blob[start:start+view["byteLength"]])).convert("RGB"))
    uv = array(doc,blob,skin["attributes"]["TEXCOORD_0"])[original] - [4.,0.]
    texel = np.clip((uv * [image.shape[1],image.shape[0]]).astype(int),0,[image.shape[1]-1,image.shape[0]-1])
    srgb = image[texel[:,1],texel[:,0]] / 255.
    scanned = np.where(srgb<=.04045,srgb/12.92,((srgb+.055)/1.055)**2.4)
    for key, midx in list(skin["attributes"].items()):
        vals = array(doc,blob,midx)
        acc = doc["accessors"][midx]
        tail = np.zeros((len(added),vals.shape[1]),dtype=vals.dtype)
        if key=="POSITION": tail[:]=added
        if key=="NORMAL": tail[:]=skin_normal
        if key=="COLOR_0":
            tint = array(doc,blob,att[key])[0,:3]
            blend = np.clip((added[:,1]-wrist[1,3]-.056)/.090,0.,1.)[:,None]
            tail[:,:3]=tint*(1.-blend)+scanned.mean(0)*blend
            tail[-len(original):,:3]=scanned
        if key=="JOINTS_0": tail[:,0]=forearm
        if key=="WEIGHTS_0": tail[:,0]=1.
        if key in ("JOINTS_0","WEIGHTS_0","NORMAL"): tail[-len(original):]=vals[original]
        skin["attributes"][key]=out.accessor(np.concatenate((vals,tail)),acc["type"],acc["componentType"])
    skin["indices"] = out.accessor(np.concatenate([triangles[~remove],stitched]).ravel(), "SCALAR", doc["accessors"][skin["indices"]]["componentType"])
    for key, values in (("POSITION",new_hand),("NORMAL",normal)):
        att[key] = out.accessor(values,"VEC3")
    for key in ("COLOR_0", "TEXCOORD_0"):
        acc = doc["accessors"][att[key]]
        values = array(doc, blob, att[key])
        att[key] = out.accessor(np.concatenate([values, values[rim]]), acc["type"], acc["componentType"])
    hand["indices"] = out.accessor(hand_faces.ravel(), "SCALAR", 5123)
    out.write(target)
    print(f"Replaced {remove.sum()} scanned forearm triangles, sewed {len(stitched)} triangles to {len(bank)} original seam points")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    sew(args.source, args.target)

