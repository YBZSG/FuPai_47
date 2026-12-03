"""Fit the high-detail ferry costumes to the game's pinned cloth patches."""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, laplacian
from scipy.sparse.linalg import spsolve

SOURCE = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(SOURCE / "build/art-source/hunyuan"))
from game_figures import array, read_glb


def smooth(a, b, value):
    t = np.clip((value - a) / (b - a), 0., 1.)
    return t * t * (3. - 2. * t)


def collider(name, joint_a, joint_b, radius):
    return dict(name=name, a_joint=joint_a, b_joint=joint_b,
                a=[0, 0, 0], b=[0, 0, 0], radius=radius)


def add_patch(patches, masks, uv2, alpha, name, anchor, rest,
              marker, colliders, slack, u, depth, weight):
    rows, cols = rest.shape[:2]
    start_row = sum(p["rows"] + 1 for p in patches)
    mask = masks & (weight > 0.)
    uv2[mask, 0] = (.5 + (cols - 1) * np.clip(u[mask], 0., 1.)) / 8.
    uv2[mask, 1] = start_row + .5 + (rows - 1) * np.clip(depth[mask], 0., 1.)
    alpha[mask] = weight[mask]
    # The top edge is pinned. Slack is limited to the actual gap to the body.
    patches.append(dict(name=name, anchor=anchor, rows=rows, cols=cols,
                        points=np.round((rest-marker).reshape(-1,3), 5).tolist(),
                        inv_mass=([0] * cols + [1] * ((rows-1)*cols)),
                        pin_targets={}, colliders=colliders, max_slack=slack))


def child_sleeve_weights(vertices, triangles, names, joints, weights):
    # Each arm is disconnected from the hanging robe below the cuff. Weld only
    # for this topology query so the texture seams keep identical skin weights.
    v, first, inverse = np.unique(vertices.round(5), axis=0, return_index=True, return_inverse=True)
    f = inverse[triangles]
    edges = np.unique(np.sort(np.concatenate([f[:,[0,1]], f[:,[1,2]], f[:,[2,0]]]), axis=1), axis=0)
    edges = edges[edges[:,0]!=edges[:,1]]
    a, b = edges.T
    lengths = np.linalg.norm(v[a]-v[b],axis=1)
    graph = coo_matrix((1./np.maximum(.001,lengths), (a,b)), shape=(len(v),len(v))).tocsr()
    graph = graph+graph.T
    low = v[:,1]<.90
    cut = edges[low[edges].all(axis=1)]
    _, group = connected_components(coo_matrix((np.ones(len(cut)),cut.T),shape=graph.shape), directed=False)
    hands = [group[np.argmin(np.linalg.norm(v-[side*.222,.70,-.023],axis=1))] for side in (-1,1)]
    assert hands[0]!=hands[1] and all(np.sum(group==g)>400 for g in hands)
    arm_ids = [i for i,n in enumerate(names) if n.startswith(("Shoulder","Elbow","Wrist"))]
    dense = np.zeros((len(vertices),len(names)))
    np.add.at(dense, (np.arange(len(vertices))[:,None],joints), weights)
    field = dense[first][:,arm_ids].sum(axis=1)
    fixed = (v[:,1]>=1.12) | (np.abs(v[:,0])<.083) | (v[:,1]<.88)
    field[v[:,1]<.88] = np.isin(group[v[:,1]<.88],hands)
    outer_cuff = (np.abs(v[:,0])>.189) & (v[:,1]<1.035) & (v[:,1]>=.88)
    fixed |= outer_cuff
    field[outer_cuff] = 1.
    free = ~fixed
    lap = laplacian(graph).tocsr()
    field[free] = spsolve(lap[free][:,free], -lap[free][:,fixed]@field[fixed])
    influence = np.clip(field[inverse],0.,1.)
    x,y = vertices[:,:2].T
    active = (y<1.12) & ((dense[:,arm_ids].sum(axis=1)>.0001) | (influence>.0001))
    trunk = dense.copy()
    trunk[:,arm_ids] = 0.
    empty = trunk.sum(axis=1)<1e-7
    trunk[empty,names.index("Torso")] = 1.
    trunk /= trunk.sum(axis=1)[:,None]
    corrected = trunk*(1.-influence[:,None])
    wrist = 1.-smooth(.707,.768,y)
    upper = smooth(.911,1.012,y)
    for side, sign in (("L",-1),("R",1)):
        side_weight = influence*(x*sign>0)
        corrected[:,names.index("Wrist"+side)] = side_weight*wrist
        corrected[:,names.index("Elbow"+side)] = side_weight*(1.-wrist)*(1.-upper)
        corrected[:,names.index("Shoulder"+side)] = side_weight*upper
    selected = np.argsort(corrected,axis=1)[:,-4:][:,::-1]
    selected_weights = np.take_along_axis(corrected,selected,axis=1)
    selected_weights /= selected_weights.sum(axis=1)[:,None]
    return np.where(active[:,None],selected,joints), np.where(active[:,None],selected_weights,weights)


