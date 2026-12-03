"""Cut the scholar's bell sleeves, fit his undershirt and keep his arms independently bound."""

import argparse
import heapq
from pathlib import Path
import sys

import numpy as np

AXIS = (.100, .245, .371)
HEIGHT = 1.76
CUT = "shoulder-flare-1"


def bell_scale(along, depth):
    # In the raised-arm pattern, reduce the ease at the armhole. The hanging
    # edge gains fullness faster than the crown and turns smoothly into the cuff.
    stations = (.068, .090, .100, .116, .140, .162, .180, .210, .245, .285, .322, .343, .355, .371)
    crown = np.interp(along, stations, (1., .93, .84, .85, .95, .99, .96, .90, .95, 1.02, 1.05, 1.06, 1.06, 1.06))
    fall = np.interp(along, stations, (1., .88, .64, .53, .52, .50, .50, .61, .75, .92, 1.04, 1.07, 1.045, .955))
    breadth = np.interp(along, stations, (1., .91, .75, .67, .65, .65, .68, .75, .86, 1., 1.05, 1.06, 1.055, 1.04))
    hem = np.clip((depth-.003)/.046, 0., 1.)
    weight = hem*hem*(3.-2.*hem)
    return crown+(fall-crown)*weight, breadth


def armhole_ease(along, cross):
    grain = np.exp(-((along-.145)/.041)**2)
    front = np.clip((.020-cross)/.061,0.,1.)
    return .030*grain*front*front*(3.-2.*front)


def sewn_edges(tunic, neighbours):
    def position_key(points):
        return np.ascontiguousarray(np.rint(points*1.e5),dtype="i4").view("V12").ravel()
    return np.unique(tunic[np.isin(position_key(tunic),position_key(neighbours))],axis=0)


