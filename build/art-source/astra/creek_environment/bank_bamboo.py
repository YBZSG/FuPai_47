"""溪岸散生竹。按游戏地形逐秆取高，竹节、枝梢和竹叶共用顶点色材质。"""
from math import cos, pi, sin, sqrt
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

here = Path(__file__).resolve().parent
project = here.parents[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
terrain_names = ['InkMountain','EntrySpur','PineLanding','LowerLedge','FallsShelf',
                 'FallsFace','ListeningRock','PavilionIsle','FarSpur']
with bpy.data.libraries.load(str(here/'revision_03'/'creek_details.blend')) as (src, dst):
    dst.objects = terrain_names
terrain = list(dst.objects)
for ob in terrain: bpy.context.collection.objects.link(ob)
bpy.context.view_layer.update()

def ground(x,y):
    heights = []
    for ob in terrain:
        hit, p, _, _ = ob.ray_cast((x,y,70),(0,0,-1))
        if hit: heights.append(p.z)
    return max(heights)

mat = bpy.data.materials.new('溪竹 · 竿青与叶墨')
mat.use_nodes = True
pigment = mat.node_tree.nodes.new('ShaderNodeVertexColor')
pigment.layer_name = 'Pigment'
bsdf = mat.node_tree.nodes.get('Principled BSDF')
mat.node_tree.links.new(pigment.outputs['Color'],bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value = .88
mat.diffuse_color = (.19,.27,.15,1)
rng = Random(4609)

# The wider stands rise behind the shore. A shorter spray balances the opposite bank.
stands = [('EntryShore',-11.5,-4.35,3.4,9),('PineCove',-9.7,22.8,4.6,12),
          ('FallsBank',8.8,42.8,2.45,7),('ListeningBank',-11.2,53.1,3.85,10),
          ('PavilionBank',-11.35,74.3,3.65,9),('FarSpurBank',4.65,66.4,2.45,7)]

def tube(path, radii, colors, sides):
    offset = len(verts)
    for i, p in enumerate(path):
        axis = (path[min(i+1,len(path)-1)]-path[max(i-1,0)]).normalized()
        ref = Vector((1,0,0)) if abs(axis.x)<.8 else Vector((0,1,0))
        u = axis.cross(ref).normalized()
        v = axis.cross(u)
        for j in range(sides):
            a=2*pi*j/sides
            verts.append(p+(u*cos(a)+v*sin(a))*radii[i])
        if i:
            for j in range(sides):
                k=offset+(i-1)*sides
                faces.append((k+j,k+(j+1)%sides,k+sides+(j+1)%sides,k+sides+j))
                inks.append(colors[i-1])
    faces.append(tuple(range(offset+(len(path)-1)*sides,offset+len(path)*sides)))
    inks.append(colors[-1])

leaf_palette=['4e624e','607456','758561','89906a','526c55']
for name,cx,cy,scale,count in stands:
    verts, faces, inks = [], [], []
    roots=[]
    for k in range(count):
        angle = k*2.40+rng.uniform(-.26,.26)
        spread = sqrt((k+.3)/count)
        x = cx+cos(angle)*spread*scale*.31
        y = cy+sin(angle)*spread*scale*.27
        h = scale*rng.uniform(.61,1.10)*(1-.17*spread)
        bed = ground(x,y)
        if bed < .12: continue
        roots.append((x,y,bed))
        root = Vector((x,y,bed-.075))
        outward = Vector((cos(angle),sin(angle),0))
        lean = outward * (h*spread*rng.uniform(.14,.35))
        def stem(t): return root+Vector((0,0,h*t))+lean*(.36*t+.64*t*t)
        sections = rng.randint(6,8)
        path, radii, colors = [root], [h*.014], []
        shaft = rng.choice(['697653','899168','768259','657756'])
        for j in range(1,sections+1):
            t=j/sections
            rad=h*.014*(1-.79*t)
            for dt,r,col in ((-.014,rad,shaft),(-.010,rad*1.22,'9c9e73'),(0.,rad*1.16,'889268')):
                path.append(stem(t+dt))
                radii.append(r)
                colors.append(col)
        tube(path,radii,colors,6)
        for j in range(max(2,sections//2-1),sections):
            t=j/sections
            a=angle+(j%2)*2.35+rng.uniform(-.55,.55)
            along=Vector((cos(a),sin(a),0))
            cross=Vector((-sin(a),cos(a),0))
            length=h*(1.03-t)*rng.uniform(.44,.62)+.25
            start=stem(t)
            knee=start+along*length*.46+Vector((0,0,length*.51))
            tip=start+along*length+Vector((0,0,length*.50))
            tube([start,knee,tip],[.024,.018,.006],[shaft,'79815d'],4)
            for f in range(2):
                side=(-1)**f
                attach=knee.lerp(tip,f*.56)
                twig=attach+along*.15+cross*(side*length*.27)+Vector((0,0,.10))
                tube([attach,twig],[.012,.005],['727e5a'],3)
                for n in range(4):
                    a2=(n-1.5)*.52+side*.31+rng.uniform(-.15,.15)
                    direction=along*cos(a2)+cross*sin(a2)
                    length2=rng.uniform(.30,.55)*(.76+h*.065)
                    mid=twig+direction*length2*.44+Vector((0,0,.05))
                    point=twig+direction*length2+Vector((0,0,-length2*rng.uniform(.18,.64)))
                    ridge=mid+Vector((0,0,.023))
                    wide=Vector((-direction.y,direction.x,.42))*length2*.087
                    idx=len(verts)
                    verts.extend([twig,mid-wide,ridge,mid+wide,point])
                    faces.extend([(idx,idx+1,idx+2),(idx,idx+2,idx+3),
                                  (idx+1,idx+4,idx+2),(idx+2,idx+4,idx+3)])
                    col=rng.choice(leaf_palette)
                    inks.extend([col]*4)
    assert len(roots)>=count//2, (name,len(roots))
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    attr=mesh.color_attributes.new(name='Pigment',type='BYTE_COLOR',domain='CORNER')
    mesh.color_attributes.active_color=attr
    for poly,hex_color in zip(mesh.polygons,inks):
        rgba=tuple(int(hex_color[j:j+2],16)/255 for j in (0,2,4))+(1,)
        for index in poly.loop_indices: attr.data[index].color_srgb=rgba
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    mesh.materials.append(mat)
    print('BAMBOO',name,'culms',len(roots),'root elevation',min(p[2] for p in roots),max(p[2] for p in roots))
for ob in terrain: bpy.data.objects.remove(ob,do_unlink=True)
bpy.context.scene.name='溪岸 · 散生竹'
bpy.ops.wm.save_as_mainfile(filepath=str(here/'溪岸散竹.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(project/'assets/world/creek_bamboo.glb'),
                          export_vertex_color='ACTIVE',export_materials='NONE',
                          export_active_vertex_color_when_no_material=True,export_animations=False)

