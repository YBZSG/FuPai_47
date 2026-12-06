"""River terraces, masonry abutments and the street reached through the village gate."""
from math import ceil, cos, pi, sin
from random import Random
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bridge_path
from riverside import plant_clear_of_eaves,river_tree,market,mooring
from build_sets import Geometry, PROJECT, route
from bridge_figures.reduce_figures import accessor, load_glb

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


def market_pavement():
    # Fit the verge to the finished R1 street, including the extended roof exit.
    # These slabs run continuously from the last roof to the end of the village.
    slabs={f'Route_{i}__Floor' for i in range(57,61)}
    vertices=[]
    faces=[]
    for pack in sorted((PROJECT/'assets/world/campaign/r1/bridge_village').glob('geometry_*.glb')):
        doc,raw=load_glb(pack)
        for node in doc['nodes']:
            if node['name'] not in slabs: continue
            for part in doc['meshes'][node['mesh']]['primitives']:
                pos=accessor(doc,raw,part['attributes']['POSITION'])+node.get('translation',(0.,0.,0.))
                idx=accessor(doc,raw,part['indices']).reshape(-1,3).astype('int32')+len(vertices)
                vertices.extend((x,-z,y) for x,y,z in pos)
                faces.extend(idx)
            slabs.remove(node['name'])
    if slabs: raise ValueError(f'Missing market pavement: {sorted(slabs)}')
    return BVHTree.FromPolygons(vertices,faces,all_triangles=True)


market_surface=market_pavement()


def market_road_height(x,offset=0.):
    xx,yy,_=bridge_path.at(x,offset)
    hit=market_surface.ray_cast((xx,yy,0.),(0.,0.,-1.))[0]
    return hit.z if hit is not None else None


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
        pavement=market_road_height(x)
        if pavement is not None:
            # The inner lip tucks under the stone. Blend back into the existing
            # terrace before its river slope so the outer bank and plantings keep their level.
            for edge in (row,back):
                edge[0]=(edge[0][0],pavement-.012)
                edge[1]=(edge[1][0],pavement-.035)
                edge[2]=(edge[2][0],edge[2][1]+.50*(pavement-z))
        sections.append((x,row,back))
    for which in (1,2):
        vs=[(entry[0],y,z) for entry in sections for y,z in entry[which]]
        fs=[(7*i+k,7*i+7+k,7*i+8+k,7*i+k+1) for i in range(len(sections)-1) for k in range(6)]
        if which==1: fs=[tuple(reversed(f)) for f in fs]
        g.mesh('Earth',vs,fs,'95a083')


