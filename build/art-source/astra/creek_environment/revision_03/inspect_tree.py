import bpy
from mathutils import Vector
s=bpy.context.scene
for k in ['PineGroves','NeedleBoughs','InkMountain']:
 o=bpy.data.objects[k];v=o.data.vertices;print('DATA',k,len(v),len(o.data.polygons),o.matrix_world,flush=True)
 if k=='PineGroves':
  for j in [0,1,9,25,72]:
   g=v[j*260:(j+1)*260];c=sum([p.co for p in g[:7]],Vector())/7;print('TREE',j,c, max((p.co-c).length for p in g),g[84].co)
