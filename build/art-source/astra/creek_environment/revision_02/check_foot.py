import bpy,math,csv,sys
from pathlib import Path
from mathutils import Vector
out=Path(__file__).resolve().parent; root=out.parents[4]
def load(path):
    before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));return {o.name.split('.')[0]:o for o in set(bpy.data.objects)-before}
bpy.ops.wm.read_factory_settings(use_empty=True)
original=load(root/'assets/world/creek_valley.glb')
version=sys.argv[-1]
test=load((out.parent if version=='initial' else out)/'creek_details.glb')
def sample(o,dx,dy):
    pos=o.matrix_world.translation+Vector((dx,dy,4))
    hit,v,_,_=o.ray_cast(o.matrix_world.inverted()@pos,Vector((0,0,-1)))
    return (o.matrix_world@v).z if hit else None
with (out/(version+'_foot_heights.csv')).open('w',newline='') as f:
    w=csv.writer(f);w.writerow(['stone','samples','center_original_m','center_candidate_m','center_delta_m','min_delta_m','max_delta_m','lost_support','added_support'])
    for i in range(17):
        name='Stone%02d'%i;o=original[name];c=test[name];ds=[];lost=added=0
        for j in range(-10,11):
            for k in range(-10,11):
                if j*j+k*k>100:continue
                a=sample(o,j*.05,k*.05);b=sample(c,j*.05,k*.05)
                if a is None:added+=int(b is not None)
                elif b is None:lost+=1
                else:ds.append(b-a)
        a=sample(o,0,0);b=sample(c,0,0)
        w.writerow([name,len(ds),a,b,b-a,min(ds),max(ds),lost,added])
