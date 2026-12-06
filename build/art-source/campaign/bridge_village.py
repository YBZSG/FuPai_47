"""A continuous village, two crossings, granaries and playable roof ridges."""
from pathlib import Path
from math import sin,cos,pi,ceil
import sys,json,random
import bpy
from mathutils import Vector

P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from bridge_master import DetailedGeometry
import build_sets as base
import bridge_path
from riverside import plant_clear_of_eaves,river_tree,wood,quay_house,eaves
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
route=base.route(1)
water=-10.6

def height(x):
    for s in route:
        if x<s['bx']:
            t=max(0.,min(1.,(x-s['ax'])/(s['bx']-s['ax'])))
            return -(s['ay']+(s['by']-s['ay'])*t)*.01
    return -route[-1]['by']*.01

def x_at(seconds):
    for s in route:
        if seconds*1000<=s['b']:
            return s['ax']+(s['bx']-s['ax'])*(seconds*1000-s['a'])/(s['b']-s['a'])
    return route[-1]['bx']

class Village(DetailedGeometry):
    def rock(self,center,size,seed,kind='Cliff'):
        rng=random.Random(seed);x,y,z=center;a,b,c=size
        vs=[];fs=[];n=18;phase=rng.random()*pi*2
        for level,(height_scale,width_scale) in enumerate(((0.,1.),(.18,1.03),(.43,.94),(.68,.79),(.87,.55),(1.,.18))):
            for j in range(n):
                angle=j*2*pi/n
                radius=width_scale*(1.+.09*sin(angle*3+phase)+.045*cos(angle*5-phase))
                vs.append((x+a*radius*cos(angle)+a*.12*height_scale,y+b*radius*sin(angle),z+c*height_scale+.06*c*sin(angle*2+phase)*sin(pi*height_scale)))
                if level:fs.append(((level-1)*n+j,(level-1)*n+(j+1)%n,level*n+(j+1)%n,level*n+j))
        fs.append(tuple(range(5*n,6*n)))
        self.mesh(kind,vs,fs)

    def stem(self,points,radii,color='384c47'):
        wood(self,points,radii,color,'DarkWood')

    def tree(self,x,y,z,seed,pine=False):
        species='pine' if pine and seed%3 else 'willow' if seed%3==0 else 'hackberry'
        river_tree(self,x,y,z,seed,species)

    def floor(self,a,b,near,far,color='a4aaa0',sides=False):
        n=max(1,ceil((b-a)/.8));vs=[];fs=[]
        for i in range(n+1):
            x=a+(b-a)*i/n
            for y in (near,far):vs.append((x,y,height(x)))
            if i:fs.append((2*i-2,2*i,2*i+1,2*i-1))
        self.mesh('Floor',vs,fs,color)
        if sides:
            # Follow each paving row around bends. A single chord pokes through the verge.
            count=len(vs)
            walls=[(i,i+count,i+count+2,i+2) for i in range(0,count-2,2)]
            walls.extend((i,i+2,i+count+2,i+count) for i in range(1,count-2,2))
            walls.extend(((0,1,count+1,count),(count-2,2*count-2,2*count-1,count-1)))
            self.mesh('Earth',vs+[(x,y,water-1) for x,y,z in vs],walls,'8c9a8b')

    def sacks(self,x,y,z,number):
        for k in range(number):
            xx=x+(k%4)*.55;yy=y+(k//4)*.48;zz=z+.28
            self.ellipsoid('Sack',(xx,yy,zz),(.35,.29,.29))
            self.beam('Rope',(xx-.14,yy,zz+.23),(xx+.15,yy,zz+.23),.012,'7e6f50')

    def arch(self,a,b,z):
        # Open masonry arch below the deck; the water remains visible through it.
        center=(a+b)*.5;radius=(b-a)*.5;vs=[];fs=[];n=24
        for side in (-1,1):
            for outer in (False,True):
                for i in range(n+1):
                    angle=pi*i/n
                    vs.append((center+radius*cos(angle),side*1.5,z+(2.0+(.48 if outer else 0))*sin(angle)))
        for side in range(2):
            off=side*(n+1)*2
            for i in range(n):fs.append((off+i,off+i+1,off+n+2+i,off+n+1+i))
        for outer in range(2):
            off=outer*(n+1)
            for i in range(n):fs.append((off+i,off+i+1,off+i+1+2*(n+1),off+i+2*(n+1)))
        self.mesh('Stone',vs,fs,'78867d')

g=Village()
g.groves=[]
crossings=[(x_at(16),x_at(32)),(x_at(64),x_at(80))]
roof_exits={s['bx']:s['bx']-s['ax'] for i,s in enumerate(route) if s['kind']=='roof' and (i+1==len(route) or route[i+1]['kind']!='roof')}
crossings=[(a-roof_exits.get(a,0.)*.11-(.20 if a in roof_exits else 0.),b) for a,b in crossings]
g.group='RiverBack'
g.box('Water',(235,32,water-.04),(530,44,.08))
for index,(a,b) in enumerate(crossings):
    g.group=f'RiverCrossing_{index}'
    g.box('Water',((a+b)/2,-15,water-.04),(b-a+3,56,.08))

# The walkable route and the banks are connected volumes. Roof runs have a lower street.
for i,s in enumerate(route):
    a=s['ax'];b=s['bx'];kind=s['kind'];g.group=f'Route_{i:02d}'
    if kind=='bridge':continue
    if a in roof_exits and kind!='roof':a-=roof_exits[a]*.11+.20
    if kind=='roof':
        z=max(water+.12,min(-s['ay']*.01,-s['by']*.01)-4.8)
        g.box('Earth',((a+b)*.5,4.,z-.7),(b-a+.04,22.,1.4),'8c9a8b')
    else:
        g.floor(a,b,-3.4,11.,sides=True)
        # Irregular bank shelves, grouped in threes rather than a row of identical stones.
        if i%3!=1:
            for k in range(3):
                x=a+(b-a)*(.2+.22*k);r=.55+.38*sin(i*2.1+k)**2
                g.rock((x,-3.35-.15*k,height(x)-.66),(r*1.5,.55+.2*k,.70),100+i*7+k,'Stone')
    if kind!='roof' and i%3==0:
        g.tree(a+1.6,8.,height(a)-.05,200+i,True)

for a,b in [(-18.,0.),(route[-1]['bx'],route[-1]['bx']+22.)]:
    g.group='VillageEnds';g.floor(a,b,-3.4,12)
    g.box('Earth',((a+b)*.5,4.,height(a)-1.04),(b-a,16.,2.),'8c9a8b')

# Timber first, masonry second: the two crossings have visibly different structures.
for crossing,(a,b) in enumerate(crossings):
    n=ceil((b-a)/.55)
    for i in range(n):
        x=a+(b-a)*i/n;end=a+(b-a)*(i+1)/n;z=height(x)
        g.group=f'Bridge{crossing}_{i//16:02d}'
        g.floor(x,end,-1.7,1.7,'948364' if crossing==0 else '8b988d')
        # Both ends follow the route slope. Horizontal boxes used to cut through
        # the sloped surface, producing large pale wedges on the bridge deck.
        vertices=[(xx,y,height(xx)-drop) for drop in (.025,.28) for xx,y in [(x,-1.7),(end,-1.7),(end,1.7),(x,1.7)]]
        g.mesh('Wood' if crossing==0 else 'Stone',vertices,[(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],'756f58' if crossing==0 else '8b988d')
        g.mesh('Wood' if crossing==0 else 'Stone',[(x,-1.68,z+.002),(x+.018,-1.68,height(x+.018)+.002),(x+.018,1.68,height(x+.018)+.002),(x,1.68,z+.002)],[(0,1,2,3)],'625b49' if crossing==0 else '6f8077')
        if i%5==0:
            finish=min(b,x+(b-a)/n*5)
            for side in (-1,1):
                y=side*1.55;rail=.40 if side<0 else .64
                g.beam('DarkWood' if crossing==0 else 'Stone',(x,y,z-.22),(x,y,z+.76),.085 if crossing==0 else .11,'455d54' if crossing==0 else '88968a')
                g.beam('Wood' if crossing==0 else 'Stone',(x,y,z+rail),(finish,y,height(finish)+rail),.065,'7f775b' if crossing==0 else '9ba393')
        if crossing==0 and i%10==0:
            for sy in (-1.15,1.15):
                g.beam('DarkWood',(x,sy,water-.2),(x,sy,z-.2),.16)
                g.box('Stone',(x,sy,water+.35),(.72,.70,1.1),'7b8f82')
            g.beam('Wood',(x,-1.3,water+.9),(x,1.3,z-.26),.075)
    if crossing==1:
        count=5
        for i in range(count):
            aa=a+(b-a)*i/count;bb=a+(b-a)*(i+1)/count
            g.group=f'StoneArch_{i}'
            crown=min(height(aa),height(bb))-.5
            g.arch(aa,bb,crown-2.48)
            for x in (aa,bb):g.box('Stone',(x,0,(water+crown-1.2)*.5),(1.05,3.2,crown-1.2-water),'71867b')

# Opening village: low rooms, a recessed courtyard and a covered shop, not one repeating facade.
for i,(t,y,w,d,h) in enumerate([(1.5,8.5,7,5,3),(5,11,10,6,3.4),(9,8,5,6,3.1),(13,12,8.5,7,4.0)]):
    x=x_at(t);z=height(x)-.1;g.group=f'OpeningHome_{i}'
    g.house(x,y,z,w,d,h,i==2)
    if i==1:
        g.house(x+5.8,y+2.,z,4,7,2.6)
        g.box('Wall',(x+3.8,5.8,z+1.0),(5.,.34,2.),'b6bdac')
        g.roof(x+3.8,5.8,z+2.,5.4,1.0,.24)
    if i==2:g.sacks(x-1.4,6.0,z,6)

# Plots and matching load-bearing terraces use the same world layout.
from bridge_bank_layout import SITES
for i,site in enumerate(SITES):
    g.group=site.key
    quay_house(g,site.x,site.y,site.z,site.width,site.depth,site.height,site.shop)
    if i%3==0:
        g.group='FarBanksideTree_'+site.key
        g.tree(site.x-4.8,site.y+4.8,site.z-.10,1000+i,True)

# Two river storeyards: a central weighing canopy, flanking warehouses and
# an uninterrupted passage into the main store, all at one rigid road datum.
from bridge_grain_layout import YARDS, rigid_anchor
for block,yard in enumerate(YARDS):
    x=yard.anchor; z=height(x)+yard.lift; w=yard.porch_width
    g.group=f'GrainHall_{block}'
    g.house(x,11.0,z,yard.main_width,7.5,4.0,True)
    for side in (-1,1):
        wing=x+side*yard.wing_spacing
        g.group=f'GrainWing{"L" if side<0 else "R"}_{block}'
        g.house(wing,12.0,z,5.5,8.,3.0,False)
        # The facing door opens into the courtyard, not into a perimeter wall.
        for k in range(4):
            xx=wing+(k-1.5)*.47
            g.box('Stone',(xx,7.26,z-.086),(.435,1.38,.095),'9b9b85')
    g.group=f'GrainCanopy_{block}'
    roofcentre=5.63; depth=3.20; pitch=.53; y0=roofcentre-depth/2; y1=roofcentre+depth/2
    e=z+2.75
    g.roof(x,roofcentre,e,w,depth,pitch)
    # The tile surface is thin; a hidden board bed gives the timber a
    # physical seat while ensuring none of it shows through roof valleys.
    for side in (-1,1):
        v=[]
        for ix in range(-1,2):
            for i in range(9):
                t=i/8;xx=x+ix*(w/2-.025)
                v.append((xx,roofcentre+side*t*depth/2,e+pitch*(1-t)+.16*t**5+.07*abs(ix)-.051))
        f=[(k,k+1,k+10,k+9) for k in range(17) if k!=8]
        g.mesh('Wood',v,f if side>0 else [f0[::-1] for f0 in f],'524d40')
    span=w/2-.55
    for direction in (-1,1):
        xx=x+direction*span
        g.beam('Wood',(xx,y0+.12,e+.078),(xx,y1-.12,e+.078),.078,'837257')
        for yy in (y0+.18,y1-.18):
            g.box('Stone',(xx,yy,z+.028),(.47,.48,.25),'8b9384')
            g.beam('DarkWood',(xx,yy,z+.14),(xx,yy,e+.144),.113,'4a4c3e')
            g.beam('Wood',(xx,yy,e-.45),(xx-direction*.65,yy,e-.12),.076,'77694e')
    for along in (-1,1):
        yy=roofcentre+along*(depth/2-.18)
        g.beam('DarkWood',(x-span-.21,yy,e+.075),(x+span+.21,yy,e+.075),.080)
    for xx in (x-span+.12,x-span/2,x,x+span/2,x+span-.12):
        # The saddle interpolates the emitted roof bed; only its inner top
        # enters the tile shell, with no exposed vertical seam from below.
        for side in (-1,1):
            v=[]
            for t in (0.,.125,.25,.375,.5,.625,.75,.875,1.):
                yy=roofcentre+side*t*depth/2
                top=e+pitch*(1-t)+.16*t**5+.14*abs(xx-x)/w-.037
                v += [(xx-.06,yy,e+.115),(xx+.06,yy,e+.115),(xx+.06,yy,top),(xx-.06,yy,top)]
            f=[(i+j,i+j+1,i+j+5,i+j+4) for i in range(0,len(v)-4,4) for j in range(3)]
            f += [(i+3,i,i+4,i+7) for i in range(0,len(v)-4,4)] + [(0,3,2,1),(len(v)-4,len(v)-3,len(v)-2,len(v)-1)]
            g.mesh('Wood',v,f if side>0 else [row[::-1] for row in f],'76654d')
    # A subdued timber weighbench, two drying racks, and staggered loads free
    # up the centre aisle. Different work zones distinguish the two yards.
    g.group=f'GrainFurnishings_{block}'
    bench=x-(2.5 if not block else 3.8)
    for xx in (bench-.72,bench+.72):
        for yy in (5.53,6.22):
            g.beam('DarkWood',(xx,yy,z-.09),(xx,yy,z+.8),.046)
    g.box('Wood',(bench,5.87,z+.79),(1.77,.91,.14),'957c58')
    g.box('DarkWood',(bench,5.87,z+.91),(.48,.35,.10),'5d5844')
    g.beam('DarkWood',(bench,5.87,z+.92),(bench,5.87,z+1.40),.028)
    g.beam('Wood',(bench-.43,5.87,z+1.33),(bench+.43,5.87,z+1.40),.022,'b1a175')
    for dx,dz in ((-.37,1.34),(.37,1.39)):
        for dd in (-.12,.12):
            g.beam('Rope',(bench+dx,5.87,z+dz),(bench+dx+dd,5.87,z+1.13),.010,'a79873')
        g.ellipsoid('Stone',(bench+dx,5.87,z+1.11),(.16,.16,.036))
    for k in range(4):
        xx=x+yard.wing_spacing+(.4 if block else -.8)+.86*(k-1.5)
        g.box('Wood',(xx,7.05,z+.21),(.73,.67,.58),['8e7759','a28a67','827158'][k%3])
        for off in (-.24,.24):
            g.box('DarkWood',(xx+off,7.05,z+.23),(.045,.69,.56),'73604b')
    g.sacks(x+span*.64,5.87,z-.083,10 if block else 7)
    g.sacks(x-span*.53,6.55,z-.083,5)
    g.group=f'GrainCart_{block}'
    cart=x+yard.wing_spacing-.9; yc=4.87
    g.box('Wood',(cart,yc,z+.60),(2.50,1.21,.14),'84765a')
    for sy in (yc-.62,yc+.62):
        for k in range(20):
            a=k*pi/10;b=(k+1)*pi/10
            g.beam('DarkWood',(cart+.48*cos(a),sy,z+.43+.48*sin(a)),(cart+.48*cos(b),sy,z+.43+.48*sin(b)),.039)
        for k in range(4):
            a=k*pi/4;g.beam('Wood',(cart-.46*cos(a),sy,z+.43-.46*sin(a)),(cart+.46*cos(a),sy,z+.43+.46*sin(a)),.025)
    g.sacks(cart-.61,yc-.24,z+.67,4)

# Each written landing has a complete warehouse beneath it. Narrow ridge caps
# follow the route slope during the planted portion before takeoff and after landing.
landings=sorted(set([s['ax'] for s in route if s['kind']=='roof']+[s['bx'] for s in route if s['kind']=='roof'])-roof_exits.keys())
for i,x in enumerate(landings):
    z=height(x);g.group=f'LandingHouse_{i:02d}'
    before=x-landings[i-1] if i and x-landings[i-1]<15 else 8.
    after=landings[i+1]-x if i+1<len(landings) and landings[i+1]-x<15 else 8.
    width=min(7.2,min(before,after)*.78)
    roof_height=.80 if width<5 else 1.12
    floor=max(water+.45,z-2.98-roof_height)
    wall_height=z-roof_height-floor
    ground=max(water+.12,min(min(-s['ay']*.01,-s['by']*.01)-4.8 for s in route if s['kind']=='roof' and s['ax']<=x+.01 and s['bx']>=x-.01))
    depth=6.0+(i%3)*.55
    g.box('Stone',(x,0,(floor+ground-.2)*.5),(width,depth,floor-ground+.2),'78877a')
    g.house(x,0,floor,width,depth,wall_height,False)
    # The playable ridge follows the musical route's small slopes. Deform the
    # upper walls and eaves with it, rather than placing a floating helper beam.
    for name,(vertices,faces,colors) in g.groups.items():
        if name.startswith(g.group+'__'):
            for k,(xx,yy,zz) in enumerate(vertices):
                weight=max(0.,min(1.,(zz-floor-wall_height+.53)/.40))
                vertices[k]=(xx,yy,zz+(height(xx)-z)*weight)
    g.floor(x-before*.11-.20,x+after*.11+.20,-.20,.20,'344e48')
    g.box('Stone',(x+width*.22,8.5,(floor+ground-.2)*.5),(width*.75,5.,floor-ground+.2),'78877a')
    g.house(x+width*.22,8.5,floor,width*.75,5.,2.6,i%3==1)
    if i%3==0:
        g.tree(x-2.,12.,z-4.2,1500+i,True)
        g.sacks(x-1.,4.,z-4.1,4)

# Landing approaches and exits join the high street with roofed stair housings.
for i,t in enumerate((47.,63.,95.,111.)):
    x=x_at(t);z=height(x);g.group=f'RoofApproach_{i}'
    g.house(x,7.5,z-.1,6.4,7.,3.3,True)
    for k in range(7):g.box('Stone',(x-2.6+k*.42,4.6,z-.8+k*.12),(.46,1.1,.16),'859489')

# Final crossing in the background leaves a clear lane for the returning villagers.
g.group='ReopenedBridge'
final=x_at(118.5)
for i in range(24):
    x=final-9+i*.8;z=height(final)+.2+.7*sin(pi*i/23)
    g.box('Wood',(x,12,z),(.78,3.2,.18),'7b745c')
    if i<23:
        next_z=height(final)+.2+.7*sin(pi*(i+1)/23)
        for y in (10.5,13.5):g.beam('Wood',(x,y,z+.50),(x+.8,y,next_z+.50),.045,'776c50')
    if i%3==0:
        for y in (10.5,13.5):g.beam('DarkWood',(x,y,z),(x,y,z+.65),.07)
    if i%6==0:
        for y in (10.8,13.2):g.beam('DarkWood',(x,y,water-.25),(x,y,z),.11)
        g.beam('Wood',(x,10.8,water+.35),(x,13.2,z-.10),.065)
for y in (10.8,13.2):g.beam('DarkWood',(final+9.4,y,water-.25),(final+9.4,y,height(final)+.2),.11)
for x in (final-9.,final+9.4):
    g.rock((x,12,water-.9),(4.2,4.0,height(final)-water+1.1),2100+int(x),'Earth')
# Gate, roof and attached wings are authored once in bridge_banks.py.
# Keeping a second gate here put two different crowns across the same opening.

import bridge_banks
from bridge_outcrops import add_outcrops
add_outcrops(g, bridge_banks.g.groups, x_at, water)
for i,t in enumerate((22.,29.,70.,76.,116.)):
    g.group=f'RiverBoat_{i}';g.boat(x_at(t),7.5,water+.12)

# Distant mountains use wide connected masses and woodland shoulders, not repeated cones.
for i in range(15):
    x=-20+i*37.;g.group=f'Mountain_{i:02d}'
    g.mountain((x,79.+(i%3)*9,water-5.),(43,24,15.+(i%4)*3.3),220+i)
    if i%2==0:g.mountain((x+14,125.,water-6.),(54,30,27.),420+i)
    for k in range(3):g.tree(x-12+k*8,49.+(i%2)*7,water+1.0,1900+i*3+k,True)
# The old bent boxes overlap at the inner curve, leaving coplanar surfaces.
# Retain their world-space footprint as one triangulated upper skin, with a
# shallow bank skirt submerged below the water; no interior box faces remain.
g.group='FarBankGround'
ground=json.loads((P/'far_bank_ground.json').read_text(encoding='utf-8'))
xy=ground['xy']; n=len(xy)
zs=[water+.80+.032*sin(.072*x+.045*y)+.026*sin(.14*y-.021*x) for x,y in xy]
bank_edges=[(b,a,a+n,b+n) for a,b in ground['shore_edges']]
g.mesh('Earth',[(x,y,z) for (x,y),z in zip(xy,zs)]+[(x,y,water-.36) for x,y in xy],
       ground['triangles']+bank_edges,'8f9d91')
g.groups['FarBankGround__Earth'][2][-len(bank_edges):]=['829488']*len(bank_edges)

# The following camera sees both banks and looks beyond each end of the route.
# These masses are placed in world space, outside the playable river corridor.
for i,s in enumerate(range(-25,int(x_at(120.))+61,62)):
    x,y,_=bridge_path.at(s,-102.)
    g.group=f'OuterRidge_{i:02d}'
    g.mountain((x,y,water-8.),(44.,31.,25.+(i%3)*5.),3300+i)
    g.rock((x,y+8.,water-4.),(48.,34.,4.8),3400+i,'Earth')
for end,s in enumerate((-78.,x_at(120.)+76.)):
    for k,offset in enumerate((-72.,-12.,52.,111.)):
        x,y,_=bridge_path.at(s,offset)
        g.group=f'ValleyEnd_{end}_{k}'
        g.mountain((x,y,water-7.),(40.+k*3.,34.,27.+((end+k)%3)*5.),3500+end*10+k)

# The play route, crossings and shore are bent in real space, not merely viewed
# from a tilted camera. Buildings away from the route retain their rigid shape.
bridge_path.save_route()
for key in list(g.groups):
    if key.endswith('__Water'):del g.groups[key]
extent=[bridge_path.at(s,offset) for s in range(-40,540,4) for offset in (-85,150)]
min_x=min(p[0] for p in extent);max_x=max(p[0] for p in extent)
min_y=min(p[1] for p in extent);max_y=max(p[1] for p in extent)
g.group='RiverWater';g.box('Water',((min_x+max_x)/2,(min_y+max_y)/2,water-.04),(max_x-min_x,max_y-min_y,.08))
centers={}
source_vertices={name:list(vs) for name,(vs,_,_) in g.groups.items()}
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0]
    bounds=centers.setdefault(prefix,[float('inf'),-float('inf')])
    bounds[0]=min(bounds[0],min(v[0] for v in vs));bounds[1]=max(bounds[1],max(v[0] for v in vs))
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0]
    if prefix in ('RiverWater','FarBankGround') or prefix.startswith(('OuterRidge_','ValleyEnd_')):continue
    following=prefix.startswith(('Route_','Bridge0_','Bridge1_','LandingHouse_','StoneArch_','NearBank_')) or prefix in ('VillageEnds','ReopenedBridge')
    anchor=rigid_anchor(prefix)
    if anchor is None:anchor=next((p.x for p in SITES if p.key==prefix),sum(centers[prefix])*.5)
    px,py,angle=bridge_path.at(anchor)
    for i,(x,y,z) in enumerate(vs):
        if following:xx,yy,_=bridge_path.at(x,y)
        else:xx=px+(x-anchor)*cos(angle)-y*sin(angle);yy=py+(x-anchor)*sin(angle)+y*cos(angle)
        vs[i]=(xx,yy,z)

