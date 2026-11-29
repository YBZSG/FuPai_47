"""Fit neutral costume meshes to a Blender deformation rig and record its motion checks."""
from pathlib import Path
import heapq
import json
import sys
from math import radians
import bpy
import numpy as np
from mathutils import Vector, Quaternion

root=Path(sys.argv[sys.argv.index("--")+1]); role=sys.argv[sys.argv.index("--")+2]
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
bpy.ops.import_scene.gltf(filepath=str(root/role/"hunyuan-color.glb"),merge_vertices=True)
ob=next(o for o in bpy.context.scene.objects if o.type=="MESH")
ob.name=role+"_costume"
mesh=ob.data
p=np.array([ob.matrix_world @ v.co for v in mesh.vertices],dtype=np.float64)
height=np.ptp(p[:,2]); q=(p[:,2]-p[:,2].min())/height
waist=p[(q>.59)&(q<.63)]
cx=np.mean(np.quantile(waist[:,0],[.02,.98])); middle=waist[np.abs(waist[:,0]-cx)<height*.09]
cy=np.median(middle[:,1])
p=(p-np.array([cx,cy,p[:,2].min()]))/height
h={"hero":1.87,"hermit":1.84,"rider":1.98}[role]
ob.matrix_world.identity()
mesh.vertices.foreach_set("co",np.asarray(p*h,dtype=np.float32).ravel())
mesh.update()
x,y,z=p.T
edge_verts=np.empty(len(mesh.edges)*2,np.int32)
mesh.edges.foreach_get("vertices",edge_verts)
edge_verts=edge_verts.reshape(-1,2)
def branches_below(level,min_count):
    parent=np.arange(len(p))
    def find(i):
        while parent[i]!=i:
            parent[i]=parent[parent[i]]
            i=parent[i]
        return i
    for ia,ib in edge_verts[(z[edge_verts]<level).all(axis=1)]:
        ra,rb=find(ia),find(ib)
        if ra!=rb:parent[rb]=ra
    labels=np.array([find(i) for i in range(len(p))])
    return [np.flatnonzero(labels==lab) for lab in np.flatnonzero(np.bincount(labels)>=min_count)]

finger_parts=branches_below(.47,8)
digits={}
for sign,side in ((1,".L"),(-1,".R")):
    cut={"hero":.142,"hermit":.181,"rider":.171}[role]
    fingers=[ids for ids in finger_parts if .405<z[ids].min()<.468 and sign*np.median(x[ids])>cut]
    if len(fingers)!=5:
        raise ValueError(f"{role} {side}: expected five finger branches, found {len(fingers)}")
    thumb=min(fingers,key=lambda ids:sign*np.median(x[ids]))
    others=sorted((ids for ids in fingers if ids is not thumb),key=lambda ids:np.median(y[ids]))
    for label,ids in zip(("Thumb","Index","Middle","Ring","Little"),[thumb,*others]):
        points=p[ids]
        tip=float(np.quantile(points[:,2],.01))
        root_level=.493 if label=="Thumb" else .485
        measured=np.linspace(tip+.001,.4678,5)
        centers=[]
        for q0 in measured:
            closest=np.argsort(np.abs(points[:,2]-q0))[:min(10,len(points))]
            centers.append(np.median(points[closest,:2],axis=0))
        centers=np.array(centers)
        stem=centers[-1]+np.clip((centers[-1]-centers[-3])*(root_level-measured[-1])/(measured[-1]-measured[-3]),-.011,.011)
        levels=np.r_[measured,root_level]
        xy=np.vstack((centers,stem))
        nodes=[]
        for f in (0,.42,.71,1):
            q0=root_level+(tip-root_level)*f
            nodes.append((np.interp(q0,levels,xy[:,0]),np.interp(q0,levels,xy[:,1]),q0))
        digits[label+side]=(ids,np.asarray(nodes))
arm=bpy.data.armatures.new(role+"_skeleton")
rig=bpy.data.objects.new(role+"_rig",arm);bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active=rig
rig.select_set(True);ob.select_set(False)
bpy.ops.object.mode_set(mode="EDIT")
bones={}
def bone(name,head,tail,parent=None,deform=True):
    b=arm.edit_bones.new(name)
    b.head=Vector(head)*h;b.tail=Vector(tail)*h;b.use_deform=deform
    if parent:b.parent=arm.edit_bones[parent]
    bones[name]=(head,tail)
    return name

