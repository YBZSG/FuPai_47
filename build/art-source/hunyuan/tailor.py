"""Blender authoring pass. Separate the ink costumes, fit the CC0 anatomy, and pin the drape."""
import json
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
from garment_dyes import bake_dyes, to_linear
import costume_patterns

ANATOMY = ROOT.parent / "campaign/anatomy"
role = sys.argv[sys.argv.index("--")+1]
rig = bpy.data.objects[role+"_rig"]
source = bpy.data.objects[role+"_costume"]
bpy.context.scene.frame_set(1)
mesh = source.data
n = len(mesh.polygons)
verts = np.array([v.co[:] for v in mesh.vertices])
h = verts[:, 2].max()
tri = np.array([f.vertices[:] for f in mesh.polygons])
xyz = verts[tri].mean(axis=1)/h
x,y,z = xyz.T
side = np.where(x>0, "L", "R")
uv = np.array([loop.uv[:] for loop in mesh.uv_layers.active.data])
corner = np.array([f.loop_indices[:] for f in mesh.polygons])
paint = source.active_material
im = next(node.image for node in paint.node_tree.nodes if node.type=="TEX_IMAGE")
pixels = np.empty(len(im.pixels),np.float32)
im.pixels.foreach_get(pixels)
w,hpx = im.size
texel = (uv[corner].mean(axis=1)*[w,hpx]).astype(int).clip([0,0],[w-1,hpx-1])
rgb = pixels.reshape(hpx,w,4)[texel[:,1],texel[:,0],:3]
red = (rgb[:,0]>1.34*rgb[:,1]) & (rgb[:,0]-rgb[:,1]>.085) & (rgb[:,0]>1.3*rgb[:,2])
linear=to_linear(rgb)
arm = np.zeros(len(verts))
hands = np.zeros(len(verts))
for v in mesh.vertices:
    for g in v.groups:
        name = source.vertex_groups[g.group].name
        if name.startswith(("Hand","Index","Little","Ring","Middle","Thumb")):
            hands[v.index]+=g.weight
            arm[v.index]+=g.weight
        elif name.startswith(("UpperArm","Forearm","Sleeve")):
            arm[v.index]+=g.weight
arm = arm[tri].mean(axis=1)
hands = hands[tri].mean(axis=1)
parts = np.full(n,"Tunic",dtype="U18")
parts[z<.58] = "RobeSkirt" if role!="rider" else "RidingCoat"
if role!="hermit":
    trouser = (z<.213) | ((z<.365)&(linear.max(axis=1)<(.09 if role=="hero" else .047)))
    parts[trouser]="Trousers"
    parts[z<(.161 if role=="hero" else .190)]="Boot"
else:
    feet=(z<.045)&(y<-.022)&(rgb.max(axis=1)<.085)
    parts[feet]="Boot"
parts[(z>.546)&(z<.603)&(np.abs(x)<.112)]="Sash"
arms=arm>.46
parts[arms]=np.char.add("Sleeve",side)[arms]
if role=="hero":
    parts[(~arms)&(z<.621)]="OldSkirt"
    parts[parts=="Sash"]="Tunic"
    for sign,s in ((1,"L"),(-1,"R")):
        ankle=np.array(rig.data.bones["Foot."+s].head_local)
        knee=np.array(rig.data.bones["Shin."+s].head_local)
        k=np.clip((z*h-ankle[2])/(knee[2]-ankle[2]),0,1)
        center=ankle+k[:,None]*(knee-ankle)
        radius=np.linalg.norm(xyz[:,:2]*h-center[:,:2],axis=1)
        parts[(x*sign>0)&((z<.151)|((z<.161)&(radius<.082)))]="Boot"
    scarf=(z>.737)&(red | (y>.083))&(z<.928)
    parts[z>.838]="OldHead"
    parts[scarf]="OldScarf"
    parts[(z>.905)|((z>.890)&(np.abs(x)>.104))]="Hat"