mat=bpy.data.materials.new('村渡 · 矿物色与墨骨');mat.use_nodes=True
bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink';mat.node_tree.links.new(attr.outputs['Color'],bs.inputs['Base Color']);bs.inputs['Roughness'].default_value=1.
for name,(vs,fs,colors) in g.groups.items():
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Surface')
    source=source_vertices[name]
    kind=name.split('__')[1]
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=kind in ('Distant','TreeInk','Bark','ShoreRock','ShoreSedge')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        face=tuple(poly.vertices)
        normal=(Vector(source[face[1]])-Vector(source[face[0]])).cross(Vector(source[face[2]])-Vector(source[face[0]]))
        axis=max(range(3),key=lambda k:abs(normal[k]))
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            vertex=mesh.loops[li].vertex_index
            if kind in ('Foliage','WillowSpray','BroadSpray','PineSpray'):uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][vertex%4]
            else:
                p=source[vertex]
                across=p[0] if axis!=0 else p[1]
                along=p[2] if axis!=2 else p[1]
                scale=(.22,.26) if kind=='Wall' else (.38,.33) if kind in ('Wood','DarkWood') else (.32,.32)
                uv.data[li].uv=(across*scale[0],along*scale[1])
# The two packs share the same bend and camera. Include the opposite pack's
# built surfaces before planting the village, then export the authored packs separately.
bank_surfaces=bridge_banks.make_objects(supports_only=True)
plant_clear_of_eaves(g,water)
for obj in bank_surfaces:
    mesh=obj.data
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.meshes.remove(mesh)
from ink_surface_blender import assign
for ob in bpy.data.objects:
    if ob.type=='MESH': assign(ob,ob.name.split('__')[-1].split('.')[0])
bpy.context.scene.name='桥头行 · 两岸村落与连檐'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'桥头_完整村落.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/bridge_village.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('BRIDGE_VILLAGE',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',len(landings),'roof landings',flush=True)