def place_arm(sign,level,at):
    row=p[np.abs(z-level)<.009]
    pos=np.quantile(row[:,0], .97 if sign>0 else .03)-sign*at
    vals=row[np.abs(row[:,0]-pos)<.018]
    return (pos,np.median(vals[:,1]),level)

def limb_y(sign, level, lateral):
    row=p[(np.abs(z-level)<.013)&(np.abs(x-sign*lateral)<.033)]
    return np.median(row[:,1]) if len(row) else 0

def smooth(a,b,u):
    t=np.clip((u-a)/(b-a),0,1)
    return t*t*(3-2*t)

bone("Root",(0,0,0),(0,0,.09),deform=False)
bone("Hips",(0,0,.48),(0,0,.59),"Root")
bone("Spine",(0,0,.59),(0,0,.70),"Hips")
bone("Chest",(0,0,.70),(0,0,.806),"Spine")
bone("Neck",(0,0,.806),(0,-.005,.86),"Chest")
bone("Head",(0,-.005,.86),(0,-.005,.965),"Neck")
for sign,side in ((1,".L"),(-1,".R")):
    shoulder=(sign*.098,0,.79)
    elbow=place_arm(sign,.665,.015)
    wrist=place_arm(sign,.535,.010)
    palm=np.mean([digits[l+side][1][0] for l in ("Index","Middle","Ring","Little")],axis=0)
    hip=(sign*.067,.002,.505)
    knee=(sign*.093,limb_y(sign,.258,.093)-.009,.258)
    ankle=(sign*.107,limb_y(sign,.075,.107),.074)
    toe=(ankle[0],ankle[1]-.075,.02)
    bone("Clavicle"+side,(0,0,.78),shoulder,"Chest")
    bone("UpperArm"+side,shoulder,elbow,"Clavicle"+side)
    bone("Forearm"+side,elbow,wrist,"UpperArm"+side)
    bone("Hand"+side,wrist,palm,"Forearm"+side)
    bone("Grip"+side,palm,(palm[0],palm[1]-.035,palm[2]),"Hand"+side,False)
    for label in ("Thumb","Index","Middle","Ring","Little"):
        nodes=digits[label+side][1]
        parent="Hand"+side
        for segment in range(3):
            parent=bone(label+str(segment+1)+side,nodes[segment],nodes[segment+1],parent)
    bone("Thigh"+side,hip,knee,"Hips")
    bone("Shin"+side,knee,ankle,"Thigh"+side)
    bone("Foot"+side,ankle,toe,"Shin"+side)
    if role=="hermit":
        bone("Sleeve"+side,elbow,(sign*.169,elbow[1]+.028,.327),"Forearm"+side)
panels=[(".L",1,0),("Back",0,1),(".R",-1,0),("Front",0,-1)]
bottom={"hermit":.025,"hero":.205,"rider":.22}[role]
for label,s,f in panels:
    top=(s*.09,f*.07,.55)
    hinge=(s*.115,f*.08,(.55+bottom)*.5)
    end=(s*.142,f*.10,bottom)
    base=bone("Hem"+label,top,hinge,"Hips")
    bone("HemTip"+label,hinge,end,base)
base=(.012,.02,.84) if role!="rider" else (0,.014,.968)
peak=(.048,.11,.825) if role!="rider" else (.032,.067,.962)
end=(.095,.19,.796) if role!="rider" else (.075,.13,.888)
bone("Ribbon",base,peak,"Head" if role!="hero" else "Chest")
bone("RibbonTip",peak,end,"Ribbon")
bpy.ops.object.mode_set(mode="OBJECT")
names=[b.name for b in arm.bones if b.use_deform]
w=np.zeros((len(p),len(names)),dtype=np.float64)
def put(name,mass):
    w[:,names.index(name)]+=mass

sidew=smooth(-.097,.097,x); a=np.abs(x)
cut=np.interp(z,[0,.415,.49,.58,.68,.76,.80,.84,1],[.185,.171,.14,.12,.102,.084,.074,.092,.12])
arms=smooth(cut-.012,cut+.025,a)*smooth(.40,.445,z)*(1-smooth(.80,.853,z))
limit=.73 if role=="hermit" else .62
arm_island=np.zeros(len(p))
for ids in branches_below(limit,60):
    end=z[ids].min()
    is_arm=(.265<end<.37) if role=="hermit" else (.39<end<.47)
    if is_arm and abs(np.median(x[ids]))>.115:arm_island[ids]=1