elif role=="hermit":
    parts[(~arms)&(z<.618)]="OldSkirt"
    parts[parts=="Sash"]="Tunic"
    parts[parts=="RobeSkirt"]="OldSkirt"
    parts[z>.845]="OldHead"
    parts[z>.932]="Hair"
    # The captured ribbon intersects the scan at the scalp and was also classified as sleeve.
    parts[(z>.722)&(z<.936)&(y>.093)]="OldHead"
else:
    parts[(~arms)&(z>.604)&(z<.825)]="Breastplate"
    parts[(z>.716)&(z<.806)&(np.abs(x)>.077)]="Pauldron"
    cape=(z>.465)&(z<.852)&red&((y>.035)|((x>.057)&(z>.601)))
    parts[cape]="Cape"
    parts[z>.841]="Helmet"
    # Cut only the dark face in the visor opening. Keep the brim, bowl and cheek guards.
    opening=(z>.812)&(z<.892)&(np.abs(x)<.045)&(y<-.026)
    parts[opening&(linear.max(axis=1)<.117)]="InkVisor"
    parts[(z>.89)&red]="Plume"
hand_cut=(hands>.40)&(z<.55)&((linear.max(axis=1)<.105)|(hands>.84))
if role!="hermit":
    hand_cut |= arms & (z<.525)
parts[hand_cut]="OldHand"

image_node=next(node for node in paint.node_tree.nodes if node.type=="TEX_IMAGE")
image_node.image=bake_dyes(role,im,corner,uv,parts)
uv[:,1]=(1+31*uv[:,1])/32
mesh.uv_layers.active.data.foreach_set("uv",uv.astype(np.float32).ravel())

ink=bpy.data.materials.new("Ink black")
ink.diffuse_color=(0,0,0,1)
ink.use_nodes=True
principled=next(node for node in ink.node_tree.nodes if node.type=="BSDF_PRINCIPLED")
principled.inputs["Base Color"].default_value=(0,0,0,1)
principled.inputs["Roughness"].default_value=1
principled.inputs["Specular IOR Level"].default_value=0

# Keep the same smooth normal on both copies of a newly opened sewing edge.
mesh.normals_split_custom_set_from_vertices([v.normal[:] for v in mesh.vertices])
labels=sorted(set(parts))
mesh.materials.clear()
for label in labels:
    m=(ink if label in ("Hair","InkVisor","OldHand","OldHead") else paint).copy()
    m.name=role+"_"+label
    mesh.materials.append(m)
mesh.polygons.foreach_set("material_index",np.searchsorted(labels,parts).astype(np.int32))
if role in ("hero","hermit"):
    # Compress the lower rib cage into the wrapped waist and blend out before the armpit.
    fitted=verts.copy()
    center=np.array([0.,.019])
    scale=np.array({"hero":(.144,.110),"hermit":(.140,.106)}[role])
    torso_ids=np.unique(tri[parts=="Tunic"].ravel())
    rib=fitted[torso_ids,:2]-center
    radius=np.linalg.norm(rib/scale,axis=1)
    weight=1-costume_patterns.ease(.658,.758,fitted[torso_ids,2]/h)
    fitted[torso_ids,:2]=center+rib*(1-weight+weight/np.maximum(radius,1.))[:,None]
    mesh.vertices.foreach_set("co",fitted.astype(np.float32).ravel())
    mesh.update()
    xyz=fitted[tri].mean(axis=1)/h
bpy.ops.object.select_all(action="DESELECT")
source.select_set(True)
bpy.context.view_layer.objects.active=source
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="MATERIAL")
bpy.ops.object.mode_set(mode="OBJECT")
pieces={}
for obj in list(rig.children):
    if obj.type!="MESH": continue
    used=obj.data.materials[obj.data.polygons[0].material_index]
    label=used.name.removeprefix(role+"_")
    if label in ("OldHand","OldHead","OldSkirt","OldScarf"):
        bpy.data.objects.remove(obj,do_unlink=True)
        continue
    obj.name=role+"_"+label
    obj.data.materials.clear()
    obj.data.materials.append(used)
    pieces[label]=obj

