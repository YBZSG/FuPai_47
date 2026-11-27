"""Art-directed bridge encounter. Real geometry, one editable Blender source.
The exact route surface is shared with the game's authored contact positions.
"""
import sys,json,random
from pathlib import Path
from math import sin,cos,pi
import bpy
from mathutils import Vector
P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from bridge_master import DetailedGeometry
import build_sets as base
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
g=DetailedGeometry();rng=random.Random(4281)
route=base.route(1)
water=-8.80

def height(x):
    for s in route:
        if x<s['bx']:
            t=max(0,min(1,(x-s['ax'])/(s['bx']-s['ax'])))
            return -(s['ay']+(s['by']-s['ay'])*t)*.01
    return -route[-1]['by']*.01

def trunk(name,points,radii):
    vs=[];fs=[];n=16
    for k,p in enumerate(points):
        c=Vector(p)
        d=Vector(points[min(k+1,len(points)-1)])-Vector(points[max(k-1,0)])
        d.normalize();u=d.cross(Vector((0,1,0))).normalized();v=d.cross(u)
        for j in range(n):
            a=j*2*pi/n;r=radii[k]*(1+.07*sin(j*2.7+k*.36))
            vs.append(tuple(c+(u*cos(a)+v*sin(a))*r))
            if k:fs.append(((k-1)*n+j,(k-1)*n+(j+1)%n,k*n+(j+1)%n,k*n+j))
    g.mesh('DarkWood',vs,fs,'484b37')

# River runs through the entire composition; far shore supports every house.
g.group='River'
g.box('Water',(103,0,water-.04),(210,80,.08))
for i in range(17):
    x=34+i*6
    g.group=f'Shore_{i:02d}'
    g.rock((x,14.,water-.7),(4.6,6.,1.65),i,'Earth')
    for j in range(3):
        g.rock((x-1.7+j*1.5,8.2+.5*sin(i),water-.25),(1.2,.75,.9),i*3+j,'Stone')
    for row in range(4):
        for k in range(8):
            g.box('Stone',(x-2.8+k*.78+(.34 if row%2 else 0),9.3,water+.12+row*.38),(.74,.68,.35),['94967d','8e927b','a4a58b'][(k+row)%3])
    # Submerged small shelves and ivy pockets interrupt the retaining wall.
    if i%2==0:
        g.foliage((x+1.,9.1,water+1.65),1.3,.48,.22)
        for k in range(4):g.rock((x+1.+k*.19,8.6,water+.2),(.25,.28,.30),i+k,'Earth')

# A structurally legible timber bridge, pegged plank deck on stone footings.
for i in range(149):
    x=48+i*.48;z=height(x);g.group=f'Bridge_{i//10:02d}'
    g.box('Wood',(x,0,z-.105),(.46,3.25,.21),['7e7155','837758','746b50','8b7c5c'][i%4])
    for sy in (-1.22,1.22):
        g.beam('DarkWood',(x-.014,sy,z+.005),(x+.014,sy,z+.005),.018,'45483a')
    if i%5==0:
        for sy in (-1.48,1.48):
            g.beam('DarkWood',(x,sy,z-.40),(x,sy,z+.68),.10)
            g.box('Wood',(x,sy,z+.70),(.25,.26,.12),'8f805f')
            g.box('DarkWood',(x,sy,z-.04),(.24,.25,.12),'444a3b')
        end=x+2.4;zz=height(end)
        for sy in (-1.48,1.48):
            # Foreground rail is lower, leaving torso and the input cue readable.
            rail=.42 if sy<0 else .55
            g.beam('Wood',(x,sy,z+rail),(end,sy,zz+rail),.055,'8d7a59')
    if i%10==0:
        for sy in (-1.05,1.05):
            g.beam('DarkWood',(x,sy,water+.1),(x,sy,z-.15),.18)
            for row in range(3):g.box('Stone',(x,sy,water+.1+row*.27),(.63-row*.07,.66-row*.07,.29),'8c917c')
        g.beam('DarkWood',(x,-1.55,z-.30),(x,1.55,z-.30),.16)
        g.beam('Wood',(x,-1.2,water+.9),(x,1.2,z-.32),.065)
        g.beam('Wood',(x,1.2,water+.9),(x,-1.2,z-.32),.065)
    if i<148:
        for sy in (-1.22,1.22):g.beam('DarkWood',(x,sy,z-.32),(x+.48,sy,height(x+.48)-.32),.16)

