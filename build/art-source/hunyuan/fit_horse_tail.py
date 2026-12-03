"""Articulate the watergate horse's existing tail from the dock to the tip."""
import argparse
from pathlib import Path
import sys

import numpy as np


sys.path.insert(0, str(Path(__file__).resolve().parent))
from game_figures import GameGLB, array, read_glb, smooth


def fit(source, output):
    doc, blob = read_glb(source)
    glb = GameGLB()
    glb.doc, glb.binary = doc, bytearray(blob)
    nodes = {n["name"]: i for i, n in enumerate(doc["nodes"])}
    skin = doc["skins"][0]
    joint_names = [doc["nodes"][i]["name"] for i in skin["joints"]]
    tail_index = joint_names.index("ClothHorseTail")
    body_index = joint_names.index("ClothHorseBody")
    binds = list(array(doc, blob, skin["inverseBindMatrices"]).reshape(-1,4,4))
    root = np.array([0.,1.360,1.004])
    mid = np.array([0.,1.054,1.067])
    lower = np.array([0.,.706,1.119])
    body = np.asarray(doc["nodes"][nodes["horse__HorseBody"]]["translation"])
    marker = nodes["horse__HorseTail"]
    doc["nodes"][marker]["translation"] = (root-body).tolist()
    doc["nodes"][nodes["ClothHorseTail"]]["translation"] = root.tolist()
    binds[tail_index][3,:3] = -root
    for suffix, point, parent_point in [("Mid",mid,root),("Tip",lower,mid)]:
        marker = glb.node("horse__HorseTail"+suffix, marker, translation=(point-parent_point).tolist())
        joint = glb.node("ClothHorseTail"+suffix,nodes["horse__TrouserRig"],translation=point.tolist())
        skin["joints"].append(joint)
        bind = np.eye(4)
        bind[3,:3] = -point
        binds.append(bind)
    skin["inverseBindMatrices"] = glb.accessor(binds,"MAT4")
    mid_index = len(skin["joints"])-2
    for node in doc["nodes"]:
        if "skin" not in node:
            continue
        a = doc["meshes"][node["mesh"]]["primitives"][0]["attributes"]
        pos = array(doc,blob,a["POSITION"])
        joints = array(doc,blob,a["JOINTS_0"])
        weights = array(doc,blob,a["WEIGHTS_0"])
        W = np.zeros((len(pos),len(skin["joints"])))
        for j in range(4):
            np.add.at(W,(np.arange(len(pos)),joints[:,j]),weights[:,j])
        original = W[:,tail_index].copy()
        y = pos[:,1]
        tail = original
        mobile = tail*(1.-smooth(1.282,1.350,y))
        W[:,body_index] += tail-mobile
        to_mid = 1.-smooth(.975,1.140,y)
        to_tip = 1.-smooth(.616,.804,y)
        W[:,tail_index] = mobile*(1.-to_mid)
        W[:,mid_index] = mobile*(to_mid-to_tip)
        W[:,mid_index+1] = mobile*to_tip
        ranked = np.argsort(-W,axis=1)[:,:4]
        mass = np.take_along_axis(W,ranked,axis=1)
        a["WEIGHTS_0"] = glb.accessor(mass/mass.sum(1)[:,None],"VEC4")
        a["JOINTS_0"] = glb.accessor(ranked,"VEC4",5121)
    glb.write(output)


if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("source",type=Path)
    args.add_argument("output",type=Path)
    parsed=args.parse_args()
    fit(parsed.source,parsed.output)

