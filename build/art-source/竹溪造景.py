import bpy, math, random
from mathutils import Vector
from pathlib import Path
from math import sin, cos, pi, exp, sqrt
root=Path("F:/音游/FuPai_47"); out=root/"assets"/"world";out.mkdir(exist_ok=True)
src=root/"build"/"art-source"
r=random.Random(7716)
S=bpy.data.scenes.new("竹溪 · 三维原景");bpy.context.window.scene=S
def color(h):
    v=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple((s/12.92 if s<.04045 else ((s+.055)/1.055)**2.4) for s in v)+(1,)
class Batch:
    def __init__(self): self.v=[];self.f=[];self.c=[]
    def part(self,vs,faces,colors):
        i=len(self.v);self.v.extend(vs)
        self.f.extend([tuple(i+j for j in f) for f in faces])
        self.c.extend([colors]*len(faces) if isinstance(colors,str) else colors)
    def make(self,name,parent=None,at=(0,0,0)):
        m=bpy.data.meshes.new(name);m.from_pydata(self.v,[],self.f);m.update()
        o=bpy.data.objects.new(name,m);S.collection.objects.link(o);o.parent=parent;o.location=at
        att=m.color_attributes.new(name="Ink",type="BYTE_COLOR",domain="CORNER")
        cache={h:color(h) for h in set(self.c)}
        for p,h in zip(m.polygons,self.c):
            for j in p.loop_indices:att.data[j].color=cache[h]
        m.color_attributes.active_color=att
        return o
def tube(b,a,d,ra,rb,h,n=7):
    a,d=Vector(a),Vector(d);axis=(d-a).normalized()
    u=axis.cross(Vector((0,0,1)) if abs(axis.z)<.92 else Vector((0,1,0))).normalized()
    v=axis.cross(u)
    vs=[p+radius*(u*cos(i*2*pi/n)+v*sin(i*2*pi/n)) for p,radius in [(a,ra),(d,rb)] for i in range(n)]
    fs=[(i,(i+1)%n,n+(i+1)%n,i+n) for i in range(n)]+[tuple(range(2*n-1,n-1,-1))]
    b.part(vs,fs,h)
def rings(b,levels,h,n=10,twist=.12):
    vs=[];fs=[]
    for j,(x,y,z,rx,ry) in enumerate(levels):
        for i in range(n):
            a=2*pi*(i/n)+twist
            vs.append((x+rx*cos(a),y+ry*sin(a),z))
        if j:
            for i in range(n):fs.append(((j-1)*n+i,(j-1)*n+(i+1)%n,j*n+(i+1)%n,j*n+i))
    fs += [tuple(reversed(range(n))),tuple(range((len(levels)-1)*n,len(levels)*n))]
    b.part(vs,fs,h)
def lump(b,at,width,depth,height,h,seed):
    rg=random.Random(seed);n=9;vs=[];fs=[]
    x,y,z=at;angles=[2*pi*(i+rg.uniform(-.18,.18))/n for i in range(n)]
    radii=[rg.uniform(.78,1.09) for i in range(n)]
    for level,(mult,hz,shift) in enumerate([(.77,-.20,-.07),(1,.06,0),(.78,.57,.04),(.33,.88,.09)]):
        for i,a in enumerate(angles):
            vs.append((x+width*(cos(a)*radii[i]*mult+shift),y+depth*sin(a)*radii[i]*mult,z+height*(hz+rg.uniform(-.11,.11))))
        if level:
            for i in range(n):
                j=(i+1)%n;fs.extend([((level-1)*n+i,(level-1)*n+j,level*n+j),((level-1)*n+i,level*n+j,level*n+i)])
    fs.extend([tuple(range(3*n,4*n)),tuple(reversed(range(n)))])
    b.part(vs,fs,h)
def empty(name,parent=None,loc=(0,0,0)):
    o=bpy.data.objects.new(name,None);S.collection.objects.link(o);o.parent=parent;o.location=loc;return o