def shore_rock(x,y,z,size,rng,color):
    # Start with an even triangular surface. Three oblique fracture faces
    # interrupt the rounded outline without adding a band around the stone.
    bm=bmesh.new()
    bmesh.ops.create_icosphere(bm,subdivisions=3,radius=1.)
    bm.verts.index_update()
    yaw=rng.uniform(-pi,pi); c,s=cos(yaw),sin(yaw)
    phase=rng.uniform(-pi,pi)
    cuts=[(Vector((rng.uniform(-.52,.52),rng.uniform(-.46,.46),1.)).normalized(),rng.uniform(.67,.88)),
          (Vector((1.,rng.uniform(-.38,.38),rng.uniform(.18,.55))).normalized(),rng.uniform(.64,.82)),
          (Vector((rng.uniform(-.75,-.35),-1.,rng.uniform(-.15,.42))).normalized(),rng.uniform(.72,.89))]
    vertices=[]
    for v in bm.verts:
        a,b,h=v.co
        p=v.co*(1.+.055*sin(3.*a+1.6*b+phase)+.047*sin(2.7*b-2.1*h-phase))
        for normal,offset in cuts:
            p-=normal*max(0.,p.dot(normal)-offset)
        u=(p.x+.16*p.z)*size[0]; w=p.y*size[1]
        vertices.append((x+c*u-s*w,y+s*u+c*w,z+size[2]*(p.z-.14*p.x+.09*p.y)))
    faces=[tuple(v.index for v in face.verts) for face in bm.faces]
    bm.free()
    g.mesh('ShoreRock',vertices,faces,color)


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
        rng=Random(round(x*93)+int(sign)*379)
        stones=[((1.54,.86,.83),'87887c'),((1.10,.73,.60),'88877d'),
                ((.72,.62,.53),'80877e'),((1.27,.96,.93),'909084')]
        rng.shuffle(stones)
        for t,(size,color) in zip((.17,.31,.39,.615),stones):
            t+=rng.uniform(-.021,.021)
            reach=4.5+7.5*sin(pi*t)**.8+1.05*sin(3*pi*t)
            f=rng.uniform(.80,.90)
            corner=min(1.,max(0.,(t-.57)/.43))
            xx=x+direction*(-.86+reach*f-2.1*corner*corner*(3.-2.*corner))
            yy=sign*(1.37+extent*t+(.5+.9*sin(t*3.7))*f*(1.-t))
            shore_rock(xx,yy,water-rng.uniform(.19,.34),size,rng,color)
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
    # The wall box's front face is inset 0.20 m. Fill at the actual wall
    # plane and stop at the same roof bed; from the street no sky is visible.
    for yy,side in ((y-d*.5+.20,-1),(y+d*.5,1)):
        t=abs(yy-y)/(d+.90)*2; grid=t*6; k=int(grid); f=grid-k
        def profile(i):
            u=i/6
            return pitch*(1.-u)+.16*u**5
        h0=z+h+profile(k)*(1.-f)+profile(min(6,k+1))*f+.022
        line=[-w*.5,0.,w*.5]
        v=[(x+u,yy,z+h-.072) for u in line]+[(x+u,yy,h0+.14*abs(u)/(w+.75)) for u in line]
        g.mesh('Wall',v,[(0,1,4,3),(1,2,5,4)] if side==-1 else [(3,4,1,0),(4,5,2,1)],'b4b8a5')
        g.beam('DarkWood',(x-w/2,yy+side*.05,z+h+.02),(x+w/2,yy+side*.05,z+h+.02),.091,'534e3d')
    for side in (-1,1):
        xx=x+side*w*.5
        # Match the exported roof's piecewise-linear tile bed at the wall plane.
        for j in range(12):
            ya=max(-d*.5,(j-6)*(d+.9)/12)
            yb=min(d*.5,(j+1-6)*(d+.9)/12)
            if yb<=ya: continue
            def bed(yy):
                t=abs(yy)/(d+.9)*2; grid=t*6; k=int(grid); f=grid-k
                def profile(i):
                    u=i/6
                    return pitch*(1.-u)+.16*u**5
                a=profile(k); b=profile(min(k+1,6))
                return z+h+a+(b-a)*f+.07*w/(w+.75)+.014
            verts=[(xx,y+ya,z+h-.035),(xx,y+yb,z+h-.035),(xx,y+yb,bed(yb)),(xx,y+ya,bed(ya))]
            g.mesh('Wall',verts,[(0,1,2,3) if side>0 else (3,2,1,0)],'c6c6ae')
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

# Terrace centre and local basis are the exact same registered house plot.
from bridge_bank_layout import SITES
site_anchors={}
for site in SITES:
    g.group='SiteTerrace_'+site.key
    site_anchors[g.group]=site.x
    terrace(site.x,site.y,site.z,site.width,site.depth)

# Stone pitch, top fill and small coping stones follow a continuous slope.
# For this registry only, vertices are already placed in world XY.
from bridge_bank_layout import LINKS
from math import hypot
for number,(a_site,b_site,pa,pb,_) in enumerate(LINKS):
    g.group=f'LinkFar_{number:02d}'
    dx,dy=pb[0]-pa[0],pb[1]-pa[1];length=hypot(dx,dy)
    nx,ny=-dy/length,dx/length
    stepped=abs(a_site.z-b_site.z)/length>.18
    n=max(4,ceil(length/(.48 if stepped else .7)),ceil(abs(a_site.z-b_site.z)/.16)+1)
    for j in range(n):
        v=[]
        for i in (j,j+1):
            f=i/n;x=pa[0]+dx*f;y=pa[1]+dy*f
            elev=j/(n-1) if stepped else f
            z=a_site.z+(b_site.z-a_site.z)*elev-.028
            top=.58+.045*sin(i*1.62)
            base=top+.31
            for width,lvl in ((base,water-.38),(top,z)):
                for sign in (-1,1):
                    v.append((x+nx*width*sign,y+ny*width*sign,lvl))
        # Each run shares the same vertex positions at segment joins.
        g.mesh('Floor',v,[(2,6,7,3)],'a49a7f' if j%5 in (1,3) else '9b927a')
        g.mesh('Stone',v,[(0,4,6,2),(1,3,7,5)],('7a8171','888777','828575')[j%3])
        if stepped and j+1<n:
            h=(b_site.z-a_site.z)/(n-1)
            u=[v[6],v[7],(v[7][0],v[7][1],v[7][2]+h),(v[6][0],v[6][1],v[6][2]+h)]
            g.mesh('Stone',u,[(0,1,2,3) if h<0 else (3,2,1,0)],'8b8773')
