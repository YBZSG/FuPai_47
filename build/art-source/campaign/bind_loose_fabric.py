"""Fit sparse cloth controls to the existing night ties and stockade coat in game space."""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hunyuan"))
from game_figures import GameGLB, array, read_glb, smooth


def store_attribute(model, index, values):
    acc = model.doc["accessors"][index]
    view = model.doc["bufferViews"][acc["bufferView"]]
    values = np.ascontiguousarray(values)
    assert not view.get("byteStride") and values.nbytes == view["byteLength"]
    start = view["byteOffset"]
    model.binary[start:start + values.nbytes] = values.tobytes()
    acc.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())


def panel(name, anchor, grid, origin, contacts, slack):
    rows, cols, _ = grid.shape
    return dict(name=name, anchor=anchor, cols=cols, rows=rows,
                points=(grid-origin).reshape(-1, 3).round(6).tolist(),
                inv_mass=[0]*cols + [1]*(cols*(rows-1)), pin_targets={},
                parts=[], colliders=contacts, max_slack=slack)


def fit_night_sleeves(position, triangles, markers, names, joints, weights):
    # Skin each sleeve along its own surface. In a lowered arm pose the inside
    # of a sleeve is only millimetres away from the jacket below the armpit.
    v, welded = np.unique(position.round(6), axis=0, return_inverse=True)
    faces = welded[triangles]
    edges = np.vstack((faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]))
    edges = np.unique(np.sort(edges, axis=1), axis=0)
    lengths = np.linalg.norm(v[edges[:, 0]]-v[edges[:, 1]], axis=1)
    graph = coo_matrix((lengths, edges.T), shape=(len(v), len(v))).tocsr()
    graph = graph + graph.T
    x, y, _ = v.T
    below = np.flatnonzero(y < .96)
    count, labels = connected_components(graph[below][:, below], directed=False)
    sleeve = np.zeros(len(v), dtype=bool)
    for i in range(count):
        ids = below[labels == i]
        if abs(x[ids].mean()) > .165 and y[ids].max() > .88:
            sleeve[ids] = True
    shoulder = markers["ShoulderR"][1]
    arm_seed = sleeve | ((abs(x) > .203) & (y >= 1.18) & (y < shoulder-.045))
    trunk_seed = (~sleeve & (y < .96)) | (abs(x) < .062) | (y > shoulder+.025)
    arm_distance = dijkstra(graph, indices=np.flatnonzero(arm_seed), min_only=True)
    trunk_distance = dijkstra(graph, indices=np.flatnonzero(trunk_seed), min_only=True)
    connected = np.isfinite(arm_distance) & np.isfinite(trunk_distance)
    mix = np.zeros(len(v))
    mix[sleeve] = 1.
    mix[connected] = smooth(0, 1, trunk_distance[connected] /
                            np.maximum(1e-8, (arm_distance+trunk_distance)[connected]))
    mix = mix[welded]
    full = np.zeros((len(position), len(names)))
    np.add.at(full, (np.arange(len(full))[:, None], joints), weights)
    arms = np.array([s.startswith(("Shoulder","Elbow","Wrist")) for s in names])
    update = (mix > 0) | (full[:, arms].sum(axis=1) > 0)
    update &= (position[:, 1] < shoulder+.055) & (position[:, 1] > .67)
    remaining = full.copy()
    remaining[:, arms] = 0
    remaining[remaining.sum(axis=1) < 1e-8, list(names).index("Torso")] = 1.
    remaining *= ((1-mix)/remaining.sum(axis=1))[:, None]
    for side, sign in (("L",-1), ("R",1)):
        arm = mix*(position[:,0]*sign>0)
        wrist_y = markers["Wrist"+side][1]
        elbow_y = markers["Elbow"+side][1]
        palm = 1-smooth(wrist_y-.012, wrist_y+.058, position[:,1])
        lower = (1-smooth(elbow_y-.12, elbow_y+.12, position[:,1]))*smooth(.12, .9, mix)
        for joint, factor in (("Shoulder",1-lower), ("Elbow", lower*(1-palm)), ("Wrist",lower*palm)):
            remaining[:,list(names).index(joint+side)] = arm*factor
    # Keep the fitted cuff rim seated on its original rigid grip.
    grip = (joints[:,0] == list(names).index("WristR")) & (weights[:,0] > .99)
    update &= ~grip
    order = np.argsort(-remaining[update], axis=1)[:, :4]
    w = np.take_along_axis(remaining[update], order, axis=1)
    joints[update], weights[update] = order, w/w.sum(axis=1)[:,None]