# 连续河床；岭脊来自成组山峰，留出溪谷尽头的远眺。
peaks=[(-32,24,17,13,22),(-48,44,28,19,27),(-29,77,19,16,19),
       (36,37,17,12,21),(44,68,29,15,22),(29,95,20,15,22),
       (-56,105,43,22,36),(-24,120,22,18,19),(58,127,38,24,24),
       (20,155,29,19,24),(-18,174,43,25,27),(-77,-11,36,29,28),
       (-100,69,45,22,36),(78,2,37,17,35),(101,67,51,24,26)]
def center(y): return 2.5*sin(y*.059+.3)+1.4*sin(y*.091)
def shore(y,x): return 12+2.3*cos(.105*y+(.5 if x<0 else 2.4))+1.5*sin(.19*y)+max(0,y-65)*.045
def height(x,y):
    d=abs(x-center(y))-shore(y,x)
    if d<0: return -.48+d*.19
    ridge=sum(h*exp(-(((x-cx)/wx)**2+((y-cy)/wy)**2)*1.22) for cx,cy,h,wx,wy in peaks)
    edge=(1-exp(-d*.14))
    rock=sin(x*.34+y*.14)*.93+cos(y*.31-x*.13)*.66+sin(x*.53+y*.36)*.24
    return -.48+edge*(2.6+ridge+min(d*.11,3.8)+rock)+.55*sin(d*.76)*exp(-d*.056)
b=Batch(); vs=[];fs=[];tints=[]
nx,ny=107,124
for j in range(ny):
    for i in range(nx):
        x=-137+i*2.6+r.uniform(-.53,.53);y=-67+j*2.17+r.uniform(-.48,.48)
        vs.append((x,y,height(x,y)))
for j in range(ny-1):
    for i in range(nx-1):
        a=j*nx+i
        for tri in [(a,a+1,a+nx+1),(a,a+nx+1,a+nx)]:
            x,y,z=vs[a]; h=height(x+.6,y)-z
            tints.append("768975" if z>2.2 and h<.19 else ("979e90" if z>1.4 else "b6b39c"))
            fs.append(tri)
b.part(vs,fs,tints);b.make("InkMountain")
# 近岸片石形成转折的水陆接缝。
b=Batch()
for i in range(280):
    y=r.uniform(-19,104);side=r.choice([-1,1]);x=center(y)+side*(shore(y,side*20)+r.uniform(-1.05,2.1));z=height(x,y)
    size=r.uniform(.35,2.2);lump(b,(x,y,max(-.50,z-.25)),size,size*r.uniform(.5,1.35),size*.61,r.choice(["839183","a7aa92","78867c","929d88"]),i+600)
b.make("ShaleBanks")
# 松为真树干、斜枝和彼此咬合的扁平分叉树冠，同一处山坡用树丛组织疏密。
b=Batch()
def pine(x,y,z,h,seed):
    rg=random.Random(seed);lean=rg.uniform(-.21,.21);defl=rg.uniform(-.12,.12)
    def p(t):return Vector((x+h*(lean*t+sin(t*5)*.035),y+h*defl*t,z+h*t))
    for a,d in [(0,.37),(.37,.72),(.72,.94)]:tube(b,p(a),p(d),h*(.046-.033*a),h*(.046-.033*d),"463e35",6)
    for k in range(6):
        f=.40+k*.10;angle=k*2.43+seed;reach=h*(.32-.18*f)*rg.uniform(.8,1.45)
        q=p(f)+Vector((cos(angle)*reach,sin(angle)*reach,h*.07))
        mid=p(f).lerp(q,.58)+Vector((0,0,-h*.05))
        tube(b,p(f),mid,h*.023,h*.014,"514b3c",5);tube(b,mid,q,h*.014,h*.006,"514b3c",5)
        lump(b,q,h*(.22-.075*f),h*(.19-.055*f),h*.09,rg.choice(["465849","50654f","5b6c55"]),seed*10+k)
    lump(b,p(.98),h*.16,h*.14,h*.08,"596e54",seed+778)