from bridge_grain_layout import YARDS,rigid_anchor
# Registered sill elevations of the two grain yards in the shipped R1 village.
# The road rises and falls alongside the yards; it does not set their floor levels.
grain_sills=(-5.8453,-6.6156)
for block,yard in enumerate(YARDS):
    x=yard.anchor;z=grain_sills[block];cy=yard.centre_y
    g.group=f'GrainTerrace_{block}'
    # Single connected terrace: no four stacked earth plates in the same
    # place. The front wall seats start outside the route's lateral envelope.
    wide=yard.apron_width*.5
    contours=[]
    for dx,front,back,h in ((2.85,3.06,22.8,water-.64),(1.59,3.20,21.85,water+.09),
                            (.66,3.38,19.50,z-.42),(0.,3.57,18.80,z-.09)):
        a=wide+dx
        contours.extend([(x-a+.7,front,h),(x+a-.72,front,h),
                         (x+a,front+.68,h),(x+a,back-.87,h),
                         (x+a-.95,back,h),(x-a+1.04,back,h),
                         (x-a,back-.66,h),(x-a,front+.82,h)])
    faces=[(8*k+i,8*k+(i+1)%8,8*k+(i+1)%8+8,8*k+i+8)
           for k in range(3) for i in range(8)]
    g.mesh('Earth',contours,faces+[tuple(range(24,32))],'8e957c')
    # Broken apron: flush rectangular pads on opposite sides of the walk.
    for ix in range(-4,5):
        for iy in range(3):
            if (ix+2*iy+block)%7==0:continue
            xx=x+ix*.96+.13*(iy%2);yy=4.30+iy*.85
            g.box('Stone',(xx,yy,z-.117),(.89,.78,.109),('9e9c83','aaa48a','929482')[(ix+2*iy)%3])
    for xx in (x-2.05,x+.72):
        g.box('Stone',(xx,3.53,z-.172),(1.83,.59,.222),'969982')
    for k in range(9):
        xx=x+yard.wing_spacing+1.32-k*.08
        yy=18.34+k*.43;top=max(water+.05,z-.11-k*.28)
        g.box('Stone',(xx,yy,(top+water-.18)*.5),(2.09,.48,max(.21,top-water+.18)),'909a87')
    # Detached transfer shed. Posts on both sides actually bear on its framed
    # floor; clay tile bed is separated from the neighbouring granary.
    g.group=f'GrainShed_{block}'
    xx=x+yard.shed_offset;yy=12.15
    terrace(xx,yy,z-.22,3.42,5.26)
    g.box('Wood',(xx,yy,z-.117),(3.38,5.24,.205),'87785b')
    ez=z+2.26
    g.roof(xx,yy,ez,4.1,5.98,.53)
    for sx in (-1,1):
        xp=xx+sx*1.46
        g.beam('DarkWood',(xp,yy-2.45,ez+.092),(xp,yy+2.45,ez+.092),.075)
        for dy in (-2.33,0.,2.33):
            g.box('Stone',(xp,yy+dy,z+.044),(.34,.38,.145),'879384')
            g.beam('DarkWood',(xp,yy+dy,z+.110),(xp,yy+dy,ez+.15),.091)
            g.beam('Wood',(xp,yy+dy,ez-.32),(xp-sx*.45,yy+dy,ez+.16),.048)
    for dy in (-2.33,0.,2.33):
        t=abs(dy)/(5.98/2)
        top=ez+.53*(1-t)+.16*t**5
        g.beam('Wood',(xx-1.65,yy+dy,top-.106),(xx+1.65,yy+dy,top-.106),.074,'74634c')
        for sx in (-1,1):
            xp=xx+sx*1.46
            g.beam('Wood',(xp,yy+dy,ez+.135),(xp,yy+dy,top-.082),.055,'77654b')
    for i in range(6):
        g.box('Wood',(xx-.40,yy-.76+i*.29,z+.19),(1.24,.235,.40),'8d7758')
    # Three short palisade sections protect the far dock edge, not the road.
    for i in range(4):
        y=yy-1.16+i*.50
        g.beam('DarkWood',(xx-1.48,y,z+.11),(xx-1.48,y,z+.91),.036)
    g.beam('Wood',(xx-1.48,yy-1.21,z+.67),(xx-1.48,yy+.42,z+.67),.059)

