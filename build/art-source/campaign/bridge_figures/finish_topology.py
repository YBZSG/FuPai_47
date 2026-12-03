"""Restore the thin head-tie silhouettes with longitudinal rings sewn into the cage."""
from pathlib import Path
import sys,math
import numpy as np
import bpy,bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
role,folder=sys.argv[sys.argv.index("--")+1:];work=Path(folder)
cage=np.load(work/(role+"-cage.npz"));fit=np.load(work/(role+"-fit.npz"))
tree=BVHTree.FromPolygons(fit["xyz"].tolist(),fit["faces"].tolist(),all_triangles=True)
bm=bmesh.new()
for p in cage["xyz"]:bm.verts.new(p)
bm.verts.ensure_lookup_table()
for q in cage["cells"]:bm.faces.new([bm.verts[i] for i in q if i>=0])
strokes=[[
    (-.047,1.077,-.030),(-.064,1.075,-.030),(-.088,1.077,-.040),(-.110,1.084,-.055),(-.129,1.082,-.070),(-.146,1.076,-.072),(-.163,1.068,-.065)],[
    (-.046,1.069,-.025),(-.061,1.069,-.027),(-.080,1.059,-.035),(-.102,1.053,-.055),(-.123,1.043,-.056),(-.138,1.035,-.052),(-.144,1.031,-.044)],[
    (-.005,1.083,-.044),(-.004,1.078,-.061),(-.005,1.067,-.081),(-.008,1.060,-.100),(-.005,1.055,-.122),(.002,1.046,-.143),(-.005,1.039,-.158)],[
    (.006,1.087,-.044),(.008,1.085,-.063),(.023,1.079,-.081),(.039,1.079,-.101),(.048,1.079,-.124),(.045,1.075,-.143),(.037,1.064,-.168)]]
if role=="thrower":
    for axis,cut in ((0,-.045),(2,-.044)):
        sub=[v for v in bm.verts if v.co.y>1.015]
        es=[e for e in bm.edges if all(v.co.y>1.015 for v in e.verts)]
        fs=[p for p in bm.faces if all(v.co.y>1.015 for v in p.verts)]
        normal=Vector((0,0,0));normal[axis]=1
        bmesh.ops.bisect_plane(bm,geom=sub+es+fs,plane_co=normal*cut,plane_no=normal,dist=1e-7)
        bad=[p for p in bm.faces if p.calc_center_median().y>1.027 and p.calc_center_median()[axis]<cut-.000001 and (axis==2 or p.calc_center_median().z<-.010)]
        bmesh.ops.delete(bm,geom=bad,context="FACES")
        bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary],sides=0)
    ng=[p for p in bm.faces if len(p.verts)>4]
    if ng:bmesh.ops.triangulate(bm,faces=ng,ngon_method="BEAUTY")
    bm.normal_update()
    used=set()
    for i,path in enumerate(strokes):
        path=[Vector(p) for p in path];axis=(path[1]-path[0]).normalized()
        root=min((p for p in bm.faces if p not in used and p.calc_center_median().y>1.035 and len(p.verts)<=4),
                 key=lambda p:(p.calc_center_median()-path[0]).length+.009*(1-p.normal.dot(axis))+.002*(len(p.verts)!=4))
        ring=list(root.verts);size=len(ring);center=root.calc_center_median();bm.faces.remove(root)
        direction=Vector((0,.62,.78)) if i<2 else Vector((.84,.55,0.))
        prev=ring;phase=0.
        for j,point in enumerate(path[1:]):
            axis=(path[min(j+2,len(path)-1)]-path[j]).normalized()
            u=(direction-axis*direction.dot(axis)).normalized();vz=axis.cross(u).normalized()
            if j==0:
                rel=ring[0].co-center;phase=math.atan2(rel.dot(vz),rel.dot(u))
            width=[.007,.010,.011,.010,.007,.0018][j]
            if i==1:width*=.88
            row=[bm.verts.new(point+u*(width*math.cos(phase+math.tau*k/size))+vz*(width*.30*math.sin(phase+math.tau*k/size))) for k in range(size)]
            for k in range(size):used.add(bm.faces.new((prev[k],prev[(k+1)%size],row[(k+1)%size],row[k])))
            prev=row
        used.add(bm.faces.new(prev))
    import json
    (work/"thrower-ties.json").write_text(json.dumps(strokes))
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000012)
bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.000004)
loose=[e for e in bm.edges if not e.link_faces]
if loose:bmesh.ops.delete(bm,geom=loose,context="EDGES")
loose=[v for v in bm.verts if not v.link_faces]
if loose:bmesh.ops.delete(bm,geom=loose,context="VERTS")
rim=[e for e in bm.edges if e.is_boundary]
if rim:bmesh.ops.holes_fill(bm,edges=rim,sides=0)
ng=[p for p in bm.faces if len(p.verts)>4]
if ng:bmesh.ops.triangulate(bm,faces=ng,ngon_method="BEAUTY")
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
bm.verts.index_update();bm.faces.ensure_lookup_table();bm.normal_update()
if role=="carrier":
    # On the inner right sleeve two opposite sides of the fold projected to
    # the same patch of the sculpt. Give that fold its physical thickness back.
    crease=Vector((-.093,.773,.009))
    for vertex in bm.verts:
        distance=(vertex.co-crease).length
        if distance<.022:
            vertex.co+=vertex.normal*(.0015*(1.-distance/.022)**2)
    bm.normal_update()
xyz=np.array([p.co[:] for p in bm.verts],np.float32)
cells=[];parts=[]
for face in bm.faces:
    ids=[v.index for v in face.verts];cells.append(ids+[-1]*(4-len(ids)))
    near=tree.find_nearest(face.calc_center_median())
    parts.append(int(fit["parts"][near[2]]))
np.savez(work/(role+"-shell.npz"),xyz=xyz,cells=np.array(cells),parts=np.array(parts))
print(role,"final",len(bm.faces),"quads",sum(len(p.verts)==4 for p in bm.faces),"open",sum(e.is_boundary for e in bm.edges),"multi",sum(not e.is_manifold for e in bm.edges),"parts",np.bincount(parts).tolist())

