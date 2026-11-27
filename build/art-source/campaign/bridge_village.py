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
        vs=[];fs=[];n=10
        for k,p in enumerate(points):
            direction=(Vector(points[min(k+1,len(points)-1)])-Vector(points[max(0,k-1)])).normalized()
            across=direction.cross(Vector((0,1,0))).normalized();other=direction.cross(across)
            for j in range(n):
                a=j*2*pi/n;r=radii[k]*(1+.06*sin(j*2.4+k*.7))
                vs.append(tuple(Vector(p)+(across*cos(a)+other*sin(a))*r))
                if k:fs.append(((k-1)*n+j,(k-1)*n+(j+1)%n,k*n+(j+1)%n,k*n+j))
        self.mesh('DarkWood',vs,fs,color)

    def tree(self,x,y,z,seed,pine=False):
        rng=random.Random(seed);h=4.7+rng.random()*2.2;lean=(-1 if seed%2 else 1)*(1.0+rng.random()*.8)
        points=[(x,y,z),(x+.15*lean,y-.12,z+h*.28),(x+.35*lean,y+.10,z+h*.49),(x+.80*lean,y-.08,z+h*.70),(x+lean,y+.12,z+h*.88)]
        self.stem(points,[.24,.20,.15,.095,.025])
        for i in range(6):
            a=i*2.36+rng.random()*.3;t=.40+i*.085
            start=Vector((x+lean*(t-.2),y,z+h*t));end=start+Vector((cos(a)*(1.7-i*.11),sin(a)*(1.1-i*.06),.45))
            self.stem([tuple(start),tuple(start.lerp(end,.55)+Vector((0,0,-.17))),tuple(end)],[.085,.046,.012])
            for j in range(2):
                crown=end+Vector((cos(a+1.2)*j*.65,sin(a+1.2)*j*.65,.16*j))
                self.foliage(tuple(crown),2.5-i*.1,1.35,a*.21)
        for i in range(3):
            a=i*2.1;self.stem([(x,y,z+.18),(x+.7*cos(a),y+.6*sin(a),z+.03),(x+1.0*cos(a),y+.9*sin(a),z-.08)],[.10,.065,.005])

    def floor(self,a,b,near,far,color='a4aaa0'):
        n=max(1,ceil((b-a)/.8));vs=[];fs=[]
        for i in range(n+1):
            x=a+(b-a)*i/n
            for y in (near,far):vs.append((x,y,height(x)))
            if i:fs.append((2*i-2,2*i,2*i+1,2*i-1))
        self.mesh('Floor',vs,fs,color)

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
        g.floor(a,b,-3.4,11.)
        vertices=[(a,-3.4,height(a)),(b,-3.4,height(b)),(b,11,height(b)),(a,11,height(a)),(a,-3.4,water-1),(b,-3.4,water-1),(b,11,water-1),(a,11,water-1)]
        g.mesh('Earth',vertices,[(0,4,5,1),(3,2,6,7),(0,3,7,4),(1,5,6,2)],'8c9a8b')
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

# Quiet far bank, clustered silhouettes separated by open water and trees.
for i,t in enumerate((3,7,18,22,27,35,43,52,57,65,72,78,86,91,99,105,114,119)):
    x=x_at(t);y=29.+(i%3)*5;z=water+1.4+(i%3)*.4;g.group=f'FarVillage_{i:02d}'
    g.rock((x,y,z-1.8),(9.,11.,2.),550+i,'Earth')
    w=5.2+(i%3)*1.4;h=2.8+(i%4)*.35
    g.house(x,y,z,w,5.3,h,i%5==2)
    if i%3==0:
        g.house(x+4.,y+3.5,z+.4,4.8,5.,2.5)
        g.house(x-3.,y+7.5,z+2.0,6.1,5.3,3.6)
    elif i%3==1:
        g.house(x+w*.61,y+2.,z,3.8,6.3,2.2)
        g.box('Wall',(x-3.6,y-3.0,z+.65),(3.2,.24,1.3),'b6b6a3')
        g.roof(x-3.6,y-3.0,z+1.3,3.5,.65,.18)
    else:
        g.house(x-2.7,y+5.6,z+1.2,7.1,5.8,4.2)
    g.tree(x-4.5,y-1,z,1000+i,True)

