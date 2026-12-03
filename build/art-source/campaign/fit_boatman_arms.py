"""Align the boatman's elbows to the scanned arm sections and bind the attached shirt sleeves."""
import argparse
from pathlib import Path
import sys
import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.csgraph import connected_components, laplacian
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

PROJECT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(PROJECT / "build/art-source/hunyuan"))
from game_figures import DTYPES, GameGLB, array, read_glb, smooth, transforms


def store(doc, binary, idx, data):
    acc = doc["accessors"][idx]
    view = doc["bufferViews"][acc["bufferView"]]
    typ = np.dtype(DTYPES[acc["componentType"]])
    result = np.ndarray(data.shape, typ, buffer=binary,
                        offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                        strides=(view.get("byteStride", data.shape[1] * typ.itemsize), typ.itemsize))
    result[:] = data
    if "min" in acc: acc.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())


def fit(src, reference, out):
    doc, buf = read_glb(src)
    binary = bytearray(buf)
    node = next(n for n in doc["nodes"] if n["name"].endswith("__InkPartTunic"))
    prim = doc["meshes"][node["mesh"]]["primitives"][0]
    attr = prim["attributes"]
    pos = array(doc, buf, attr["POSITION"])
    tri = array(doc, buf, prim["indices"]).reshape(-1, 3)
    p, first, inv = np.unique(pos.round(5), axis=0, return_index=True, return_inverse=True)
    raw_edges = inv[tri[:, [0,1,1,2,2,0]]].reshape(-1,2)
    edges = np.unique(np.sort(raw_edges, axis=1), axis=0)
    edges = edges[edges[:,0] != edges[:,1]]
    both = np.concatenate([edges, edges[:,::-1]])
    distances = np.linalg.norm(p[both[:,0]] - p[both[:,1]], axis=1)
    graph = coo_matrix((1 / np.maximum(distances, .0015), both.T), shape=(len(p),len(p))).tocsr()

    # Original split meshes share the UV atlas with the final, reposed figure.
    source, blob = read_glb(reference)
    _, space = transforms(source)
    uv, vertices = [], []
    for i, section in enumerate(source["nodes"]):
        if "mesh" not in section: continue
        for item in source["meshes"][section["mesh"]]["primitives"]:
            v = array(source, blob, item["attributes"]["POSITION"])
            vertices.append(v @ space[i][:3,:3].T + space[i][:3,3])
            uv.append(array(source, blob, item["attributes"]["TEXCOORD_0"]))
    distance, match = cKDTree(np.concatenate(uv)).query(array(doc, buf, attr["TEXCOORD_0"])[first] - [4.,0.])
    if np.mean(distance < .00002) < .97:
        raise ValueError("Boatman reference does not match the game UV atlas")
    native = np.concatenate(vertices)[match]
    x, y, z = p.T
    lower = y < 1.028
    clipped = edges[lower[edges].all(axis=1)]
    _, islands = connected_components(coo_matrix((np.ones(len(clipped)),clipped.T),shape=graph.shape),directed=False)
    names = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
    weights = array(doc, buf, attr["WEIGHTS_0"])
    joints = array(doc, buf, attr["JOINTS_0"])
    dense = np.zeros((len(p),len(names)))
    np.add.at(dense,(np.arange(len(p))[:,None],joints[first]),weights[first])
    new_weights = dense.copy()
    bent_positions = p.copy()
    affected = np.zeros(len(p), dtype=bool)
    byname={n["name"]:n for n in doc["nodes"]}
    inverse_index=doc["skins"][0]["inverseBindMatrices"]
    inverse=array(doc,buf,inverse_index)
    for side, sign in [("L",-1),("R",1)]:
        shoulder_id, elbow_id, wrist_id = [names.index("Cloth"+name+side) for name in ("Shoulder","Elbow","Wrist")]
        wrist_vertex = np.argmin(np.linalg.norm(p-[sign*.217,.77,.018],axis=1))
        limb = lower & (islands==islands[wrist_vertex])
        # The whole exposed arm is its own island below the sleeve seam. Select the
        # actual limb across UV seams; the nearby vest belongs exclusively to the trunk.
        if limb.sum() < 400: raise ValueError(f"Missing {side} arm island")
        ax = abs(native[:,0]); ny = native[:,1]
        lateral = x*sign
        upper = smooth(.118,.234,ax) * (1.-smooth(1.31,1.48,ny))
        chosen = (lateral>.072) & (y>.705) & (y<1.345)
        arm_pins = limb & (y<.992)
        body_pins = (~limb & lower & ((y<.988)|(lateral<.146))) | (lateral<.082) | (y>1.328)
        fixed = arm_pins | body_pins | ~chosen
        arm = upper.copy()
        arm[body_pins | ~chosen] = 0
        arm[arm_pins] = 1
        # Above the exposed arm the continuous sleeve/vest surface, rather than
        # horizontal distance in a standing A-pose, determines its blend.
        lap = laplacian(graph).tocsr()
        unknown = ~fixed
        guide = 1.8
        lhs = lap[unknown][:,unknown] + diags(np.full(unknown.sum(),guide))
        arm[unknown] = spsolve(lhs,guide*upper[unknown] - lap[unknown][:,fixed]@arm[fixed])
        arm = np.clip(arm,0,1)
        sections=[]
        for height in [.745,.78,.815,.85,.885,.92,.95,.965,.98,1.0,1.015]:
            face=pos[tri]
            mask=(face[:,:,1].min(1)<height)&(face[:,:,1].max(1)>height)&(np.sum(limb[inv[tri]],axis=1)>=2)
            edge=face[mask][:,[0,1,1,2,2,0]].reshape(-1,2,3)
            edge=edge[(edge[:,0,1]<height)!=(edge[:,1,1]<height)]
            t=(height-edge[:,0,1])/(edge[:,1,1]-edge[:,0,1])
            cut=edge[:,0]+(edge[:,1]-edge[:,0])*t[:,None]
            sections.append((cut.min(0)+cut.max(0))*.5)
        centers=np.array(sections)
        elbow=centers[7]
        # Recenter the rotation axis inside the elbow. Preserve both hand sockets
        # and inverse binds, so the replacement hands stay sewn at the wrist.
        sh = np.array(byname["ClothShoulder"+side]["translation"])
        wr = np.array(byname["ClothWrist"+side]["translation"])
        byname["porter__Elbow"+side]["translation"]=(elbow-sh).tolist()
        byname["porter__Wrist"+side]["translation"]=(wr-elbow).tolist()
        byname["ClothElbow"+side]["translation"]=elbow.tolist()
        inverse[elbow_id,12:15]=-elbow
        print(side, "elbow centre",elbow.round(4),"arm island",limb.sum())
        # Broad shoulder support gives way to the forearm through the elbow.
        fore = 1.-smooth(.912,1.015,y)
        original_arm=dense[:,[shoulder_id,elbow_id,wrist_id]].sum(1)
        original_wrist=dense[:,wrist_id]/np.maximum(original_arm,1.e-8)
        wrist=np.clip(original_wrist,0,1)*fore
        active=chosen & ((arm>.0001)|(original_arm>.0001)) & ((y>.762)|limb)
        active &= (y>.747) | (original_arm<.999)
        affected |= active
        for j in range(len(names)):
            if j in (shoulder_id,elbow_id,wrist_id): continue
            denom=np.maximum(1.-original_arm,1.e-8)
            fallback=(1.-arm) if names[j]=="ClothTorso" else 0.
            other=np.where(original_arm<.99999,dense[:,j]*(1.-arm)/denom,fallback)
            new_weights[active,j]=other[active]
        new_weights[active,shoulder_id]=(arm*(1.-fore))[active]
        new_weights[active,elbow_id]=(arm*(fore-wrist))[active]
        new_weights[active,wrist_id]=(arm*wrist)[active]
        # Bring back the muscular forearm's volume. Wrist and cloth edge keep
        # their scanned circumference where they meet the sewn hand and sleeve.
        swell=.10*smooth(.765,.85,y)*(1-smooth(.94,1.015,y))*limb
        for axis in [0,2]:
            centre=np.interp(y,centers[:,1],centers[:,axis])
            bent_positions[:,axis]+=(p[:,axis]-centre)*swell
    order=np.argsort(-new_weights,axis=1)[:,:4]
    val=np.take_along_axis(new_weights,order,axis=1)
    val/=np.maximum(val.sum(1)[:,None],1.e-12)
    store(doc,binary,inverse_index,inverse)
    changed = affected[inv]
    weights[changed] = val[inv[changed]]
    joints[changed] = order[inv[changed]]
    store(doc,binary,attr["WEIGHTS_0"],weights)
    store(doc,binary,attr["JOINTS_0"],joints)
    store(doc,binary,attr["POSITION"],pos+(bent_positions-p)[inv])
    model=GameGLB();model.doc=doc;model.binary=binary;model.write(out)

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("source",type=Path)
    ap.add_argument("reference",type=Path)
    ap.add_argument("output",type=Path)
    args=ap.parse_args()
    fit(args.source,args.reference,args.output)