if role=="hermit":
    # The widest point of the hanging sleeve had placed the wrist behind the actual palm.
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for sign,s in ((1,"L"),(-1,"R")):
        wrist=Vector((sign*.366,-.022,1.006))
        rig.data.edit_bones["Forearm."+s].tail=wrist
        rig.data.edit_bones["Hand."+s].head=wrist
    bpy.ops.object.mode_set(mode="OBJECT")
    costume_patterns.scholar(rig,pieces,paint)
elif role=="hero":
    costume_patterns.traveler(rig,pieces,paint,h)
if role in ("hero","hermit"):
    costume_patterns.finish_waist(rig,pieces,paint,h,xyz[parts=="Tunic"]*h,role=="hermit")

def attach(label,p,faces,weights):
    data=bpy.data.meshes.new(label)
    data.from_pydata(p.tolist(),[],faces)
    data.update()
    obj=bpy.data.objects.new(role+"_"+label,data)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent=rig
    mat=ink.copy();mat.name=role+"_"+label
    data.materials.append(mat)
    data.polygons.foreach_set("use_smooth",np.ones(len(data.polygons),bool))
    # A neutral UV keeps the same vertex layout when cloth and skin share an atlas in Godot.
    data.uv_layers.new(name="UVMap")
    for name,values in weights.items():
        vg=obj.vertex_groups.new(name=name)
        for i in np.flatnonzero(values>.00001): vg.add([int(i)],float(values[i]),"REPLACE")
    m=obj.modifiers.new("Deform","ARMATURE");m.object=rig
    pieces[label]=obj

base=json.loads((ANATOMY/"parts.json").read_text(encoding="utf8"))["head"]
p=np.array(base["vertices"])
height={"hero":.156,"hermit":.148,"rider":.129}[role]*h
p[:,0]*= .76 if role=="hermit" else .79
p[:,1]=-(p[:,1]-.063)*.78
p[:,2]=(p[:,2]-p[:,2].min())*height/np.ptp(p[:,2])+.809*h
if role=="rider":
    p[:,0]*=.89
    p[:,1]=p[:,1]*.82-.071
    p[:,2]-=.023
attach("InkHead",p,base["faces"],{"Head":np.ones(len(p))})

# Retarget each knuckle of the continuous MakeHuman hand to the existing five-finger rig.
base_v=[]; body_faces=[]; group=""
for line in (ANATOMY/"base.obj").read_text(encoding="utf8").splitlines():
    if line.startswith("v "): base_v.append([float(k) for k in line.split()[1:4]])
    elif line.startswith("g "): group=line[2:]
    elif group=="body" and line.startswith("f "): body_faces.append([int(v.split("/")[0])-1 for v in line.split()[1:]])
base_v=np.array(base_v)
native=json.loads((ANATOMY/"default.mhskel").read_text(encoding="utf8"))
joint={k:base_v[idx].mean(axis=0) for k,idx in native["joints"].items()}
skin=json.loads((ANATOMY/"default_weights.mhw").read_text(encoding="utf8"))["weights"]
def axis_frame(d,b):
    d=d/np.linalg.norm(d)
    b=b-d*(b@d);b=b/np.linalg.norm(b)
    return np.array([d,b,np.cross(d,b)]).T