def night_ties(position, triangles, markers, cloth, uv, mass):
    # The sculpt has three free branches. Cut transversely past their shared knot,
    # welding UV seams for component detection only. Hair never enters this cut.
    v, welded = np.unique(position.round(6), axis=0, return_inverse=True)
    faces = welded[triangles]
    active = (v[:, 0] < -.093) & (v[:, 1] > 1.405)
    edge = np.vstack((faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]))
    edge = edge[active[edge].all(axis=1)]
    graph = coo_matrix((np.ones(len(edge)), edge.T), shape=(len(v), len(v))).tocsr()
    selected = np.flatnonzero(active)
    count, labels = connected_components(graph[selected][:, selected], directed=False)
    strips = [selected[labels == i] for i in range(count) if (labels == i).sum() > 100]
    assert len(strips) == 3
    cloth["patches"] = [p for p in cloth["patches"] if not p["name"].startswith("ScarfTie")]
    start = sum(p["rows"]+1 for p in cloth["patches"])
    for number, strip in enumerate(sorted(strips, key=lambda ids: v[ids, 1].mean())):
        points = v[strip]
        root, tip = points[:, 0].max(), points[:, 0].min()
        rows, cols = 8, 3
        grid = []
        last_axis = None
        for x in np.linspace(root, tip, rows):
            sample = points[np.argsort(abs(points[:, 0]-x))[:22], 1:]
            center = np.median(sample, axis=0)
            axis = np.linalg.eigh(np.cov(sample.T))[1][:, -1]
            if last_axis is not None and axis @ last_axis < 0:
                axis = -axis
            last_axis = axis
            low, high = np.percentile((sample-center) @ axis, [5, 95])
            grid.append([[x, *(center + t*axis)] for t in np.linspace(low, high, cols)])
        grid = np.array(grid)
        mask = np.isin(welded, strip)
        vertices = position[mask]
        length = np.clip((root-vertices[:, 0])/(root-tip), 0, 1)
        row = length*(rows-1)
        a = np.minimum(row.astype(int), rows-2)
        frac = (row-a)[:, None, None]
        span = (1-frac)*grid[a] + frac*grid[a+1]
        side = span[:, -1] - span[:, 0]
        across = np.clip(((vertices-span[:, 0])*side).sum(1)/(side*side).sum(1), 0, 1)
        uv[mask] = np.c_[(across*(cols-1)+.5)/8, start+row+.5]
        mass[mask] = .97*smooth(.015, .22, length)
        cloth["patches"].append(panel(f"ScarfTie{number+1}", "Head", grid, markers["Head"],
                                      ["head", "chest"], .12))
        start += rows+1


