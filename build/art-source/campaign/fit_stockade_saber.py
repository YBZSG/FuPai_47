"""Fit the stockade captain's right hand around the saber and end the cuff at his wrist."""
import argparse
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation

from fit_saber_hand import GameGLB, array, fitted_hand, read_glb


def fit(source, output):
    doc, binary = read_glb(source)
    model = GameGLB()
    model.doc, model.binary = doc, bytearray(binary)
    nodes = {node["name"]: node for node in doc["nodes"]}
    def mesh(name):
        return doc["meshes"][nodes["captain__"+name]["mesh"]]["primitives"][0]
    def write_mesh(pr, positions, normals, colors, triangles):
        pr["attributes"] = {
            "POSITION": model.accessor(positions, "VEC3"),
            "NORMAL": model.accessor(normals, "VEC3"),
            "COLOR_0": model.accessor(colors, "VEC4"),
            "TEXCOORD_0": model.accessor(np.zeros((len(positions), 2)), "VEC2")
        }
        pr["indices"] = model.accessor(triangles.ravel(), "SCALAR", 5123)

    hand, normals, fingers, grip, basis = fitted_hand()
    cuff_shift = np.array([.022, 0., -.006])
    fingers = fingers[(hand[fingers,1]<.018).all(1)]
    overlap = np.clip((hand[:,1]+.006)/.024,0.,1.)
    hand[:,0] = -.006+(hand[:,0]+.006)*(1.-.40*overlap)
    hand[:,2] *= 1.-.40*overlap
    hand += cuff_shift
    shade = .96 + .06*np.clip((hand[:,1]+.11)/.10, 0., 1.)
    skin_color = np.array([.155, .118, .095]) * shade[:,None]
    write_mesh(mesh("HandR"), hand, normals, np.column_stack((skin_color, np.ones(len(hand)))), fingers)
    nodes["captain__SwordGrip"].update(translation=(grip+cuff_shift-.024*basis[:,2]).tolist(),
                                        rotation=Rotation.from_matrix(basis).as_quat().tolist())
    # This blade's width was modeled across X. Align the blade and its guard
    # with the palm's cutting plane just as on the short saber (width across Y).
    blade_roll = Rotation.from_euler("z",90,degrees=True).as_quat().tolist()
    nodes["captain__Blade"]["rotation"] = blade_roll

    # Keep the original guard in its exact position in sword space.
    node = nodes["captain__GripBinding"]
    pr = mesh("GripBinding")
    A = Rotation.from_quat(node["rotation"]).as_matrix()
    attrs = pr["attributes"]
    p = array(doc, binary, attrs["POSITION"]) @ A.T + node["translation"]
    n = array(doc, binary, attrs["NORMAL"]) @ A.T
    c = array(doc, binary, attrs["COLOR_0"])
    c = np.column_stack((c[:,:3],np.ones(len(c))))
    triangles = array(doc, binary, pr["indices"]).reshape(-1,3)
    points, index = np.unique(p.round(5),axis=0,return_inverse=True)
    edges = index[triangles[:,[0,1,1,2,2,0]]].reshape(-1,2)
    groups, labels = connected_components(coo_matrix((np.ones(len(edges)),edges.T),shape=(len(points),)*2), directed=False)
    pieces = labels[index]
    guard = np.argmax([np.ptp(p[pieces==i,0]) for i in range(groups)])
    kept, tri = np.unique(triangles[pieces[triangles[:,0]]==guard],return_inverse=True)
    pos, norm, col, faces = list(p[kept]), list(n[kept]), list(c[kept]), list(tri.reshape(-1,3))

    # The five fingers close around a 33 mm oval shaft. Its braided leather
    # has a shallow raised edge so it remains legible between adjacent fingers.
    sectors, rings = 24, 108
    offset = len(pos)
    for row, z in enumerate(np.linspace(-.117,.052,rings)):
        for j in range(sectors):
            angle = 2*np.pi*j/sectors
            rib = .5+.5*np.cos(2*np.pi*z/.013-angle)
            r = .0163+.0008*rib**3
            pos.append((r*np.cos(angle),r*.95*np.sin(angle),z))
            norm.append((np.cos(angle),np.sin(angle),0.))
            col.append((.035+.043*rib, .026+.030*rib, .019+.018*rib, 1.))
            if row:
                a = offset+(row-1)*sectors+j
                b = offset+(row-1)*sectors+(j+1)%sectors
                faces.extend([(a,b,b+sectors),(a,b+sectors,a+sectors)])
    for row, z, s in [(0,-.117,-1),(rings-1,.052,1)]:
        apex = len(pos)
        pos.append((0.,0.,z));norm.append((0.,0.,s));col.append((.095,.060,.040,1.))
        for j in range(sectors):
            a=offset+row*sectors+j
            b=offset+row*sectors+(j+1)%sectors
            faces.append((apex,a,b) if s>0 else (apex,b,a))
    node.pop("translation")
    node.pop("rotation")
    node["rotation"] = blade_roll
    write_mesh(pr,np.array(pos),np.array(norm),np.array(col),np.array(faces))

    # The scan's cuff was tapered 42 mm onto the old hand. Slide only the
    # right cuff opening back and keep its upper rings continuous with the sleeve.
    body = mesh("InkPartTunic")
    a = body["attributes"]
    vertices = array(doc,binary,a["POSITION"])
    weights = array(doc,binary,a["WEIGHTS_0"])
    influence = array(doc,binary,a["JOINTS_0"])
    names = [doc["nodes"][j]["name"] for j in doc["skins"][nodes["captain__InkPartTunic"]["skin"]]["joints"]]
    fore = (weights*np.isin(influence,[names.index("ClothElbowR"),names.index("ClothWristR")])).sum(1)
    wrist = np.asarray(nodes["ClothWristR"]["translation"])
    t = np.clip((.095-(vertices[:,1]-wrist[1]))/.137,0.,1.)
    vertices[:,1] += .036*t*t*(3.-2.*t)*fore
    a["POSITION"] = model.accessor(vertices,"VEC3")
    model.write(output)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    fit(args.source,args.output)