for s in ("L","R"):
    suffix="."+s
    def src(name,end): return joint[native["bones"][name+suffix][end]]
    def dest(name,end):
        b=rig.data.bones[name+suffix]
        return np.array(b.head_local if end=="head" else b.tail_local)
    origin=src("wrist","head"); wrist=dest("Hand","head")
    old_mcp=np.array([src(f"finger{i}-1","head") for i in range(2,6)])
    digits=["Thumb","Index","Middle","Ring","Little"]
    mcp=np.array([dest(d+"1","head") for d in digits[1:]])
    old_axis=old_mcp.mean(axis=0)-origin;axis=mcp.mean(axis=0)-wrist
    old_frame=axis_frame(old_axis,old_mcp[0]-old_mcp[-1]);new_frame=axis_frame(axis,mcp[0]-mcp[-1])
    length=(.102 if role=="rider" else .098)/np.linalg.norm(old_axis)
    width=(.072 if role=="rider" else .070)/np.linalg.norm(old_mcp[0]-old_mcp[-1])
    hand_scale=np.array([length,width,min(length,width)*1.08])
    def fit_joint(point):
        return wrist+(((point-origin)@old_frame)*hand_scale)@new_frame.T
    # The scan's finger cuts give a useful palm orientation. Use a connected
    # anatomical chain for the joint lengths, thumb root and knuckle arc.
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    edits=rig.data.edit_bones
    edits["Hand"+suffix].tail=fit_joint(old_mcp.mean(axis=0))
    grip=edits["Grip"+suffix]
    grip_direction=grip.tail-grip.head
    grip.head=edits["Hand"+suffix].tail
    grip.tail=grip.head+grip_direction
    for j,digit in enumerate(digits,1):
        for link in (1,2,3):
            b=edits[digit+str(link)+suffix]
            b.head=fit_joint(src(f"finger{j}-{link}","head"))
            b.tail=fit_joint(src(f"finger{j}-{link}","tail"))
    bpy.ops.object.mode_set(mode="OBJECT")
    palm_local=(base_v-origin)@old_frame
    # Add volume across the palm and through the thenar pad without moving the grip pivot.
    palm=wrist+(palm_local*[length,width*1.06,min(width,length)*1.18])@new_frame.T
    out=np.zeros_like(base_v); total=np.zeros(len(out)); groups={}
    for key,pairs in skin.items():
        if not key.endswith(suffix) or not key.startswith(("wrist","meta","finger","lowerarm")):continue
        ids,amount=np.array(pairs).T;ids=ids.astype(int)
        point=palm[ids]
        target="Hand"+suffix
        if key.startswith("finger"):
            j,link=map(int,key[6:-2].split("-"))
            bone=digits[j-1]+str(link)
            target=bone+suffix
            a,b=src(key[:-2],"head"),src(key[:-2],"tail")
            a1,b1=dest(bone,"head"),dest(bone,"tail")
            f0=axis_frame(b-a,old_frame[:,1]);f1=axis_frame(b1-a1,new_frame[:,1])
            radius=width*(1.18 if j==1 else 1.10)
            point=a1+(((base_v[ids]-a)@f0)*[np.linalg.norm(b1-a1)/np.linalg.norm(b-a),radius,radius])@f1.T
        out[ids]+=point*amount[:,None];total[ids]+=amount
        groups.setdefault(target,np.zeros(len(out)))[ids]+=amount
    take=(total>.45)&(palm_local[:,0]>-.37)&(np.linalg.norm(palm_local[:,1:],axis=1)<1.40)
    faces=[f for f in body_faces if all(take[i] for i in f)]
    ids=np.unique(np.concatenate(faces)); remap={i:j for j,i in enumerate(ids)}
    v=out[ids]/total[ids,None]
    mass=np.array([values[ids] for values in groups.values()]).T
    rank=np.argsort(mass,axis=1)[:,:-4];np.put_along_axis(mass,rank,0.,axis=1)
    mass/=mass.sum(axis=1)[:,None]
    attach("InkHand"+s,v,[[remap[i] for i in f] for f in faces],dict(zip(groups,mass.T)))

# A single light collision object follows the same bones as the visible suit.
coll=bpy.data.collections.new(role+"_collision")
bpy.context.scene.collection.children.link(coll)
shape_v=[];shape_f=[];groups={}
for name,rad in [("Spine",.108),("Chest",.119)]+[(key+"."+s,r) for s in ("L","R") for key,r in (("Thigh",.076),("Shin",.049),("UpperArm",.043),("Forearm",.032))]:
    b=rig.data.bones[name];a=np.array(b.head_local);v=np.array(b.tail_local)-a
    axes=axis_frame(v,np.array([1.,0.,0.]))
    start=len(shape_v)
    for t,r in [(-.07,.30),(.04,.88),(.30,1.),(.76,.85),(1.04,.35)]:
        for j in range(10):
            phi=j*2*np.pi/10
            shape_v.append(a+t*v+rad*r*(np.cos(phi)*axes[:,1]+np.sin(phi)*axes[:,2]))
    for k in range(4):
        for j in range(10):
            a0=start+k*10+j;b0=start+k*10+(j+1)%10
            shape_f.append([a0,b0,b0+10,a0+10])
    shape_f.extend([[start+j for j in reversed(range(10))],[start+40+j for j in range(10)]])
    groups[name]=list(range(start,len(shape_v)))