def seam_falloff(pieces, seam):
    # Follow the stitches along the surface. In the lowered game bind, the
    # free elbow can pass close to the sash without being sewn to it.
    all_points = np.vstack([p for p,f in pieces.values()])
    keys,first,ids = np.unique(np.rint(all_points*1.e5).astype("i4"),axis=0,
                               return_index=True,return_inverse=True)
    split = np.split(ids,np.cumsum([len(p) for p,f in pieces.values()])[:-1])
    tri = np.vstack([local[f] for local,(p,f) in zip(split,pieces.values())])
    edges = np.unique(np.sort(tri[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1),axis=0)
    pts = all_points[first]
    lengths = np.linalg.norm(pts[edges[:,0]]-pts[edges[:,1]],axis=1)
    neighbours = [[] for _ in pts]
    for (a,b),d in zip(edges,lengths):
        neighbours[a].append((b,d))
        neighbours[b].append((a,d))
    fixed = np.rint(seam*1.e5).astype("i4").view("V12").ravel()
    pinned = np.flatnonzero(np.isin(np.ascontiguousarray(keys).view("V12").ravel(),fixed))
    distance = np.full(len(pts),.032)
    distance[pinned] = 0.
    queue = [(0.,i) for i in pinned]
    while queue:
        value,i = heapq.heappop(queue)
        if value > distance[i]:
            continue
        for nxt,step in neighbours[i]:
            reach = value+step
            if reach < distance[nxt]:
                distance[nxt] = reach
                heapq.heappush(queue,(reach,nxt))
    t = distance/.032
    return {name:(t*t*(3.-2.*t))[index] for name,index in zip(pieces,split)}


def angle_normals(points, faces):
    triangles = points[faces]
    area = np.cross(triangles[:, 1]-triangles[:, 0], triangles[:, 2]-triangles[:, 0])
    normal = area / np.maximum(np.linalg.norm(area, axis=1)[:, None], 1.e-14)
    weighted = np.zeros_like(points)
    for k in range(3):
        a = triangles[:, (k+1)%3]-triangles[:, k]
        b = triangles[:, (k+2)%3]-triangles[:, k]
        theta = np.arctan2(np.linalg.norm(np.cross(a,b),axis=1), (a*b).sum(1))
        np.add.at(weighted, faces[:, k], normal*theta[:, None])
    return weighted


def arm_tube(points, faces, side, guide=None):
    # Walk the original transverse sections so UV seams, wrist openings and
    # the hand itself keep their topology in both the game and author meshes.
    author = guide is None
    v, ids = np.unique(points.round(6),axis=0,return_inverse=True)
    f = ids[faces]
    stations = np.array([.093,.105,.128,.153,.184,.212,.232,.243,.252,.271,.296,.325,.351,.370,.380])
    thickness = (.013,.017,.019,.020,.021,.019,.0175,.0168,.0175,.0197,.0200,.0185,.0160,.0144,.0155)
    breadth = (.016,.019,.021,.022,.022,.021,.020,.0193,.0200,.0220,.0210,.0190,.0173,.0177,.0200)
    plane = np.abs(v[:,0])/HEIGHT if author else v[:,1]
    levels = stations if author else np.interp(stations,AXIS,guide[:,1])
    loops = {}
    for k in (7,8,9):
        loops[k] = np.flatnonzero(abs(plane-levels[k])<.000008)
    count = len(loops[8])
    if count < 20 or any(len(r)!=count for r in loops.values()):
        raise ValueError(f"Missing elbow rings for {side}: {[len(r) for r in loops.values()]}")
    for direction in (-1,1):
        k = 8+direction
        while 0 < k < len(stations)-1:
            current = loops[k]
            incident = f[np.isin(f,current).any(1)]
            nxt = np.setdiff1d(np.unique(incident),np.r_[current,loops[k-direction]])
            if len(nxt)!=count:
                raise ValueError(f"Open arm section at {stations[k]} for {side}")
            loops[k+direction] = nxt
            k += direction
    out = v.copy()
    for k,along in enumerate(stations):
        if along >= .370:
            continue
        row = loops[k]
        ring = v[row]
        sign = 1 if side=="L" else -1
        if author:
            axis_y = np.interp(along,AXIS,(.781,.779,.769))
            axis_z = np.interp(along,AXIS,(.012,.011,.016))
            center = np.array([sign*along,-axis_z,axis_y-.003])*HEIGHT
            radial = np.array([[0.,0.,1.],[0.,1.,0.]])
        else:
            center = np.array([np.interp(along,AXIS,x) for x in guide.T])
            center += (guide[1]-guide[0])*min(0.,(along-AXIS[0])/(AXIS[1]-AXIS[0]))
            radial = np.array([[1.,0.,0.],[0.,0.,1.]])
        socket = np.clip((.200-along)/.081,0.,1.)
        socket = socket*socket*(3.-2.*socket)
        if author:
            center += np.array([sign*.019,.015,-.008])*socket
        else:
            center += np.array([sign*.008,-.019,.015])*socket
        projected = ring@radial.T
        rays = projected-(projected.min(0)+projected.max(0))*.5
        rays /= np.maximum(np.ptp(projected,axis=0),1.e-10)
        rays /= np.maximum(np.linalg.norm(rays,axis=1)[:,None],1.e-10)
        ellipse = center+(rays*np.array([thickness[k],breadth[k]])*HEIGHT)@radial
        mix = .60 if along==.351 else 1.
        out[row] = ring+(ellipse-ring)*mix
    # Re-seat the buried end cap at its new section centroid.
    cap = np.setdiff1d(np.unique(f[np.isin(f,loops[0]).any(1)]),np.r_[loops[0],loops[1]])
    if len(cap)!=1:
        raise ValueError(f"Open shoulder cap for {side}")
    out[cap] = out[loops[0]].mean(0)
    return points+(out-v)[ids]


def game_bell(doc, original, nodes, worlds, replace):
    from game_figures import DTYPES, array

    names = ("InkPartTunic","InkPartSleeveL","InkPartSleeveR","InkPartCuffL","InkPartCuffR",
             "InkPartFreeHandL","InkPartWristR")
    if doc["meshes"][nodes[names[1]]["mesh"]].get("extras", {}).get("sleeveCut") == CUT:
        return
    def positions(name):
        prim = doc["meshes"][nodes[name]["mesh"]]["primitives"][0]
        return array(doc,original,prim["attributes"]["POSITION"])
    seam = sewn_edges(positions("InkPartTunic"),np.vstack((positions("InkPartSash"),positions("InkPartHead"))))
    def topology(name):
        p = doc["meshes"][nodes[name]["mesh"]]["primitives"][0]
        return positions(name),array(doc,original,p["indices"]).reshape(-1,3)
    seam_weights = seam_falloff({name:topology(name) for name in names[:5]},seam)
    groups = []
    for name in names:
        mesh = doc["meshes"][nodes[name]["mesh"]]
        prim = mesh["primitives"][0]
        att = prim["attributes"]
        def attribute(key):
            index = att[key]
            if index in replace:
                return np.asarray(replace[index],dtype=DTYPES[doc["accessors"][index]["componentType"]])
            return array(doc,original,index)
        pos = attribute("POSITION").astype(float)
        st = attribute("TEXCOORD_1")
        norm = attribute("NORMAL")
        moved = pos.copy()
        face_id = prim["indices"]
        faces = (replace[face_id] if face_id in replace else array(doc,original,face_id)).reshape(-1,3)
        for side in "LR":
            if name != names[0] and not name.endswith(side):
                continue
            guide = np.stack([worlds[k+side] for k in ("Shoulder","Elbow","Wrist")])
            if name.startswith(("InkPartCuff","InkPartFreeHand","InkPartWrist")):
                bones = [doc["nodes"][i]["name"] for i in doc["skins"][nodes[name]["skin"]]["joints"]]
                shoulder, elbow, fold = [bones.index("Cloth"+bone+side) for bone in ("Shoulder","Elbow","ElbowFold")]
                joints = attribute("JOINTS_0").copy()
                weights = attribute("WEIGHTS_0").copy()
                folded = (weights*(joints==fold)).sum(1)
                hinge = (folded>0) & (st[:,1]==0)
                if hinge.any():
                    forearm = (weights[hinge]*(joints[hinge]==elbow)).sum(1)+folded[hinge]*.5
                    joints[hinge] = [shoulder,elbow,0,0]
                    weights[hinge] = np.column_stack((1.-forearm,forearm,np.zeros((len(forearm),2))))
                    replace[att["JOINTS_0"]] = joints
                    replace[att["WEIGHTS_0"]] = weights
            if name in names[-2:]:
                moved = arm_tube(pos,faces,side,guide)
                continue
            first_row = 35.5 if side == "L" else 82.5
            # The shirt added to the cuff mesh has zero cloth coordinates.
            selected = (st[:,1]>=first_row-.0001) & (st[:,1]<=first_row+10.0001)
            t = np.clip((st[selected,1]-first_row)/10.,0.,1.).astype(float)
            along = AXIS[0]+t*(AXIS[-1]-AXIS[0])
            center = np.stack([np.interp(along,AXIS,x) for x in guide.T],axis=1)
            delta = pos[selected]-center
            old_fall = np.interp(along,(.10,.135,.18,.24,.295,.335,.354,.374),
                                 (.042,.102,.119,.148,.183,.200,.203,.199))
            depth = np.clip((st[selected,0]-.0625)*2.,0.,1.)*old_fall
            cut_at = along.copy()
            clipped = t < .00001
            cut_at[clipped] += np.minimum(0.,(abs(pos[selected,0][clipped])-.182)*.48)
            drop, breadth = bell_scale(cut_at,depth)
            # Returning a T-pose to the game's lowered bind carries the hanging
            # edge rearwards. Separate that rearward fall from the tube width.
            back = -delta[:,1]*(.48+.06*np.sin(np.pi*t))/.88
            offset = delta.copy()
            offset[:,:2] *= (drop-1.)[:,None]
            offset[:,2] = (delta[:,2]-back)*(breadth-1.)+back*(drop-1.)
            offset[:,2] -= armhole_ease(cut_at,delta[:,2]-back)
            # A newly generated undershirt can extend this primitive. Its
            # vertices all have zero atlas coordinates and remain unselected.
            fixed = seam_weights[name][np.flatnonzero(selected)]
            moved[selected] += offset*fixed[:,None]
        groups.append((att,pos,moved,norm,faces))
        mesh.setdefault("extras",{})["sleeveCut"] = CUT
    update_sewn_normals(groups, replace)


def update_sewn_normals(groups, replace):
    # UV splits and the sewn join between tunic, sleeves and facing have
    # matching normals. Rotate the original smoothed normals across that join.
    before = np.vstack([angle_normals(p,f) for _,p,_,_,f in groups])
    after = np.vstack([angle_normals(q,f) for _,_,q,_,f in groups])
    src = np.vstack([np.column_stack((p,n)) for _,p,_,n,_ in groups])
    unique, shared = np.unique(src.round(6),axis=0,return_inverse=True)
    def unit_sum(v):
        total = np.zeros((len(unique),3))
        np.add.at(total, shared, v)
        return total / np.maximum(np.linalg.norm(total,axis=1)[:, None],1.e-12)
    a, b = unit_sum(before), unit_sum(after)
    twist = np.cross(a,b)[shared]
    base = src[:,3:]
    rotated = base+np.cross(twist,base)+np.cross(twist,np.cross(twist,base))/(1.+(a*b).sum(1)[shared,None])
    for (att,pos,moved,norm,faces), normals in zip(groups,np.split(rotated,np.cumsum([len(row[1]) for row in groups[:-1]]))):
        replace[att["POSITION"]] = moved
        replace[att["NORMAL"]] = normals


def shoulder_slope(points, seam_weight, flat_pattern=False):
    # Work in the lowered bind axes. The raised pattern uses X across the arms,
    # Z for height and reversed X/Y for the game's left and back.
    x, y, z = (-points[:, 0], points[:, 2], points[:, 1]) if flat_pattern else points.T
    side = np.abs(x)
    levels = [.060, .090, .135, .180, .215, .250, .290, .355, .440]
    high = np.interp(side, levels, [0., .007, .031, .050, .044, .030, .018, .006, 0.])
    low = np.interp(side, levels, [0., .002, .009, .020, .016, .004, 0., 0., 0.])
    inset = np.interp(side, levels, [0., .001, .003, .008, .011, .010, .006, .002, 0.])
    active = np.clip((y-1.225)/.168, 0., 1.)
    active = active*active*(3.-2.*active)*seam_weight
    # Take the ease out of the rear shoulder cap near the neck, retaining the front overlap.
    neck = np.clip((side-.045)/.092, 0., 1.)
    back = np.maximum(0.,z+.018)*.185*neck*neck*(3.-2.*neck)
    # The fan-side cap turns under more sharply at its outer corner.
    # Retain its outer edge as the top of the cap is lowered.
    high -= .007*np.exp(-((side-.111)/.026)**2)
    drop = np.where(x>0.,high,low)
    outer = np.clip((side-.231)/.039, 0., 1.)
    outer *= np.clip((.345-side)/.064, 0., 1.)
    inset = np.where(x>0.,inset,.28*inset-.0096*outer)
    delta = np.column_stack((-np.sign(x)*inset, -drop, -back))
    if flat_pattern:
        # With the arm raised the deltoid comes up under the sleeve. Carry the
        # smaller drop along the upper arm instead of cutting a notch at its root.
        reach = [.060, .090, .135, .180, .220, .280, .360, .445, .545, .600]
        drop = np.interp(side,reach,[0., .002, .009, .015, .016, .015, .012, .007, .002, 0.])
        depth = np.clip((.485-side)/.17,0.,1.)
        delta = np.column_stack((np.sign(x)*np.interp(side,levels,[0.,.001,.003,.007,.009,.007,.005,.002,0.]),
                                 -back*depth,-drop))
    return points + delta*active[:,None]


def preserve_slivers(graded):
    # A curved cut applied at the three corners of a long, thin triangle
    # can move its middle vertex through the long edge. Restore clearance in
    # the original face plane, treating UV and garment seam duplicates together.
    originals = [row[0] for row in graded]
    offsets = np.cumsum([0]+[len(a) for a in originals[:-1]])
    ids, first, seam = np.unique(np.vstack(originals).round(6),axis=0,return_index=True,return_inverse=True)
    triangles = seam[np.vstack([row[2]+off for row,off in zip(graded,offsets)])]
    points = np.vstack(originals)[first]
    moved = np.vstack([row[1] for row in graded])[first].copy()
    correction = np.zeros_like(moved)
    def areas(p):
        return np.cross(p[triangles[:,1]]-p[triangles[:,0]],p[triangles[:,2]]-p[triangles[:,0]])
    normal = areas(points)
    area = np.linalg.norm(normal,axis=1)
    normal /= np.maximum(area[:,None],1.e-14)
    for _ in range(12):
        projected = np.einsum("ij,ij->i",areas(moved),normal)
        bad = np.flatnonzero((projected < .08*area) & (area>2.e-9))
        if not len(bad):
            break
        for i in bad:
            face = triangles[i]
            edges = moved[np.roll(face,-2)]-moved[np.roll(face,-1)]
            at = np.linalg.norm(edges,axis=1).argmax()
            grad = np.cross(normal[i],edges[at])
            shift = (.48*area[i]-projected[i])*grad/np.dot(grad,grad)
            moved[face[at]] += shift
            correction[face[at]] += shift
    else:
        raise ValueError("The shoulder cut collapsed a sewn triangle")
    for row, start in zip(graded,offsets):
        row[1][:] += correction[seam[start:start+len(row[1])]]


def game_shoulders(doc, original, nodes, replace):
    from game_figures import array
    names = ("InkPartTunic", "InkPartSleeveL", "InkPartSleeveR", "InkPartFreeHandL", "InkPartWristR")
    tunic = doc["meshes"][nodes[names[0]]["mesh"]]
    if tunic.get("extras", {}).get("shoulderSlope") == 1:
        return
    def lookup(idx):
        return replace[idx] if idx in replace else array(doc,original,idx)
    pieces = {}
    for name in (*names, "InkPartHead"):
        prim = doc["meshes"][nodes[name]["mesh"]]["primitives"][0]
        att = prim["attributes"]
        pieces[name] = (att,lookup(att["POSITION"]).astype(float),lookup(att["NORMAL"]),lookup(prim["indices"]).reshape(-1,3))
    seam = sewn_edges(pieces[names[0]][1], pieces["InkPartHead"][1])
    ease = seam_falloff({n:(pieces[n][1],pieces[n][3]) for n in names[:3]},seam)
    groups = []
    for name in names:
        att,pos,normal,faces = pieces[name]
        moved = shoulder_slope(pos, ease[name] if name in ease else 1.)
        groups.append((att,pos,moved,normal,faces))
    preserve_slivers([(p,q,f) for _,p,q,_,f in groups])
    update_sewn_normals(groups, replace)
    tunic.setdefault("extras", {})["shoulderSlope"] = 1


def author_bell(output):
    import bpy

    def coords(name):
        verts = bpy.data.objects[name].data.vertices
        a = np.empty(len(verts)*3,dtype="f")
        verts.foreach_get("co",a)
        return a.reshape(-1,3).astype(float)
    garments = ("交领上衣与双肩","左广袖","右广袖","左袖口翻边","右袖口翻边")
    def topology(name):
        mesh = bpy.data.objects[name].data
        mesh.calc_loop_triangles()
        return coords(name),np.array([tri.vertices[:] for tri in mesh.loop_triangles])
    pieces = {name:topology(name) for name in (*garments,"左手与整臂","右手与整臂")}
    seam = sewn_edges(pieces[garments[0]][0],np.vstack((coords("腰封"),coords("头颈发髻"))))
    seam_weights = seam_falloff({name:pieces[name] for name in garments},seam)
    for name,(v,faces) in pieces.items():
        obj = bpy.data.objects[name]
        if obj.get("sleeveCut") == CUT:
            continue
        mesh = obj.data
        if name.endswith("手与整臂"):
            v = arm_tube(v, faces, "L" if name.startswith("左") else "R")
        else:
            along = abs(v[:,0])/HEIGHT
            z = (np.interp(along,AXIS,(.781,.779,.769))-.003)*HEIGHT
            y = -np.interp(along,AXIS,(.012,.011,.016))*HEIGHT
            drop, breadth = bell_scale(along,(z-v[:,2])/HEIGHT)
            gusset = armhole_ease(along,v[:,1]-y)
            ease = seam_weights[name]
            v[:,1] += ((v[:,1]-y)*(breadth-1.)-gusset)*ease
            v[:,2] += (v[:,2]-z)*(drop-1.)*ease
        mesh.vertices.foreach_set("co",v.astype("f").ravel())
        mesh.update()
        obj["sleeveCut"] = CUT
    # This last cut also applies to already-fitted author files.
    graded = []
    selected = []
    for name in (garments[0], garments[1], garments[2], "左手与整臂", "右手与整臂"):
        obj = bpy.data.objects[name]
        if obj.get("shoulderSlope") == 1:
            continue
        current = coords(name)
        fitted = shoulder_slope(current, seam_weights[name] if name in seam_weights else 1., True)
        graded.append((current, fitted, pieces[name][1]))
        selected.append(obj)
    if graded:
        preserve_slivers(graded)
        for obj, (_, fitted, _) in zip(selected,graded):
            obj.data.vertices.foreach_set("co",fitted.astype("f").ravel())
            obj.data.update()
            obj["shoulderSlope"] = 1
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True)