transition=1-smooth(limit-.025,limit,z)
arms=arms*(1-transition)+arm_island*transition
head=smooth(.816,.865,z)*(1-arms)
remaining=(1-head)*(1-arms)
leg=1-smooth(.461,.564,z)
ribbon=smooth(.047,.115,y)*smooth(.72,.79,z)*(1-smooth(.905,.977,z))
if role=="rider":
    ribbon=smooth(.012,.072,y)*smooth(.905,.951,z)
ribbon=np.clip(ribbon,0,1)
wrist=1-smooth(.512,.562,z)
elbow=1-smooth(.632,.701,z)
collar=smooth(.766,.816,z)*(1-smooth(.07,.13,a))
for sign,side,blend in ((1,".L",sidew),(-1,".R",1-sidew)):
    active=arms*blend
    if role=="hermit":
        hand_end=np.mean([digits[k+side][1][0] for k in ("Index","Middle","Ring","Little")],axis=0)
        hand_start=np.array(bones["Hand"+side][0])
        t=smooth(hand_end[2],hand_start[2],z)
        hand_x=hand_end[0]+t*(hand_start[0]-hand_end[0])
        hand_y=hand_end[1]+t*(hand_start[1]-hand_end[1])
        distance=np.hypot((x-hand_x)/.039,(y-hand_y)/.044)
        near_palm=(1-smooth(.77,1.28,distance))*smooth(.410,.448,z)
        for k in ("Thumb","Index","Middle","Ring","Little"):near_palm[digits[k+side][0]]=1
        sleeve=(1-near_palm)*(1-smooth(.555,.695,z))
        put("Sleeve"+side,active*sleeve)
        active=active*(1-sleeve)
    put("Hand"+side,active*wrist)
    put("Forearm"+side,active*(1-wrist)*elbow)
    put("UpperArm"+side,active*(1-wrist)*(1-elbow)*(1-collar))
    put("Clavicle"+side,active*(1-wrist)*(1-elbow)*collar)
chest=smooth(.647,.758,z); waist_mix=smooth(.535,.652,z)
torso=remaining*(1-leg)
neck=smooth(.793,.848,z)
put("Hips",torso*(1-waist_mix))
put("Spine",torso*waist_mix*(1-chest))
put("Chest",torso*waist_mix*chest*(1-neck))
put("Neck",torso*waist_mix*chest*neck)
put("Head",head)
legs=remaining*leg
tip={"hero":.21,"hermit":.01,"rider":.21}[role]
cloth=smooth(tip-.05,tip+.06,z)*(np.full(len(p),.97) if role=="hermit" else 1-.40*smooth(.055,.12,a))
angular=np.mod(np.arctan2(y/.085,x/.11)/(np.pi*.5),4)
distal=1-smooth((tip+.55)/2-.069,(tip+.55)/2+.077,z)
for idx,(label,s,f) in enumerate(panels):
    distance=np.abs((angular-idx+2)%4-2)
    mass=legs*cloth*(1-smooth(0,1,distance))
    put("Hem"+label,mass*(1-distal));put("HemTip"+label,mass*distal)
for side,blend in ((".L",sidew),(".R",1-sidew)):
    remaining_leg=legs*(1-cloth)*blend
    foot=1-smooth(.056,.095,z); calf=1-smooth(.219,.303,z)
    put("Thigh"+side,remaining_leg*(1-foot)*(1-calf))
    put("Shin"+side,remaining_leg*(1-foot)*calf)
    put("Foot"+side,remaining_leg*foot)
w*=1-ribbon[:,None]
distal=smooth(.08,.15,y)
put("Ribbon",ribbon*(1-distal));put("RibbonTip",ribbon*distal)
# Smooth weights across the actual mesh. UV seams share positions and weights.
_,unique,inv=np.unique(np.rint(p*1e5).astype(np.int32),axis=0,return_index=True,return_inverse=True)
edges=np.empty(len(mesh.edges)*2,np.int32);mesh.edges.foreach_get("vertices",edges)
edges=inv[edges.reshape(-1,2)]
a0=np.r_[edges[:,0],edges[:,1]];b0=np.r_[edges[:,1],edges[:,0]]
d=np.maximum(1,np.bincount(a0,minlength=len(unique)))
vals=w[unique]
for iteration in range(20):
    pooled=np.zeros_like(vals);np.add.at(pooled,a0,vals[b0])
    vals=.48*vals+.52*pooled/d[:,None]
