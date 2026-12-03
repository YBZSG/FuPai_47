"""Author the segmented game mesh and the editable Blender cloth rig in separate passes."""
import json
import gzip
import math
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Matrix, Vector, Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
from reduce_figures import PARTS

mode,role,work,out,art=sys.argv[sys.argv.index("--")+1:]
work,out,art=Path(work),Path(out),Path(art)
title=role.title()
doc=json.loads((work/(role+"-rig.json")).read_text())
pattern=json.loads((work/(role+"-cloth.json")).read_text())
bones=doc["bones"];keys=list(bones)
controls={row[0] for row in pattern["controls"]}
def bl(p):return Vector((p[0],-p[2],p[1]))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.fps=60;scene.frame_end=121
bpy.context.preferences.filepaths.save_version=0
def coll(name):
    c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
wardrobe=coll("Costume");rigs=coll("Rig")
def rig(name,master):
    data=bpy.data.armatures.new(name);ob=bpy.data.objects.new(name,data);rigs.objects.link(ob)
    bpy.context.view_layer.objects.active=ob;ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for k,t in bones.items():
        if master and k in controls:continue
        b=data.edit_bones.new(k);b.head=bl(t["head"]);b.tail=bl(t["tail"])
        if t["parent"]:b.parent=data.edit_bones[t["parent"]]
        if abs((b.tail-b.head).normalized().y)<.94:b.align_roll(Vector((0,1,0)))
    bpy.ops.object.mode_set(mode="OBJECT");ob.select_set(False)
    data.display_type="STICK"
    for b in data.bones:
        category="Cloth" if b.name in controls else "Fingers" if any(b.name.startswith(n) for n in ("Index","Thumb","Ring","Little","Middle")) else "Body"
        group=data.collections.get(category) or data.collections.new(category)
        group.assign(b)
    return ob
game=rig("Rig",False)
src=np.load(work/(role+"-low.npz"));skin=np.load(work/(role+"-skin.npz"))
ii,ww=skin["indices"],skin["weights"];f=src["faces"];v=src["xyz"];parts=src["parts"]
coords=np.column_stack((-(v[:,0]-doc["center"]),v[:,2],v[:,1]))*doc["scale"]
n=np.zeros_like(coords,dtype=float);fn=np.cross(coords[f[:,1]]-coords[f[:,0]],coords[f[:,2]]-coords[f[:,0]])
for k in range(3):np.add.at(n,f[:,k],fn)
n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12)
uv=src["uv"].copy();uv[:,:,1]=1-uv[:,:,1]
material=bpy.data.materials.new(title+" dye");material.use_nodes=True
tree=material.node_tree;shader=next(node for node in tree.nodes if node.type=="BSDF_PRINCIPLED")
image=bpy.data.images.load(str(work/(role+"-baked.jpg")));image.name=title+"Dye";image.pack()
texture=tree.nodes.new("ShaderNodeTexImage");texture.image=image
tree.nodes.active=texture;tree.links.new(texture.outputs["Color"],shader.inputs["Base Color"])
shader.inputs["Roughness"].default_value=.95
relief=bpy.data.images.load(str(work/(role+"-normal.png")));relief.name=title+"Normal"
relief.colorspace_settings.name="Non-Color";relief.pack()
if mode!="game":
    import os
    for picture,filename in ((image,role+"-baked.jpg"),(relief,role+"-normal.png")):
        picture.filepath="//"+Path(os.path.relpath(out/(title+"_"+filename),art)).as_posix()
normal_tex=tree.nodes.new("ShaderNodeTexImage");normal_tex.image=relief
normal_map=tree.nodes.new("ShaderNodeNormalMap")
tree.links.new(normal_tex.outputs["Color"],normal_map.inputs["Color"])
tree.links.new(normal_map.outputs["Normal"],shader.inputs["Normal"])
def mesh_obj(name,verts,faces,collection):
    m=bpy.data.meshes.new(name);m.from_pydata(verts,[],faces);m.update()
    ob=bpy.data.objects.new(name,m);collection.objects.link(ob);return ob
def bind(ob,arm):
    ob.parent=arm;mod=ob.modifiers.new("Skin","ARMATURE");mod.object=arm
    return mod
def vg(ob,name):
    return ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