def shirt_cuff(points, frame, elbow, wrist, count):
    # Cut each ring around the scanned arm. Axial and radial coordinates are
    # expressed in metres in both the Blender T-pose and the game's bind pose.
    local = points @ frame.T
    levels, counts = np.unique(local[:, 0].round(5), return_counts=True)
    along = (levels-elbow)/(wrist-elbow)
    levels = levels[(counts >= 20) & (along > .02) & (along < 1.08)]
    if len(levels) != 7:
        raise ValueError(f"Expected seven forearm sections, found {levels}")
    angles = np.arange(count)*2*np.pi/count
    radial = np.column_stack((np.cos(angles), np.sin(angles)))
    outer, inner, source_ids = [], [], []
    for at in levels:
        ids = np.flatnonzero(np.isclose(local[:, 0], at, atol=.000007, rtol=0))
        ring, first = np.unique(local[ids, 1:].round(6), axis=0, return_index=True)
        center = (ring.max(0)+ring.min(0))*.5
        offsets = ring-center
        azimuth = np.arctan2(offsets[:, 1], offsets[:, 0])
        radius = np.interp(angles, azimuth, np.linalg.norm(offsets, axis=1), period=2*np.pi)
        u = (at-elbow)/(wrist-elbow)
        radius += .007 + .002*(1-u) + .0018*np.cos(3*angles+u*1.4)
        section = np.column_stack((np.full(count, at), center+radial*radius[:, None]))
        outer.append(section)
        lining = section.copy()
        lining[:, 1:] -= radial*.0026
        inner.append(lining)
        nearest = np.argmax(np.cos(angles[:, None]-azimuth), axis=1)
        source_ids.extend(ids[first[nearest]])
    rings = len(outer)
    position = np.concatenate(outer+inner) @ frame
    faces = []
    strip = np.arange(count)
    next_col = np.roll(strip, -1)
    def bridge(a, b):
        faces.extend(np.column_stack((a+strip,a+next_col,b+next_col)))
        faces.extend(np.column_stack((a+strip,b+next_col,b+strip)))
    for r in range(rings-1):
        bridge(r*count, (r+1)*count)
        bridge((rings+r+1)*count, (rings+r)*count)
    bridge((rings-1)*count,(2*rings-1)*count)
    bridge(rings*count,0)
    return position, np.array(faces), np.tile(source_ids,2)


