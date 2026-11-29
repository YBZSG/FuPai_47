"""River terraces, masonry abutments and the street reached through the village gate."""
from math import ceil, cos, pi, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bridge_path
from riverside import plant_clear_of_eaves,river_tree,market,mooring
from build_sets import Geometry, PROJECT, route

spans = route(1)
water = -10.6
g = Geometry()
g.groves=[]


def height(x):
    for s in spans:
        if x <= s['bx']:
            t = max(0., (x-s['ax'])/(s['bx']-s['ax']))
            return -.01*(s['ay']+(s['by']-s['ay'])*t)
    return -.01*spans[-1]['by']


def shelf_z(x):
    for s in spans:
        if s['ax'] <= x < s['bx'] and s['kind']=='roof':
            return max(water+.12, min(-s['ay']*.01,-s['by']*.01)-4.8)
    return height(x)


def bank(a,b,near,far,floor):
    # A high inner terrace, an uneven flood bench and a submerged toe. All
    # strips share their edge vertices; the last row wraps around each bridgehead.
    count=ceil((b-a)/1.8)
    xrows=[a+(b-a)*i/count for i in range(count+1)]
    xrows=sorted(set(xrows+[s['ax'] for s in spans if a<s['ax']<b]))
    sections=[]
    for x in xrows:
        z=floor(x)
        ebb=sin(.29*x)+.72*sin(.67*x+.6)
        left=near-2.7-.58*ebb
        right=far+3.9+.85*ebb
        row=[(near+.12,z-.06),(near-1.15,z-.09),(left,z-.22),
             (left-2.8-.48*ebb,water+(z-water)*.78),(left-5.5-.40*ebb,water+(z-water)*.41),
             (left-7.8-.72*ebb,water+.16),(left-9.4,water-.85)]
        back=[(far-.12,z-.06),(far+1.7,z-.09),(right,z-.25),
              (right+3.9+.33*ebb,water+(z-water)*.73),(right+6.3+.48*ebb,water+(z-water)*.38),
              (right+8.5+.64*ebb,water+.13),(right+10.1,water-.85)]
        sections.append((x,row,back))
    for which in (1,2):
        vs=[(entry[0],y,z) for entry in sections for y,z in entry[which]]
        fs=[(7*i+k,7*i+7+k,7*i+8+k,7*i+k+1) for i in range(len(sections)-1) for k in range(6)]
        if which==1: fs=[tuple(reversed(f)) for f in fs]
        g.mesh('Earth',vs,fs,'95a083')


def abutment(x,direction):
    z=height(x)
    # The recessed centre gives the deck a seat. Splayed wings slope out into the river.
    for side in (-1,1):
        inner=side*1.64
        vs=[]
        for distance,width,drop in ((-.65,4.2,.04),(.75,3.7,.28),(1.8,3.0,.9),(3.2,2.3,1.8),(4.6,1.9,z-water+.40)):
            xx=x+direction*distance; top=max(water-.60,z-drop)
            vs.extend([(xx,inner,top),(xx,width*side,top-.16),(xx,(width+2.6)*side,water-.65)])
        fs=[]
        for i in range(0,len(vs)-3,3):
            fs.extend([(i,i+3,i+4,i+1),(i+1,i+4,i+5,i+2)])
        g.mesh('Stone',vs,fs if direction*side>0 else [f[::-1] for f in fs],'839180')
    # A rounded point under each bank wraps both side slopes. Return the outer
    # ends underwater, so an oblique camera never looks into an open cross-section.
    for sign,extent in [(-1,13.6),(1,26.)]:
        vs=[]; fs=[]
        for i in range(25):
            t=i/24
            y=sign*(1.37+extent*t)
            length=4.5+7.5*sin(t*pi)**.8+1.05*sin(t*3*pi)
            corner=min(1.,max(0.,(t-.57)/.43))
            corner=corner*corner*(3.-2.*corner)
            inner=z-(z-water+.35)*corner
            for j in range(10):
                f=j/9
                eased=f*f*(3.-2.*f)
                xx=x+direction*(-.86+length*f-2.1*corner)
                yy=y+sign*(.5+.9*sin(t*3.7))*f*(1.-t)
                high=inner+(water-.70-inner)*eased+.11*sin(4.*t*pi+f*2.)*sin(pi*f)
                vs.append((xx,yy,high-.06))
                if i and j:
                    k=i*10+j
                    face=(k-11,k-1,k,k-10)
                    fs.append(face if sign*direction<0 else face[::-1])
        g.mesh('Earth',vs,fs,'97a286')
        # A low shelf of weathered stone and real water steps on the outside bank.
        for i in range(4):
            t=.19+i*.115
            yy=sign*(1.37+extent*t); reach=4.5+7.5*sin(pi*t)**.8+1.05*sin(3*pi*t)
            g.rock((x+direction*reach*.79,yy,water-.42),(1.3+i*.25,1.35,.86+.18*(i%2)),41+i,'Stone')
        if sign>0:
            river_tree(g,x-direction*1.9,11.8,z-.15,int(x)+819,'willow')
            for j in range(9):
                f=j/9; top=z-.20-j*min(.33,(z-water)/10.)
                g.box('Stone',(x+direction*(.7+.62*j),6.2,(water+top-.22)*.5),
                      (.70,2.20,top-water+.22),'a1a690')
    g.box('Stone',(x+direction*.12,0,(z+water)*.5-.18),(1.32,3.45,z-water+.23),'77877a')
    for i in range(7):
        y=1.65+i*.76
        top=z-.13-.045*i
        g.box('Stone',(x+direction*.42,y,top-.13),(.80,.73,.25),'98a28c' if i%3 else '899782')


