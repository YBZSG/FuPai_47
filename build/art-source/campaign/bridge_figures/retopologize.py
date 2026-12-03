"""Construct a quad cage and relax it onto the stitched fitting surface."""
from pathlib import Path
import numpy as np
import bpy,bmesh,sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
role,folder=sys.argv[sys.argv.index("--")+1:]
work=Path(folder);src=np.load(work/(role+"-fit.npz"))
v,f,parts=src["xyz"],src["faces"],src["parts"]
def ramp(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t)
warp=v.copy()
arm_ids=[5,11] if role=="thrower" else [9,10]
mask=np.zeros(len(v));mask[np.unique(f[np.isin(parts,arm_ids)])]=1.
x,y,z=v.T
gain=mask*(1-ramp(.602,.731,y))
# Give the solver more surface samples on individual fingers, far from the trouser leg.
sgn=np.sign(x)
warp[:,0]+=gain*(.155*sgn+2.5*(x-sgn*.217))
warp[:,1]+=gain*2.0*(y-.603)
warp[:,2]+=gain*2.7*(z-.027)
# Scale the head tie and its knot before remeshing. Restore physical dimensions by projection.
g=ramp(.96,1.024,y)
warp[:,0]+=g*x*.98;warp[:,2]+=g*(z-.009)*1.35;warp[:,1]+=g*(y-.965)*1.3
if role=="thrower":
    tw=ramp(.045,.126,np.maximum(-x,-z))*g
    warp[:,1]+=tw*(y-1.074)*2.3
bpy.ops.wm.read_factory_settings(use_empty=True)
m=bpy.data.meshes.new("Fit");m.from_pydata(warp.tolist(),[],f.tolist());m.update()
o=bpy.data.objects.new("Fit",m);bpy.context.scene.collection.objects.link(o);bpy.context.view_layer.objects.active=o;o.select_set(True)
# Remove sub-millimetre tunnels where the source sculpt folds into itself.
# Their curvature would otherwise pull rows away from the shoulder and waist.
if role=="carrier":
    m.remesh_voxel_size=.0036
    bpy.ops.object.voxel_remesh()
    smooth=o.modifiers.new("Quiet surface relief","SMOOTH");smooth.factor=.64;smooth.iterations=3
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    reduce=o.modifiers.new("Field input","DECIMATE");reduce.ratio=min(1.,48000./len(o.data.polygons))
    bpy.ops.object.modifier_apply(modifier=reduce.name)
bpy.ops.object.quadriflow_remesh(use_mesh_symmetry=False,use_preserve_sharp=False,use_preserve_boundary=True,
                                smooth_normals=True,target_faces=9100 if role=="thrower" else 7400,seed=4)
assert all(len(poly.vertices)==4 for poly in o.data.polygons), "Quad field did not converge"
tree=BVHTree.FromPolygons(warp.tolist(),f.tolist(),all_triangles=True)
# Project in the sampling domain. This keeps thin ribbons and bent fingers on the right surface.
me=o.data;normals=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get("normal",normals);normals=normals.reshape(-1,3)
for pt in me.vertices:
    point,normal,idx,dist=tree.find_nearest(pt.co)
    tri=f[idx];pt.co=barycentric_transform(point,*[Vector(a) for a in warp[tri]],*[Vector(a) for a in v[tri]])
me.update()
# Close holes left by the field solver on thin surfaces. The enclosed cut boundaries are never capped.
bm=bmesh.new();bm.from_mesh(me)
bound=[e for e in bm.edges if e.is_boundary]
if bound:bmesh.ops.holes_fill(bm,edges=bound,sides=0)
ng=[p for p in bm.faces if len(p.verts)>4]
if ng:bmesh.ops.triangulate(bm,faces=ng,ngon_method="BEAUTY")
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000012)
bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.000004)
bm.verts.ensure_lookup_table();bm.verts.index_update();bm.faces.ensure_lookup_table()
xyz=np.array([p.co[:] for p in bm.verts],np.float32)
faces=[np.array([x.index for x in p.verts]) for p in bm.faces]
rows=np.array([list(face)+[-1]*(4-len(face)) for face in faces],np.int32)
print("CAGE",role,len(xyz),len(rows),"quads",sum(rows[:,-1]>=0),"remaining open",sum(e.is_boundary for e in bm.edges),flush=True)
np.savez(work/(role+"-cage.npz"),xyz=xyz,cells=rows)