def fit_arms(source, output):
    from game_figures import DTYPES, GameGLB, array, read_glb, transforms

    doc, original = read_glb(source)
    _, transforms_at_rest = transforms(doc)
    nodes = {node["name"]: node for node in doc["nodes"]}
    world = {node["name"]: mat[:3,3] for node,mat in zip(doc["nodes"],transforms_at_rest)}
    replace = {}
    for side, part in (("L", "InkPartFreeHandL"), ("R", "InkPartWristR")):
        node = nodes[part]
        skin = doc["skins"][node["skin"]]
        names = [doc["nodes"][i]["name"] for i in skin["joints"]]
        inverse_binds = array(doc, original, skin["inverseBindMatrices"])
        prim = doc["meshes"][node["mesh"]]["primitives"][0]
        accessor_id = prim["attributes"]["JOINTS_0"]
        joints = array(doc, original, accessor_id)
        for sleeve, arm in (("SleeveUpper", "Shoulder"), ("SleeveFore", "Elbow")):
            old = names.index("Cloth" + sleeve + side)
            new = names.index("Cloth" + arm + side)
            if not np.allclose(inverse_binds[old], inverse_binds[new], atol=1e-6):
                raise ValueError(f"{arm}{side} and its sleeve have different bind frames")
            joints[joints == old] = new
        replace[accessor_id] = joints
        mesh = doc["meshes"][nodes["InkPartCuff"+side]["mesh"]]
        if mesh.get("extras", {}).get("innerShirt"):
            continue
        sleeve = mesh["primitives"][0]
        points = array(doc,original,prim["attributes"]["POSITION"])
        frame = np.array([[0.,-1.,0.],[1.,0.,0.],[0.,0.,1.]])
        pos, faces, ids = shirt_cuff(points, frame, -world["Elbow"+side][1], -world["Wrist"+side][1], 24)
        triangles = pos[faces]
        fn = np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
        normal = np.zeros_like(pos)
        for col in faces.T:
            np.add.at(normal, col, fn)
        normal /= np.linalg.norm(normal,axis=1)[:,None]
        st = np.column_stack((4.065+.024*np.cos(2*np.pi*np.arange(len(pos))/24),
                              np.full(len(pos),.981)))
        extra = {"POSITION":pos, "NORMAL":normal, "TEXCOORD_0":st,
                 "COLOR_0":np.tile([.86,1.,1.,0.],(len(pos),1)), "TEXCOORD_1":np.zeros((len(pos),2)),
                 "JOINTS_0":joints[ids], "WEIGHTS_0":array(doc,original,prim["attributes"]["WEIGHTS_0"])[ids]}
        start = doc["accessors"][sleeve["attributes"]["POSITION"]]["count"]
        for attr, acc_id in sleeve["attributes"].items():
            replace[acc_id] = np.vstack((array(doc,original,acc_id),extra[attr]))
        acc_id = sleeve["indices"]
        replace[acc_id] = np.vstack((array(doc,original,acc_id),(start+faces).reshape(-1,1)))
        mesh.setdefault("extras",{})["innerShirt"] = True
    game_bell(doc,original,nodes,world,replace)
    game_shoulders(doc,original,nodes,replace)
    # Preserve all other buffer views byte-for-byte, including the fan's
    # morph target, the head ties and the original material images.
    patches = {}
    for idx, arr in replace.items():
        acc = doc["accessors"][idx]
        view = doc["bufferViews"][acc["bufferView"]]
        if acc.get("byteOffset",0) or "byteStride" in view:
            raise ValueError("This fitter requires tightly packed character attributes")
        arr = arr.astype(DTYPES[acc["componentType"]])
        patches[acc["bufferView"]] = arr.tobytes()
        acc.update(count=len(arr),min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
    game = GameGLB()
    game.doc = doc
    for idx,view in enumerate(doc["bufferViews"]):
        begin = view.get("byteOffset",0)
        data = patches.get(idx, original[begin:begin+view["byteLength"]])
        game.binary.extend(b"\0"*((-len(game.binary))%4))
        view.update(byteOffset=len(game.binary),byteLength=len(data))
        game.binary.extend(data)
    game.write(output)


if __name__ == "__main__":
    if "--" in sys.argv:
        # blender -b upstream.blend -P fit_hermit_sleeves.py -- fitted.blend
        author_bell(Path(sys.argv[sys.argv.index("--")+1]).resolve())
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument("source", type=Path)
        parser.add_argument("output", type=Path)
        args = parser.parse_args()
        fit_arms(args.source, args.output)
