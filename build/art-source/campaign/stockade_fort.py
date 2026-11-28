"""Wooden mountain fort: grounded terraces, enclosed cabins and joined trestles."""
from pathlib import Path
from math import sin,cos,pi,ceil,exp
import sys,random
import bpy
from mathutils import Vector

P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from bridge_master import DetailedGeometry
import build_sets as base
import stockade_path as path
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
route=base.route(2)

def span_at(x):
    return next((s for s in route if x<s['bx']),route[-1])

def height(x):
    s=span_at(x);u=max(0.,min(1.,(x-s['ax'])/(s['bx']-s['ax'])))
    return -(s['ay']+(s['by']-s['ay'])*u)*.01

def earth(x,y):
    # Lower valleys under the jumping platforms. A continuous slope supports trees and cabins.
    lift=2.8 if span_at(x)['kind']=='scaffold' else .28
    edge=max(0.,abs(y)-2.8)
    shoulder=(1.5+1.1*sin(x*.027))*(1.-exp(-edge*.16)) if y>0 else -edge*.15
    rockiness=(.55*sin(x*.18+y*.26)+.35*cos(x*.33-y*.21))*min(1.,max(0.,edge-2.)*.20)
    return height(x)-lift+shoulder+rockiness

class Fort(DetailedGeometry):
    def floor(self,a,b,near,far,color):
        vs=[];fs=[];n=max(1,ceil((b-a)/.35))
        for i in range(n+1):
            x=a+(b-a)*i/n
            for y in (near,far):vs.append((x,y,height(x)))
            if i:fs.append((2*i-2,2*i,2*i+1,2*i-1))
        self.mesh('Floor',vs,fs,color)

    def trunk(self,points,radii):
        vs=[];fs=[];n=10
        for k,p in enumerate(points):
            direction=(Vector(points[min(k+1,len(points)-1)])-Vector(points[max(0,k-1)])).normalized()
            u=direction.cross(Vector((0,1,0))).normalized();v=direction.cross(u)
            for j in range(n):
                a=j*2*pi/n
                vs.append(tuple(Vector(p)+(u*cos(a)+v*sin(a))*radii[k]))
                if k:fs.append(((k-1)*n+j,(k-1)*n+(j+1)%n,k*n+(j+1)%n,k*n+j))
        self.mesh('DarkWood',vs,fs,'46564a')

    def pine(self,x,y,z,seed):
        rng=random.Random(seed);h=5.5+rng.random()*3.5;lean=rng.uniform(-1.1,1.1)
        self.trunk([(x,y,z),(x+.1,y-.12,z+h*.3),(x+lean*.5,y+.1,z+h*.62),(x+lean,y,z+h*.9)],[.27,.20,.12,.025])
        for i in range(7):
            a=i*2.4+.3;t=.37+i*.077;r=2.1-i*.17
            start=Vector((x+lean*t,y,z+h*t));end=start+Vector((r*cos(a),r*.7*sin(a),.38))
            self.trunk([tuple(start),tuple(start.lerp(end,.58)-Vector((0,0,.18))),tuple(end)],[.085,.046,.009])
            self.foliage(tuple(end),3.3-i*.16,1.35,a*.3)
        for k in range(3):
            a=k*2.1;self.trunk([(x,y,z+.17),(x+.6*cos(a),y+.6*sin(a),z+.02),(x+cos(a),y+sin(a),z-.09)],[.10,.06,.005])

    def deck(self,a,b,near=-2.5,far=3.1):
        self.floor(a,b,near,far,'8f7856')
        # Broad planks; seams are shallow, without thick black stripes.
        for k in range(ceil((b-a)/.36)):
            xx=a+k*.36;z=height(xx)
            self.beam('Wood',(xx,near,z-.12),(xx,far,z-.12),.10,['796a50','8c795a','82745c'][k%3])
        for yy in (near+.20,far-.20):
            self.beam('DarkWood',(a,yy,height(a)-.28),(b,yy,height(b)-.28),.14)
        for xx in (a+.24,b-.24):
            z=height(xx)
            for yy in (near+.32,far-.32):
                base_z=earth(xx,yy)-.12
                self.box('Stone',(xx,yy,base_z+.12),(.62,.58,.38),'7c8270')
                self.beam('DarkWood',(xx,yy,base_z),(xx,yy,z-.18),.16)
            self.beam('Wood',(xx,near+.32,earth(xx,near+.32)+.23),(xx,far-.32,z-.32),.08)
            self.beam('Wood',(xx,far-.32,earth(xx,far-.32)+.23),(xx,near+.32,z-.32),.08)
        for xx in (a+.2,b-.2):
            self.beam('Wood',(xx,far,height(xx)),(xx,far,height(xx)+.92),.075)
        for h in (.45,.86):self.beam('Wood',(a+.2,far,height(a)+h),(b-.2,far,height(b)+h),.05)

    def roof(self,x,y,z,w,d,h=.9):
        # Thick split-shingle courses; closed roof with anchored ridge and rafter ends.
        for side in (-1,1):
            vs=[(x+sx*w*.5,y+side*t*d*.5,z+h*(1-t)+.09*t*t) for sx in (-1,1) for t in (0,1)]
            self.mesh('Wood',vs,[(0,2,3,1) if side>0 else (1,3,2,0)],'6b6751')
            for row in range(7):
                t0=row/7;t1=min(1.03,(row+1.18)/7)
                for k in range(ceil(w/.43)):
                    a=x-w/2+k*.43;b=min(x+w/2,a+.415)
                    zz=z+.035+(7-row)*.012
                    corners=[(a,y+side*t0*d/2,zz+h*(1-t0)+.09*t0*t0),(b,y+side*t0*d/2,zz+h*(1-t0)+.09*t0*t0),(b,y+side*t1*d/2,zz+h*(1-t1)+.09*t1*t1),(a,y+side*t1*d/2,zz+h*(1-t1)+.09*t1*t1)]
                    self.mesh('Wood',corners,[(0,1,2,3) if side>0 else (3,2,1,0)],['6f6c54','77735a','666852'][(k+row)%3])
            self.beam('DarkWood',(x-w*.5,y+side*d*.5,z+.07),(x+w*.5,y+side*d*.5,z+.07),.09)
            for k in range(ceil(w/.72)):
                xx=x-w*.5+k*.72
                self.beam('Wood',(xx,y,z+h-.12),(xx,y+side*(d*.5+.10),z-.02),.06)
        self.beam('DarkWood',(x-w*.5-.1,y,z+h+.10),(x+w*.5+.1,y,z+h+.10),.12)

    def hut(self,x,y,z,w,d,h,granary=False):
        self.box('Stone',(x,y,z-.32),(w+.5,d+.5,.64),'7f8876')
        self.box('Wood',(x,y,z+.03),(w,d,.14),'8b7d5c')
        for side in (-1,1):
            yy=y+side*d*.5
            for k in range(ceil(w/.32)):
                xx=x-w*.5+(k+.5)*w/ceil(w/.32)
                doorway=side<0 and abs(xx-x)<.65
                low=2.05 if doorway else 0.
                self.box('Wood',(xx,yy,z+(low+h)/2),(w/ceil(w/.32)-.012,.19,h-low),['8f8060','978665','8b7c5d'][k%3])
            if side<0:
                self.box('DarkWood',(x,yy+.14,z+1.0),(1.30,.10,2.0),'303e36')
                for sign in (-1,1):self.box('Wood',(x+sign*.72,yy+.03,z+1.0),(.26,.28,2.0),'685f49')
                self.beam('DarkWood',(x-.76,yy-.08,z+2.08),(x+.76,yy-.08,z+2.08),.08)
            for xx in (x-w*.5,x+w*.5):
                self.beam('DarkWood',(xx,yy,z-.02),(xx,yy,z+h+.06),.12)
            for zz in (.32,h-.2):self.beam('Wood',(x-w*.5,yy-.12,z+zz),(x+w*.5,yy-.12,z+zz),.07,'655e48')
        for side in (-1,1):
            xx=x+side*w*.5
            for k in range(ceil(d/.33)):
                yy=y-d*.5+(k+.5)*d/ceil(d/.33)
                low=1.1 if abs(yy-y)<.58 else h
                self.box('Wood',(xx,yy,z+low/2),(.19,d/ceil(d/.33)-.014,low),'8b7d5d')
                if low<h:
                    self.box('Wood',(xx,yy,z+(1.85+h)/2),(.19,d/ceil(d/.33)-.014,h-1.85),'8b7d5d')
                    self.box('DarkWood',(xx-side*.06,yy,z+1.47),(.08,d/ceil(d/.33),.74),'37453a')
            for j in range(6):self.beam('Wood',(xx+side*.11,y-.53+j*.21,z+1.10),(xx+side*.11,y-.53+j*.21,z+1.85),.022,'b0a17d')
            vertices=[(xx,y-d/2,z+h),(xx,y+d/2,z+h),(xx,y,z+h+.9)]
            self.mesh('Wood',vertices,[(0,1,2) if side>0 else (2,1,0)],'85795b')
            self.beam('DarkWood',vertices[0],vertices[2],.065);self.beam('DarkWood',vertices[2],vertices[1],.065)
        self.roof(x,y,z+h,w+.85,d+.90,.9)
        for k in range(3):self.box('Stone',(x,y-d*.5-.22-k*.27,z-.08-k*.14),(1.7,.48,.20),'909681')
        if granary:self.sacks(x-w*.40,y-d*.5-1.0,z-.1,6)

    def sacks(self,x,y,z,count):
        for k in range(count):
            xx=x+(k%3)*.59;yy=y+(k//3)*.48;zz=z+.30
            self.ellipsoid('Sack',(xx,yy,zz),(.36,.28,.30))
            self.beam('Rope',(xx-.1,yy,zz+.25),(xx+.1,yy,zz+.25),.022,'6d6045')

    def fence(self,a,b,y):
        for j in range(ceil((b-a)/.40)):
            xx=a+j*.40;z=earth(xx,y);h=1.8+.17*sin(j*1.7)
            self.beam('Wood',(xx,y,z-.12),(xx,y,z+h-.23),.13,'756b50')
            self.mesh('Wood',[(xx-.13,y-.13,z+h-.25),(xx+.13,y-.13,z+h-.25),(xx+.13,y+.13,z+h-.25),(xx-.13,y+.13,z+h-.25),(xx+.035,y,z+h)],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'8d7c59')
        for level in (.5,1.3):self.beam('DarkWood',(a,y-.16,earth(a,y)+level),(b,y-.16,earth(b,y)+level),.075)

g=Fort()
# Grounded path and trestle landing surfaces exactly follow the gameplay height.
for i,s in enumerate(route):
    a,b=s['ax'],s['bx'];g.group=f'Route_{i:02d}'
    if i==len(route)-1:b+=6.
    if s['kind']!='scaffold':
        if s['kind']=='timber':
            g.floor(a,b,-2.5,3.1,'8f7856')
            for xx in range(ceil(a/.42),ceil(b/.42)):
                x=xx*.42;g.beam('Wood',(x,-2.5,height(x)-.12),(x,3.1,height(x)-.12),.10,'807458')
        else:g.floor(a,b,-2.8,3.2,'a6a88d')
        for side in (-1,1):
            y=-2.8 if side<0 else 3.2
            g.mesh('Cliff',[(a,y,height(a)),(b,y,height(b)),(b,y,earth(b,y)-.2),(a,y,earth(a,y)-.2)],[(0,1,2,3)],'7f8a75')
    else:
        previous=route[max(0,i-1)]
        left=a-max(1.5,(a-previous['ax'])*.13)
        right=a+max(2.,(b-a)*.13)
        g.deck(left,right)
        if i+1==len(route) or route[i+1]['kind']!='scaffold':
            g.deck(b-(b-a)*.13-.2,b+2.1)

# Terrain is connected under every pier and beyond both shoulders.
for i,a in enumerate(range(-24,int(path.distance(120))+29,8)):
    g.group=f'Hillside_{i:03d}';vs=[];fs=[]
    ys=[-45,-25,-13,-6,-2.8,0,3.2,7,13,22,38,62]
    for row in range(9):
        x=a+row
        for y in ys:vs.append((x,y,earth(x,y)))
        if row:
            for j in range(len(ys)-1):
                p=row*len(ys)+j;fs.append((p-len(ys),p,p+1,p-len(ys)+1))
    g.mesh('Earth',vs,fs,'8d9880')

# Each phrase has a different arrangement: gate, trestles, stores, cabins, courtyard, exit.
for i,t in enumerate((3,12,22,36,42,51,57,68,74,82,88,94,104,115)):
    x=path.distance(t);y=[8.2,11.,7.,12.,8.8,7.8,11.,8.6,12.,9.,11.5,8.5,12.,8.][i]
    g.group=f'Cabin_{i:02d}'
    w=[5.4,4.2,3.6,6.2,4.4,5.8,4.1][i%7];d=4.+(i%3)*.55;z=earth(x,y)+.20
    g.box('Earth',(x,y,z-.75),(w+2.,d+2.,1.4),'8a9178')
    g.hut(x,y,z,w,d,2.8+(i%3)*.18,i in (2,3,5,8,10))
    if i in (1,4,7,9,12):g.fence(x-w*.7,x+w*.7,y-d/2-1.1)

for i,t in enumerate((8.,31.,79.,113.)):
    x=path.distance(t);z=height(x);g.group=f'Gate_{i}'
    for yy in (-9.5,4.4):
        g.box('Stone',(x,yy,earth(x,yy)+.18),(.8,.8,.65),'7c8672')
        g.beam('DarkWood',(x,yy,earth(x,yy)),(x,yy,z+4.8),.25)
        g.beam('Wood',(x-1.25,yy,earth(x-1.25,yy)),(x,yy,z+2.2),.13)
    g.beam('DarkWood',(x,-9.5,z+4.5),(x,4.4,z+4.5),.24)
    g.roof(x,-2.55,z+4.8,2.4,15.1,1.05)
    for yy in (5.0,12.0):g.fence(x-2.6,x+2.6,yy)

for i,t in enumerate((17.,28.,38.,50.,61.,98.,109.)):
    x=path.distance(t);g.group=f'Watchpost_{i}';y=6.2;z=earth(x,y)+3.1
    g.box('Wood',(x,y,z),(3.4,3.2,.24),'8d7c58')
    for xx in (-1.45,1.45):
        for yy in (-1.35,1.35):
            bottom=earth(x+xx,y+yy)
            g.beam('DarkWood',(x+xx,y+yy,bottom),(x+xx,y+yy,z+2.2),.13)
    for yy in (-1.35,1.35):
        g.beam('Wood',(x-1.45,y+yy,earth(x-1.45,y+yy)),(x+1.45,y+yy,z),.09)
        for h in (.45,.9):g.beam('Wood',(x-1.45,y+yy,z+h),(x+1.45,y+yy,z+h),.06)
    g.roof(x,y,z+2.2,4.0,3.9,.75)
    for step in range(8):
        h=(z-earth(x,y))*(step+1)/8;g.beam('Wood',(x-1.2,y-1.8,h+earth(x,y)),(x-.4,y-1.8,h+earth(x,y)),.035)
    for xx in (x-1.2,x-.4):g.beam('DarkWood',(xx,y-1.8,earth(x,y)),(xx,y-1.8,z),.05)

for i,t in enumerate(range(0,122,3)):
    x=path.distance(t)+1.5;y=7.5+(i%4)*2.1;g.group=f'Pine_{i:02d}'
    g.pine(x,y,earth(x,y),310+i)
    if i%3==0:
        g.rock((x-4,y+4,earth(x-4,y+4)-.3),(3.3,3.0,2.4),600+i)
    if i%3==1:
        g.group=f'NearRock_{i:02d}';g.rock((x,-5.4,earth(x,-5.4)-.25),(2.8,2.0,1.6),700+i)
        # Broken scree and low juniper grow into the foot of the same outcrop.
        for j,(dx,dy,r,h) in enumerate(((-1.4,.9,.74,.58),(1.3,.25,.95,.62),(2.2,-.3,.52,.34))):
            xx=x+dx;yy=-5.4+dy;zz=earth(xx,yy)
            g.rock((xx,yy,zz-.12),(r,r*.62,h),1300+3*i+j)
        for dx,dy in ((1.1,.9),(1.7,.6),(-1.5,.7)):
            xx=x+dx;yy=-5.4+dy;zz=earth(xx,yy)
            g.trunk([(xx,yy,zz-.12),(xx+.18,yy+.04,zz+.30),(xx+.48,yy+.02,zz+.46)],[.045,.022,.004])
            g.foliage((xx+.35,yy,zz+.37),1.30,.61,dx)
    if i%2==0:
        g.group=f'ShoulderRock_{i:02d}';g.rock((x+3.,4.7,earth(x+3.,4.7)-.3),(2.3,1.7,1.65),900+i)
        for k in range(3):
            xx=x+2+k*.7;yy=5.8;zz=earth(xx,yy)
            g.trunk([(xx,yy,zz),(xx+.15,yy,zz+.35),(xx+.4,yy+.1,zz+.7)],[.06,.035,.005])
            g.foliage((xx+.3,yy+.1,zz+.6),1.4,.8,k*.7)

for i,t in enumerate((6.,20.,43.,66.,85.,117.)):
    x=path.distance(t);g.group=f'TrackedGrain_{i}';g.sacks(x,3.4,earth(x,3.4),3+i%3)

# Groups of pines over the first shoulder separate the stockade from the
# distant ridges. Their feet follow the same hillside as the near cabins.
for i,t in enumerate((6.,17.,28.,40.,53.,65.,71.,85.,101.,115.)):
    x=path.distance(t);g.group=f'HighGrove_{i:02d}'
    for j,(dx,yy) in enumerate(((-3.6,23.),(0.,26.),(3.1,24.4),(5.5,29.))):
        g.pine(x+dx,yy,earth(x+dx,yy)-.20,1700+i*4+j)

for i,x in enumerate(range(-45,int(path.distance(120))+80,46)):
    g.group=f'Ridge_{i:02d}'
    g.mountain((x,65.,height(x)-8),(48,28,22+(i%3)*6),110+i)
    g.mountain((x+14,110.,height(x)-9),(60,34,34),230+i)

path.save_route()
# Distant silhouettes continue around the outside of the switchbacks.
for i,s in enumerate(range(-25,int(path.distance(120))+55,54)):
    x,y,_=path.at(s,-78.)
    g.group=f'OuterRidge_{i:02d}'
    g.mountain((x,y,height(s)-11),(50,33,29+(i%3)*6),1400+i)
for i,s in enumerate((-70.,path.distance(120)+65.)):
    for k,offset in enumerate((-65.,0.,65.)):
        x,y,_=path.at(s,offset);g.group=f'ValleyEnd_{i}_{k}'
        g.mountain((x,y,height(s)-12),(52,42,38),1500+i*10+k)
source={name:list(vs) for name,(vs,_,_) in g.groups.items()}
centers={}
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0];bounds=centers.setdefault(prefix,[float('inf'),-float('inf')])
    bounds[0]=min(bounds[0],min(v[0] for v in vs));bounds[1]=max(bounds[1],max(v[0] for v in vs))
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0];anchor=sum(centers[prefix])*.5;px,py,angle=path.at(anchor)
    if prefix.startswith(('OuterRidge_','ValleyEnd_')):continue
    for i,(x,y,z) in enumerate(vs):
        if prefix.startswith(('Route_','Hillside_')):xx,yy,_=path.at(x,y)
        else:xx=px+(x-anchor)*cos(angle)-y*sin(angle);yy=py+(x-anchor)*sin(angle)+y*cos(angle)
        vs[i]=(xx,yy,z)

mat=bpy.data.materials.new('木寨 · 木褐岩灰墨绿');mat.use_nodes=True
bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink';mat.node_tree.links.new(attr.outputs['Color'],bs.inputs['Base Color']);bs.inputs['Roughness'].default_value=1.
for name,(vs,fs,colors) in g.groups.items():
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Surface');kind=name.split('__')[1]
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=kind=='Distant'
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        face=tuple(poly.vertices);normal=(Vector(source[name][face[1]])-Vector(source[name][face[0]])).cross(Vector(source[name][face[2]])-Vector(source[name][face[0]]))
        axis=max(range(3),key=lambda k:abs(normal[k]))
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba;vertex=mesh.loops[li].vertex_index;p=source[name][vertex]
            if kind=='Foliage':uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][vertex%4]
            else:uv.data[li].uv=((p[0] if axis!=0 else p[1])*.32,(p[2] if axis!=2 else p[1])*.28)
bpy.context.scene.name='木栅听风 · 山门栈台粮寨'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'山寨_完整木寨.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/stockade_fort.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('STOCKADE_FORT',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',flush=True)