w=vals[inv]
# Below the webbing the five fingers are separate pieces of the surface. Keep
# their weights separate even where the fingertips nearly touch in the pose.
for side in (".L",".R"):
    labels=("Thumb","Index","Middle","Ring","Little")
    scores=np.zeros((len(p),5))
    fractions=np.zeros_like(scores)
    coverage=np.zeros_like(scores)
    distances=np.full_like(scores,np.inf)
    side_sign=1 if side==".L" else -1
    domain=(side_sign*x>.122)&(z>.395)&(z<.516)
    neighbours={int(i):[] for i in np.flatnonzero(domain)}
    for ia,ib in edge_verts[domain[edge_verts].all(axis=1)]:
        cost=np.linalg.norm(p[ia]-p[ib])
        neighbours[ia].append((ib,cost));neighbours[ib].append((ia,cost))
    for i,label in enumerate(labels):
        ids,nodes=digits[label+side]
        center=[np.interp(z,nodes[::-1,2],nodes[::-1,k]) for k in (0,1)]
        scores[:,i]=np.exp(-((x-center[0])**2+(y-center[1])**2)/(.0085**2))
        fractions[:,i]=np.clip((nodes[0,2]-z)/(nodes[0,2]-nodes[-1,2]),0,1)
        coverage[:,i]=1-smooth(nodes[0,2]-.003,nodes[0,2]+.013,z)
        queue=[(0.,int(v)) for v in ids if domain[v]]
        distances[ids,i]=0.
        heapq.heapify(queue)
        while queue:
            cost,vert=heapq.heappop(queue)
            if cost>distances[vert,i]: continue
            for dest,length in neighbours[vert]:
                candidate=cost+length
                if candidate<distances[dest,i]:
                    distances[dest,i]=candidate
                    heapq.heappush(queue,(candidate,dest))
    near=distances.min(axis=1)
    traced=np.isfinite(near)
    scores[traced]=np.exp(-(distances[traced]-near[traced,None])/.0035)
    scores/=np.maximum(1e-12,scores.sum(axis=1,keepdims=True))
    for i,label in enumerate(labels):
        ids,_=digits[label+side]
        scores[ids]=0
        scores[ids,i]=1
    shares=scores*coverage*w[:,names.index("Hand"+side),None]
    w[:,names.index("Hand"+side)]-=shares.sum(axis=1)
    for i,label in enumerate(labels):
        mid=smooth(.30,.53,fractions[:,i])
        distal=smooth(.61,.80,fractions[:,i])
        for segment,factor in enumerate((1-mid,mid*(1-distal),mid*distal),1):
            put(label+str(segment)+side,shares[:,i]*factor)
rank=np.argsort(w,axis=1);top4=rank[:,-4:]
mass=np.take_along_axis(w,top4,axis=1)
floor=np.take_along_axis(w,rank[:,-5:-4],axis=1)
mass=np.maximum(mass-floor,0)
mass/=mass.sum(axis=1)[:,None]
mass[mass<.003]=0;mass/=mass.sum(axis=1)[:,None]
if not np.isfinite(mass).all():raise ValueError("nonfinite skin weights")
groups=[ob.vertex_groups.new(name=n) for n in names]
for vi,(indices,values) in enumerate(zip(top4,mass)):
    for idx,v in zip(indices,values):
        if v:groups[int(idx)].add([vi],float(v),"REPLACE")
