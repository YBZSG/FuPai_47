"""Build the grounded riverbank, pine terraces and secondary mountain folds of the bamboo creek."""
import csv
import math
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = HERE.parent / '竹溪三维原景.blend'
TREES = HERE.parent / 'astra/creek_environment/revision_03/tree_support.csv'
water = -.09
rng = Random(599262)
bpy.ops.wm.read_factory_settings(use_empty=True)
names = ['InkMountain', 'ShaleBanks', 'BambooBanks', 'PavilionIsle', 'FordPavilion']
with bpy.data.libraries.load(str(SOURCE), link=False) as (src, dst):
    dst.objects = names
for ob in dst.objects:
    bpy.context.collection.objects.link(ob)
bpy.context.view_layer.update()
mountain, bank, bamboo, isle, pavilion = dst.objects


def height(x, y):
    return mountain.ray_cast((x, y, 100), (0, 0, -1))[1].z


class Part:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def face(self, vertices, faces, colors):
        i = len(self.v)
        self.v.extend(vertices)
        self.f.extend(tuple(i+j for j in face) for face in faces)
        self.c.extend(colors)

    def object(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        mesh.update()
        ink = mesh.color_attributes.new(name='Ink', type='BYTE_COLOR', domain='CORNER')
        mesh.color_attributes.active_color = ink
        for poly, value in zip(mesh.polygons, self.c):
            c = tuple(int(value[j:j+2], 16)/255. for j in (0, 2, 4)) + (1.,)
            for i in poly.loop_indices:
                ink.data[i].color_srgb = c
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


# The original nine-sided stone skirts stop halfway down the downhill face
# on steep slopes. Retain every upper ring, UV and silhouette above the foot.
raised = []
for start in range(0, len(bank.data.vertices), 36):
    rock = bank.data.vertices[start:start+36]
    center = sum((v.co for v in rock),Vector())/36
    ground = height(center.x,center.y)
    heights = [height(v.co.x,v.co.y) for v in rock]
    raised.extend(v.co.z-max(water,h) for v,h in zip(rock[:9],heights[:9]))
    if ground>.30:
        # Dry shale follows the grade. A small, isolated high chip reads as a
        # hanging dark fleck; set that sub-metre chip entirely into its slope.
        radius=max((v.co.xy-center.xy).length for v in rock)
        sink=.14+.07*radius
        if ground>1.0 and radius<1.08:
            sink=max(v.co.z-h for v,h in zip(rock,heights))+.09
        for v,h in zip(rock,heights):
            v.co.z += min(1.,ground-.30)*(.69*(h-ground)-sink)
    for v,h in zip(rock[:9],heights[:9]):
        v.co.z=min(v.co.z,max(water-.35,h-.10))
bank.name = 'SeatedShaleBanks'

# The older bamboo on the opposite bank was laid out against an analytic
# slope. Seat its lowest stem rings on the final, triangulated mountain.
bamboo_before = []
for start in range(0, len(bamboo.data.vertices), 138):
    for v in bamboo.data.vertices[start:start+5]:
        ground = height(v.co.x, v.co.y)
        bamboo_before.append(v.co.z-ground)
        v.co.z = ground-.085
bamboo.name = 'SeatedBambooBanks'

# Follow the real contour on each shore. The terrace is level across its
# walking-width shoulder, with a broken lip and a submerged foot at the bend.
apron = Part()
for side, first, last, phase in [(-1,8,37,.7), (-1,41,87,2.3), (-1,89,103,4.1),
                                  (1,17,44,1.2), (1,50,79,3.7), (1,80,106,5.3)]:
    rows = math.ceil((last-first)/1.25)
    vertices=[]; faces=[]; colors=[]
    for j in range(rows+1):
        t=j/rows; y=first+t*(last-first)
        extent=max(0.,math.sin(math.pi*t))**.55
        contour_z=.63+.19*math.sin(y*.20+phase)+.15*math.cos(y*.47)
        lo,hi=0.,38.
        for k in range(19):
            x=(lo+hi)*.5
            if height(x*side,y)>contour_z: hi=x
            else: lo=x
        origin=lo*side
        reach=(1.45+.42*math.sin(y*.51+phase)+.16*math.sin(y*1.34))*extent
        for offset, lift in [(1.15,-.11),(.22,.07),(-reach*.48,.03),(-reach*.84,-.12),(-reach,-.43),(-reach*.85,-1.03)]:
            x=origin+side*offset
            ground=height(x,y)
            if offset>0:
                z=ground+lift*extent-.035*(1-extent)
            elif lift<-.9:
                z=min(ground-.12,water-.26)
            else:
                z=min(contour_z+lift,ground+extent*(contour_z-ground+lift))-.05*(1-extent)
            vertices.append((x,y,z))
        if j:
            for k, color in enumerate(('879078','939782','91947e','737f6d','677565')):
                a=(j-1)*6+k
                f=(a,a+1,a+7,a+6)
                faces.append(f if side<0 else f[::-1]);colors.append(color)
    apron.face(vertices,faces,colors)
 
# Pine shoulders cut across the fall line. The upper face meets the existing
# rooted shaft, the broken front face runs downhill into the mountain.
roots = Part()
tree_count=0
rows=list(csv.DictReader(TREES.open(encoding='utf-8-sig')))
for row in rows:
    x,y = float(row['blender_x']),float(row['blender_y'])
    if row['ground']!='InkMountain' or not 2<y<130 or abs(x)>42: continue
    z=height(x,y)
    if z<.28: continue
    tree_count+=1
    gx=(height(x+.3,y)-height(x-.3,y))/.6
    gy=(height(x,y+.3)-height(x,y-.3))/.6
    down=Vector((-gx,-gy))
    down.normalize()
    lateral=Vector((down.y,-down.x))
    width=rng.uniform(2.0,4.3);depth=rng.uniform(1.30,2.0)
    rad=[rng.uniform(.85,1.12) for _ in range(13)]
    verts=[]
    for ring, scale in enumerate((.18,.61,.92,1.18,1.42)):
        for k in range(13):
            a=k*2*math.pi/13
            d=math.sin(a)*depth*rad[k]*scale
            dp=lateral*(math.cos(a)*width*rad[k]*scale)+down*d
            xx,yy=x+dp.x,y+dp.y
            g=height(xx,yy)
            shelf=z-.17*d+.035*math.sin(a*3)*scale
            # On the upslope side it disappears into the host mountain.
            lip=min(shelf,g+.79)
            zz=[z-.010,lip+.018,lip-.075,.50*lip+.50*g-.10,min(g-.13,lip-.32)][ring]
            verts.append((xx,yy,zz))
    faces=[tuple(range(13))];colors=['858c6f']
    for j in range(4):
        for k in range(13):
            a=j*13+k; b=j*13+(k+1)%13
            faces.append((a,a+13,b+13,b))
            colors.append(('899074','899177','78826b','647461')[j])
    roots.face(verts,faces,colors)

# Clumps of berry scrub and creeping juniper grow along the stony shelves.
# Each crown rises directly from the relief below it, even on a steep face.
scrub=Part()
def shrub(x,y,r):
    # Two crooked fans sprout from the same patch. Laying the whole leaf on the
    # local slope would turn a shrub into a vertical disc on the steeper bank.
    for angle in (rng.uniform(0,math.pi),rng.uniform(math.pi,2*math.pi)):
        u=Vector((math.cos(angle),math.sin(angle)))
        across=Vector((-u.y,u.x))
        z=height(x,y)
        vertices=[]
        for v in (0.,.5,1.):
            for t in (-1.,0.,1.):
                p=u*(r*t)+across*(r*(.17*(1.-t*t)+.14*v))
                xx=x+p.x; yy=y+p.y
                base=min(z,height(xx,yy))-.18*r
                top=z+r*(.57+.21*(1.-t*t)+.12*t)
                vertices.append((xx,yy,base*(1.-v)+top*v))
        fs=((0,1,4,3),(1,2,5,4),(3,4,7,6),(4,5,8,7))
        scrub.face(vertices,fs,['73836a']*4)
for row in rows:
    x,y=float(row['blender_x']),float(row['blender_y'])
    if row['ground']!='InkMountain' or not 0.<y<130 or abs(x)>44: continue
    for j in range(rng.randint(3,7)):
        xx=x+rng.uniform(-2.2,2.2);yy=y+rng.uniform(-3.1,3.1)
        if height(xx,yy)>.20:
            shrub(xx,yy,rng.uniform(.58,1.32))
for j in range(155):
    side=rng.choice((-1,1)); y=rng.uniform(22,119)
    # A broken strip between dry land and the water; dense around the bends.
    if math.sin(y*.24+side*.7)+math.cos(y*.13)<-.38: continue
    lo,hi=0.,37.
    target=rng.uniform(.85,3.7)
    for k in range(15):
        x=(lo+hi)*.5
        if height(x*side,y)>target: hi=x
        else: lo=x
    for k in range(rng.randint(2,5)):
        xx=lo*side+rng.uniform(-1.2,1.2);yy=y+rng.uniform(-2,2)
        if height(xx,yy)>.10: shrub(xx,yy,rng.uniform(.45,1.15))

# A nearer spur frames the pavilion from behind the left abutment. A second
# one emerges from the far right wall, separated by a low, mist-filled saddle.
ridges = Part()
for left,right,cy,depth,rise,phase in [(-35,-5,87.,5.7,4.0,.7),(-10,39,108.,8.1,6.7,2.8)]:
    vertices=[]; faces=[];colors=[]
    steps=42
    for j in range(steps+1):
        t=j/steps
        envelope=max(0.,math.sin(math.pi*t))**.73
        x=left+(right-left)*t
        spine=cy+2.9*math.sin(t*4.8+phase)+.85*math.sin(t*12.8+.5*phase)
        curve=(.84+.19*math.sin(t*10.5+phase)+.13*math.sin(t*19.2))*rise
        for across,profile in ((-1,0),(-.68,.16),(-.45,.36),(-.28,.70),(-.17,.78),(0,1.),(.21,.85),(.57,.48),(1.,0)):
            yy=spine+depth*across
            g=height(x,yy)
            zz=g+envelope*profile*curve-.18
            vertices.append((x,yy,zz))
        if j:
            for k,col in enumerate(('677d70','768a78','7b907c','6f8574','83967f','9ba995','94a28b','98a48f')):
                a=(j-1)*9+k
                faces.append((a,a+9,a+10,a+1));colors.append(col)
    ridges.face(vertices,faces,colors)

# Four dressed bases extend from the island stone to the actual lowest post
# ring. The island and post heights differ across its sloping shoulders.
footings=Part()
for start in (36,60,88,116):
    v=pavilion.data.vertices[start].co
    # The complete foot ring is selected by height and distance, independently of export ordering.
    ring=[p.co for p in pavilion.data.vertices if abs(p.co.z-v.z)<.001 and (p.co.xy-v.xy).length<.26]
    cx=sum(p.x for p in ring)/len(ring);cy=sum(p.y for p in ring)/len(ring)
    top=v.z+pavilion.location.z+.065
    verts=[]
    for j,w in enumerate((.22,.22,.18)):
        for dx,dy in ((-w,-w),(w,-w),(w,w),(-w,w)):
            xx,yy=cx+dx,cy+dy
            ok,hit,_,_=isle.ray_cast((xx,yy,30),(0,0,-1))
            assert ok
            verts.append((xx,yy,hit.z-.10 if j==0 else top-.075 if j==1 else top))
    fs=[(8,9,10,11)]+[(j*4+i,j*4+(i+1)%4,j*4+(i+1)%4+4,j*4+i+4) for j in range(2) for i in range(4)]
    footings.face(verts,fs,['969b84']+['747e6b']*4+['89917c']*4)

parts=[bank,bamboo,apron.object('BankBenches'),roots.object('PineLedges'),ridges.object('DistantSpurs'),
       footings.object('PavilionFootings')]
leaves=scrub.object('BankScrub')
uv=leaves.data.uv_layers.new(name='BranchInk')
for poly in leaves.data.polygons:
    for loop in poly.loop_indices:
        idx=leaves.data.loops[loop].vertex_index%9
        uv.data[loop].uv=(.5*(idx%3),.5*(idx//3))
leafmat=bpy.data.materials.new('Creek shrub wash');leafmat.use_nodes=True
t=leafmat.node_tree.nodes.new('ShaderNodeTexImage')
t.image=bpy.data.images.load(str(ROOT/'assets/art/creek_pine_bough.png'));t.image.pack()
bs=leafmat.node_tree.nodes.get('Principled BSDF')
leafmat.node_tree.links.new(t.outputs['Color'],bs.inputs['Base Color'])
leafmat.node_tree.links.new(t.outputs['Alpha'],bs.inputs['Alpha'])
leaves.data.materials.append(leafmat);parts.append(leaves)
mountain.name = 'ContinuousMountain'
parts.append(mountain)
for poly in mountain.data.polygons:
    poly.use_smooth = True
for name in ('DistantSpurs','PineLedges'):
    for poly in bpy.data.objects[name].data.polygons:
        # Keep the undercut outer lip of each pine ledge as a rock edge.
        poly.use_smooth = name=='DistantSpurs' or poly.index % 53 < 27
for obj in (isle,pavilion):
    bpy.data.objects.remove(obj,do_unlink=True)
for obj in parts:
    obj.select_set(True)
    if not obj.data.materials:
        mat=bpy.data.materials.get('Creek ink') or bpy.data.materials.new('Creek ink')
        if not mat.use_nodes:
            mat.use_nodes=True
            tint=mat.node_tree.nodes.new('ShaderNodeVertexColor');tint.layer_name='Ink'
            mat.node_tree.links.new(tint.outputs['Color'],mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
        obj.data.materials.append(mat)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'竹溪_山脊与河岸.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(ROOT/'assets/world/creek_slopes.glb'),use_selection=True,export_materials='NONE',
                          export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_animations=False)
print('SLOPES',tree_count,'pine ledges,',len(raised),'stone skirt vertices; max previous exposure',max(raised),
      'old bamboo max gap',max(bamboo_before))
