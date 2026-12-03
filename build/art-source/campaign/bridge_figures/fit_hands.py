"""Sew an anatomical forearm and five articulated fingers into a rolled, lined sleeve."""
from collections import Counter, defaultdict, deque
from pathlib import Path
import json
import sys

import numpy as np

from reduce_figures import PARTS

ANATOMY = Path(__file__).resolve().parents[1] / "anatomy"
DIGITS = ("Thumb", "Index", "Middle", "Ring", "Little")


def unit(v):
    return v / np.linalg.norm(v)


def frame(axis, across):
    along = unit(axis)
    width = unit(across - along * (along @ across))
    return np.column_stack((along, width, np.cross(along, width)))


def open_ring(faces):
    edges = Counter(tuple(sorted((a,b))) for f in faces for a,b in zip(f,f[1:]+f[:1]))
    border = defaultdict(list)
    for (a,b),count in edges.items():
        assert count <= 2
        if count == 1:
            border[a].append(b)
            border[b].append(a)
    assert border and all(len(v)==2 for v in border.values()), "Unexpected cuff cut"
    ring = [next(iter(border))]
    previous = -1
    while True:
        nxt = next(k for k in border[ring[-1]] if k!=previous)
        if nxt == ring[0]:
            break
        previous = ring[-1]
        ring.append(nxt)
    assert len(ring) == len(border), "More than one open cut"
    return ring


def orient(faces, xyz):
    adjacent = defaultdict(list)
    for i,face in enumerate(faces):
        for a,b in zip(face,face[1:]+face[:1]):
            adjacent[min(a,b),max(a,b)].append((i, int(a<b)))
    assert all(len(v)==2 for v in adjacent.values()), "Sewn garment is open or non-manifold"
    signs = {0:False}
    queue = deque([0])
    while queue:
        i = queue.popleft()
        face = faces[i]
        for a,b in zip(face,face[1:]+face[:1]):
            for j,positive in adjacent[min(a,b),max(a,b)]:
                if j==i:
                    continue
                flip = signs[i] ^ (positive==int(a<b))
                if j not in signs:
                    signs[j]=flip
                    queue.append(j)
                else:
                    assert signs[j]==flip, "Twisted sleeve return"
    assert len(signs)==len(faces)
    for i,flip in signs.items():
        if flip:
            faces[i].reverse()
    triangles = np.array([[f[0],f[j],f[j+1]] for f in faces for j in range(1,len(f)-1)])
    a,b,c=xyz[triangles].transpose(1,0,2)
    if np.sum(a*np.cross(b,c))<0:
        for face in faces:
            face.reverse()


def source_hand():
    vertices=[]; faces=[]; group=""
    for line in (ANATOMY/"base.obj").read_text().splitlines():
        if line.startswith("v "):
            vertices.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("g "):
            group=line[2:]
        elif group=="body" and line.startswith("f "):
            faces.append([int(v.split("/")[0])-1 for v in line.split()[1:]])
    xyz=np.array(vertices)
    rig=json.loads((ANATOMY/"default.mhskel").read_text(encoding="utf8"))
    skin=json.loads((ANATOMY/"default_weights.mhw").read_text(encoding="utf8"))["weights"]
    joint={name:xyz[ids].mean(0) for name,ids in rig["joints"].items()}
    chains={key[:-2]:[joint[bone[end]] for end in ("head","tail")] for key,bone in rig["bones"].items() if key.endswith(".L")}
    wrist=chains["wrist"][0]; elbow=chains["lowerarm01"][0]
    axis=elbow-wrist
    along=(xyz-wrist)@axis/(axis@axis)
    total=np.zeros(len(xyz)); weight=defaultdict(lambda:np.zeros(len(xyz)))
    for key,pairs in skin.items():
        if not key.endswith(".L") or not key.startswith(("wrist","metacarpal","finger","lowerarm","upperarm")):
            continue
        ids,mass=np.array(pairs).T; ids=ids.astype(int)
        if key.startswith("finger"):
            digit,link=map(int,key[6:-2].split("-"))
            bone=DIGITS[digit-1]+str(link)
        else:
            bone="Forearm" if key.startswith(("lowerarm","upperarm")) else "Hand"
        total[ids]+=mass
        weight[bone][ids]+=mass
    use=(total>.93)&(along<.63)
    chosen=[f for f in faces if all(use[i] for i in f)]
    ids=np.unique(np.concatenate(chosen))
    index={old:i for i,old in enumerate(ids)}
    return xyz[ids],[[index[i] for i in f] for f in chosen],chains,{b:m[ids] for b,m in weight.items()}