gate=at(120.)+4.; z=height(gate)
# One gate with explicit load paths: footing -> posts -> ties -> purlins -> tile.
# Offsets are relative to the bent road centre, shared by both exported packs.
g.group='GateApron'
g.box('Earth',(gate+1.03,0.75,z-.31),(5.55,10.02,.60),'91967e')
g.group='GateQuarter'
gate_x=gate+1.02
eave_z=z+4.20
for yy in (-3.05,4.55):
    for xx in (gate_x-1.69,gate_x+1.69):
        g.box('Stone',(xx,yy,z+.12),(.63,.66,.30),'899783')
        g.beam('DarkWood',(xx,yy,z+.19),(xx,yy,eave_z+.13),.177,'4a4b3e')
        g.box('Wood',(xx,yy,eave_z-.18),(.53,.62,.25),'7d6e52')
        for sign in (-1,1):
            g.beam('Wood',(xx,yy,eave_z-.92),(xx,yy+sign*.63,eave_z-.42),.077,'79694c')
    g.beam('Wood',(gate_x-2.23,yy,eave_z+.105),(gate_x+2.23,yy,eave_z+.105),.095,'79694c')
for xx in (gate_x-1.69,gate_x+1.69):
    g.beam('DarkWood',(xx,-3.40,eave_z-.47),(xx,4.90,eave_z-.47),.16,'494a3e')
    g.beam('Wood',(xx,-3.48,eave_z-.25),(xx,4.98,eave_z-.25),.115,'786950')
def gate_bed(yy):
    u=abs(yy-.75)/4.75*6; k=int(u); f=u-k
    def profile(i):
        t=i/6
        return 1.18*(1.-t)+.16*t**5
    return eave_z+profile(k)*(1.-f)+profile(min(6,k+1))*f
for yy in (-3.05,-1.78,-.51,.75,2.01,3.28,4.55):
    roof_z=gate_bed(yy)
    top=roof_z-.13
    for xx in (gate_x-1.69,gate_x+1.69):
        g.beam('DarkWood',(xx,yy,eave_z-.20),(xx,yy,top),.071,'554f40')
    # One purlin per station connects the pair of short struts.
    g.beam('Wood',(gate_x-2.28,yy,top),(gate_x+2.28,yy,top),.074,'79694c')
    # A shaped roof-bed saddle sits on the purlin and meets the tiled roof.
    for lo,hi in ((-2.19,0.),(0.,2.19)):
        v=[]
        for upper in (False,True):
            for dx in (lo,hi):
                for dy in (-.052,.052):
                    zz=gate_bed(yy+dy)+.07*abs(dx)/2.45-.039 if upper else top+.056
                    v.append((gate_x+dx,yy+dy,zz))
        g.mesh('Wood',v,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],'665842')
g.roof(gate_x,.75,eave_z,4.90,9.50,1.18)
# Tile skin has its own continuous pitched timber undersheathing: the
# saddle engages the underside, entirely below the visible upper tile surface.
bed=[(gate_x+sx*2.45,.75+(j-6)*4.75/6,gate_bed(.75+(j-6)*4.75/6)+.07*abs(sx))
     for sx in (-1,0,1) for j in range(13)]
skin=[(x,y,h-.073) for x,y,h in bed]+bed
faces=[]
for i in range(2):
    for j in range(12):
        k=i*13+j;faces.append((k,k+1,k+14,k+13))
for i in range(2):
    for j in (0,12):
        k=i*13+j;faces.append((k,k+13,k+52,k+39) if j==0 else (k,k+39,k+52,k+13))
for a in (0,26):
    for j in range(12):
        k=a+j;faces.append((k,k+39,k+40,k+1) if a==0 else (k,k+1,k+40,k+39))
g.mesh('Roof',skin,faces,'55564b')

# Recessed side rooms: roofs remain separated from the gate crown.
for sign in (-1,1):
    yy=.75+sign*8.10
    g.group=f'GateSideRoom_{sign:+d}'
    terrace(gate+1.32,yy,z,3.85,3.30)
    closed_house(gate+1.32,yy,z,3.85,3.30,3.08)
    for i in range(3):
        x=gate+6.1+i*3.4
        g.box('Wall',(x,.75+sign*7.25,z+.81),(3.42,.38,1.62),'b7b59b')
        g.roof(x,.75+sign*7.25,z+1.52,3.5,.72,.18)

for i,(dx,dy,w,d,h) in enumerate([(13.8,8.,6.,5.5,3.5),(23.,5.8,7.6,5.4,3.2),
                                    (30.,-1.8,6.3,5.0,3.7),(36.,8.2,8.,5.6,4.1)]):
    x=gate+dx; g.group='InnerVillage'; terrace(x,dy,z,w,d);closed_house(x,dy,z,w,d,h)
for i,(dx,dy) in enumerate([(7.,9.8),(18.,-4.7),(24.,10.7),(38.,4.7)]):
    river_tree(g,gate+dx,dy,z-.08,83+i,'hackberry' if i%2==0 else 'willow',1.12)

