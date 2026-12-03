"""Measure the surfaces actually shipped to Godot in the encounter bind pose."""
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "build/art-source/hunyuan"))
from game_figures import OUTPUT, ROLES, array, read_glb, transforms


def check_figure(role):
    doc, blob = read_glb(OUTPUT / (role + ".glb"))
    nodes = doc["nodes"]
    ids = {node["name"].split("__")[-1]: i for i, node in enumerate(nodes)}
    _, world = transforms(doc)

    def surface(name):
        return doc["meshes"][nodes[ids[name]]["mesh"]]["primitives"][0]

    pieces = [surface(name)["attributes"] for name in ids if name.startswith("InkPart")]
    def attribute(key):
        return np.concatenate([array(doc,blob,piece[key]) for piece in pieces])
    points = attribute("POSITION")
    joints = attribute("JOINTS_0")
    weights = attribute("WEIGHTS_0")
    for name in ("InkHead","InkHandL","InkHandR"):
        ink = array(doc,blob,surface("InkPart"+name)["attributes"]["COLOR_0"])
        assert not ink.any(), (role,name)
    bones = [nodes[i]["name"] for i in doc["skins"][0]["joints"]]
    assert np.max(abs(weights.sum(axis=1)-1)) < 1.e-5
    assert np.isfinite(points).all()
    if role=="hero":
        leg=surface("InkPartTrousers")["attributes"]
        dye=array(doc,blob,leg["COLOR_0"])
        assert np.max(dye[:,3])==0, "The two trouser legs must not sample the coat simulation"
        used=array(doc,blob,leg["WEIGHTS_0"])>.01
        bone_ids=set(array(doc,blob,leg["JOINTS_0"])[used])
        assert {bones[i] for i in bone_ids}=={"ClothPelvis","ClothThighL","ClothThighR","ClothShinL","ClothShinR"}
        for name in ("Hat","Sash"):
            assert not array(doc,blob,surface("InkPart"+name)["attributes"]["COLOR_0"])[:,3].any()
    if role=="hermit":
        for name in ("RobeLining","RobeSkirt","SleeveL","SleeveR","HairTie"):
            influence=array(doc,blob,surface("InkPart"+name)["attributes"]["COLOR_0"])[:,3]
            assert influence.max()>.5, (role,name,"no free hem")
    def hand(side):
        bone = bones.index("ClothWrist"+side)
        return points[np.sum(np.where(joints == bone, weights, 0), axis=1) > .95]

    grip = world[ids["PaperFan" if role == "hermit" else "SwordGrip"]]
    # Check the visible palm and finger pads on both sides of the prop, after skin fitting.
    local = (hand("R")-grip[:3, 3]) @ grip[:3, :3]
    local = local[np.abs(local[:, 2]) < .060]
    radius = np.linalg.norm(local[:, :2], axis=1)
    near = local[radius < .032]
    quadrants = [np.count_nonzero((near[:, 0]*x>0) & (near[:, 1]*y>0)) for x in (-1, 1) for y in (-1, 1)]
    assert min(quadrants) >= 3, (role, quadrants)
    if role != "hermit":
        assert .014 < radius.min() < .019, (role, radius.min())
    else:
        assert radius.min() < .007
    print(f"{role} grasp: {np.round(1000*radius.min(), 2)} mm to axis; {quadrants} nearby vertices")

    if role in ("hero", "rider"):
        for side in ("L", "R"):
            name = "Soft boot "+side if role == "hero" else "Shoe"+side
            shoe = array(doc, blob, surface(name)["attributes"]["POSITION"])
            expected = -.055 if role == "hero" else -.040
            assert abs(shoe[:, 1].min()-expected) < .001
            if role == "rider":
                iron = array(doc, blob, surface("Stirrup"+side)["attributes"]["POSITION"])
                low = iron[iron[:, 1] < iron[:, 1].min()+.008]
                xmin, _, zmin = low.min(axis=0)
                xmax, _, zmax = low.max(axis=0)
                underfoot = shoe[(shoe[:, 0] > xmin) & (shoe[:, 0] < xmax) &
                                (shoe[:, 2] > zmin) & (shoe[:, 2] < zmax)]
                gap = abs(underfoot[:, 1].min()-low[:, 1].max())
                print(f"{role} {side} sole-to-tread distance: {1000*gap:.2f} mm")
                assert gap < .001

    if role == "rider":
        anchors = [ids["ReinGrip"+side] for side in ("L", "R")]
        assert all(i in nodes[ids["WristL"]]["children"] for i in anchors)
        distances = [np.linalg.norm(hand("L")-world[i][:3, 3], axis=1).min() for i in anchors]
        print("rider rein endpoints to hand surface (mm)", np.round(1000*np.array(distances), 2))
        assert max(distances) < .001
    uv = attribute("TEXCOORD_1")
    cloth = attribute("COLOR_0")[:, 3] > .1
    assert np.count_nonzero(cloth) > 1000
    assert ((uv[cloth, 0] >= .0624) & (uv[cloth, 0] <= .938)).all()
    assert (uv[cloth, 1] >= .5).all()


if __name__ == "__main__":
    for role in ROLES:
        check_figure(role)