for i in range(108):
    y=r.uniform(-28,130);side=r.choice([-1,1]);x=center(y)+side*(shore(y,side*20)+r.uniform(1,20))
    pine(x,y,height(x,y)-.08,r.uniform(2.3,6.8),i+33)
b.make("PineGroves")
# 三组近岸竹丛，细叶合并为单个网格。
b=Batch()
for side,y0 in [(-1,3),(1,22),(-1,45),(1,61),(-1,78)]:
    for j in range(10):
        y=y0+r.uniform(-2.7,2.7);x=center(y)+side*(shore(y,side*20)+r.uniform(.3,1.8));z=height(x,y)-.06;h=r.uniform(2.8,6.4)
        lean=Vector((r.uniform(-1,1),r.uniform(-.7,.7),h));p=Vector((x,y,z))
        tube(b,p,p+lean,.038,.015,"5d6b4b",5)
        for k in range(4):
            base=p+lean*(.44+k*.13);tip=base+Vector((r.uniform(-.8,.8),r.uniform(-.75,.75),.26));tube(b,base,tip,.017,.008,"6e795b",4)
            for l in range(6):
                start=base.lerp(tip,(l+1)/6);d=Vector((r.uniform(-.48,.48),r.uniform(-.36,.36),r.uniform(-.44,.04)))
                mid=start+d*.45;w=Vector((.045,.022,.05))
                b.part([start,mid+w,start+d,mid-w],[(0,1,2,3)],r.choice(["4b6652","687b5b"]))
b.make("BambooBanks")
# 踏石直接使用手工建模的三个原网格；物体原点皆为上表面落脚点。
lanes=[0,-1.26,1.28,-.62,-1.55,.66,-1.06,.12,1.43,-.45,1,-1.41,-.24,1.52,-.74,.68,0]
rocks=[bpy.data.objects[n] for n in ["卧砚","折溪","苔洲"]]
for i,lat in enumerate(lanes):
    model=rocks[i%3];b=Batch()
    pal=["67786d","839082","a6ab94","b9b69b","55665d","768660","959d71"]
    for face in model.data.polygons:
        b.part([tuple(model.data.vertices[j].co) for j in face.vertices],[tuple(range(len(face.vertices)))],pal[face.material_index])
    o=b.make("Stone%02d"%i,at=(lat,i*3.90,.18+.045*sin(i*1.72)));width=1.02+.16*sin(i*1.61)
    o.scale=(width,1.18+.2*cos(i*2.3),1.65);o.rotation_euler.z=.30*sin(i*2.15)
# 对岸小亭提供朝向与距离参照。
b=Batch();x,y=-8.2,75;z=height(x,y)+.35
lump(b,(x,y,z-.25),3.25,2.7,.64,"868d79",920)
for xx in [-1.3,1.3]:
    for yy in [-1.1,1.1]:tube(b,(x+xx,y+yy,z),(x+xx,y+yy,z+2.55),.095,.078,"6f5344")
for tier in range(2):
    xw=2.10-tier*.58;yw=1.90-tier*.45;zz=z+2.4+tier*.41
    v=[(x+xx*xw,y+yy*yw,zz+.24) for xx,yy in [(-1,-1),(1,-1),(1,1),(-1,1)]]+[(x-1.02,y,zz+.98),(x+1.02,y,zz+.98),
       (x,y-yw*.97,zz-.07),(x,y+yw*.97,zz-.07)]
    b.part(v,[(0,6,4),(6,5,4),(6,1,5),(1,2,5),(2,7,5),(7,4,5),(7,3,4),(3,0,4)],"47534b")
b.make("FordPavilion")
def export(path):
    bpy.ops.export_scene.gltf(filepath=str(path),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
export(out/"creek_valley.glb")
bpy.data.libraries.write(str(src/"竹溪三维原景.blend"),{S},fake_user=True,compress=True)
print("valley",len(S.objects))