def terrace(x,y,z,w,d):
    # Broad apron beneath the full footprint, including the gable ends and steps.
    profiles=[(w*.5+5.8,d*.5+5.1,water-.65),(w*.5+4.6,d*.5+3.9,water+.16),
              (w*.5+2.65,d*.5+2.25,water+(z-water)*.57),(w*.5+1.65,d*.5+1.45,z-.32),
              (w*.5+.8,d*.5+.9,z-.04)]
    vs=[]
    for a,b,h in profiles:
        vs += [(x+dx*a,y+dy*b,h) for dx,dy in [(-.8,-1),(.78,-1),(1,-.76),(1,.8),(.73,1),(-.81,1),(-1,.71),(-1,-.72)]]
    fs=[(8*j+k,8*j+(k+1)%8,8*j+(k+1)%8+8,8*j+k+8) for j in range(4) for k in range(8)]
    fs.append(tuple(range(32,40)))
    g.mesh('Earth',vs,fs,'8c987e')
    g.box('Stone',(x,y,z-.23),(w+.34,d+.34,.46),'829182')


def closed_house(x,y,z,w,d,h):
    g.house(x,y,z,w,d,h)
    pitch=.80 if w<5 else 1.12
    for side in (-1,1):
        xx=x+side*w*.5
        g.mesh('Wall',[(xx,y-d*.5,z+h-.02),(xx,y+d*.5,z+h-.02),(xx,y,z+h+pitch)],
               [(0,1,2)],'c6c6ae')
        g.box('DarkWood',(xx+side*.022,y,z+h*.56),(.055,1.12,.83),'39483e')
        for i in range(5):
            yy=y-.43+i*.21
            g.beam('Wood',(xx+side*.06,yy,z+h*.56-.41),(xx+side*.06,yy,z+h*.56+.41),.023,'94866a')


at=bridge_path.distance
for i,(a,b) in enumerate([(-18.,at(16)),(at(32),at(64)),(at(80),at(120)+48.)]):
    g.group='VillageTerrace'+str(i)
    bank(a,b,-3.4,11.,shelf_z)
    if i==2:
        # The played street continues beyond the last camera position.
        end=spans[-1]['bx']+21.8
        g.box('Earth',((end+b)*.5,3.7,height(b)-.53),(b-end,15.2,1.0),'959c85')

for i,(seconds,sign) in enumerate([(16,1),(32,-1),(64,1),(80,-1)]):
    g.group='QuayHead'+str(i)
    abutment(at(seconds),sign)