ob.parent=rig
modifier=ob.modifiers.new("Costume deformation","ARMATURE");modifier.object=rig
modifier.use_deform_preserve_volume=False
rig.show_in_front=True;arm.display_type="STICK"
scene=bpy.context.scene;scene.render.fps=24;scene.frame_start=1;scene.frame_end=49
for frame,phase in [(1,0),(9,-.32),(19,1),(30,.30),(38,-.65),(49,0)]:
    data={}
    def turn(name,axis,deg):data[name]=(axis,deg*phase)
    turn("Chest","X",{"hero":8,"hermit":3,"rider":5}[role]);turn("Neck","X",-2)
    for sign,side in ((1,".L"),(-1,".R")):
        if role=="hero":knee=18 if sign<0 else 7; thigh=sign*20;upper=-sign*14;forearm=-19
        elif role=="hermit":knee=12;thigh=-10;upper=-7 if sign<0 else 4;forearm=-24 if sign<0 else -6
        else:knee=25;thigh=-25;upper=-13;forearm=-22
        turn("Thigh"+side,"X",thigh);turn("Shin"+side,"X",knee);turn("Foot"+side,"X",-knee*.35)
        turn("UpperArm"+side,"X",upper);turn("Forearm"+side,"X",forearm)
        for digit in ("Thumb","Index","Middle","Ring","Little"):
            for seg,angle in enumerate((32,44,25),1):
                axis="X" if digit=="Thumb" else "Y"
                curl=-angle*.49 if digit=="Thumb" else sign*angle
                data[digit+str(seg)+side]=(axis,curl*max(0.,phase))
        turn("Hem"+side,"X",thigh*(.35 if role=="hermit" else .56))
        turn("HemTip"+side,"X",knee*.22)
        if role=="hermit":turn("Sleeve"+side,"X",8*sign)
    for label in ("Front","Back"):
        turn("Hem"+label,"X",{"hero":1.5,"hermit":-3,"rider":-12}[role])
        turn("HemTip"+label,"X",{"hero":2,"hermit":4,"rider":5}[role])
    turn("Ribbon","Z",5);turn("RibbonTip","Z",6)
    for name,(axis,angle) in data.items():
        pb=rig.pose.bones[name]
        world_axis=Vector({"X":(1,0,0),"Y":(0,1,0),"Z":(0,0,1)}[axis])
        local=pb.bone.matrix_local.to_3x3().inverted() @ world_axis
        pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion(local.normalized(),radians(angle))
        pb.keyframe_insert(data_path="rotation_quaternion",frame=frame,group=name)
rig.animation_data.action.name=role+"_fitcheck"
scene.frame_set(1)
bpy.ops.object.select_all(action="DESELECT");rig.select_set(True);ob.select_set(True)
bpy.context.view_layer.objects.active=rig
for a in bpy.context.screen.areas:
    if a.type=="VIEW_3D":
        a.spaces.active.overlay.show_overlays=False
        a.spaces.active.shading.color_type="TEXTURE"
        a.spaces.active.region_3d.view_distance=3.35
        a.spaces.active.region_3d.view_location=(0,0,.95)
        a.spaces.active.region_3d.view_rotation=Vector((.18,1,-.04)).to_track_quat("-Z","Y")
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/role/"character.blend"))
bpy.ops.export_scene.gltf(filepath=str(root/role/"hunyuan-rig.glb"),use_selection=True,export_format="GLB",export_animations=True,export_def_bones=False)
edges0=np.empty(len(mesh.edges)*2,np.int32);mesh.edges.foreach_get("vertices",edges0);ia,ib=edges0.reshape(-1,2).T
l0=np.linalg.norm((p[ia]-p[ib])*h,axis=1);valid=l0>.001
report={"bones":len(arm.bones),"deform_bones":len(names),"separate_fingers":len(digits),"finger_bones":3*len(digits),"skin_vertices":len(p),"max_influences":int((mass>0).sum(axis=1).max()),"max_weight_error":float(np.abs(mass.sum(axis=1)-1).max()),"frames":{}}
for frame in (1,9,14,19,24,30,38,44,49):
    scene.frame_set(frame);dep=bpy.context.evaluated_depsgraph_get();deformed=ob.evaluated_get(dep).data
    buf=np.empty(len(p)*3,np.float32);deformed.vertices.foreach_get("co",buf);v=buf.reshape(-1,3)
    if not np.isfinite(v).all():raise ValueError("nonfinite deformed mesh")
    ratio=np.linalg.norm(v[ia]-v[ib],axis=1)[valid]/l0[valid]
    report["frames"][str(frame)]={"edge_stretch_p99":round(float(np.quantile(ratio,.99)),3),"edge_stretch_p999":round(float(np.quantile(ratio,.999)),3),"edge_stretch_max":round(float(ratio.max()),3)}
(root/role/"rig-check.json").write_text(json.dumps(report,indent=2),encoding="utf8")
print("RIG",role,report,flush=True)
