from pathlib import Path
import sys, json
import bpy, bmesh
import numpy as np

output=Path(__file__).resolve().parent
work=output/'work'
role='guard'
src=np.load(work/'guard-labeled.npz')
verts, faces, uv, normals, groups = (src[k] for k in ("pos","tri","uv","normals","part"))
names = [str(x) for x in src["names"]]
budget=82000

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
scene.unit_settings.scale_length=1.
def collection(name):
    layer=bpy.data.collections.new(name)
    scene.collection.children.link(layer)
    return layer
high_parts=collection("01 高模分件")
low_parts=collection("02 低模分件")
working=collection("03 连续拓扑")
texture=bpy.data.images.load(str(src["material_path"]),check_existing=True)
texture.name="混元高模原始颜色"
texture.pack()
main=bpy.data.materials.new("原始配色")
main.use_nodes=True
bsdf=next(n for n in main.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
bsdf.inputs["Roughness"].default_value=.80
image=main.node_tree.nodes.new("ShaderNodeTexImage")
image.image=texture
image.label="生成高模的原始颜色图集"
main.node_tree.links.new(image.outputs["Color"],bsdf.inputs["Base Color"])

def layer_uv(mesh, data):
    layer=mesh.uv_layers.new(name="原始颜色UV")
    layer.uv.foreach_set("vector", np.asarray(data,dtype="f").reshape(-1))
    return layer

def triangular(name, v, f, tex, rig_col):
    mesh=bpy.data.meshes.new(name)
    mesh.vertices.add(len(v))
    mesh.vertices.foreach_set("co",np.ascontiguousarray(v,dtype="f").ravel())
    mesh.loops.add(f.size)
    mesh.loops.foreach_set("vertex_index",np.ascontiguousarray(f,dtype="i").ravel())
    mesh.polygons.add(len(f))
    mesh.polygons.foreach_set("loop_start",np.arange(0,f.size,3,dtype="i"))
    mesh.polygons.foreach_set("use_smooth",np.ones(len(f),bool))
    mesh.update(calc_edges=True)
    layer_uv(mesh,tex)
    obj=bpy.data.objects.new(name,mesh)
    rig_col.objects.link(obj)
    return obj

for group,name in enumerate(names):
    mask=groups==group
    idx,inverse=np.unique(faces[mask],return_inverse=True)
    obj=triangular(f"{group+1:02d} {name}｜高模",verts[idx],inverse.reshape(-1,3),uv[mask],high_parts)
    obj.data.materials.append(main)
    obj.data.normals_split_custom_set_from_vertices(normals[idx].tolist())
    obj["预拆分区域"]=name
    obj["高模三角面数"]=int(mask.sum())

# Weld just the matching geometric positions and retain the imported UVs on loops.
_, used, weld = np.unique(np.rint(verts*1e6).astype("i"),axis=0,return_index=True,return_inverse=True)
mapped=weld[faces]
keep=np.all(mapped!=np.roll(mapped,-1,axis=1),axis=1)
keys=np.sort(mapped,axis=1)
_, unique_f=np.unique(keys,axis=0,return_index=True)
unique_faces=np.zeros(len(mapped),bool)
unique_faces[unique_f]=True
keep&=unique_faces
low=triangular(role+" 连续低模",verts[used],mapped[keep],uv[keep],working)
mesh=low.data
for name in names:
    mesh.materials.append(main)
mesh.polygons.foreach_set("material_index",groups[keep].astype("i"))

bpy.context.view_layer.objects.active=low
low.select_set(True)
decimate=low.modifiers.new("连续减面与轮廓保留","DECIMATE")
decimate.ratio=min(1.,budget/len(mesh.polygons))
decimate.use_collapse_triangulate=True
assert bpy.ops.object.modifier_apply(modifier=decimate.name)=={"FINISHED"}
mesh=low.data
editable=bmesh.new()
editable.from_mesh(mesh)
bmesh.ops.dissolve_degenerate(editable,dist=.000002,edges=list(editable.edges))

bmesh.ops.join_triangles(editable,faces=list(editable.faces),cmp_materials=True,cmp_uvs=True,cmp_seam=True,
                         angle_face_threshold=.62,angle_shape_threshold=1.12)
loose=[p for p in editable.verts if not p.link_faces]
if loose: bmesh.ops.delete(editable,geom=loose,context="VERTS")
editable.to_mesh(mesh)
editable.free()
mesh.update(calc_edges=True)
mesh.calc_loop_triangles()
mesh.polygons.foreach_set("use_smooth",np.ones(len(mesh.polygons),bool))

# Slice the continuous topology into independently editable objects. All copies
# retain shared seam positions and custom normals from the same continuous mesh.
coordinates=np.empty(len(mesh.vertices)*3,"f")
mesh.vertices.foreach_get("co",coordinates)
coordinates=coordinates.reshape(-1,3)
corner=np.empty(len(mesh.loops)*3,"f")
mesh.corner_normals.foreach_get("vector",corner)
corner=corner.reshape(-1,3)
low_uv=np.empty(len(mesh.loops)*2,"f")
mesh.uv_layers.active.uv.foreach_get("vector",low_uv)
low_uv=low_uv.reshape(-1,2)
polys=[(p.material_index, tuple(p.vertices), tuple(p.loop_indices)) for p in mesh.polygons]
for group,name in enumerate(names):
    polygons=[p for p in polys if p[0]==group]
    shared=np.unique(np.concatenate([p[1] for p in polygons]))
    index=np.full(len(coordinates),-1,dtype="i")
    index[shared]=np.arange(len(shared),dtype="i")
    face_ids=[index[list(p[1])].tolist() for p in polygons]
    loop_ids=np.concatenate([p[2] for p in polygons])
    part_mesh=bpy.data.meshes.new(f"{group+1:02d} {name}｜低模")
    part_mesh.from_pydata(coordinates[shared].tolist(),[],face_ids)
    part_mesh.update(calc_edges=True)
    part_mesh.materials.append(main)
    part_mesh.polygons.foreach_set("use_smooth",np.ones(len(polygons),bool))
    layer_uv(part_mesh,low_uv[loop_ids])
    part_mesh.normals_split_custom_set(corner[loop_ids].tolist())
    obj=bpy.data.objects.new(part_mesh.name,part_mesh)
    low_parts.objects.link(obj)
    obj["预拆分区域"]=name

# Geometry for comparing projection and optional normal baking, using the
# exact Blender loop triangles and tangent frames that will be exported.
mesh.calc_tangents(uvmap=mesh.uv_layers.active.name)
tangents=np.empty(len(mesh.loops)*3,"f")
sign=np.empty(len(mesh.loops),"f")
mesh.loops.foreach_get("tangent",tangents)
mesh.loops.foreach_get("bitangent_sign",sign)
loop_tris=np.asarray([tuple(lt.loops) for lt in mesh.loop_triangles],dtype="i")
tris=np.asarray([tuple(lt.vertices) for lt in mesh.loop_triangles],dtype="i")
part=np.asarray([mesh.polygons[lt.polygon_index].material_index for lt in mesh.loop_triangles],dtype="i")
np.savez(work/(role+"-blender-low.npz"),pos=coordinates,tri=tris,uv=low_uv[loop_tris],normal=corner[loop_tris],
         tangent=tangents.reshape(-1,3)[loop_tris], sign=sign[loop_tris],part=part)
# Preserve the true vertex welds and split only corner-UV discontinuities in the gameplay export.
flat_vert=tris.ravel().astype('i')
flat_uv=low_uv[loop_tris].reshape(-1,2).copy()
flat_uv[:,1]=1.-flat_uv[:,1]
pairs=np.empty(len(flat_vert),dtype=[('vert','i4'),('u','f4'),('v','f4')])
pairs['vert']=flat_vert;pairs['u']=flat_uv[:,0];pairs['v']=flat_uv[:,1]
_,keep,idx=np.unique(pairs,return_index=True,return_inverse=True)
game_xyz=coordinates[:,[0,2,1]]*[1.,1.,-1.]
surface=output/'guard_surface.npz'
pending=output/'work'/'guard_surface.npz'
np.savez_compressed(pending,xyz=game_xyz.astype('f'),src=flat_vert[keep],uv=flat_uv[keep],faces=idx.reshape(-1,3).astype('i'),part=part)
pending.replace(surface)
print('BINDING_SURFACE_READY',surface,game_xyz.shape,len(keep),len(tris),flush=True)
quality={"高模三角面":len(faces),"高模分件三角面合计":sum(len(o.data.polygons) for o in high_parts.objects),
         "低模三角面":len(tris),"低模四边面":sum(len(p[1])==4 for p in polys),"低模剩余三角面":sum(len(p[1])==3 for p in polys),
         "原始颜色图尺寸":list(texture.size),"分件":{name:int(np.sum(part==i)) for i,name in enumerate(names)},
         "保留率":round(len(tris)/len(faces),4),"模板对齐的截尾平均误差（按身高归一）":round(float(src["alignment"]),5)}
(output/"拓扑统计.json").write_text(json.dumps(quality,ensure_ascii=False,indent=2),encoding="utf-8")

low.select_set(False)
high_parts.hide_viewport=True
high_parts.hide_render=True
working.hide_viewport=True
working.hide_render=True
for obj in low_parts.objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active=next(iter(low_parts.objects))
for screen in bpy.data.screens:
    for region in screen.areas:
        if region.type=="VIEW_3D":
            for space in region.spaces:
                if space.type=="VIEW_3D":
                    space.region_3d.view_distance=3.9
                    space.region_3d.view_location=(0,0,.93)
                    space.shading.color_type="TEXTURE"
bpy.ops.wm.save_as_mainfile(filepath=str(output/"高低模_分件与拓扑.blend"),compress=True)
bpy.ops.export_scene.gltf(filepath=str(output/"低模_分件.glb"),export_format="GLB",use_selection=True,
                         export_animations=False,export_tangents=True)
print("TOPO",role,quality,flush=True)