def turned(kind,x,y,z,rings,colors,*,depth=1.,sides=14):
    """Build a vessel from base to lip, then back down to its interior floor."""
    vertices=[]
    for radius,h in rings:
        vertices.extend((x+radius*cos(2*pi*i/sides),y+depth*radius*sin(2*pi*i/sides),z+h)
                        for i in range(sides))
    faces=[tuple(reversed(range(sides)))]
    face_colors=[colors[0]]
    for row,color in enumerate(colors):
        for j in range(sides):
            a=row*sides+j
            b=row*sides+(j+1)%sides
            faces.append((a,b,b+sides,a+sides))
            face_colors.append(color)
    faces.append(tuple(range(len(vertices)-sides,len(vertices))))
    face_colors.append(colors[-1])
    g.mesh(kind,vertices,faces,colors[0])
    g.groups[g.group+'__'+kind][2][-len(faces):]=face_colors


def basket_goods(x,y,z,w):
    for i,(r,h) in enumerate(((.31,.34),(.26,.23),(.32,.44),(.25,.26))):
        xx=x+(i-1.5)*w*.195
        yy=y-.76; zz=z+.85
        turned('Wicker',xx,yy,zz,
               [(r*.60,0),(r*.70,h*.12),(r*.82,h*.39),(r*.85,h*.46),(r*.96,h*.78),
                (r,h*.83),(r,h),(r*.85,h+.015),(r*.80,h*.83),(r*.52,h*.18)],
               ['927046','c39b59','806341','c6a56b','8a663d','c6a371','eed196','947345','a78051'],depth=.84)
        if i in (0,2):
            handle=[(xx+r*.86*cos(pi*j/8),yy+.02,zz+h-.04+.39*sin(pi*j/8)) for j in range(9)]
            for a,b in zip(handle,handle[1:]):
                g.beam('Wicker',a,b,.023,'ab844f')
    # Two backlit sieves hang vertically so their open weave reads against the river.
    g.beam('Wood',(x-w*.49,y,z+2.52),(x+w*.49,y,z+2.52),.048,'746245')
    for xx,rise,r in ((x-.72,1.89,.46),(x+.37,1.94,.34)):
        cy=y-.07; cz=z+rise
        edge=[(xx+r*cos(2*pi*j/20),cy,cz+r*sin(2*pi*j/20)) for j in range(20)]
        for j in range(20):
            g.beam('Wicker',edge[j],edge[(j+1)%20],.03,'ae8657')
        for i in range(-3,4):
            u=i*r*.24
            chord=(r*r-u*u)**.5
            g.beam('Wicker',(xx+u,cy+.014,cz-chord),(xx+u,cy+.014,cz+chord),.012,'c9ac75')
            g.beam('Wicker',(xx-chord,cy-.014,cz+u),(xx+chord,cy-.014,cz+u),.012,'ac8854')
        g.beam('Rope',(xx,cy,cz+r),(xx,y,z+2.52),.017,'94774b')


def grain_goods(x,y,z,w):
    for i,h in enumerate((.21,.32,.21)):
        xx=x+(i-1.5)*w*.195
        flour=('d9b779','d5ac66','be9c70')[i]
        turned('Sack',xx,y-.76,z+.85,[(.17,0),(.28,.08),(.235,h*.57),(.11,h*.90),(.037,h)],
               [flour]*4,depth=.94,sides=13)
    for xx,yy,h in ((x+.95,y-.78,.64),(x-1.01,y-1.53,.71),(x-.47,y-1.61,.52)):
        bottom=z+.85 if yy>y-1 else z
        turned('Sack',xx,yy,bottom,
               [(.15,0),(.29,h*.15),(.32,h*.55),(.24,h*.76),(.080,h*.86),
                (.083,h*.91),(.14,h),(.080,h*.96)],
               ['99805b','b6a079','c3af81','ac976a','765f42','bb9f71','ab8e60'],depth=.91,sides=11)
    # Steelyard suspended from the rear rail, with a stone counterweight and a tied weighing pan.
    g.beam('Wood',(x-w*.49,y,z+2.53),(x+w*.49,y,z+2.53),.055,'756347')
    cy=y-.13; pivot=x+.20
    g.beam('Rope',(pivot,y,z+2.53),(pivot,cy,z+1.91),.025,'9c835b')
    g.beam('DarkWood',(x-.76,cy,z+1.86),(x+.93,cy,z+1.97),.033,'614d37')
    for i in range(4):
        xx=x+.35+.12*i;ht=z+1.93+.009*i
        g.beam('Wicker',(xx,cy-.036,ht-.026),(xx,cy-.036,ht+.028),.010,'d9ba7e')
    g.beam('Rope',(x+.73,cy,z+1.95),(x+.73,cy,z+1.70),.015,'887455')
    turned('Stone',x+.73,cy,z+1.49,[(.09,0),(.13,.04),(.10,.17),(.05,.21)],
           ['858674','716d58','a9a493'],sides=8)
    for j in range(3):
        a=2*pi*j/3
        g.beam('Rope',(x-.61,cy,z+1.87),(x-.61+.33*cos(a),cy+.33*sin(a),z+1.36),.016,'ad926a')
    turned('Wicker',x-.61,cy,z+1.24,[(.10,0),(.33,.10),(.35,.13),(.31,.13),(.13,.035)],
           ['93734e','bc965d','dcc48c','a3835c'])