def night_hem(position, markers, cloth, uv, mass, joints, names):
    # Fit each quarter of the jacket to the outside of the scanned costume.
    # The previous front panel extended past the hem and used a 23 cm knee.
    x, y, z = position.T
    body = np.isin(names[joints[:, 0]], ["Pelvis", "Torso", "CoatL", "CoatR",
                                         "ThighL", "ThighR", "ShinL", "ShinR"])
    radius = np.hypot(x, z)
    azimuth = np.arctan2(abs(x), abs(z))
    uv[mass > 0] = 0
    mass[:] = 0
    limits = {"hip":.082, "thigh":.072, "knee":.058, "calf":.055}
    for collider in cloth["colliders"]:
        label = collider["name"][:-1]
        if label in limits:
            collider["radius"] = limits[label]
    start = 0
    hems = []
    for original in cloth["patches"]:
        name = original["name"]
        if not name.startswith(("Front", "Back")):
            continue
        side = 1 if name.endswith("R") else -1
        facing = -1 if name.startswith("Front") else 1
        anchor = original["anchor"]
        mask = body & (x*side >= 0) & (z*facing >= 0)
        rows, cols = 7, 6
        heights = np.linspace(.951,.55,rows)
        angles = np.linspace(.015, np.pi/2-.015,cols)
        radial = np.empty((rows,cols))
        ids = np.flatnonzero(mask & (y>.50) & (y<.995))
        for j,h in enumerate(heights):
            for k,a in enumerate(angles):
                nearest = ids[np.argsort(((y[ids]-h)/.033)**2+((azimuth[ids]-a)/.20)**2)[:20]]
                radial[j,k] = np.percentile(radius[nearest],85)
        a,h = np.meshgrid(angles,heights)
        grid = np.stack((side*np.sin(a)*radial,h,facing*np.cos(a)*radial),axis=-1)
        row = np.clip((heights[0]-y)/(heights[0]-heights[-1]),0.,1.)*(rows-1)
        col = np.clip((azimuth-angles[0])/(angles[-1]-angles[0]),0.,1.)*(cols-1)
        j = np.minimum(row.astype(int),rows-2)
        k = np.minimum(col.astype(int),cols-2)
        u,t = col-k,row-j
        shell = (1-t)*((1-u)*radial[j,k]+u*radial[j,k+1])+t*((1-u)*radial[j+1,k]+u*radial[j+1,k+1])
        # The jacket opens down the centre. Taper into the scanned trousers
        # and the shared side seams so adjacent panels cannot tear apart.
        weight = (.70*smooth(.535,.595,y)*smooth(.006,.15,row/(rows-1))
                  *smooth(-.028,-.006,radius-shell)*smooth(.002,.038,abs(x))
                  *smooth(.001,.030,abs(z)))
        selected = mask & (weight>0) & (y<heights[0])
        uv[selected] = np.c_[(col[selected]+.5)/8, start+row[selected]+.5]
        mass[selected] = weight[selected]
        colliders = [part+name[-1] for part in ("hip","thigh","knee")]
        hems.append(panel(name,anchor,grid,markers[anchor],colliders,.055))
        start += rows+1
    cloth["patches"] = hems


