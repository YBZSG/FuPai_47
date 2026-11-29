"""永昌水门；日夜两关使用同一套桥拱、水道、停船与登船板。"""
import json
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from night_geometry import NightGeometry
from riverside import plant_clear_of_eaves,river_tree,market,mooring,quay_house,quay_lodge,eaves
from build_sets import PROJECT, route

spans = route(4)
out = PROJECT / 'assets/world/campaign'
water = -10.5
step = .10
bends = [(10,24,.62),(31,43,-.18),(45,59,.78),(64,77,.18),
         (80,93,-.49),(97,107,-.18),(109,117,.54)]

def distance(sec):
    for s in spans:
        if sec*1000 <= s['b']:
            u = (sec*1000-s['a'])/(s['b']-s['a'])
            return s['ax']+(s['bx']-s['ax'])*u
    return spans[-1]['bx']

def level(x):
    for s in spans:
        if x <= s['bx']:
            u = max(0., (x-s['ax'])/(s['bx']-s['ax']))
            return -(s['ay']+(s['by']-s['ay'])*u)*.01
    return -spans[-1]['by']*.01

turns = [(distance(a),distance(b),yaw) for a,b,yaw in bends]
def heading(s):
    previous = 0.
    for a,b,yaw in turns:
        if s < a: break
        if s <= b:
            u=(s-a)/(b-a)
            return previous+(yaw-previous)*u**3*(10+u*(6*u-15))
        previous=yaw
    return previous

samples = [[0.,0.,0.]]
for i in range(1,math.ceil((distance(120)+80)/step)+1):
    h=heading((i-.5)*step)
    samples.append([samples[-1][0]+step*math.cos(h),samples[-1][1]+step*math.sin(h),heading(i*step)])

def place(s,offset):
    f=max(0.,min(len(samples)-1.001,s/step))
    i=int(f)
    x,y,a=[samples[i][k]+(f-i)*(samples[i+1][k]-samples[i][k]) for k in range(3)]
    return x+min(0.,s)-offset*math.sin(a),y+offset*math.cos(a),a

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
g=NightGeometry()
g.groves=[]
anchors={}
def group(name,s):
    g.group=name
    anchors[name]=s

def roof_fire(x, y, ridge, width):
    # The painted coal bed lies 11% above the lower edge of the transparent sheet.
    height = width * 2 / 3
    base = ridge - height * .11
    g.mesh('Fire', [(x-width/2,y,base),(x+width/2,y,base),
                    (x+width/2,y,base+height),(x-width/2,y,base+height)],
           [(0,1,2,3)], 'ffffff')

def strip(kind,a,b,y0,y1,top,bottom,color):
    """A closed bank or deck, including the shadowed side down to the water."""
    n=max(1,math.ceil((b-a)/1.5))
    vs=[];fs=[]
    for i in range(n+1):
        x=a+(b-a)*i/n; z=top(x)
        vs += [(x,y0,z),(x,y1,z),(x,y1,bottom(x)),(x,y0,bottom(x))]
        if i:
            for k in range(4):
                j=(i-1)*4+k; q=(i-1)*4+(k+1)%4
                fs.append((j,j+4,q+4,q))
    fs.extend([(0,1,2,3),(4*n+3,4*n+2,4*n+1,4*n)])
    g.mesh(kind,vs,fs,color)

def arch(cx,y,depth,radius,rise,spring,top,n=24):
    # Wedge-shaped voussoirs run through the span. The spandrel bears on the ring.
    for i in range(n):
        inside=[]; outside=[]
        for j in (i,i+1):
            angle=math.pi*(1.-j/n)
            inner=(cx+radius*math.cos(angle),spring+rise*math.sin(angle))
            outer=(inner[0],inner[1]+.27+.08*math.sin(angle))
            inside.append(inner);outside.append(outer)
        for profile,color in ((inside+outside[::-1],['969a89','aaa994','9ea18c'][i%3]),
                               (outside+[(x,top(x)) for x,z in reversed(outside)],'828c81')):
            v=[(x,yy,z) for yy in (y-depth/2,y+depth/2) for x,z in profile]
            g.mesh('Stone',v,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],color)