# Grain yard and the leader's compound use the same bags and a distinct gate landmark.
for block,t in enumerate((37.,84.)):
    x=x_at(t);z=height(x);g.group=f'GrainCompound_{block}'
    g.house(x,11,z,15 if block else 11,7.5,4.0,True)
    g.roof(x,6.0,z+2.6,12 if block else 9,3.0,.50)
    for sx in (-1,1):
        g.beam('DarkWood',(x+sx*4.1,4.6,z),(x+sx*4.1,4.6,z+2.72),.12)
        g.house(x+sx*9,12,z,5.5,8.,3.0)
        g.box('Wall',(x+sx*9,6.5,z+1.1),(5.8,.38,2.2),'b8bda9')
        g.roof(x+sx*9,6.5,z+2.2,6.2,1.2,.28)
    g.sacks(x-3.2,5.6,z,15)
    g.sacks(x+5.6,3.3,z,6)
    g.group=f'CourtyardPine_{block}'
    g.tree(x-5.8,4.9,z,700+block,True)
    g.group=f'GrainCart_{block}'
    g.box('Wood',(x+7.,3.,z+.55),(2.5,1.25,.13),'84765a')
    for sy in (2.38,3.62):
        for k in range(20):
            a=k*pi/10;b=(k+1)*pi/10
            g.beam('DarkWood',(x+7+.48*cos(a),sy,z+.49+.48*sin(a)),(x+7+.48*cos(b),sy,z+.49+.48*sin(b)),.038)
        for k in range(4):
            a=k*pi/4;g.beam('Wood',(x+7-.46*cos(a),sy,z+.49-.46*sin(a)),(x+7+.46*cos(a),sy,z+.49+.46*sin(a)),.025)
    g.sacks(x+6.3,2.6,z+.62,4)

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
g.group='VillageGate'
x=x_at(120.)+4.;z=height(x)
for y in (-3.1,4.6):
    g.beam('DarkWood',(x,y,z),(x,y,z+4.6),.18)
    g.box('Stone',(x,y,z+.22),(.58,.58,.44),'809387')
g.beam('Wood',(x,-3.1,z+4.25),(x,4.6,z+4.25),.18)
g.roof(x,.75,z+4.5,2.3,9.,.85)

# Near roots frame the river from below the combat line. No floating grass strips.
for i,t in enumerate((15.,31.,62.,79.,113.)):
    x=x_at(t);z=height(x)-2.8;g.group=f'NearBank_{i}'
    g.rock((x,-8.,z-.7),(4.3,3.7,1.3),800+i,'Cliff')
    for k in range(3):
        xx=x+(k-1)*.70
        g.stem([(xx,-8.,z+.10),(xx+.25,-8.,z+.55),(xx+.7,-7.8,z+.85)],[.07,.035,.008])
        g.foliage((xx+.65,-7.8,z+.83),1.8,.70,k*.45)
for i,t in enumerate((22.,29.,70.,76.,116.)):
    g.group=f'RiverBoat_{i}';g.boat(x_at(t),7.5,water+.12)

# Distant mountains use wide connected masses and woodland shoulders, not repeated cones.
for i in range(15):
    x=-20+i*37.;g.group=f'Mountain_{i:02d}'
    g.mountain((x,79.+(i%3)*9,water-5.),(43,24,15.+(i%4)*3.3),220+i)
    if i%2==0:g.mountain((x+14,125.,water-6.),(54,30,27.),420+i)
    for k in range(3):g.tree(x-12+k*8,49.+(i%2)*7,water+1.0,1900+i*3+k,True)
g.group='FarBankGround'
for x in range(-40,530,4):g.box('Earth',(x+2,57,water-.7),(4.02,35,3.),'8f9d91')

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
    if prefix=='RiverWater' or prefix.startswith(('OuterRidge_','ValleyEnd_')):continue
    following=prefix.startswith(('Route_','Bridge0_','Bridge1_','LandingHouse_','StoneArch_')) or prefix in ('FarBankGround','VillageEnds','ReopenedBridge')
    anchor=sum(centers[prefix])*.5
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
        poly.use_smooth=name.endswith('__Distant')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        face=tuple(poly.vertices)
        normal=(Vector(source[face[1]])-Vector(source[face[0]])).cross(Vector(source[face[2]])-Vector(source[face[0]]))
        axis=max(range(3),key=lambda k:abs(normal[k]))
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            vertex=mesh.loops[li].vertex_index
            if kind=='Foliage':uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][vertex%4]
            else:
                p=source[vertex]
                across=p[0] if axis!=0 else p[1]
                along=p[2] if axis!=2 else p[1]
                scale=(.22,.26) if kind=='Wall' else (.38,.33) if kind in ('Wood','DarkWood') else (.32,.32)
                uv.data[li].uv=(across*scale[0],along*scale[1])
bpy.context.scene.name='桥头行 · 两岸村落与连檐'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'桥头_完整村落.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/bridge_village.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('BRIDGE_VILLAGE',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',len(landings),'roof landings',flush=True)