proxy_data=bpy.data.meshes.new(role+"_collision");proxy_data.from_pydata(shape_v,[],shape_f);proxy_data.update()
proxy=bpy.data.objects.new(role+"_collision",proxy_data);coll.objects.link(proxy);proxy.parent=rig
for key,ids in groups.items(): proxy.vertex_groups.new(name=key).add(ids,1.,"REPLACE")
mod=proxy.modifiers.new("Follow joints","ARMATURE");mod.object=rig
proxy.modifiers.new("Cloth contact","COLLISION");proxy.collision.thickness_outer=.003
proxy.hide_render=True;proxy.display_type="WIRE"
loose={"hero":["Scarf","RobeSkirt"],"hermit":["RobeSkirt","RobeLining","SleeveL","SleeveR","HairTie"],"rider":["Cape","RidingCoat"]}[role]
for label in loose:
    obj=pieces[label];bm=bmesh.new();bm.from_mesh(obj.data);bm.verts.ensure_lookup_table()
    pin=obj.vertex_groups.new(name="Stitch")
    border={v.index for e in bm.edges if e.is_boundary for v in e.verts}
    for v in bm.verts:
        x0,y0,z0=np.array(v.co)/h
        if label in ("Scarf","HairTie"): freedom=np.clip((y0-.042)/.15,0,1)
        elif label.startswith("Sleeve"):
            wrist=rig.data.bones["Hand."+label[-1]].head_local
            behind_wrist=np.clip((wrist.z+.06-v.co.z)/.25,0,1)
            freedom=np.clip((.720-z0)/.32,0,1)*(.20+.80*behind_wrist)
        elif label=="Cape": freedom=np.clip((.78-z0)/.31,0,1)
        else: freedom=np.clip((.55-z0)/(.46 if role=="hermit" else .30),0,1)
        # Cut hems and the loose ends are free, only sewn junctions stay fully pinned.
        sewn=v.index in border and label not in ("RobeSkirt","RobeLining","HairTie","SleeveL","SleeveR")
        pin.add([v.index],1. if sewn else float(1.-.93*freedom),"REPLACE")
    # Retain the broad shoulder fold and soften small scanned puckers.
    if label=="Cape":
        interior=[v for v in bm.verts if v.index not in border]
        for _ in range(5): bmesh.ops.smooth_vert(bm,verts=interior,factor=.48,use_axis_x=True,use_axis_y=True,use_axis_z=True)
        for v in interior: obj.data.vertices[v.index].co=v.co
    bm.free()
    m=obj.modifiers.new("Pinned silk" if label=="Scarf" else "Pinned linen","CLOTH")
    settings=m.settings;settings.quality=5;settings.mass=.13 if label=="Scarf" else .24
    settings.vertex_group_mass=pin.name;settings.pin_stiffness=.85;settings.use_dynamic_mesh=True
    settings.tension_stiffness=38;settings.compression_stiffness=32;settings.shear_stiffness=20
    settings.bending_stiffness=.7;settings.air_damping=4
    m.collision_settings.collection=coll;m.collision_settings.distance_min=.003
    m.point_cache.frame_end=720
for label,obj in pieces.items(): obj["costume_part"]=label
# Use the same anatomical bend axes for the editable fitting action and the game grip.
for frame,grasp in ((1,.11),(9,.18),(19,.83),(30,.35),(38,.14),(49,.11)):
    bpy.context.scene.frame_set(frame)
    for s in ("L","R"):
        costume_patterns.pose_fingers(rig,s,grasp)
        for digit in ("Thumb","Index","Middle","Ring","Little"):
            for j in (1,2,3):
                pb=rig.pose.bones[f"{digit}{j}.{s}"]
                pb.keyframe_insert(data_path="rotation_quaternion",frame=frame,group=pb.name)
bpy.context.scene.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/role/"character.blend"))
print("TAILORED",role,[(label,len(obj.data.polygons)) for label,obj in pieces.items()],flush=True)