def captain_coat(position, markers, cloth, uv, mass, joints, joint_names):
    # The grey trousers sit beneath two overlapping brown side panels.
    # Fit the outside envelope along each thigh, fading at the waist, central
    # splits and lower edge so the underlying trousers keep their own skinning.
    x, y, z = position.T
    body = np.isin(joint_names[joints[:, 0]], ["Pelvis", "Torso", "ThighL", "ThighR", "ShinL", "ShinR"])
    radius = np.hypot(x, z)
    angle = np.arctan2(abs(x), -z)
    rows, cols = 7, 7
    start = 0
    for suffix, sign in (("L", -1), ("R", 1)):
        upper, lower = "Thigh"+suffix, "Shin"+suffix
        length = markers[lower][1]-markers[upper][1]
        cloth["colliders"].append(dict(name=upper, a_joint=upper, b_joint=lower,
                                       a=[0, -.055, 0], b=[0, .045, 0], radius=.075))
        cloth["colliders"].append(dict(name=lower, a_joint=lower, b_joint=lower,
                                       a=[0, .035, 0], b=[0, -.10, 0], radius=.050))
        side = body & (sign*x >= 0)
        heights = np.linspace(markers[upper][1]-.015, markers[upper][1]+length-.015, rows)
        angles = np.linspace(0, np.pi, cols)
        radial = np.empty((rows, cols))
        for j, h in enumerate(heights):
            slab = side & (abs(y-h) < .037)
            for k, azimuth in enumerate(angles):
                band = slab & (abs(angle-azimuth) < .23)
                radial[j, k] = np.percentile(radius[band], 87)
        ah, yh = np.meshgrid(angles, heights)
        grid = np.stack([sign*np.sin(ah)*radial, yh, -np.cos(ah)*radial], axis=2)
        row = np.clip((heights[0]-y)/(heights[0]-heights[-1]), 0, 1)*(rows-1)
        column = angle/np.pi*(cols-1)
        j = np.minimum(row.astype(int), rows-2)
        k = np.minimum(column.astype(int), cols-2)
        u, t = column-k, row-j
        shell = ((1-u)*(1-t)*radial[j,k]+u*(1-t)*radial[j,k+1]
                 +(1-u)*t*radial[j+1,k]+u*t*radial[j+1,k+1])
        mask = side & (y > heights[-1]-.018) & (y < heights[0]) & (radius > shell-.033)
        strength = (smooth(heights[-1]-.018, heights[-1]+.055, y)
                    *smooth(.01, .22, row/(rows-1))*smooth(.006, .051, abs(x))
                    *smooth(-.033, -.009, radius-shell))
        uv[mask] = np.c_[(column[mask]+.5)/8, start+row[mask]+.5]
        mass[mask] = .78*strength[mask]
        cloth["patches"].append(panel("SplitHem"+suffix, upper, grid, markers[upper], [upper, lower], .052))
        start += rows+1


def build(source, output, role):
    name = "night_swordsman" if role == "knife" else "captain"
    doc, blob = read_glb(source/(name+".glb"))
    model = GameGLB()
    model.doc, model.binary = doc, bytearray(blob)
    node = next(n for n in doc["nodes"] if n["name"].endswith("InkPartTunic"))
    pr = doc["meshes"][node["mesh"]]["primitives"][0]
    attrs = pr["attributes"]
    pos = array(doc, blob, attrs["POSITION"])
    uv = array(doc, blob, attrs["TEXCOORD_1"])
    color = array(doc, blob, attrs["COLOR_0"])
    bones = [doc["nodes"][i] for i in doc["skins"][node["skin"]]["joints"]]
    joint_names = np.array([n["name"].removeprefix("Cloth") for n in bones])
    markers = {s: np.array(n["translation"]) for s, n in zip(joint_names, bones)}
    if role == "knife":
        filename = "night_cloth.json"
        cloth = json.loads((source/filename).read_bytes())
        triangles = array(doc, blob, pr["indices"]).reshape(-1,3)
        joints = array(doc, blob, attrs["JOINTS_0"])
        weights = array(doc, blob, attrs["WEIGHTS_0"])
        fit_night_sleeves(pos, triangles, markers, joint_names, joints, weights)
        store_attribute(model, attrs["JOINTS_0"], joints)
        store_attribute(model, attrs["WEIGHTS_0"], weights)
        night_hem(pos, markers, cloth, uv, color[:, 3], joints, joint_names)
        night_ties(pos, triangles, markers, cloth, uv, color[:, 3])
    else:
        filename = "captain_cloth.json"
        cloth = {"patches": [], "colliders": []}
        captain_coat(pos, markers, cloth, uv, color[:, 3], array(doc, blob, attrs["JOINTS_0"]), joint_names)
    store_attribute(model, attrs["TEXCOORD_1"], uv)
    store_attribute(model, attrs["COLOR_0"], color)
    output.mkdir(parents=True, exist_ok=True)
    model.write(output/(name+".glb"))
    (output/filename).write_text(json.dumps(cloth, ensure_ascii=False, separators=(",", ":"))+"\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("role", choices=["knife", "captain"])
    args = parser.parse_args()
    build(args.source, args.output, args.role)