def fit(model, project):
    base = project / "assets/world/campaign"
    path = base / (model + ".glb")
    doc, data = read_glb(path)
    blob = bytearray(data)
    child = model == "child"
    mesh = next(m for m in doc["meshes"] if m["name"].endswith("InkPartTunic"))
    prim = mesh["primitives"][0]
    attr = prim["attributes"]
    xyz = array(doc, blob, attr["POSITION"]).astype(float)
    uv2 = np.zeros((len(xyz), 2))
    alpha = np.zeros(len(xyz))
    aliases = [doc["nodes"][j] for j in doc["skins"][0]["joints"]]
    markers = {n["name"].removeprefix("Cloth"):np.array(n["translation"]) for n in aliases}
    names = [n["name"].removeprefix("Cloth") for n in aliases]
    joints = array(doc, blob, attr["JOINTS_0"])
    weights = array(doc, blob, attr["WEIGHTS_0"])
    tri = array(doc,blob,prim["indices"]).reshape(-1,3)
    if child:
        joints, weights = child_sleeve_weights(xyz,tri,names,joints,weights)
    bones = np.array(names)[joints]
    arms = np.isin(bones, ["ShoulderL","ShoulderR","ElbowL","ElbowR","WristL","WristR"])
    arm_weight = (arms * weights).sum(axis=1)
    x, y, z = xyz.T
    theta = np.arctan2(np.abs(x), -z) / np.pi
    angular_grid = np.linspace(0., 1., 6)
    # Trace the cut of the visible garment. The child's overlapping wrap dips
    # below the hips at the sides, the boatman's vest ends above the knees.
    hemline = ([.56, .51, .47, .46, .43, .45] if child
               else [.675, .658, .692, .712, .706, .712])
    top = .854 if child else .900
    bottom = np.interp(theta, angular_grid, hemline)
    depth = (top - y) / (top - bottom)
    # Fade into both the trouser seam and the front/back center seams. Hands,
    # exposed forearms and the belt retain their normal skeletal deformation.
    weight = (smooth(0., .55, depth) * smooth(-.018, .013, y - bottom)
              * smooth(.003, .042, np.abs(x)) * (1.-smooth(.035,.36,arm_weight)))
    patches = []
    scale = .73 if child else 1.
    leg_radius = .052 if child else .049
    colliders = [collider("leg"+s, "Thigh"+s, "Shin"+s, leg_radius*scale) for s in ("L","R")]
    for side, sign in (("L",-1),("R",1)):
        eligible = (x * sign >= 0.) & (arm_weight < .25) & (y > .38) & (y < .94)
        points = np.zeros((4,len(angular_grid),3))
        for col, angle in enumerate(angular_grid):
            for row, t in enumerate(np.linspace(0.,1.,len(points))):
                h = top + t*(hemline[col]-top)
                score = ((theta-angle)/.065)**2 + ((y-h)/.027)**2
                nearest = np.flatnonzero(eligible)
                nearest = nearest[np.argsort(score[nearest])[:20]]
                radius = np.percentile(np.hypot(x[nearest],z[nearest]), 72)
                points[row,col] = [sign*radius*np.sin(np.pi*angle), h, -radius*np.cos(np.pi*angle)]
        add_patch(patches, x*sign>=0., uv2, alpha, "Vest"+side, "Thigh"+side,
                  points, markers["Thigh"+side], ["legL","legR"], .033*scale,
                  theta, depth, weight*.82)
    if child:
        # The neck knot and the overlapping shoulder are close in 3D. Separate
        # the two unsewn tails by mesh connectivity beyond the tied section.
        v, inverse = np.unique(xyz.round(5),axis=0,return_inverse=True)
        cut = (v[:,0]<-.112) & (v[:,1]>1.135) & (v[:,1]<1.275)
        faces = inverse[tri]
        edges = np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]])
        edges = edges[cut[edges].all(axis=1)]
        graph = coo_matrix((np.ones(len(edges)),edges.T), shape=(len(v),len(v)))
        _, labels = connected_components(graph,directed=False)
        ids, counts = np.unique(labels[cut],return_counts=True)
        tips = [i for i in ids[counts>100] if v[labels==i,0].min()<-.22]
        assert len(tips)==2, "Expected the two free ends of the red scarf"
        # The scarf lies over the collarbone, above the rotating upper sleeve.
        colliders += [collider("shoulder","Torso","Torso",.029*scale),
                      collider("neck","Torso","Head",.059*scale)]
        colliders[-2].update(a=[-.074,.249,.022],b=[-.165,.211,.030])
        colliders[-1]["a"]=[0,.14,0]
        for name, tip in zip(("ScarfUpper","ScarfLower"),sorted(tips,key=lambda i:-v[labels==i,1].mean())):
            mask = labels[inverse]==tip
            # Use cross sections of the original mesh; one row at the neck and
            # four toward the tip preserve each tail's swept, forked silhouette.
            x0, x1 = -.115, x[mask].min()+.006
            t = (x-x0)/(x1-x0)
            rows = np.linspace(0.,1.,5)
            points = np.zeros((len(rows),3,3))
            local_v = np.zeros(len(xyz))
            edges_y = []
            for row, step in enumerate(rows):
                near = np.flatnonzero(mask)
                near = near[np.argsort(np.abs(t[near]-step))[:32]]
                low, high = np.percentile(y[near],[8,92])
                edges_y.append([low,high])
                for col,u in enumerate((0.,.5,1.)):
                    h = low + u*(high-low)
                    section = near[np.argsort(np.abs(y[near]-h))[:7]]
                    points[row,col] = [x0+step*(x1-x0),h,np.median(z[section])]
            edges_y = np.array(edges_y)
            lower = np.interp(t,rows,edges_y[:,0])
            upper = np.interp(t,rows,edges_y[:,1])
            local_v[mask] = (y[mask]-lower[mask])/np.maximum(.006,upper[mask]-lower[mask])
            add_patch(patches,mask,uv2,alpha,name,"Torso",points,markers["Torso"],
                      ["shoulder","neck"],.045*scale,local_v,t,.85*smooth(0.,.76,t))
    colors = array(doc,blob,attr["COLOR_0"]).copy()
    colors[:,3] = alpha
    channels = {"COLOR_0":colors, "TEXCOORD_1":uv2}
    if child:
        channels.update(JOINTS_0=joints, WEIGHTS_0=weights)
    for key, values in channels.items():
        acc = doc["accessors"][attr[key]]
        view = doc["bufferViews"][acc["bufferView"]]
        assert "byteStride" not in view
        start = view.get("byteOffset",0)+acc.get("byteOffset",0)
        raw = values.astype({5126:"<f4",5121:"u1"}[acc["componentType"]]).tobytes()
        assert len(raw)==view["byteLength"]
        blob[start:start+len(raw)] = raw
        if "min" in acc: acc["min"]=values.min(axis=0).tolist()
        if "max" in acc: acc["max"]=values.max(axis=0).tolist()
    js = json.dumps(doc,separators=(",",":"),ensure_ascii=False).encode("utf-8")
    js += b" "*((-len(js))%4)
    blob += b"\0"*((-len(blob))%4)
    path.write_bytes(struct.pack("<4sIII4s",b"glTF",2,28+len(js)+len(blob),len(js),b"JSON")
                     +js+struct.pack("<I4s",len(blob),b"BIN\0")+blob)
    (base/(model+"_cloth.json")).write_text(json.dumps({"colliders":colliders,"patches":patches},
                                        separators=(",",":")),encoding="utf-8")
    print(model,"active vertices",np.sum(alpha>.01),"panels",len(patches))


if __name__ == "__main__":
    project = Path(sys.argv[1]) if len(sys.argv)>1 else SOURCE
    for model in ("porter","child"):
        fit(model,project)
