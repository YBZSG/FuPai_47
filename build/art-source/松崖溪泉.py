from pathlib import Path
import bpy, math, random
from mathutils import Vector
from math import sin,cos,pi,sqrt
root=Path("F:/音游/FuPai_47")
pre=(root/"build/art-source/竹溪造景.py").read_text("utf8")
exec(pre[:pre.index("# 连续河床")].replace('S=bpy.data.scenes.new("竹溪 · 三维原景")','S=bpy.data.scenes["竹溪 · 三维原景"]'))
land=S; actor=bpy.data.scenes["竹溪 · 斗笠侠客"]; combined=bpy.data.scenes["踏石过溪 · 总览"]
def crag(name,x,y,rx,ry,h,seed,angle):
    b=Batch(); rg=random.Random(seed);n=19;vs=[];faces=[];cols=[];cs=cos(angle);sn=sin(angle)
    radial=[.93+rg.uniform(-.13,.11)+.075*cos(i*1.7) for i in range(n)]
    ang=[2*pi*(i+rg.uniform(-.21,.21))/n for i in range(n)]
    cuts=[rg.uniform(-.11,.09) for i in range(n)]
    for layer,(z,span,dx) in enumerate([(-.46,.94,-.01),(.07,1.03,0),(.18,.98,.005),(.31,.96,.013),(.42,.82,-.035),(.50,.88,-.056),(.77,.81,-.065),(.82,.85,-.075),(.96,.70,-.08),(1.0,.29,-.065)]):
        for i,a in enumerate(ang):
            tx=(cos(a)*span*radial[i]+dx)*rx;ty=sin(a)*span*radial[i]*ry
            vs.append((x+tx*cs-ty*sn,y+tx*sn+ty*cs,z*h+(.07 if layer==9 else .61)*cuts[i]*h+.06*tx))
        if layer:
            for i in range(n):
                j=(i+1)%n;l=(layer-1)*n;u=layer*n
                faces.extend([(l+i,l+j,u+j),(l+i,u+j,u+i)])
                hue= "a6b099" if layer>=8 else ("808476" if layer in [3,5,7] else "838980")
                cols.extend([hue,hue])
    faces.append(tuple(range(9*n,10*n)));cols.append("a5a687")
    b.part(vs,faces,cols);return b.make(name)
slabs=[crag("PineLanding",-9.7,27.4,5.6,5.7,2.38,33,-.28),crag("LowerLedge",-10.1,20.9,4.0,4.8,1.15,111,.28),
       crag("FallsFace",15.1,45.8,7.,7.3,6.65,97,.71),crag("FallsShelf",11.5,43.5,4.8,4.3,2.39,113,-.21),
       crag("ListeningRock",-10.4,54.1,4.2,5.3,2.60,82,.43),crag("PavilionIsle",-8.2,75.,4.4,4.0,1.08,266,-.2)]
def surface(x,y):
    z=-.10
    for o in slabs:
        ok,at,n,idx=o.ray_cast(Vector((x,y,25)),Vector((0,0,-1)))
        if ok: z=max(z,at.z)
    return z
pav=land.objects["FordPavilion"];bottom=min(v.co.z for v in pav.data.vertices);pav.location.z=surface(-8.2,75)-bottom-.13
# 千年松分出两根负重臂。整株偏向水面，根尖落在各自下方真实的岩面。
trunk=Batch();leaves=Batch();uvs=[]
def limb(points,radii,h):
    n=10;vs=[];fs=[]
    for i,p in enumerate(points):
        p=Vector(p);axis=(Vector(points[min(i+1,len(points)-1)])-Vector(points[max(0,i-1)])).normalized()
        u=axis.cross(Vector((0,1,0))).normalized();v=axis.cross(u)
        for j in range(n):
            a=2*pi*j/n+i*.09
            vs.append(p+radii[i]*(u*cos(a)*(1.0+.08*sin(j*2.))+v*sin(a)))
        if i:
            for j in range(n):fs.append(((i-1)*n+j,(i-1)*n+(j+1)%n,i*n+(j+1)%n,i*n+j))
    if len(points)>1:fs.append(tuple(range((len(points)-1)*n,len(points)*n)))
    trunk.part(vs,fs,h)