def rebuild(role,work):
    src=np.load(work/(role+"-shell.npz"))
    xyz=list(src["xyz"].astype(float))
    faces=[list(map(int,row[row>=0])) for row in src["cells"]]
    parts=src["parts"].tolist()
    surface=[0]*len(faces)
    names=PARTS[role]
    hand_v,hand_f,src_bones,source_weights=source_hand()
    wrist0,elbow0=src_bones["wrist"][0],src_bones["lowerarm01"][0]
    knuckles=np.array([src_bones[f"finger{i}-1"][0] for i in range(2,6)])
    length=knuckles.mean(0)-wrist0; width=knuckles[0]-knuckles[-1]
    base=frame(length,width)
    fore0=frame(elbow0-wrist0,width)
    fore_t=(hand_v-wrist0)@(elbow0-wrist0)/np.sum((elbow0-wrist0)**2)
    is_throw=role=="thrower"
    origin=-.001 if is_throw else .0045
    hand_ids=[]; hand_weights=[]; bone_names=[]; joints={}; cuff_ids=[]; cuff_blend=[]
    for side,sgn in (("L",1),("R",-1)):
        sleeve=names.index("Sleeve_"+side); arm=names.index("Arm_"+side)
        cuff=sleeve if is_throw else names.index("Cuff_"+side)
        def at(x,y,z):
            return np.array([origin+x*sgn,y,z])
        wrist=at(.209 if is_throw else .217,.608 if is_throw else .603,.025 if is_throw else .016)
        elbow=at(.159 if is_throw else .166,.769 if is_throw else .773,-.012 if is_throw else -.018)
        along=unit(elbow-wrist)
        # This plane crosses the outer sleeve just above its turned-back edge.
        cut_height=.012 if is_throw else -.0137
        lip_height=-.044 if is_throw else -.042
        plane=elbow+along*cut_height
        heights=(np.asarray(xyz)-plane)@along
        # Isolate the limb on the sleeve side of this plane. The segmented scan
        # puts some armpit faces in the jacket as well as in the named sleeve.
        below=defaultdict(set)
        for face in faces:
            for a,b in zip(face,face[1:]+face[:1]):
                if heights[a]<0 and heights[b]<0:
                    below[a].add(b);below[b].add(a)
        seed=next(i for face,part in zip(faces,parts) if part==arm for i in face if heights[i]<0)
        limb={seed};queue=[seed]
        while queue:
            near=below[queue.pop()]-limb
            limb.update(near);queue.extend(near)
        assert len(limb)<len(xyz)*.35, "Sleeve plane reaches the torso"
        keep=[];kp=[];ks=[];intersections={}
        for face,part,kind in zip(faces,parts,surface):
            poly=face
            if any(i in limb for i in face):
                poly=[]
                for a,b in zip(face,face[1:]+face[:1]):
                    ha=heights[a];hb=heights[b]
                    if a not in limb:poly.append(a)
                    if (a in limb)!=(b in limb):
                        key=tuple(sorted((a,b)))
                        if key not in intersections:
                            intersections[key]=len(xyz)
                            xyz.append(xyz[a]+(xyz[b]-xyz[a])*(ha/(ha-hb)))
                        poly.append(intersections[key])
            if len(poly)<3:
                continue
            # A clipped quad can be a pentagon at the end of a row.
            if len(poly)==5:
                keep.append(poly[:3]);kp.append(part);ks.append(kind)
                poly=[poly[0]]+poly[2:]
            keep.append(poly);kp.append(part);ks.append(kind)
        faces,parts,surface=keep,kp,ks
        ring=open_ring(faces)
        # Use the actual angular positions at the cut. Rings inside the roll can
        # then ease towards even spacing without crossing or pinching the outer sleeve.
        ffore=frame(along,np.array([0.,0.,1.]))
        loc=(np.array([xyz[i] for i in ring])-plane)@ffore
        centre=(loc[:,1:].max(0)+loc[:,1:].min(0))*.5
        xy=loc[:,1:]-centre
        angles=np.unwrap(np.arctan2(xy[:,1],xy[:,0]))
        direction=1 if np.median(np.diff(angles))>0 else -1
        regular=angles[0]+direction*np.arange(len(ring))*2*np.pi/len(ring)
        phase=np.arctan2(np.sin(angles-regular).sum(),np.cos(angles-regular).sum())
        regular+=phase
        offsets=np.arctan2(np.sin(angles-regular),np.cos(angles-regular))
        def connect(outer,inner,part,kind):
            # One quad for matched angular intervals, one triangle where counts differ.
            a=b=0;na=len(outer);nb=len(inner)
            while a<na or b<nb:
                ta=(a+.5)/na;tb=(b+.5)/nb
                if a<na and b<nb and abs(ta-tb)<.51/max(na,nb):
                    face=[outer[a%na],outer[(a+1)%na],inner[(b+1)%nb],inner[b%nb]];a+=1;b+=1
                elif a<na and (b==nb or ta<tb):
                    face=[outer[a%na],outer[(a+1)%na],inner[b%nb]];a+=1
                else:
                    face=[outer[a%na],inner[(b+1)%nb],inner[b%nb]];b+=1
                faces.append(face);parts.append(part);surface.append(kind)
        previous=ring
        # The visible outer fold, rounded lip, inner wall and concealed root are
        # successive closed rings. All of the opening follows the forearm together.
        def bend_weight(h):
            t=np.clip((.052-h)/.084,0.,1.)
            return t*t*(3.-2.*t)
        cuff_ids.extend(ring);cuff_blend.extend([bend_weight(cut_height)]*len(ring))
        sleeve_r=.046 if is_throw else .047
        for fraction,r,even,kind in [
            (.11,.97,.22,1),(.22,1.01,.48,2),(.32,1.08,.76,2),
            (.84,1.13,.95,2),(.96,1.10,1.,2),(1.,1.03,1.,2),
            (.93,.88,1.,3),(.86,.82,1.,3),(.81,.68,1.,3)
        ]:
            h=cut_height+(lip_height-cut_height)*fraction
            fore=1. if kind==3 else bend_weight(h)
            angle=regular+(1-even)*offsets
            fold=1.+.034*np.cos(3*angle+.7)+.023*np.sin(5*angle)
            delta=np.stack([np.cos(angle)*sleeve_r*r*fold,np.sin(angle)*sleeve_r*r*fold*.92],axis=1)
            origin2=elbow+along*h+ffore[:,1:]@(centre*(1.-even))
            sag=(.009*np.cos(angle-.65)+.003*np.sin(3*angle+.44))*even
            points=origin2+(xy*(1.-even)+delta*even)@ffore[:,1:].T+sag[:,None]*along
            ids=list(range(len(xyz),len(xyz)+len(points)));xyz.extend(points)
            connect(previous,ids,sleeve if kind==1 else cuff,kind)
            cuff_ids.extend(ids);cuff_blend.extend([fore]*len(ids));previous=ids
        # Mirror the anatomical hand as a unit so the thumb stays on the radial side.
        target=frame(np.array([.011,-.056,.006]),np.array([-.002,.002,1.]))
        scales=np.array([(.058 if is_throw else .060)/np.linalg.norm(length),(.047 if is_throw else .050)/np.linalg.norm(width),.070])
        def palm_local(p):
            return ((p-wrist0)@base*scales)@target.T
        mirror=np.array([sgn,1.,1.])
        palm=wrist+palm_local(hand_v)*mirror
        distal=frame((elbow-wrist)*mirror,np.array([0.,0.,1.]))
        radial=(hand_v-wrist0)@fore0[:,1:]
        tube=wrist+fore_t[:,None]*(elbow-wrist)+(radial*np.array([.062,.067]))@distal[:,1:].T*mirror
        t=np.clip((fore_t-.015)/.21,0.,1.);t=t*t*(3-2*t)
        shaped=palm*(1-t[:,None])+tube*t[:,None]
        ids=np.arange(len(xyz),len(xyz)+len(shaped));xyz.extend(shaped)
        native_faces=[ids[f].tolist() for f in hand_f]
        border=open_ring(native_faces)
        faces.extend(native_faces);parts.extend([arm]*len(hand_f));surface.extend([4]*len(hand_f))
        # Lengthwise forearm rows interpolate into the source wrist with its uninterrupted finger topology.
        edges=np.array([xyz[i] for i in border])
        proj=(edges-wrist)@ffore
        ang=np.arctan2(proj[:,2],proj[:,1])
        if np.sign(np.median(np.diff(np.unwrap(ang))))!=direction:
            border.reverse();ang=ang[::-1]
        start=int(np.argmin(abs(np.angle(np.exp(1j*(ang-regular[0]))))))
        border=border[start:]+border[:start]
        uv=(np.array([xyz[i] for i in border])-wrist)@ffore
        angles_b=np.arctan2(uv[:,2],uv[:,1])
        for h,r in [(cut_height+(lip_height-cut_height)*.88,.56),(lip_height-.002,.59),(-.060,.58)]:
            centre3=elbow+along*h
            points=centre3+(np.stack([np.cos(angles_b)*sleeve_r*r,np.sin(angles_b)*sleeve_r*r*.93],axis=1)@ffore[:,1:].T)
            row=list(range(len(xyz),len(xyz)+len(points)));xyz.extend(points)
            connect(previous,row,arm,4);previous=row
            cuff_ids.extend(row);cuff_blend.extend([1.]*len(row))
        connect(previous,border,arm,4)
        suffix="."+side
        for j,digit in enumerate(DIGITS,1):
            for k in (1,2,3):
                joints[digit+str(k)+suffix]=[list(wrist+palm_local(point)*mirror) for point in src_bones[f"finger{j}-{k}"]]
        joints["Forearm"+suffix]=[elbow.tolist(),wrist.tolist()]
        joints["Hand"+suffix]=[wrist.tolist(),(wrist+palm_local(knuckles.mean(0))*mirror).tolist()]
        bn=list(source_weights)
        bone_names.extend(k+suffix for k in bn)
        hand_ids.append(ids)
        hand_weights.append(np.stack([source_weights[k] for k in bn],axis=1))
    used,inverse=np.unique(np.concatenate(faces),return_inverse=True)
    remap=np.full(len(xyz),-1,np.int32);remap[used]=np.arange(len(used))
    xyz=np.array(xyz,np.float32)[used]
    faces=[remap[f].tolist() for f in faces]
    orient(faces,xyz)
    cells=np.array([f+[-1]*(4-len(f)) for f in faces],np.int32)
    np.savez(work/(role+"-retopo.npz"),xyz=xyz,cells=cells,parts=np.array(parts),surface=np.array(surface,np.int8))
    np.savez(work/(role+"-hands.npz"),ids=remap[np.stack(hand_ids)],weights=np.stack(hand_weights),names=np.array(bone_names).reshape(2,-1),
             cuff_ids=remap[cuff_ids],forearm=np.array(cuff_blend))
    (work/(role+"-hand-joints.json")).write_text(json.dumps(joints))
    print(role,"fitted hands",hand_ids[0].size,"vertices per hand and forearm;",len(faces),"closed body faces")

if __name__=="__main__":
    rebuild(sys.argv[1],Path(sys.argv[2]))