def tea_goods(x,y,z,w):
    # A shelf backs the light celadon against the darker gate; short feet rest on the stone pad.
    for dx in (-.90,.90):
        g.box('Wood',(x+dx,y-.15,z+.84),(.085,.13,1.68),'766143')
    g.box('Wood',(x,y-.16,z+1.19),(2.0,.42,.09),'8a7252')
    g.box('Wood',(x,y-.16,z+1.64),(2.0,.42,.09),'8a7252')
    for k,(dx,ht,scale) in enumerate(((-.70,1.685,.78),(-.14,1.685,1.),(.52,1.685,.77),
                                       (-.52,1.235,.76),(.28,1.235,.93),(-.73,.85,.92))):
        zz=z+ht; yy=y-.16 if k<5 else y-.76
        outline=[(.12,0),(.14,.05),(.21,.13),(.20,.30),(.12,.37),(.12,.40),
                 (.15,.408),(.11,.445),(.05,.45),(.042,.48)]
        glaze=('91b3a3','c79e70','81a292')[k%3]
        turned('Pottery',x+dx,yy,zz,[(r*scale,h*scale) for r,h in outline],
               ['76694c',glaze,glaze,glaze,'6a796a','cfbc90','b9b495','aaa483','837656'])
    xx=x-.19; yy=y-.76; zz=z+.85
    turned('Pottery',xx,yy,zz,[(.13,0),(.18,.03),(.25,.15),(.22,.27),(.15,.31),
                               (.16,.34),(.08,.371),(.038,.372),(.038,.408)],
           ['866547','b47952','b77d55','c59667','77533e','c2936c','b1845e','88694e'])
    g.beam('Pottery',(xx+.14,yy,zz+.11),(xx+.30,yy,zz+.19),.062,'b67d55')
    g.beam('Pottery',(xx+.30,yy,zz+.19),(xx+.36,yy,zz+.29),.043,'b98762')
    handle=[(xx-.18-.16*sin(pi*j/6),yy,zz+.17+.12*cos(pi*j/6)) for j in range(7)]
    for a,b in zip(handle,handle[1:]):
        g.beam('Pottery',a,b,.027,'a06e4e')
    for i in (2,3):
        xx=x+(i-1.5)*w*.195
        turned('Pottery',xx,yy,zz,[(.075,0),(.087,.034),(.14,.124),(.14,.15),(.115,.15),(.070,.055)],
               ['85816c','c1c5ad','98aa99','dbd6bc','8fa195'])


# The gate opens from a working market lane onto a quieter residential court.
# Cloth is airing along the back of the street, with a loaded grain cart
# by the bridge and winnowing trays on the low outer shoulder.
g.group='MarketDyersRack'
rack=gate-41.2
rack_y=9.05
rail=market_road_height(rack,rack_y)+2.06
for xx in (rack-1.55,rack+1.55):
    for yy in (rack_y-.48,rack_y+.48):
        g.beam('Wood',(xx,yy,market_road_height(xx,yy)),(xx,rack_y,rail+.12),.050,'776047')
g.beam('DarkWood',(rack-1.76,rack_y,rail),(rack+1.76,rack_y,rail),.056,'65543e')
for dx,width,drop,dye in ((-1.25,.68,1.20,'637e80'),(-.44,.83,1.48,'ad785c'),(.57,.61,.96,'bfaa78')):
    vertices=[]
    for v in (0.,.40,1.):
        for i in range(7):
            u=i/6
            vertices.append((rack+dx+width*u+.045*v,
                             rack_y-.08-.15*v+.062*sin(3*pi*u+.8*v),
                             rail+.045-drop*v-.065*sin(pi*u)+.055*v*cos(2*pi*u)))
    faces=[(j+i,j+i+1,j+i+8,j+i+7) for j in (0,7) for i in range(6)]
    g.mesh('DyedCloth',vertices,faces,dye)
    for u in (.08,.92):
        xx=rack+dx+width*u
        g.beam('Rope',(xx,rack_y+.075,rail-.075),(xx,rack_y-.10,rail+.015),.018,'c7ae79')