exec((root/"build/art-source/松枝与远岭.py").read_text("utf8").split("def plume(",1)[1].split("def tree(",1)[0].join(["def plume(",""]))
base=Vector((-9.0,27.6,surface(-9.,27.6)-.065))
def B(p):return base+Vector(p)
limb([B(p) for p in [(-.1,0,0),(.11,-.18,.33),(.68,-.36,.91),(.83,-.13,1.51),(.43,.10,1.96),(-.13,.03,2.31),(-.51,.10,2.86),(-.33,-.08,3.38),(.18,-.20,3.78)]],[.53,.43,.35,.30,.25,.24,.195,.145,.11],"353a32")
for dx,dy in [(2.32,-.69),(.51,-1.60),(-1.82,.45),(-.63,1.38)]:
    ps=[B((0,0,.52))]
    for t in [.28,.61,1.]:
        x=base.x+t*dx;y=base.y+t*dy+.11*sin(pi*t)
        ps.append(Vector((x,y,surface(x,y)+.19*(1-t)-.04*t)))
    limb(ps,[.29,.22,.105,.013],"44453a")
fans=[([(-.1,.03,2.3),(.73,.08,2.39),(1.64,-.08,2.50),(2.49,-.32,2.37),(3.22,-.41,2.63)],.20,1.65),
      ([(.52,.02,1.89),(.16,-.56,2.05),(-.75,-.94,2.06),(-1.21,-1.01,2.26)],.15,1.20),
      ([(-.42,.1,2.88),(-1.19,.49,3.01),(-1.95,.68,3.22),(-2.60,.86,3.18)],.16,1.56),
      ([(-.30,-.07,3.36),(.40,.38,3.62),(1.38,.55,3.60),(2.11,.62,3.85)],.14,1.5),
      ([(.16,-.2,3.76),(.58,-.40,4.06),(1.02,-.40,4.23)],.10,1.75)]
for k,(path,rad,wide) in enumerate(fans):
    pos=list(map(B,path));limb(pos,[rad*(1-.86*j/(len(pos)-1)) for j in range(len(pos))],"41453b")
    for j in range(5):
        a=.71*j-.72+.46*k;q=pos[-1]+Vector((cos(a)*j*.12,sin(a)*j*.14,.10*j))
        twig=pos[-2].lerp(q,.55)+Vector((0,0,-.05));limb([pos[-2],twig,q],[.057,.032,.011],"45483e")
        plume(q,wide*(.8+.09*(j%3)),.70+.14*sin(j),a,90+k*7+j)
old=trunk.make("AncientPineWood");crown=leaves.make("AncientPineBrush");uv=crown.data.uv_layers.new(name="InkFans")
for p,coords in zip(crown.data.polygons,uvs):
    for j,c in zip(p.loop_indices,coords):uv.data[j].uv=c
# 泉从斜切岩肩泻下，沿岩面量取瀑顶，流向溪心。
water=Batch(); all_uv=[]
for k,(lateral,width) in enumerate([(-.43,.42),(.16,.61),(.57,.16)]):
    vs=[];fs=[];coords=[];steps=37
    for j in range(steps):
        t=j/(steps-1);x=14.8-8.8*t;y=45.8-5.9*t+lateral
        z=surface(x,y)+.055
        w=width*(.74+.31*t+.08*sin(j*.35+k))
        for side in [-1,1]:
            xx=x-side*w*.57;yy=y+side*w*.82
            vs.append((xx,yy,max(z,surface(xx,yy)+.047)))
            coords.append(((side+1)*.5,t))
        if j:
            a=(j-1)*2;fs.append((a,a+1,a+3,a+2))
    water.part(vs,fs,"e2e3d3");all_uv.extend([[coords[i] for i in f] for f in fs])
cascade=water.make("SpringCascade");uv=cascade.data.uv_layers.new(name="FallStrokes")
for p,coords in zip(cascade.data.polygons,all_uv):
    for j,c in zip(p.loop_indices,coords):uv.data[j].uv=c
