"""Author the night fighter and stockade captain cuts in each model's own wrist rig."""
from pathlib import Path
import sys

import numpy as np
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/"build/art-source/hunyuan"))
from game_figures import read_glb, unit

# Wrist position relative to the right shoulder, blade direction, and the
# outside elbow target for each key. Godot's character faces negative Z.
READY = ((.035,-.34,-.24),(.12,.71,-.70),(.14,-.22,.00))
ATTACKS = {
    "up": [((.17,-.39,-.16),(.18,-.86,-.47),(.18,-.20,.04)),
           ((.14,.055,-.34),(.02,.995,.12),(.19,-.11,-.12)),
           ((.18,.19,-.26),(.04,.995,.11),(.21,-.03,-.12))],
    "down": [((.18,.08,-.27),(.04,.89,.43),(.21,-.08,.0)),
             ((.10,-.13,-.45),(-.03,-.72,-.70),(.20,-.10,-.16)),
             ((.01,-.33,-.31),(-.14,-.90,-.36),(.16,-.14,-.10))],
    "left": [((-.20,-.13,-.28),(-.92,.24,-.29),(.12,-.18,-.07)),
             ((.14,-.17,-.40),(.95,.06,.29),(.17,-.18,-.10)),
             ((.25,-.18,-.28),(.95,-.16,-.19),(.22,-.16,-.07))],
    "right": [((.25,-.16,-.21),(.94,.22,.20),(.22,-.16,.04)),
              ((-.13,-.15,-.36),(-.96,-.10,.24),(.15,-.18,-.11)),
              ((-.20,-.23,-.24),(-.94,-.17,-.25),(.09,-.20,-.08))],
}


def build(model, output):
    doc,_ = read_glb(model)
    nodes = {n["name"].removeprefix("captain__"):n for n in doc["nodes"]}
    captain = model.stem == "captain"
    upper, lower = [np.array(nodes[n]["translation"]) for n in ("ElbowR","WristR")]
    blade = Rotation.from_quat(nodes["SwordGrip"]["rotation"]).apply([0,0,-1])
    elbow_axis = unit(np.cross(lower,[0.,0.,-1.]))
    profile = []
    broadside = Rotation.from_quat(nodes["SwordGrip"]["rotation"]).apply([1.,0,0])
    def fit(key, vertical=False):
        wrist, aim, hint = map(np.array,key)
        def pose(x):
            shoulder = Rotation.from_rotvec(x[:3])
            elbow = Rotation.from_rotvec(elbow_axis*x[3])*Rotation.from_rotvec(unit(lower)*x[4])
            hand = Rotation.from_rotvec([x[5],0.,x[6]])
            joint = shoulder.apply(upper)
            tip = joint+(shoulder*elbow).apply(lower)
            ray = (shoulder*elbow*hand).apply(blade)
            return [shoulder,elbow,hand],joint,tip,ray
        def error(x):
            links,j,p,d=pose(x)
            normal = (links[0]*links[1]*links[2]).apply(broadside)
            return np.r_[4.6*(p-wrist),1.04*(d-unit(aim)),2.5*(j-hint),
                         .038*x[:3],.034*x[4],.16*x[5:],min(0.,j[0]-.055)*3.,
                         .46*normal[1] if vertical else 0.]
        best=None
        for spin in (-1.2,0.,1.2):
            result = least_squares(error,[.2,spin,.55,1.4,0,0,0],
                   bounds=([-3.,-2.9,-2.9,.38,-1.30,-.30,-.24],[3.,2.9,2.9,2.01,1.30,.30,.24]))
            if best is None or result.cost<best.cost: best=result
        quats,_,p,ray=pose(best.x)
        profile.append((np.round(np.rad2deg(best.x[3:]),1),np.round(p,2),np.round(ray,2)))
        return quats
    idle=fit(((.12,-.29,-.26),(-.10,.88,-.45),(.20,-.20,.035)) if captain else READY)
    resources=['[gd_resource type="AnimationLibrary" format=3]']
    for name,keys in ATTACKS.items():
        if captain:
            # The heavier saber starts higher and the broader shoulder carries
            # the hand farther outside the body on the follow-through.
            keys = list(keys)
            if name == "up":
                keys[0] = ((.18,-.31,-.22),(.25,-.67,-.70),(.20,-.19,.025))
            if name == "down":
                # His longer blade needs a raised wrist throughout the low lunge.
                keys[1] = ((.0866,.2363,-.3021),(.0301,-.0443,-1.0014),(.22,-.11,-.16))
                keys[2] = ((.17,.25,-.25),(.36,.32,-.88),(.22,-.045,-.14))
            keys = [(np.asarray(w)+[.035,.025,-.018],d,np.asarray(e)+[.025,0.,0.]) for w,d,e in keys]
        poses=[idle,*[fit(key,name in ("up","down")) for key in keys],idle]
        item=[f'[sub_resource type="Animation" id="{name}"]',f'resource_name = "{name}"','length = 1.010']
        for i,joint in enumerate(("ShoulderR","ElbowR","WristR")):
            values=[]
            for t,pose in zip((0.,.385 if captain else .408,.550,.665,1.010),poses):
                values.extend([t,1.,*pose[i].as_quat()])
            item += [f'tracks/{i}/type = "rotation_3d"',f'tracks/{i}/path = NodePath("{joint}")',
                     f'tracks/{i}/loop_wrap = false',
                     f'tracks/{i}/keys = PackedFloat32Array('+', '.join(f'{v:.7f}' for v in values)+')']
        resources.append('\n'.join(item))
    resources.append('[resource]\n_data = {'+', '.join(f'&"{n}": SubResource("{n}")' for n in ATTACKS)+'}')
    output.write_text('\n\n'.join(resources)+'\n',encoding='utf8')
    for pose in profile: print(*pose)


if __name__ == "__main__":
    for role, filename in (("knife","night_swordsman"),("captain","captain")):
        build(ROOT/f"assets/world/campaign/{filename}.glb",ROOT/f"assets/world/campaign/{role}_actions.tres")

