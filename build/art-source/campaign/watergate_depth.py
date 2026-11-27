"""Ground the existing watergate's buildings and extend its physical depth layers."""
from pathlib import Path
from math import sin, ceil
import sys
import json
import bpy
import bmesh

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_sets as base
from bridge_master import DetailedGeometry

bpy.ops.wm.open_mainfile(filepath=str(HERE / '05_水门.blend'))
bpy.context.preferences.filepaths.save_version = 0
spans = base.route(4)
g = DetailedGeometry()
support_points = []

def floor(s):
    return min(-s['ay']*.01, -s['by']*.01) - (3.9 if s['kind'] in ('scaffold', 'roof', 'pine', 'stone') else .15)

# The old distant houses sit at floor-1, on 36 cm foundations. Their shared
# bank follows those exact foundation levels instead of a flat unrelated plane.
anchors = [((s['ax']+s['bx'])*.5, floor(s)-1.36) for i, s in enumerate(spans) if i % 4 == 0]
def bank_height(x):
    if x <= anchors[0][0]+10.: return anchors[0][1]
    for (a, za), (b, zb) in zip(anchors, anchors[1:]):
        if x <= b+10.:
            blend=max(0.,min(1.,(x-a-10.)/(b-a-14.5)))
            return za+(zb-za)*blend
    return anchors[-1][1]

start, end = -45., spans[-1]['bx']+65.
g.group = 'RiverDistance'
g.box('Water', ((start+end)*.5, 32., -9.80), (end-start, 230., .12), '9baaa5')
count = ceil((end-start)/2.)
for band, (near, far) in enumerate(((14.,46.), (46.,84.), (84.,170.))):
    g.group = f'ContinuousBank_{band}'
    vs, fs = [], []
    for i in range(count+1):
        x=start+(end-start)*i/count
        for y in (near, far):
            z=bank_height(x)
            if y>46.: z+=(y-46.)*.018 + .6*sin(x*.024+y*.032)
            vs.append((x,y,z))
        if i: fs.append((2*i-2,2*i,2*i+1,2*i-1))
    g.mesh('Earth',vs,fs,'87958b' if band==0 else '9da99a')
    if band==0:
        for i in range(count):
            x0,z0=vs[2*i][0],vs[2*i][2]
            x1,z1=vs[2*i+2][0],vs[2*i+2][2]
            g.mesh('Stone',[(x0,near,z0),(x1,near,z1),(x1,near-.7,-11.0),(x0,near-.7,-11.0)],[(0,3,2,1)],'73867f')

for i,s in enumerate(spans):
    if i%4==0:
        x=(s['ax']+s['bx'])*.5
        support_points.extend([(x,22.,floor(s)-1.36),(x+6.,38.,floor(s)-1.36)])
    a,b=s['ax'],s['bx'];x=(a+b)*.5;z=floor(s)
    if s['kind']!='bridge':
        g.group=f'VillageFooting_{i:03d}'
        # Extend the existing ledge beneath the complete house footprint.
        depth=max(.5,z+.01-(-11.0))
        if i%2==0: support_points.append((x,6.2,z-.36))
        g.box('Stone',(x,6.5,z-depth*.5-.36),(b-a+.04,7.0,depth),'7c8a7c')
        for k in range(4):
            g.box('Stone',(x-1.0,3.65-k*.24,z-.32-k*.19),(1.4,.28,.20),'a8afa0')
    if i%8==0:
        g.group=f'BankTrees_{i:03d}'
        for k in range(3):
            xx=x+3.+k*3.5; yy=43.+(k%2)*6.
            g.tree(xx,yy,bank_height(xx),700+i*3+k,True)
    if i%12==4:
        g.group=f'HarbourSteps_{i:03d}'
        top=bank_height(x)
        for k in range(8):
            g.box('Stone',(x,14.-k*.34,top-.18-k*.19),(3.4,.39,.22),'a0ac9d')
        g.boat(x+3.,10.4,-9.65)

for i,x in enumerate(range(-50,int(end)+60,42)):
    g.group=f'HarbourRidges_{i:03d}'
    g.mountain((x,102.,bank_height(x)-3.),(33.,22.,11.+5.*sin(i*.7)**2),1000+i)
    g.mountain((x+18.,151.,bank_height(x)-4.),(48.,28.,19.+7.*sin(i*.9)**2),1500+i)

material=bpy.data.materials[0]
for name,(vs,fs,colors) in g.groups.items():
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob)
    mesh.materials.append(material)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Surface');kind=name.split('__')[1]
    for poly,color in zip(mesh.polygons,colors):
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            index=mesh.loops[li].vertex_index;p=vs[index]
            uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][index%4] if kind=='Foliage' else (p[0]*.25,p[1]*.25 if abs(poly.normal.z)>.6 else p[2]*.25)
    bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    if name.startswith('ContinuousBank_') and kind=='Earth':
        down=[face for face in bm.faces if face.normal.z<0.]
        print('BANK_NORMALS',name,'downward',len(down),flush=True)
        bmesh.ops.reverse_faces(bm,faces=down)
    bm.to_mesh(mesh);bm.free()

bpy.context.scene.name='水门 · 连岸城影'
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'水门_连岸城影.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/watergate_grounded.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
(HERE/'watergate_support.json').write_text(json.dumps(support_points),encoding='utf-8')
print('WATERGATE_DEPTH',len(g.groups),'new grounded groups',flush=True)