# 替换几处同样大小的河滩石，保留裸岸与缓湾之间的长短变化。
bank=land.objects["ShaleBanks"].data
for k in range(len(bank.vertices)//36):
    group=list(bank.vertices[k*36:k*36+36]);cen=sum((v.co for v in group),Vector())/36
    for v in group:
        if k%5==1: v.co.z=cen.z+(v.co.z-cen.z)*.49-.12
        if k%7==2: v.co.y=cen.y+(v.co.y-cen.y)*1.62
        if k%4==0 and 17<cen.y<37 and cen.x<0: v.co.z-=.55
# 三维描摹斗笠的不齐帽沿、前后差长的披肩和背负刀鞘。
S=actor;bpy.context.window.scene=actor
torso=actor.objects["Torso"]
b=Batch();n=21;verts=[];faces=[]
for j in range(4):
    for i in range(n):
        a=2*pi*i/n;back=(1.-sin(a))*.5
        rx=[.113,.29,.39,.434][j];ry=[.11,.155,.192,.224][j]
        zz=[.499,.420,.325,.252][j]-.21*back*(j/3)**2+.025*sin(a*4+.4)*(j/3)
        verts.append((rx*cos(a),ry*sin(a)-.018*j,zz))
    if j:
        for i in range(n):faces.append(((j-1)*n+i,(j-1)*n+(i+1)%n,j*n+(i+1)%n,j*n+i))
b.part(verts,faces,["454b45" if j//n==2 else ("586057" if j%n%4 else "6d7265") for j in range(len(faces))])
mantle=b.make("WindMantle",torso)
b=Batch();tube(b,(-.255,-.168,.37),(.219,-.205,-.25),.032,.043,"39352c",7);tube(b,(.176,-.201,-.19),(.219,-.205,-.25),.046,.048,"a28d64",7)
b.make("Scabbard",torso)
h=actor.objects["StrawHat"]
for v in h.data.vertices:
    x,y,z=v.co
    if z<.78:
        v.co.z+=.037*sin(math.atan2(y,x)*2.0+.7)+.024*x
        v.co.y-=.040*(1.-y)
# 独立角色资源保持以自身脚底为原点。
hero=actor.objects["Traveler"]
pose_nodes=["Torso","ShoulderR","ShoulderL","ElbowR","ElbowL"]
save_pose=[o.matrix_basis.copy() for o in [hero]+[actor.objects[n] for n in pose_nodes]]
hero.location=(0,0,0);hero.rotation_euler=(0,0,0)
for n in pose_nodes:actor.objects[n].rotation_euler=(0,0,0)
def export(sc,path):
    bpy.context.window.scene=sc
    bpy.ops.export_scene.gltf(filepath=str(root/"assets/world"/path),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
export(actor,"creek_traveler.glb");export(land,"creek_valley.glb")
# 保留实际可编辑的场景和总景。
mat=bpy.data.materials["原画 · 顶点墨色"]
for obj in [*slabs,old,cascade,mantle,actor.objects["Scabbard"]]: obj.data.materials.append(mat)
fm=bpy.data.materials["松针 · 破墨枝团"]
tree=fm.node_tree;tex=next(n for n in tree.nodes if n.type=="TEX_IMAGE");tex.image=bpy.data.images.load(str(root/"assets/art/creek_pine_bough.png"),check_existing=True);tex.image.pack()
uvnode=next(n for n in tree.nodes if n.type=="TEX_COORD");tree.links.new(uvnode.outputs["UV"],tex.inputs["Vector"]);crown.data.materials.append(fm)
for o in [*land.objects,*actor.objects]:
    if o.name not in combined.objects:combined.collection.objects.link(o)
for sc,file in [(land,"竹溪三维原景.blend"),(actor,"踏溪侠客.blend")]:
    bpy.data.libraries.write(str(root/"build/art-source"/file),{sc},fake_user=True,compress=True)
for o,pose in zip([hero]+[actor.objects[n] for n in pose_nodes],save_pose):o.matrix_basis=pose
bpy.context.window.scene=combined
bpy.data.libraries.write(str(root/"build/art-source/踏石过溪.blend"),{combined},fake_user=True,compress=True)
print("Modelled",len(slabs),"terraces; old pine landing",base,"cascade ends",vs[-1])

