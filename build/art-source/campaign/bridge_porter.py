"""Bridge and ferry cast. The child follows the village prelude's costume."""
from pathlib import Path
from math import sin, cos, pi
import sys
import bpy
from mathutils import Vector

here=Path(__file__).resolve().parent
sys.path.insert(0,str(here))
from fit_fighting_clothes import fit_costume
from tailor_details import refine

def civilian(form):
    bpy.ops.wm.open_mainfile(filepath=str(here/'五关人物.blend'))
    bpy.context.preferences.filepaths.save_version=0
    root=bpy.data.objects['thrower']
    for ob in list(bpy.context.scene.objects):
        if ob!=root and ob not in root.children_recursive: bpy.data.objects.remove(ob,do_unlink=True)
    root.location=(0,0,0)
    root.name=form
    for ob in root.children_recursive: ob.name=ob.name.replace('thrower__',form+'__')
    rig={ob.name.split('__')[1]:ob for ob in root.children_recursive}
    for name in ['Pouch','GrainCloth','ScarfL','ScarfR','ScarfTipL','ScarfTipR']:
        bpy.data.objects.remove(rig[name],do_unlink=True)
    refine(root)
    fit_costume(root, form)
    return root,rig

def save_cast(root, title):
    for ob in root.children_recursive:
        if ob.type!='MESH': continue
        key=ob.name.split('__')[-1]
        mesh=ob.data
        if not mesh.materials: mesh.materials.append(bpy.data.materials['矿物设色与墨骨'])
        if not mesh.uv_layers:
            bpy.ops.object.select_all(action='DESELECT')
            ob.select_set(True)
            bpy.context.view_layer.objects.active=ob
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.select_all(action='SELECT')
            bpy.ops.uv.smart_project(island_margin=.012)
            bpy.ops.object.mode_set(mode='OBJECT')
    bpy.context.scene.name=title
    bpy.ops.wm.save_as_mainfile(filepath=str(here/(title+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(here.parents[2]/'assets/world/campaign'/(root.name+'.glb')),
                              export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
                              export_materials='NONE',export_animations=False,export_apply=True)
    print('CIVILIAN_COMPLETE',root.name,len(root.children_recursive),flush=True)

root,rig=civilian('porter')
mat=bpy.data.materials['矿物设色与墨骨']
def mesh(name,parent,vertices,faces,color):
    data=bpy.data.meshes.new(name);data.from_pydata(vertices,[],faces);data.update()
    ob=bpy.data.objects.new('porter__'+name,data);bpy.context.scene.collection.objects.link(ob);ob.parent=parent;data.materials.append(mat)
    ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');data.color_attributes.active_color=ink
    rgba=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))+(1,)
    for p in data.polygons:
        p.use_smooth=True
        for j in p.loop_indices:ink.data[j].color_srgb=rgba
    return ob
def beam(name,parent,a,b,r,color):
    a=Vector(a);b=Vector(b);d=(b-a).normalized();u=d.cross(Vector((1,0,0))).normalized()*r;v=d.cross(u).normalized()*r
    vertices=[tuple(p+u*cos(i*pi/4)+v*sin(i*pi/4)) for p in (a,b) for i in range(8)]
    return mesh(name,parent,vertices,[(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)],color)
yoke=bpy.data.objects.new('porter__Yoke',None);bpy.context.scene.collection.objects.link(yoke);yoke.parent=rig['Torso'];yoke.location=(-.17,0,.37)
for i in range(10):
    a=-.94+i*.188;b=a+.188
    beam('Bamboo',yoke,(0,a,-.05*a*a),(0,b,-.05*b*b),.023,'887b53')
for side in (-1,1):
    basket=bpy.data.objects.new('porter__Basket'+('L' if side<0 else 'R'),None);bpy.context.scene.collection.objects.link(basket);basket.parent=yoke;basket.location=(0,side*.80,0)
    for x in (-.14,.14):beam('Rope',basket,(0,0,-.02),(x,0,-.43),.008,'9c9273')
    vertices=[];faces=[]
    for h,r in [(-.76,.16),(-.70,.20),(-.48,.24),(-.43,.23)]:
        for i in range(24):
            a=i*pi/12;vertices.append((r*cos(a),r*sin(a),h))
    for k in range(3):
        for i in range(24):faces.append((k*24+i,k*24+(i+1)%24,(k+1)*24+(i+1)%24,(k+1)*24+i))
    faces.append(tuple(range(72,96)))
    mesh('WovenBasket',basket,vertices,faces,'8d815e')
    for h in (-.69,-.56,-.44):
        r=.20 if h<-.6 else .23
        for i in range(24):
            a=i*pi/12;b=(i+1)*pi/12
            beam('BasketRim',basket,(r*cos(a),r*sin(a),h),(r*cos(b),r*sin(b),h),.009,'514f3f')
# Each basket rocks as a single object, including its rim, ropes and weave.
for pivot in [yoke]+[ob for ob in yoke.children if ob.type=='EMPTY']:
    pieces=[o for o in pivot.children if o.type=='MESH']
    if len(pieces)<2:continue
    bpy.ops.object.select_all(action='DESELECT')
    for o in pieces:o.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.join()
save_cast(root,'桥头_挑担村民')

root,rig=civilian('child')
rig['Head'].scale=(1.23,1.18,1.20)
save_cast(root,'水门_红巾孩子')