# The far bridge abutment opens into a grain yard. Its walkable surface uses
# the very same height samples as the music route, through the first pole push.
for i in range(65):
    x=119.20+i*.8;end=x+.8;z=height(x);zz=height(end)
    g.group=f'GrainYard_{i//8:02d}'
    bottom=water-1.4
    vertices=[(x,-3.2,z),(end,-3.2,zz),(end,5.5,zz),(x,5.5,z),
              (x,-3.2,bottom),(end,-3.2,bottom),(end,5.5,bottom),(x,5.5,bottom)]
    g.mesh('Floor',vertices,[(0,1,2,3),(5,4,7,6),(0,4,5,1),(3,2,6,7)],'a8a78f')
    if i%4==0:
        for sy in (-3.2,5.5):
            g.rock((x,sy,z-.75),(1.35,.8,.9),920+i,'Stone')
    if i%3==0:
        # Broad stepping slabs, with seams kept away from the central run line.
        g.box('Stone',(x,3.6,z+.018),(.72,1.3,.035),'b1af98')

g.group='GrainHall'
g.house(136,9.5,height(136)-.1,12.,6.,3.4,True)
g.roof(136,5.6,height(136)+2.3,10.,2.0,.5)
for xx in (132,140):
    g.beam('DarkWood',(xx,4.8,height(xx)),(xx,4.8,height(136)+2.35),.105)