g.group='MarketGrainCart'
cart=gate-24.8
cart_y=4.75
axle=market_road_height(cart,cart_y)+.47
g.beam('DarkWood',(cart,cart_y-.84,axle),(cart,cart_y+.84,axle),.075,'69533c')
for side in (-1,1):
    yy=cart_y+.72*side
    hoop=[(cart+.435*cos(i*pi/10),yy,axle+.435*sin(i*pi/10)) for i in range(20)]
    for i,point in enumerate(hoop):
        g.beam('DarkWood',point,hoop[(i+1)%len(hoop)],.038,'685841')
        if i%2==0:
            g.beam('Wood',(cart,yy,axle),point,.021,'9e8459')
    yy=cart_y+.47*side
    g.beam('Wood',(cart-2.48,yy,axle+.30),(cart+1.03,yy,axle+.12),.055,'886e49')
    g.beam('Wood',(cart-.83,yy,axle+.16),(cart-.88,yy,market_road_height(cart-.88,yy)),.041,'746347')
    g.beam('Wood',(cart-.95,yy,axle+.48),(cart+.95,yy,axle+.48),.047,'9a8059')
    for xx in (cart-.88,cart+.86):
        g.beam('Wood',(xx,yy,axle+.14),(xx,yy,axle+.55),.036,'866d4b')
for i in range(6):
    g.box('Wood',(cart-.78+.31*i,cart_y,axle+.16),(.29,1.07,.08),'987e59')
for dx,dy,h in ((-.57,-.15,.52),(-.06,.16,.68),(.55,-.05,.54)):
    rings=[(.17,0.),(.32,.11),(.35,h*.58),(.24,h*.80),(.083,h*.90),(.09,h*.95),(.14,h)]
    turned('Sack',cart+dx,cart_y+dy,axle+.20,rings,
           ['94825f','b8a274','ceba90','ae976d','716145','b6a17d'],depth=.83,sides=12)

g.group='MarketWinnowing'
mat=gate-37.6
for i in range(7):
    x0=mat-1.55+i*.45
    corners=[(x0,-3.16),(x0+.45,-3.16),(x0+.50,-1.76),(x0+.05,-1.76)]
    g.mesh('DyedCloth',[(x,y,market_road_height(x,y)+.018) for x,y in corners],
           [(0,1,2,3)],'74827b' if i in (0,5) else '939084')
for dx,yy,rad in ((-.26,-2.72,.53),(.87,-2.45,.40)):
    xx=mat+dx
    zz=market_road_height(xx,yy)+.018
    turned('Wicker',xx,yy,zz-.012,
           [(rad*.68,0.),(rad*.87,.07),(rad,.155),(rad,.19),(rad*.94,.20),(rad*.75,.074)],
           ['956d43','b08953','84633f','dbc090','ad8c5e'],depth=.86,sides=18)
    if dx<0:
        turned('Sack',xx,yy,zz+.08,[(rad*.78,0.),(rad*.72,.07),(rad*.30,.135),(.035,.15)],
               ['b5a379','cab389','c3a375'],depth=.82,sides=16)
    else:
        for ox,oy,size,rind in ((-.13,-.07,.125,'b07c55'),(.12,-.10,.11,'9c8252'),(.02,.12,.13,'ad825a')):
            turned('Sack',xx+ox,yy+oy,zz+.076,
                   [(size*.5,0.),(size,.60*size),(size*.8,1.3*size),(size*.32,1.55*size)],
                   [rind]*3,depth=.90,sides=10)
xx=mat-1.11
yy=-2.25
zz=market_road_height(xx,yy)+.018
turned('Wicker',xx,yy,zz,[(.20,0.),(.28,.09),(.32,.34),(.31,.39),(.33,.43),(.29,.45),(.19,.06)],
       ['7c644a','977950','a38a62','735b40','ba9c72','8a7352'],depth=.85,sides=16)
handle=[(xx+.30*cos(i*pi/10),yy,zz+.41+.35*sin(i*pi/10)) for i in range(11)]
for a,b in zip(handle,handle[1:]):
    g.beam('Wicker',a,b,.022,'a68a61')

g.group='GateMarket'
for name,dx,dy,w,paint in [('Basket',-12.0,5.8,3.1,'99795b'),('Grain',-7.1,6.3,3.3,'667f78'),('Tea',-2.9,8.6,2.5,'a98d69')]:
    g.group='GateMarket_'+name
    # Each pile of goods stays on a dressed stone pad, away from the gate apron.
    market(g,gate+dx,dy,z,w,paint)
    g.box('Stone',(gate+dx,dy-.91,z-.10),(w+.26,2.13,.20),'929382')
    {'Basket':basket_goods,'Grain':grain_goods,'Tea':tea_goods}[name](gate+dx,dy,z,w)