pieces=[]
for k,name in enumerate(PARTS[role]):
    if mode=="game":
        select=parts==k
        ids,idx=np.unique(f[select],return_inverse=True)
        polygons=idx.reshape(-1,3).tolist();loops_uv=uv[select].ravel()
    else:
        select=src["cell_parts"]==k;cells=src["cells"][select]
        ids,idx=np.unique(cells[cells>=0],return_inverse=True)
        corners=cells.copy();corners[cells>=0]=idx
        polygons=[row[row>=0].tolist() for row in corners]
        chart=src["cell_uv"][select].copy();chart[:,:,1]=1-chart[:,:,1]
        loops_uv=chart[cells>=0].ravel()
    ob=mesh_obj(name,coords[ids].tolist(),polygons,wardrobe);m=ob.data
    # The UV chart is split at garment cuts, but its smooth normal and skin weights are shared.
    layer=m.uv_layers.new(name="DyeAtlas");layer.data.foreach_set("uv",loops_uv)
    m.polygons.foreach_set("use_smooth",np.ones(len(m.polygons),dtype=bool))
    m.normals_split_custom_set_from_vertices(n[ids].tolist())
    m.materials.append(material)
    for b in np.unique(ii[ids][ww[ids]>0]):
        group=vg(ob,keys[b]);rows,cols=np.where((ii[ids]==b)&(ww[ids]>0))
        for vertex,col_index in zip(rows,cols):group.add([int(vertex)],float(ww[ids[vertex],col_index]),"REPLACE")
    bind(ob,game);pieces.append(ob)
bpy.ops.object.select_all(action="DESELECT")
game.select_set(True)
for ob in pieces:ob.select_set(True)
bpy.context.view_layer.objects.active=game
if mode=="game":
    bpy.ops.export_scene.gltf(filepath=str(out/(title+".glb")),export_format="GLB",use_selection=True,
                              export_animations=False,export_skins=True,export_yup=True,export_tangents=True,
                              export_def_bones=False,export_all_influences=False,export_cameras=False,export_lights=False)
    (out/(title+"Cloth.json")).write_text(json.dumps(pattern,separators=(",",":")),encoding="utf-8")
    source_grip=work/(role+"-grip.json")
    game_grip=out/(title+"Grip.json")
    if role=="carrier":
        import subprocess
        subprocess.run(["python", str(Path(__file__).with_name("relax_carrier_hands.py")),
                        str(out/(title+".glb")), str(source_grip), str(game_grip)], check=True)
    else:
        game_grip.write_bytes(source_grip.read_bytes())
    print("GAME",title,len(f),len(pieces),"parts",len(keys),"bones",flush=True)
    sys.exit(0)
# The control rig drives the body and cheap collision cages. The skinned output
# takes its garment positions from the solved cage. Helpers are hidden in the editing view.
master=rig("PoseControls",True)
for name in keys:
    if name not in controls:
        c=game.pose.bones[name].constraints.new("COPY_TRANSFORMS");c.target=master;c.subtarget=name
        c.target_space="POSE";c.owner_space="POSE"
for side in ("L","R"):
    b=master.pose.bones["KneeVolume."+side]
    c=b.constraints.new("COPY_ROTATION");c.target=master;c.subtarget="Shin."+side
    c.owner_space="POSE";c.target_space="POSE";c.influence=.5
sim=coll("Simulation guides");body=coll("Collision capsules")
for bone,a,b,r in pattern["capsules"]:
    a,b=bl(a),bl(b);ax=(b-a).normalized()
    dx=ax.cross(Vector((0,1,0))).normalized();dy=ax.cross(dx).normalized()
    vv=[a-ax*r];faces=[]
    for center,rad in [(a-ax*r*.65,r*.73),(a,r),(b,r),(b+ax*r*.65,r*.73)]:
        for j in range(10):vv.append(center+rad*(dx*math.cos(j*math.tau/10)+dy*math.sin(j*math.tau/10)))
    vv.append(b+ax*r)
    for j in range(10):
        k=(j+1)%10;faces.extend([(0,1+k,1+j),(31+j,31+k,41)])
        for row in range(3):faces.append((1+row*10+j,1+row*10+k,11+row*10+k,11+row*10+j))
    ob=mesh_obj("Contact_"+bone,vv,faces,body);vg(ob,bone).add(list(range(len(vv))),1.,"REPLACE");bind(ob,master)
    ob.modifiers.new("Body contact","COLLISION");ob.collision.thickness_outer=.002;ob.hide_render=True;ob.display_type="WIRE"
for patch in doc["patches"]:
    points=[pattern["points"][i] for i in patch["points"]]
    obs=[]
    for prefix in ("Guide_","Cloth_"):
        ob=mesh_obj(prefix+patch["name"],[bl(x[0]) for x in points],patch["faces"],sim)
        for j,(_,weights,pin,*rest) in enumerate(points):
            for k,w in weights.items():vg(ob,k).add([j],w,"REPLACE")
            vg(ob,"Pin").add([j],pin,"REPLACE")
        for j,name in enumerate(patch["controls"]):vg(ob,"Sample_"+name).add([len(points)-len(patch["controls"])+j],1.,"REPLACE")
        bind(ob,master);ob.hide_render=True;ob.display_type="WIRE";obs.append(ob)
    guide,proxy=obs
    mod=proxy.modifiers.new("Fabric","CLOTH");c=mod.settings;c.quality=6;c.mass=.11;c.air_damping=3.
    c.tension_stiffness=36;c.compression_stiffness=30;c.shear_stiffness=20;c.bending_stiffness=.8
    c.vertex_group_mass="Pin";c.pin_stiffness=.93;c.use_dynamic_mesh=True;c.effector_weights.gravity=.20
    mod.collision_settings.collection=body;mod.collision_settings.distance_min=.002
    mod.point_cache.frame_start=1;mod.point_cache.frame_end=121;mod.point_cache.frame_step=1;mod.point_cache.use_disk_cache=False
    for j,name in enumerate(patch["controls"]):
        pb=game.pose.bones[name];subset="Sample_"+name
        for target,influence in ((guide,1.),(proxy,.74)):
            con=pb.constraints.new("COPY_LOCATION");con.target=target;con.subtarget=subset;con.influence=influence
            con.owner_space="WORLD";con.target_space="WORLD"
        lim=pb.constraints.new("LIMIT_DISTANCE");lim.target=guide;lim.subtarget=subset
        lim.distance=points[-1][3];lim.limit_mode="LIMITDIST_INSIDE";lim.owner_space="WORLD";lim.target_space="WORLD"