rng=random.Random(9126)
landing=distance(118.15)
gate_x=landing+1.18
for index,s in enumerate(spans):
    a,b=s['ax'],s['bx'];x=(a+b)/2
    group(f'Quay_{index:02d}',None)
    bridge=s['kind']=='bridge'
    strip('Floor',a,b,-2.3,2.3,level,lambda t:level(t)-.22,'afb0a3')
    if bridge:
        # One real opening per span, with a shared abutment at either end.
        spring=water+.15
        crown=level(x)-.73
        arch(x,0.,4.38,(b-a)*.43,crown-spring,spring,lambda t:level(t)-.21)
        for lo,hi in ((a,a+(b-a)*.07),(b-(b-a)*.07,b)):
            strip('Stone',lo,hi,-2.2,2.2,lambda t:level(t)-.21,lambda t:water-.55,'7d887e')
        for k in range(3):
            xx=a+k*(b-a)/3
            for yy in (-2.14,2.14):
                # The low near parapet keeps hands and hooves visible in side view.
                h=.29 if yy<0 else .77
                if yy>0 or abs(xx-gate_x)>.89:
                    g.box('Stone',(xx,yy,level(xx)+h*.5),(.19,.22,h),'a2a893')
                    g.box('Stone',(xx,yy,level(xx)+h+.018),(.235,.25,.055),'bdbea6')
                xx2=xx+(b-a)/3
                rails=[(xx,xx2)] if yy>0 else [(xx,min(xx2,gate_x-.89)),(max(xx,gate_x+.89),xx2)]
                for lo,hi in rails:
                    if hi>lo:
                        g.beam('Stone',(lo,yy,level(lo)+h*.66),(hi,yy,level(hi)+h*.66),.055,'959c8d')
    else:
        strip('Stone',a,b,-2.3,4.8,lambda t:level(t)-.22,lambda t:water-.7,'859285')
    if index%2==0:
        group(f'OppositeBank_{index:02d}',None)
        end=spans[min(index+1,len(spans)-1)]['bx']
        strip('Earth',a,end,17.,39.,lambda t:water+1.35,lambda t:water-.85,'8c9a89')
        # A continuous orchard bench rises behind the two rows of plaster houses.
        strip('Earth',a,end,38.9,56.,lambda t:water+1.43+.23*math.sin(t*.063),lambda t:water-.85,'89957e')
        group(f'WaterVillage_{index:02d}',x)
        width=rng.uniform(4.2,7.2); depth=rng.uniform(3.6,5.0)
        hx=x+rng.uniform(-1.4,1.4);hy=22+rng.uniform(0,4);height=rng.uniform(2.8,4.6)
        quay_house(g,hx,hy,water+1.38,width,depth,height)
        face=hy-depth/2-.08
        for side in (-1,1):
            g.window(hx+side*width*.29,face,water+3.,.86,1.06,(index//2+side)%3==0)
        if index%6==2:
            eaves(g,hx,face-.75,water+3.65,width*.91,1.8,.34)
            for side in (-1,1):
                g.beam('DarkWood',(hx+side*width*.39,face-1.36,water+1.35),
                       (hx+side*width*.39,face-1.36,water+3.64),.075)
            g.lantern(hx+width*.27,face-1.28,water+2.60)
        # The stone waterline and the little flights of washing steps join
        # the houses to the river. Both visits use these same footings.
        # The banks between houses form a working waterfront rather than isolated facades.
        bank_top=water+1.36
        group(f'Quayside_{index:02d}',x)
        clear_x=x+(end-x)*.47
        adjoining=min(6.,max(3.6,(end-x)*.41))
        if index%4==0:
            market(g,clear_x,20.1,bank_top,adjoining,'a1815f' if index%8 else '687f79')
            mooring(g,clear_x+adjoining*.62,18.1,bank_top)
        else:
            quay_house(g,clear_x,23.6,bank_top,adjoining,3.8,2.60)
            market(g,clear_x,21.64,bank_top,adjoining*.88,'b29164')
        river_tree(g,x-4.6,43.3+.9*math.sin(index),bank_top,index+2081,'hackberry',1.34)
        river_tree(g,clear_x+adjoining*.52,27.7,bank_top,index+903,'willow',.99)
        # Successive roofs rise toward the foot of the hills. Trees break their ridge lines.
        quay_house(g,x-2.,35.7,bank_top,5.6+.44*(index%3),4.4,3.8)
        if index%4==2: quay_house(g,clear_x-1.3,32.0,bank_top,5.,4.9,3.15)
        for sx in (-1,1):
            g.box('Wall',(clear_x+sx*adjoining*.41,28.3,bank_top+.64),(adjoining*.80,.28,1.28),'adae97')
            eaves(g,clear_x+sx*adjoining*.41,28.3,bank_top+1.28,adjoining*.84,.64,.14)
        group(f'WashSteps_{index:02d}',x)
        for k in range(5):
            g.box('Stone',(x,16.98-k*.34,water+1.19-k*.23),(2.6+.16*k,.44,.35),'92958b')
        for side in (-1,1):
            g.beam('DarkWood',(x+side*1.7,16.3,water-.4),(x+side*1.7,16.3,water+.97),.09)
        for k in range(3):
            xx=x+2.5+k*1.08
            g.rock((xx,16.94-.20*k,water+.22),(1.1,.72,.63),770+index+k)
        if index%6==2:
            g.boat(x-2.5,13.2,water-.12)
        group(f'WaterVillage_{index:02d}',x)
        if index%6==0: quay_house(g,x+5.,32.,water+1.38,5.2,4.2,3.)
        if index%4==0: river_tree(g,x-4.,19.3,water+1.35,index+601,'willow',1.13)
    if not bridge and index%4==1:
        group(f'BoatBuilders_{index:02d}',x)
        g.boat(x,7.3,water-.12)
        if index%8==1:
            g.box('Wood',(x,4.6,water+.36),(4.4,1.2,.24),'826e51')
            for sx in (-1.85,1.85):
                for sy in (-.47,.47):g.beam('Wood',(x+sx,4.6+sy,water-1.),(x+sx,4.6+sy,water+.48),.07)
    if index%6==1:
        group(f'RiverFolds_{index:02d}',x)
        g.mountain((x,72.,water-1.),(32.,13.,10.+3*rng.random()),index+13)
        g.mountain((x+11.,108.,water-2.),(46.,18.,16.+6*rng.random()),index+99)

# The last span has a real far abutment, a road into the fort and a skyline
# ahead of the pursuing camera. These are visible before the final bar.
end=spans[-1]['bx'];z=level(end)
group('FortApproach',None)
strip('Floor',end,end+55,-2.3,2.3,level,lambda t:z-.23,'adae9e')
strip('Stone',end,end+55,-8.,16.,lambda t:z-.24,lambda t:water-.9,'8f9889')
strip('Stone',end-3.75,end,2.3,16.,lambda t:z-.24,lambda t:water-.9,'8f9889')
strip('Earth',end+4,end+58,16.,45.,lambda t:z-.2,lambda t:water-.9,'98a18e')
gateside=end+15
group('FortParade',gateside)
top=z+5.8
arch(gateside,0.,3.6,3.35,3.75,z+.04,lambda t:top)
for side in (-1,1):
    g.box('Stone',(gateside+side*8.3,0,z+2.9),(9.9,3.6,5.8),'858d80')
    for k in range(10):
        g.box('Stone',(gateside+side*(3.64+k*.98),-1.5,top+.30),(.50,.58,.60),'9ba18e')
g.house(gateside,0.,top,7.8,4.3,2.4,True)
# A raised street branches off the bridge. The first building is the ferry
# office, with a real entrance under a timber porch; the fort wall crosses the
# street at end+15 and keeps its own clear strip.
shore_houses=[(.9,8.8,6.25,4.45,2.72,True),(8.4,13.8,4.15,4.1,4.05,False),
              (22.4,12.55,5.55,4.3,3.20,False),(32.2,7.8,6.60,4.65,2.85,True)]
group('ShoreLane',end)
g.box('Stone',(end+16.1,6.0,z-.17),(38.6,8.2,.22),'8b9281')
for start,stop in ((end-3.4,gateside-2.7),(gateside+2.7,end+35.4)):
    g.box('Floor',((start+stop)*.5,4.09,z-.075),(stop-start,3.9,.11),'afb09d')
for i,(offset,yy,w,d,h,porch) in enumerate(shore_houses):
    xx=end+offset
    group(f'FortShore_{i}',end)
    quay_lodge(g,xx,yy,z-.06,w,d,h,porch)
    if i!=1:river_tree(g,xx+1.4,22.2+i%3,z,i+71,'hackberry',.91)
    group(f'NightFire_shore_{i}',end)
    roof_fire(xx-w*.19,yy,z-.06+.36+h+.32*d+.10,2.75+.23*i)
group('FortHorizon',end+32)
g.mountain((end+54,16.,water-.65),(29.,32.,12.),1901)
g.mountain((end+66,48.,water-.65),(37.,31.,18.),1902)

# A lower landing under the final bridge is the boat seen on both visits.
group('ReturningFerry',landing)
g.boat(landing,-5.40,water-.12)
rim=level(gate_x)
g.box('Floor',(gate_x,-2.79,rim-.085),(1.70,1.22,.17),'87775b')
g.box('Floor',(landing+1.40,-4.10,water+.55),(1.48,1.16,.22),'82775d')
for xx in (gate_x-.65,gate_x+.65):
    g.beam('Wood',(xx,-2.08,rim-1.06),(xx,-3.29,rim-.16),.09,'6a624e')
    g.beam('Wood',(xx,-4.03,water-.65),(xx,-4.03,water+.45),.10,'625c48')
# Feet meet the planked stern, clear of the arched canopy and of the gunwale.
g.box('Floor',(landing+1.52,-5.36,water+.156),(1.05,1.22,.10),'8b795b')

# Three views of the fortress follow the river; the last landing serves both endings.
for n,sec in enumerate((24.,52.,114.)):
    x=distance(sec)+3.; y=13.5; spring=water+.6; top=water+6.
    group(f'FortGate_{n}',x)
    arch(x,y,3.3,2.65,3.05,spring,lambda t:top)
    for side in (-1,1):
        g.box('Stone',(x+side*6.,y,(top+water-.8)/2),(6.7,3.3,top-water+.8),'899285')
        for k in range(7):
            g.box('Stone',(x+side*(3.+k*.94),y-1.34,top+.32),(.51,.56,.68),'9ca18d')
    g.house(x,y,top,5.85,3.25,2.05,True)
    g.boat(x-2.,y-4.2,water-.12)
    # Board just above the hull's floor. No steps end in mid-air over the river.
    g.box('Wood',(x-4.5,y-4.25,water+.21),(2.9,1.1,.28),'847456')
    for k in range(9):
        g.box('Stone',(x-5.3,y-2.9+k*.37,water+.23+k*.15),(2.1,.41,.27),'a5a78e')
    g.beam('Wood',(x-4.2,y-4.1,water+.37),(x-2.92,y-4.1,water+.30),.16,'a08d67')
    # Distant fire belongs to the night visit. Warm sparks sit on the roof ridge.
    for k in range(3):
        xx=x+8.+k*3.5; yy=24.+k%2*3
        group(f'BeaconRoof_{n}_{k}',x)
        g.house(xx,yy,water+1.35,3.7,3.1,2.55)
        group(f'NightFire_{n}_{k}',x)
        roof_fire(xx,yy,water+1.35+2.55+.80,2.85+.29*((n+k)%3))

# Dress the approaching ferry and shore opening at the same landmarks in both visits.
group('FerryFurniture',landing)
for dx in (-.82,-.30,.20,.71):
    vs=[]
    for j in range(14):
        a=math.pi*j/13
        yy=-5.40+.68*math.cos(a); zz=water+.33+.68*math.sin(a)
        vs.extend([(landing+dx-.028,yy,zz),(landing+dx+.028,yy,zz)])
    g.mesh('Wicker',vs,[(j*2,j*2+1,j*2+3,j*2+2) for j in range(13)],'796045')
for dx in (-.64,-.30):
    g.beam('Wood',(landing+dx,-4.9,water+.30),(landing+dx-1.12,-4.27,water+.05),.029,'805f44')

group('RiverSurface',None)
g.mesh('Water',[(-500.,-480.,water),(890.,-480.,water),(890.,560.,water),(-500.,560.,water)],[(0,1,2,3)],'97aca1')
mat=bpy.data.materials.new('水门 · 石青淡赭');mat.use_nodes=True
shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
mat.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color']);shader.inputs['Roughness'].default_value=1.
embers=bpy.data.materials.new('屋脊 · 暗火与烟');embers.use_nodes=True
fire_paint=embers.node_tree.nodes.new('ShaderNodeTexImage')
fire_paint.image=bpy.data.images.load(str(PROJECT/'assets/art/campaign/harbour_embers.png'))
fire_paint.image.pack()
fire_surface=next(n for n in embers.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
embers.node_tree.links.new(fire_paint.outputs['Color'],fire_surface.inputs['Base Color'])
embers.node_tree.links.new(fire_paint.outputs['Alpha'],fire_surface.inputs['Alpha'])
for name,(vs,fs,colors) in g.groups.items():
    group_name,kind=name.split('__')
    a=anchors[group_name]
    if group_name=='RiverSurface':
        world=vs
    elif a is None:
        world=[(*place(x,y)[:2],z) for x,y,z in vs]
    else:
        px,py,angle=place(a,0.)
        if group_name=='FortParade':angle+=math.pi*.5
        c=math.cos(angle);s=math.sin(angle)
        world=[(px+(x-a)*c-y*s,py+(x-a)*s+y*c,z) for x,y,z in vs]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(world,[],fs);mesh.update()
    obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj);mesh.materials.append(embers if kind=='Fire' else mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Brush')
    for face,color in zip(mesh.polygons,colors):
        rgba=tuple(int(color[i:i+2],16)/255. for i in (0,2,4))+(1.,)
        face.use_smooth=kind in ('Distant','Bark','TreeInk')
        for li in face.loop_indices:
            ink.data[li].color_srgb=rgba
            vi=mesh.loops[li].vertex_index;xx,yy,zz=vs[vi]
            if kind=='Fire': uv.data[li].uv=((0,0),(1,0),(1,1),(0,1))[vi%4]
            elif kind in ('Foliage','WillowSpray','BroadSpray','PineSpray'): uv.data[li].uv=((0,1),(1,1),(1,0),(0,0))[vi%4]
            else: uv.data[li].uv=(xx*.31,(yy if abs(face.normal.z)>.55 else zz)*.28)
    if mesh.validate(): raise ValueError('Invalid mesh '+name)

plant_clear_of_eaves(g,water)

def node(name,xyz):
    obj=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(obj);obj.location=xyz
for n,sec in enumerate((24.,52.,114.)):
    s=distance(sec)+3.;x,y,a=place(s,0.)
    for label,xx,yy,zz in [('Bank',-5.3,13.45,water+1.58),('Pier',-4.55,9.4,water+.38),('Bow',-3.50,9.3,water+.31)]:
        node(f'{label}{n}',(x+xx*math.cos(a)-yy*math.sin(a),y+xx*math.sin(a)+yy*math.cos(a),zz))
px,py,a=place(landing,0.)
for label,xx,yy,zz in [('UpperStep',1.18,-3.12,rim),('LowerStep',1.40,-4.10,water+.66),
                        ('FerryDeck',1.33,-5.05,water+.206),('BoatHand',1.70,-5.80,water+.206)]:
    node(label,(px+xx*math.cos(a)-yy*math.sin(a),py+xx*math.sin(a)+yy*math.cos(a),zz))
bpy.context.scene.name='永昌水门 · 石拱与渡船'
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'永昌水门_石桥与返舟.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/'harbour.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
(out/'harbour_path.json').write_text(json.dumps({'step':step,'samples':[[round(v,6) for v in row] for row in samples]},separators=(',',':')),encoding='utf-8')
print('HARBOUR',len(g.groups),'meshes',len(samples),'route samples',flush=True)