for i in range(15):
    x=130.3+(i%5)*.61;y=6.1+(i//5)*.54;z=height(136)+.32
    g.ellipsoid('Sack',(x,y,z),(.38,.32,.36))
    g.beam('Rope',(x-.22,y,z+.20),(x+.22,y,z+.22),.013,'635943')
g.group='GrainCart'
g.box('Wood',(145,3.6,height(145)+.48),(2.4,1.3,.12),'8a795b')
for sy in (3.0,4.2):
    # Open spoked wheels remain readable as a pair of dark rings.
    for k in range(16):
        a=k*pi/8;b=(k+1)*pi/8
        g.beam('DarkWood',(145+.44*cos(a),sy,height(145)+.46+.44*sin(a)),(145+.44*cos(b),sy,height(145)+.46+.44*sin(b)),.034)
    for k in range(4):
        a=k*pi/4
        g.beam('Wood',(145-.42*cos(a),sy,height(145)+.46-.42*sin(a)),(145+.42*cos(a),sy,height(145)+.46+.42*sin(a)),.024)
for sy in (3.1,4.1):g.beam('Wood',(144,sy,height(145)+.45),(141.6,sy,height(145)+.80),.045)
for k in range(4):g.ellipsoid('Sack',(144.4+(k%2)*.65,3.3+(k//2)*.55,height(145)+.78),(.44,.32,.30))
g.group='YardWillow'
g.rock((124,5.6,height(124)-.55),(1.8,1.3,.7),321,'Earth')
g.tree(124,5.6,height(124)-.15,932,True)
g.group='SideCourt'
g.house(155,12.,height(155)-.25,7.,5.,3.1)
g.tree(153,6.8,height(153)-.3,193)

# Village blocks have individual widths, setbacks, tiers and roof silhouettes.
houses=[(49,17,5.4,4.7,2.8,False),(57,14,5.0,4.0,2.7,False),(64,18,6.1,5.5,3.2,True),
        (72,13.2,5.6,4.4,2.8,True),(79,16,6.0,4.8,3.0,False),(87,14.2,5.1,4.5,2.7,True),
        (94,18,6.4,5.2,3.0,True),(102,13.5,5.0,4.4,2.8,False),(110,16,5.7,4.8,3.1,True)]
for i,(x,y,w,d,h,storey) in enumerate(houses):
    g.group=f'Home_{i:02d}'
    floor=water+1.35+(1.3 if i in (2,4,6) else 0)
    for k in range(5):g.box('Stone',(x,y-d/2-1.8+k*.30,floor-.8+k*.16),(w*.50,.36,.18),'a5a58b')
    g.house(x,y,floor,w,d,h,False)
    if storey:
        g.house(x+.18,y+.18,floor+h+.70,w*.92,d*.94,h*.85,True)
        balcony=floor+h+.72
        g.box('Wood',(x,y-d*.56,balcony),(w*.98,1.,.15),'817357')
        for k in range(13):
            xx=x-w*.46+k*w*.92/12
            g.beam('Wood',(xx,y-d*.68,balcony),(xx,y-d*.68,balcony+.68),.023)
        g.beam('DarkWood',(x-w*.48,y-d*.68,balcony+.68),(x+w*.48,y-d*.68,balcony+.68),.045)
        for side in (-1,1):g.beam('Wood',(x+side*w*.40,y-d/2,floor+.25),(x+side*w*.40,y-d*.68,balcony-.10),.065)
    if i%2==0:
        for k in range(5):g.ellipsoid('Sack',(x-1.0+k*.43,y-d/2-.70,floor+.25),(.31,.25,.28))
        g.beam('Wood',(x-1.6,y-d/2-.60,floor+.53),(x+1.5,y-d/2-.60,floor+.53),.023)
    g.tree(x+w*.62,y+1.,floor-1.,540+i,i%2==0)

# Stepped distant roofs sit on a second bank, separated by a quiet wash of air.
for i in range(13):
    x=28+i*8;g.group=f'FarHome_{i:02d}'
    level=water+2.4+2.2*sin(i*.6)**2
    g.rock((x,30.,water),(6.,8.,level-water),500+i,'Earth')
    g.house(x,30.,level,5.5+i%3,4.5,3.1+i%2*.65)
    if i%2==0:g.tree(x+4.,29.,level-1.,800+i)
for i in range(7):
    g.group=f'Mountain_{i}'
    g.mountain((25+i*18,64.,water-5),(28,15,15.+i%3*2),200+i)
    g.mountain((40+i*22,100.,water-5),(34,20,23.+i%3*3),600+i)

# Near pine creates a deliberate frame instead of repeating small decorative trees.
g.group='ForegroundPine'
g.rock((56,-5.,water-.7),(5.,3.5,3.3),99,'Cliff')
trunk('Pine',[(55,-5,water+1),(54.8,-5.1,water+2.5),(55.1,-5.1,water+4.0),(56.0,-5.0,water+5.7),(57.5,-4.7,water+6.8),(59.0,-4.4,water+7.5)],[.67,.59,.49,.37,.26,.12])
for i in range(8):
    t=i/7;start=(56+t*2.6,-4.8+t*.4,water+5.7+t*1.8)
    end=(start[0]+(3.5 if i%2 else -2.8),start[1]+(2.4 if i%3 else -1.7),start[2]+.25)
    mid=tuple(a+(b-a)*.55 for a,b in zip(start,end))
    trunk('Bough',[start,mid,end],[.15,.095,.025])
    for j in range(3):
        at=Vector(mid).lerp(Vector(end),j*.48)
        g.foliage(tuple(at+Vector((.4,0,.18))),3.1,1.20,.25*i)
for i in range(5):
    a=i*1.6
    trunk('Root',[(55,-5,water+1.7),(55+cos(a)*1.4,-5+sin(a)*1.3,water+1.1),(55+cos(a)*2.3,-5+sin(a)*2,water+.6)],[.27,.15,.025])
g.group='QuayBoat'
g.boat(79,4.3,water+.08)
g.boat(99,6.0,water+.08)
for x in (76,91):
    zz=water+1.25
    g.group='Landing_'+str(x)
    for k in range(7):g.box('Stone',(x,8.3-k*.34,zz-k*.16),(2.6,.40,.21),'a6a58b')
    g.beam('Wood',(x+1.3,6.0,water),(x+1.3,6.,water+1.5),.08)
    for k in range(3):g.ellipsoid('Sack',(x-.8+k*.65,9.,zz+.28),(.38,.30,.32))

mat=bpy.data.materials.new('Ink pigments');mat.use_nodes=True
shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
mat.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color']);shader.inputs['Roughness'].default_value=.86
for name,(vs,fs,colors) in g.groups.items():
    # Open a quiet river interval between the duel and the village silhouette.
    if name.startswith(('Shore_','Home_','FarHome_','Landing_')):
        vs=[(x,y+10.,z) for x,y,z in vs]
    if name.startswith('ForegroundPine'):
        vs=[(x,y+7.,z+max(0.,z-water-3.)*.20) for x,y,z in vs]
    data=bpy.data.meshes.new(name);data.from_pydata(vs,[],fs);data.update()
    ob=bpy.data.objects.new(name,data);bpy.context.scene.collection.objects.link(ob);data.materials.append(mat)
    ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');data.color_attributes.active_color=ink
    uv=data.uv_layers.new(name='Leaf') if name.endswith('__Foliage') else None
    for poly,color in zip(data.polygons,colors):
        poly.use_smooth=name.endswith('__Distant') or name.startswith('ForegroundPine__DarkWood')
        rgb=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgb
            if uv:uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][data.loops[li].vertex_index%4]
    if name.startswith('Bridge_') and name.endswith('__Wood'):
        bevel=ob.modifiers.new('Worn plank edges','BEVEL');bevel.width=.016;bevel.segments=2
        bpy.context.view_layer.objects.active=ob
        bpy.ops.object.modifier_apply(modifier=bevel.name)
bpy.context.scene.name='桥头 · 暖光村渡'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'桥头_精细场景.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/bridge_feature.glb'),export_vertex_color='ACTIVE',
    export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('BRIDGE_FEATURE',len(g.groups),sum(len(v[0]) for v in g.groups.values()))