# Use the poses captured from the same gameplay driver. Exported bones may have
# different roll in glTF, so transfer the world-space rest-to-pose change.
capture=work/(role+"-take.json")
take=json.loads(capture.read_bytes() if capture.exists() else gzip.decompress((art/(title+"Motion.json.gz")).read_bytes()))
basis=Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)));inverse=basis.inverted()
def matrix(row):return Matrix(np.array(row).reshape(3,4).tolist()+[[0,0,0,1]])
for fi,frame in enumerate(take["frames"]):
    posed={}
    for n,rest,at in zip(take["names"],take["rest"],frame):
        if n not in master.pose.bones:continue
        if n.startswith("KneeVolume"):continue
        pb=master.pose.bones[n];bind_m=pb.bone.matrix_local
        posed[n]=basis@matrix(at)@matrix(rest).inverted()@inverse@bind_m
        parent=pb.parent
        local=bind_m.inverted()@(parent.bone.matrix_local@posed[parent.name].inverted() if parent and parent.name in posed else Matrix.Identity(4))@posed[n]
        loc,rot,scl=local.decompose()
        if fi and pb.rotation_quaternion.dot(rot)<0:rot.negate()
        pb.rotation_mode="QUATERNION";pb.rotation_quaternion=rot;pb.location=loc
        pb.keyframe_insert(data_path="rotation_quaternion",frame=fi+1,group=n)
        if n in ("Root","Hips","Spine","Neck"):pb.keyframe_insert(data_path="location",frame=fi+1,group=n)
master.animation_data.action.name="Volley" if role=="thrower" else "ShoulderCarry"
# Keep the actual prop with the action so a Blender review shows the two
# sides of the grip and its contact through the whole movement.
prop_name="StoneHeld" if role=="thrower" else "Yoke"
before=set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(out/(prop_name+".glb")))
props=set(bpy.data.objects)-before
load_parts=coll("Carried load")
for ob in props:
    for collection in list(ob.users_collection):collection.objects.unlink(ob)
    load_parts.objects.link(ob)
prop,=[ob for ob in props if ob.parent is None]
for fi,sample in enumerate(take["equipment"],1):
    bindings=[(prop,sample["transform"])]
    if role=="carrier":
        bindings.extend((bpy.data.objects[name],sample[name]) for name in ("BasketL","BasketR"))
    for ob,row in bindings:
        location,rotation,scale=(basis@matrix(row)@inverse).decompose()
        if fi>1 and ob.rotation_quaternion.dot(rotation)<0:rotation.negate()
        ob.rotation_mode="QUATERNION"
        ob.location=location;ob.rotation_quaternion=rotation;ob.scale=scale
        for channel in ("location","rotation_quaternion"):
            ob.keyframe_insert(data_path=channel,frame=fi)
    if role=="thrower":
        for ob in props:
            if ob.type=="MESH":
                ob.hide_render=ob.hide_viewport=not sample["visible"]
                ob.keyframe_insert(data_path="hide_render",frame=fi)
                ob.keyframe_insert(data_path="hide_viewport",frame=fi)
scene.frame_set(1)
for group in (sim,body):
    for ob in group.objects:ob.hide_set(True)
master.hide_set(True);game.hide_set(True)
for ob in bpy.context.selected_objects:ob.select_set(False)
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        sp=area.spaces.active;sp.overlay.show_overlays=False;sp.shading.color_type="TEXTURE"
        sp.region_3d.view_rotation=Vector((.33,-1.,-.06)).to_track_quat("-Z","Y");sp.region_3d.view_distance=3.15
        sp.region_3d.view_location=(0.,0.,.85);sp.region_3d.view_perspective="ORTHO"
bpy.ops.ptcache.bake_all(bake=True);scene.frame_set(1)
caches=[m.point_cache for o in sim.objects for m in o.modifiers if m.type=="CLOTH"]
assert caches and all(c.is_baked for c in caches)
bpy.ops.wm.save_as_mainfile(filepath=str(art/(title+".blend")),compress=True)
print("AUTHOR",title,len(caches),"baked garment patches",scene.frame_end,"frames",flush=True)

