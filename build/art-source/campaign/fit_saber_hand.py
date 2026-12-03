"""Fit the short swordsman's continuous right hand to the wrapped handle in wrist space."""
import argparse
from pathlib import Path
import sys

import numpy as np
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE / "bridge_figures"), str(HERE.parent / "hunyuan")]
from fit_hands import DIGITS, frame, source_hand, unit
from game_figures import GameGLB, array, read_glb


def fitted_hand():
    raw, polygons, skeleton, weights = source_hand()
    wrist = skeleton["wrist"][0]
    knuckles = np.array([skeleton[f"finger{i}-1"][0] for i in range(2, 6)])
    palm = frame(knuckles.mean(axis=0)-wrist, knuckles[0]-knuckles[-1])
    # Local axes follow the palm, the index side and the inward normal.
    size = .097
    points = (raw-wrist) @ palm * size
    shaft = unit(np.array([.37, .929, 0.]))
    distal = unit(np.cross(shaft, [0., 0., 1.]))
    inward = np.array([0., 0., 1.])
    center = np.array([.076, .0, .032])
    result = points*(weights["Hand"]+weights["Forearm"])[:, None]
    total = sum(weights.values())

    for i, digit in enumerate(DIGITS, 1):
        chain = ([skeleton[f"finger{i}-{k}"][0] for k in (1, 2, 3)]
                 + [skeleton[f"finger{i}-3"][1]])
        chain = (np.array(chain)-wrist) @ palm * size
        vectors = np.diff(chain, axis=0)
        mass = np.array([weights[digit+str(k)] for k in (1, 2, 3)]).T
        selected = mass.sum(1) > .55
        p = points[selected]
        m = mass[selected]
        axial = (chain[0]-center) @ shaft
        if digit == "Thumb":
            # The thumb crosses the near face of the index. Its pad stays below the guard.
            goals = [center+shaft*z + distal*x + inward*y for z,x,y in
                     ((.046,-.030,-.016),(.045,-.025,.014),(.028,-.002,.024))]
        else:
            goals = []
            point = chain[0].copy()
            axial_tip = axial + (.002 if i==2 else -.003)
            for k, length in enumerate(np.linalg.norm(vectors, axis=1)):
                z = (point-center) @ shaft
                to_axis = point-center-shaft*z
                angle = np.arctan2(to_axis @ inward, to_axis @ distal)
                desired_z = axial + (axial_tip-axial)*(k+1)/3
                radius = (.027, .026, .023)[k] - (.001 if i==5 else 0.)
                r = np.linalg.norm(to_axis)
                angle += np.arccos(np.clip((r*r+radius*radius+(desired_z-z)**2-length*length)/(2*r*radius),-.99,1.))
                point = center+desired_z*shaft+radius*(distal*np.cos(angle)+inward*np.sin(angle))
                goals.append(point)
        basis = []
        at = chain[0].copy()
        for k, vector in enumerate(vectors):
            u, v = unit(vector), unit(goals[k]-at)
            axis = np.cross(u,v)
            turn = Rotation.from_rotvec(unit(axis)*np.arctan2(np.linalg.norm(axis), u@v))
            basis.append(turn)
            at += turn.apply(vector)
        basis = Rotation.concatenate(basis)
        def pose(angles, vertices, skin):
            turns = Rotation.from_rotvec(angles.reshape(3,3))*basis
            origin = chain[0].copy()
            output = np.zeros_like(vertices)
            joints = []
            for k, turn in enumerate(turns):
                output += skin[:,k,None]*(origin+turn.apply(vertices-chain[k]))
                origin += turn.apply(vectors[k])
                joints.append(origin.copy())
            return output, np.array(joints)
        def residual(angles):
            posed, joints = pose(angles,p,m)
            laid = posed + p*(1-m.sum(1))[:,None] - center
            cross = laid - (laid@shaft)[:,None]*shaft
            distance = np.linalg.norm(cross,axis=1) - .0167
            tip = distance[m[:,2]>.64]
            return np.r_[np.minimum(distance-.0002,0.)*2.4,
                         (np.percentile(tip,4)-.0008)*3.,
                         (joints-goals).ravel()*.84,angles*.0020]
        change = least_squares(residual,np.zeros(9),bounds=(-.65,.65),max_nfev=48)
        result += pose(change.x,points,mass)[0]
    result /= total[:,None]
    # Mirror the anatomical source into a right hand with its palm facing the body.
    to_wrist = np.array([[0.,-1.,0.],[0.,0.,-1.],[-1.,0.,0.]])
    result = result @ to_wrist
    # The end extends into the cuff and follows the existing forearm blending.
    upper = result[:,1]>.018
    result[upper,0] *= .84
    result[upper,2] *= .84
    tri = np.array([[face[0],face[k+1],face[k]] for face in polygons for k in range(1,len(face)-1)])
    tri = tri[(result[tri,1]<.051).all(1)]
    ids, triangles = np.unique(tri,return_inverse=True)
    positions = result[ids]
    triangles = triangles.reshape(-1,3)
    normals = np.zeros_like(positions)
    p0,p1,p2 = positions[triangles].transpose(1,0,2)
    for col in triangles.T:
        np.add.at(normals,col,np.cross(p1-p0,p2-p0))
    normals /= np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1e-8)
    blade_dir = shaft @ to_wrist
    blade_side = np.array([1.,0.,0.])
    orientation = np.column_stack((blade_side,np.cross(-blade_dir,blade_side),-blade_dir))
    return positions, normals, triangles, center@to_wrist-.043*blade_dir, orientation


def build(source, output):
    doc, binary = read_glb(source)
    model = GameGLB()
    model.doc, model.binary = doc, bytearray(binary)
    nodes = {n["name"]:n for n in doc["nodes"]}
    positions, normals, indices, origin, orientation = fitted_hand()
    hand = doc["meshes"][nodes["Anatomical hand R"]["mesh"]]["primitives"][0]
    # Match the opposite hand's warm brown ink in the night lighting.
    color = np.tile([.047,.041,.035,1.],(len(positions),1))
    hand["attributes"] = {name:model.accessor(value, kind) for name,value,kind in
                          (("POSITION",positions,"VEC3"),("NORMAL",normals,"VEC3"),
                           ("COLOR_0",color,"VEC4"),("TEXCOORD_0",np.zeros((len(color),2)),"VEC2"))}
    hand["indices"] = model.accessor(indices.ravel(),"SCALAR",5123)
    socket = nodes["SwordGrip"]
    socket.update(translation=origin.tolist(), rotation=Rotation.from_matrix(orientation).as_quat().tolist())
    # Leave the blade, guard and front binding at their gameplay contact stations.
    for label in ("Braided sword handle","Grip lacing","Dao pommel"):
        a = doc["meshes"][nodes[label]["mesh"]]["primitives"][0]["attributes"]
        p = array(doc,binary,a["POSITION"])
        past = p[:,2] > 0.
        p[past,2] *= .34
        a["POSITION"] = model.accessor(p,"VEC3")
        n = array(doc,binary,a["NORMAL"])
        n[past,2] /= .34
        n /= np.linalg.norm(n,axis=1,keepdims=True)
        a["NORMAL"] = model.accessor(n,"VEC3")
    output.parent.mkdir(parents=True,exist_ok=True)
    model.write(output)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("source",type=Path)
    args.add_argument("output",type=Path)
    parsed = args.parse_args()
    build(parsed.source,parsed.output)

