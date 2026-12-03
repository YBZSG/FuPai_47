"""Unwrap the editable quads and calculate the exact game triangles' MikkTSpace."""
from pathlib import Path
import sys,math
import bpy,numpy as np
role,folder=sys.argv[sys.argv.index("--")+1:];work=Path(folder)
src=np.load(work/(role+"-retopo.npz"));v=src["xyz"];cells=src["cells"];parts=src["parts"]
bpy.ops.wm.read_factory_settings(use_empty=True)
mesh=bpy.data.meshes.new("Unwrap");mesh.from_pydata(v.tolist(),[],[row[row>=0].tolist() for row in cells]);mesh.update()
o=bpy.data.objects.new("Unwrap",mesh);bpy.context.scene.collection.objects.link(o);o.select_set(True);bpy.context.view_layer.objects.active=o
# Seams between garments are UV cuts too. Treat disconnected UV islands as part of one atlas.
for k in range(int(max(parts))+1):mesh.materials.append(bpy.data.materials.new(str(k)))
mesh.polygons.foreach_set("material_index",parts.astype(np.int32))
bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(59),island_margin=.0055,margin_method="FRACTION",correct_aspect=False)
bpy.ops.object.mode_set(mode="OBJECT")
uv=np.empty(len(mesh.loops)*2,dtype=np.float32);mesh.uv_layers.active.data.foreach_get("uv",uv);uv=uv.reshape(-1,2)
cell_uv=np.zeros((len(cells),4,2),np.float32)
for i,p in enumerate(mesh.polygons):cell_uv[i,:len(p.vertices)]=uv[list(p.loop_indices)]
tri=[];tc=[];tuv=[]
for i,c in enumerate(cells):
    faces=([0,1,2],[0,2,3]) if c[3]>=0 else ([0,1,2],)
    for corners in faces:tri.append(c[corners]);tc.append(i);tuv.append(cell_uv[i,corners])
f=np.asarray(tri,np.int32);tuv=np.array(tuv,np.float32);tc=np.array(tc,np.int32)
m=bpy.data.meshes.new("Game tangent frame");m.from_pydata(v.tolist(),[],f.tolist());m.update()
m.polygons.foreach_set("use_smooth",np.ones(len(f),bool))
n=np.zeros_like(v);fn=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]])
for k in range(3):np.add.at(n,f[:,k],fn)
n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10)
m.normals_split_custom_set_from_vertices(n.tolist());layer=m.uv_layers.new(name="Atlas");layer.data.foreach_set("uv",tuv.ravel())
m.calc_tangents(uvmap=layer.name);tan=np.empty(len(m.loops)*3,'f');sign=np.empty(len(m.loops),'f')
m.loops.foreach_get('tangent',tan);m.loops.foreach_get('bitangent_sign',sign)
tuv[:,:,1]=1-tuv[:,:,1];cell_uv[:,:,1]=1-cell_uv[:,:,1]
np.savez(work/(role+"-low.npz"),xyz=v,faces=f,parts=parts[tc],surface=src["surface"][tc],uv=tuv,cells=cells,cell_parts=parts,cell_uv=cell_uv,
         normals=n,tangent=tan.reshape(-1,3,3),sign=sign.reshape(-1,3))
print("UV",role,len(f),"triangles",np.isfinite(tan).all())