# Stone paving and drainage belong to the stalls' working side, out of the chart lane.
g.group='GateMarketStoneLane'
rng=Random(252073)
for row in range(6):
    yy=3.22+.47*row
    for tile in range(22):
        xx=gate-15.0+tile*.66+.20*(row%2)
        if xx>gate-.6: continue
        w=.294+rng.uniform(-.021,.022); d=.212+rng.uniform(-.016,.017)
        rz=z+rng.uniform(.008,.018)
        g.mesh('Floor',[(xx-w+.04,yy-d,rz),(xx+w-.04,yy-d,rz),(xx+w,yy-d+.05,rz),
                        (xx+w,yy+d-.045,rz),(xx+w-.06,yy+d,rz),(xx-w+.03,yy+d,rz),
                        (xx-w,yy+d-.044,rz),(xx-w,yy-d+.045,rz)],[(0,1,2,3,4,5,6,7)],
                        rng.choice(('a6a495','999c8b','b3aa93','9da095')))
# Cargo does not spill into the route. Deliberate empty space between the three booths.
g.group='GateGrainParcels'
for i in range(4):
    xx=gate-7.94+.54*(i%2);yy=6.62+.48*(i//2)
    g.ellipsoid('Sack',(xx,yy,z+.22),(.30,.24,.23))
    g.beam('Rope',(xx-.085,yy,z+.411),(xx+.09,yy,z+.411),.019,'807052')
for i,t in enumerate((16.,32.,64.,80.)):
    x=at(t); top=height(x)
    g.group='FerryYard'+str(i)
    travel=-1 if i%2==0 else 1
    terrace(x+travel*5.2,9.6,top-.07,6.,4.8)
    market(g,x+travel*5.2,8.45,top-.05,3.85,'827d60' if i%2 else '9b7156')
    river_tree(g,x+travel*7.6,9.3,top-.15,633+i,'willow',1.07)
    mooring(g,x+travel*5.4,11.35,top-.08)
# Former independent AcrossTheWater houses duplicated land already
# accounted for by the common plot registry. No extra roofs get drawn here.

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
        key=name.split('__')[0]
        if key.startswith('LinkFar_'):
            vertices=vs
        elif key in site_anchors or rigid_anchor(key) is not None:
            a=site_anchors.get(key,rigid_anchor(key));px,py,ang=bridge_path.at(a)
            vertices=[(px+(x-a)*cos(ang)-y*sin(ang),py+(x-a)*sin(ang)+y*cos(ang),z) for x,y,z in vs]
        else:
            vertices=[(*bridge_path.at(x,y)[:2],z) for x,y,z in vs]
        mesh=bpy.data.meshes.new(name); mesh.from_pydata(vertices,[],fs);mesh.update()
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        objects.append(ob)
        if supports_only: continue
        ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
        mesh.color_attributes.active_color=ink
        uv=mesh.uv_layers.new(name='BrushDirection')
        for p,color in zip(mesh.polygons,colors):
            if kind in ('Riverbank','TreeInk','Bark','ShoreRock'): p.use_smooth=True
            rgba=tuple(int(color[i:i+2],16)/255. for i in (0,2,4))+(1.,)
            tri=[Vector(vs[v]) for v in list(p.vertices)[:3]]
            normal=(tri[1]-tri[0]).cross(tri[2]-tri[0])
            axis=max(range(3),key=lambda j:abs(normal[j]))
            for li in p.loop_indices:
                v=mesh.loops[li].vertex_index
                x,y,z=vs[v]
                if kind=='ShoreRock':
                    mineral=.98+.045*sin(1.7*x+.82*y-2.4*z)+.026*sin(.94*x-2.1*y+.43*z)
                    ink.data[li].color_srgb=(rgba[0]*mineral,rgba[1]*mineral,rgba[2]*mineral,1.)
                else:
                    ink.data[li].color_srgb=rgba
                uv.data[li].uv=([(0,1),(1,1),(1,0),(0,0)][v%4] if kind in ('Foliage','WillowSpray','BroadSpray','PineSpray')
                                else ((y if axis==0 else x)*.31,(y if axis==2 else z)*.30))
    return objects


if __name__=="__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_objects()
    plant_clear_of_eaves(g,water,HERE/'桥头_完整村落.blend')
    from ink_surface_blender import assign
    for ob in bpy.data.objects:
        if ob.type=='MESH': assign(ob,ob.name.split('__')[-1].split('.')[0])
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'桥头_集市与城门.blend'),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world/campaign/bridge_banks.glb'),export_animations=False,
                              export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True)
    print('BRIDGE_BANKS',len(g.groups),'batches',sum(len(v[0]) for v in g.groups.values()),'vertices')
