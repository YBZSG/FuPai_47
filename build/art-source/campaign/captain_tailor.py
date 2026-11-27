"""The captain's black sleeves, wrap vest, layered collar and curved saber."""
from pathlib import Path
from math import sin,cos,pi
import sys,bpy
P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from tailor_details import refine
bpy.ops.wm.open_mainfile(filepath=str(P/'五关人物.blend'))
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene;root=bpy.data.objects['captain']
for ob in list(scene.objects):
    if ob!=root and ob not in root.children_recursive:bpy.data.objects.remove(ob,do_unlink=True)
root.location=(0,0,0)
rig={ob.name.split('__')[1]:ob for ob in root.children_recursive}
refine(root)
rig['HairBun'].scale=(.62,.62,.62);rig['HairBun'].location=(0,.008,.025)
rig['HeadBand'].scale=(.74,.80,.42);rig['HeadBand'].location=(0,.04,.082)
mat=rig['BlackFace'].data.materials[0]

def surface(name,parent,rows,cols,point,color,closed=False):
    vertices=[point(j/cols,k/rows) for k in range(rows+1) for j in range(cols if closed else cols+1)]
    width=cols if closed else cols+1;faces=[]
    for k in range(rows):
        for j in range(cols):
            a=k*width+j;b=k*width+(j+1)%width
            faces.append((a,b,b+width,a+width))
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vertices,[],faces);mesh.update()
    ob=bpy.data.objects.new('captain__'+name,mesh);scene.collection.objects.link(ob);ob.parent=rig[parent]
    mesh.materials.append(mat);ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='BrushDirection');rgb=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))
    for face in mesh.polygons:
        face.use_smooth=True
        for li in face.loop_indices:
            idx=mesh.loops[li].vertex_index;u=idx%width/cols;t=idx//width/rows
            ink.data[li].color_srgb=(*rgb,1.);uv.data[li].uv=(u,.02+.96*t)
    solid=ob.modifiers.new('Stitched cloth thickness','SOLIDIFY');solid.thickness=.006
    return ob

for name in ('CrossedTunic','CollarLeft','CollarRight','SleeveL','SleeveR','CuffL','CuffR','SplitHemL','SplitHemR','Blade'):
    bpy.data.objects.remove(rig[name],do_unlink=True)

def tunic(u,t):
    a=2*pi*u;neck=max(0.,(t-.72)/.28);neck=neck*neck*(3-2*neck)
    r=.215+.021*sin(pi*t)-.088*neck
    fold=.006*sin(a*5+t*2.1)*sin(pi*t)**.8
    return ((r+fold)*cos(a),.012+(.151+.010*sin(pi*t)-.038*neck+fold)*sin(a),-.058+.485*t-.04*abs(cos(a))*t**7)
surface('WrapVest','Torso',28,48,tunic,'9b9479',True)
for side,s in [(-1,'L'),(1,'R')]:
    def sleeve(u,t,side=side):
        a=2*pi*u;r=.089+.012*sin(pi*t)-.018*t
        r+=.004*sin(a*3-2*t)*sin(pi*t)
        return (side*.012*t+r*cos(a),-.01*t+r*1.06*sin(a),.02-.276*t)
    surface('CharcoalSleeve'+s,'Shoulder'+s,22,36,sleeve,'424a46',True)
    def panel(u,t,side=side):
        a=(-.45*pi if side>0 else .55*pi)+u*.90*pi
        length=.27+.16*sin(pi*u)**.7
        fold=.013*sin(u*4*pi+t*.7)*sin(pi*t)
        return ((.21+.09*t+fold)*cos(a)-side*.065,(-.01+(.162+.10*t+fold)*sin(a))+.015,.03-length*t)
    surface('WrapSkirt'+s,'Coat'+s,26,28,panel,'948d70')
    def lapel(u,t,side=side):
        return (side*(.09-.20*t)+(.045*u-.022),.152+.008*sin(pi*t),.423-.35*t)
    surface('Lapel'+s,'Torso',22,4,lapel,'c7c1a8' if side>0 else 'abae98')
# Saber is thin and edged, with a visible curved spine instead of a flat rectangle.
vertices=[];faces=[]
for i in range(33):
    t=i/32;center=.006+.09*t*t;w=.079*(1-t)**.30+.001;th=.008*(1-.9*t)
    y=.125+.86*t;vertices.extend([(center-w*.5,y,0),(center,y,th),(center+w*.5,y,0),(center,y,-th)])
for i in range(32):
    for j in range(4):faces.append((i*4+j,i*4+(j+1)%4,(i+1)*4+(j+1)%4,(i+1)*4+j))
faces.extend([(3,2,1,0),(128,129,130,131)])
mesh=bpy.data.meshes.new('Curved saber');mesh.from_pydata(vertices,[],faces);mesh.update()
ob=bpy.data.objects.new('captain__Blade',mesh);scene.collection.objects.link(ob);ob.parent=rig['SwordGrip'];mesh.materials.append(mat)
ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
for face in mesh.polygons:
    color=['9aaba3','c1cfc0','485f59','81978f'][face.index%4];rgba=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))+(1,)
    for li in face.loop_indices:ink.data[li].color_srgb=rgba
bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
for ob in root.children_recursive:ob.select_set(True)
bpy.context.view_layer.objects.active=root
scene.name='持刀寨主 · 黑袖交襟与柳叶刀'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'寨主_衣装与佩刀.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(P.parents[2]/'assets/world/campaign/captain.glb'),use_selection=True,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False,export_apply=True)
print('CAPTAIN_TAILORED',len(root.children_recursive),flush=True)
