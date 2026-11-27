import bpy, json
from pathlib import Path
from mathutils import Vector
h=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(h/'cloth_pole/motion.blend'))
for o in bpy.context.scene.objects:
 for m in o.modifiers:
  if m.type=='CLOTH':m.show_viewport=False
for f in [1,61,193,205]:
 bpy.context.scene.frame_set(f)
 bpy.context.view_layer.update()
 for side in ['L','R']:
  p=bpy.data.objects['pole__WrapPanel'+side]
  results=[]
  for name in ['pelvis','thighL','thighR']:
   c=bpy.data.objects['collision_'+name]
   extent=Vector((max(abs(v.co.x) for v in c.data.vertices),max(abs(v.co.y) for v in c.data.vertices),max(abs(v.co.z) for v in c.data.vertices)))
   values=[]
   for v in p.data.vertices:
    t=c.matrix_world.inverted() @ p.matrix_world @ v.co
    values.append(sum((t[i]/extent[i])**2 for i in range(3)))
   results.append((name,round(min(values),4),sum(x<1 for x in values)))
  print('INITIAL_INTERSECTION',f,side,results,flush=True)