for i,t in enumerate((3,7,18,22,27,35,43,52,57,65,72,78,86,91,99,105,114,119)):
    x=at(t); y=29.+(i%3)*5; z=water+1.4+(i%3)*.4; w=5.2+(i%3)*1.4
    g.group='OppositeBank'+str(i//4)
    terrace(x,y,z,w,5.3)
    if i%3==0:
        terrace(x+4.,y+3.5,z+.4,4.8,5.)
        terrace(x-3.,y+7.5,z+2.,6.1,5.3)
    elif i%3==1: terrace(x+w*.61,y+2.,z,3.8,6.3)
    else: terrace(x-2.7,y+5.6,z+1.2,7.1,5.8)

for t in (37.,84.):
    x=at(t); z=height(x); g.group='StoreQuay'+str(int(t))
    terrace(x,11,z,16,8.0)
    for side in (-1,1): terrace(x+side*9,12,z,5.6,8.)
    # Stone steps turn from the granary apron down to a mooring landing.
    for j in range(9):
        top=z-.09-j*.265
        g.box('Stone',(x-6.9-j*.36,16.,(top+water-.18)*.5),(.45,2.15,max(.20,top-water+.18)),'909a87')
    # Covered work porch on the water-facing gable, above its own stone footing.
    xx=x-12.8; yy=12.
    terrace(xx,yy,z-.12,2.6,5.3)
    g.box('Wood',(xx,yy,z+.045),(2.55,5.12,.14),'87785b')
    g.roof(xx,yy,z+2.50,3.3,5.9,.53)
    for dy in (-2.28,0.,2.28):
        g.beam('DarkWood',(xx-1.08,yy+dy,z+.07),(xx-1.08,yy+dy,z+2.65),.092)
    for dz in (.42,.72):
        g.beam('Wood',(xx-1.08,yy-2.28,z+dz),(xx-1.08,yy+.08,z+dz),.047)
    g.box('Wood',(xx,yy-1.1,z+.37),(.92,.78,.54),'927b58')

gate=at(120.)+4.; z=height(gate)
g.group='GateQuarter'
for s in (-1,1):
    yy=.75+s*5.55
    closed_house(gate+1.32,yy,z,3.85,3.95,3.08)
    for xx in (gate-.93,gate+2.96):
        g.beam('DarkWood',(xx,.75+s*3.43,z+.2),(xx,.75+s*3.43,z+4.3),.145)
        g.box('Stone',(xx,.75+s*3.43,z+.15),(.47,.52,.33),'899783')
    g.beam('Wood',(gate-1.,.75+s*3.43,z+3.77),(gate+3.15,.75+s*3.43,z+3.77),.15,'725f4a')
    for i in range(3):
        x=gate+6.1+i*3.4
        g.box('Wall',(x,.75+s*4.25,z+.81),(3.42,.38,1.62),'b7b59b')
        g.roof(x,.75+s*4.25,z+1.63,3.5,.72,.18)
g.roof(gate+1.02,.75,z+4.26,4.9,9.5,1.18)
for xx in (gate-1.32,gate+3.36):
    g.mesh('Wall',[(xx,-3.64,z+4.34),(xx,5.14,z+4.34),(xx,.75,z+5.41)],[(0,1,2)],'c4bea1')
    g.beam('DarkWood',(xx,-3.82,z+4.32),(xx,5.32,z+4.32),.105)
    g.box('Wood',(xx-.05,.75,z+4.06),(.16,1.68,.34),'6a5440')

for i,(dx,dy,w,d,h) in enumerate([(13.8,8.,6.,5.5,3.5),(23.,5.8,7.6,5.4,3.2),
                                    (30.,-1.8,6.3,5.0,3.7),(36.,8.2,8.,5.6,4.1)]):
    x=gate+dx; g.group='InnerVillage'; terrace(x,dy,z,w,d);closed_house(x,dy,z,w,d,h)
for i,(dx,dy) in enumerate([(7.,9.8),(18.,-4.7),(24.,10.7),(38.,4.7)]):
    river_tree(g,gate+dx,dy,z-.08,83+i,'hackberry' if i%2==0 else 'willow',1.12)

# The gate opens from a working market lane onto a quieter residential court.
g.group='GateMarket'
for dx,dy,w,paint in [(-7.1,4.95,3.1,'99795b'),(-2.1,5.5,3.3,'667f78'),(5.5,5.9,2.5,'a98d69')]:
    market(g,gate+dx,dy,z,w,paint)
for i,t in enumerate((16.,32.,64.,80.)):
    x=at(t); top=height(x)
    g.group='FerryYard'+str(i)
    travel=-1 if i%2==0 else 1
    terrace(x+travel*5.2,9.6,top-.07,6.,4.8)
    market(g,x+travel*5.2,8.45,top-.05,3.85,'827d60' if i%2 else '9b7156')
    river_tree(g,x+travel*7.6,9.3,top-.15,633+i,'willow',1.07)
    mooring(g,x+travel*5.4,11.35,top-.08)
for i,t in enumerate((17.6,29.8,63.9,69.8,76.1,83.1,117.1,119.)):
    x=at(t); y=31.+4.2*(i%2); top=water+1.50
    g.group='AcrossTheWater'+str(i//2)
    terrace(x,y,top,7.8,4.9)
    closed_house(x+1.7,y+1.0,top,4.5,3.,2.4+.42*(i%2))
    river_tree(g,x-2.7,y-.20,top,991+i,'willow' if i%2 else 'hackberry',.92)
    if i%2: mooring(g,x-2.6,y-1.8,top)

g.group='BasketLanding'
final=at(118.5)
for side,off in [(-1,-9.),(1,9.4)]:
    x=final+off; top=height(final)+.29
    terrace(x+side*3.1,12.,top-.035,6.2,4.45)
    for i in range(4):
        g.box('Stone',(x+side*(.34+i*.76),12.,top-.107),(.75,3.0,.205),'a3a58d')

# Reeds grow in clumps at the damp foot of the slope. Mats of creeping willow
# sit above them, with open gaps between the groups for the reflected skyline.
for k,second in enumerate((15.5,32.6,37.1,62.8,80.8,82.3,85.,112.8,115.1,117.6,119.4)):
    x=at(second); z=shelf_z(x); g.group='BankWillows'+str(k//4)
    near=-3.4; ebb=sin(.29*x)+.72*sin(.67*x+.6); lip=near-2.7-.58*ebb
    for i in range(5):
        xx=x+(i-2)*.63; yy=lip+.72+.30*sin(i*2.1)
        twig=(xx+.15,yy+.12,z+.21+.09*cos(i))
        g.beam('DarkWood',(xx,yy,z-.30),twig,.026,'75765c')
        g.foliage(twig,1.05+.22*cos(i),.57+.14*sin(i),.25*i)
    for i in range(11):
        xx=x+.18*i; yy=lip-7.55-.38*ebb+.10*cos(i*2.4)
        foot=(xx,yy,water-.21); tip=(xx+.08+.09*sin(i*1.7),yy+.08,water+.50+.29*sin(i*2.2)**2)
        g.mesh('Earth',[foot,(xx+.029,yy,water-.21),tip],[(0,1,2)],'808766')

def make_objects(supports_only=False):
    objects=[]
    for name,(vs,fs,colors) in g.groups.items():
        name=name.replace('__Earth','__Riverbank')
        kind=name.split('__')[1]
        if supports_only and kind not in ('Roof','Wall','Floor','DyedCloth','Riverbank'): continue
        vertices=[(*bridge_path.at(x,y)[:2],z) for x,y,z in vs]
        mesh=bpy.data.meshes.new(name); mesh.from_pydata(vertices,[],fs);mesh.update()
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        objects.append(ob)
        if supports_only: continue
        ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
        mesh.color_attributes.active_color=ink
        uv=mesh.uv_layers.new(name='BrushDirection')
        for p,color in zip(mesh.polygons,colors):
            if kind in ('Riverbank','TreeInk','Bark'): p.use_smooth=True
            rgba=tuple(int(color[i:i+2],16)/255. for i in (0,2,4))+(1.,)
            tri=[Vector(vs[v]) for v in list(p.vertices)[:3]]
            normal=(tri[1]-tri[0]).cross(tri[2]-tri[0])
            axis=max(range(3),key=lambda j:abs(normal[j]))
            for li in p.loop_indices:
                ink.data[li].color_srgb=rgba
                v=mesh.loops[li].vertex_index
                x,y,z=vs[v]
                uv.data[li].uv=([(0,1),(1,1),(1,0),(0,0)][v%4] if kind in ('Foliage','WillowSpray','BroadSpray','PineSpray')
                                else ((y if axis==0 else x)*.31,(y if axis==2 else z)*.30))
    return objects


if __name__=="__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_objects()
    plant_clear_of_eaves(g,water,HERE/'桥头_完整村落.blend')
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world/campaign/bridge_banks.glb'),export_animations=False,
                              export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True)
    print('BRIDGE_BANKS',len(g.groups),'batches',sum(len(v[0]) for v in g.groups.values()),'vertices')
