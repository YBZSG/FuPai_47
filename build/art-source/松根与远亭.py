import bpy,bmesh,math
from mathutils import Vector
from pathlib import Path
root=Path("F:/音游/FuPai_47")
pre=(root/"build/art-source/竹溪造景.py").read_text("utf8")
exec(pre[:pre.index("# 连续河床")].replace('S=bpy.data.scenes.new("竹溪 · 三维原景")','S=bpy.data.scenes["竹溪 · 三维原景"]'))
combined=bpy.data.scenes["踏石过溪 · 总览"];ground=[S.objects[n] for n in ["InkMountain","PineLanding","LowerLedge","FallsFace","FallsShelf","ListeningRock","PavilionIsle"]]
def top(x,y):
    high=-20
    for o in ground:
        ok,v,n,j=o.ray_cast(Vector((x,y,80)),Vector((0,0,-1)))
        if ok:high=max(high,v.z)
    return high
tr=S.objects["PineGroves"].data;fo=S.objects["NeedleBoughs"].data;skip=[]
assert len(tr.vertices)==109*260 and len(fo.vertices)==109*465
for i in range(109):
    v=tr.vertices[i*260:i*260+260];center=sum((p.co for p in v[:7]),Vector())/7.
    if (center-Vector((-9,27.6,center.z))).length<6.9:skip.append(i);continue
    dz=top(center.x,center.y)-.14-center.z
    for p in v:p.co.z+=dz
    for p in fo.vertices[i*465:i*465+465]:p.co.z+=dz
    for k in range(3):
        end=v[84+k*12+6:84+k*12+12];where=sum((p.co for p in end),Vector())/6.
        delta=top(where.x,where.y)-.085-where.z
        for p in end:p.co.z+=delta
for mesh,count in [(tr,260),(fo,465)]:
    bm=bmesh.new();bm.from_mesh(mesh);bm.verts.ensure_lookup_table()
    doomed=[bm.verts[k*count+j] for k in skip for j in range(count)]
    if doomed:bmesh.ops.delete(bm,geom=doomed,context="VERTS")
    bm.to_mesh(mesh);bm.free();mesh.update()
# 实心台基、临水石阶、斗拱檐口和四面翘角，使远亭侧转时仍然能认出亭顶。
old=S.objects["FordPavilion"];bpy.data.objects.remove(old,do_unlink=True)
b=Batch();x,y=-8.2,75.;z=top(x,y)
def box(cx,cy,cz,rx,ry,h,color):
    vs=[(cx+i*rx,cy+j*ry,cz+k*h) for k in [0,1] for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    b.part(vs,[(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)],color)
box(x,y,z-.20,2.04,1.78,.48,"777e70")
for j in range(3):box(x,y-2.35+j*.27,z-.25,.92,.24,.14+j*.12,"9aa28f")
for xx in [-1.51,1.51]:
    for yy in [-1.26,1.26]:
        tube(b,(x+xx,y+yy,z+.20),(x+xx,y+yy,z+2.69),.114,.093,"714e3c",10)
        box(x+xx,y+yy,z+2.36,.22,.22,.16,"544a39")
for yy in [-1.29,1.29]:box(x,y+yy,z+2.49,1.77,.13,.21,"624b37")
for xx in [-1.54,1.54]:box(x+xx,y,z+2.49,.13,1.51,.21,"624b37")
for side in [-1,1]:
    for h in [.55,.81]:tube(b,(x+side*1.51,y-1.23,z+h),(x+side*1.51,y+1.23,z+h),.055,.055,"66513f",6)
# 八角攒尖顶，以屋角向上的弧线和压低的檐心撑开剪影。
levels=[(2.72,2.34,2.69,.48),(2.48,2.13,2.84,.36),(1.57,1.38,3.12,.14),(.49,.40,3.83,.07),(.11,.10,4.05,.02)]
vs=[];fs=[];col=[]
for j,(rx,ry,ht,kick) in enumerate(levels):
    for i in range(24):
        a=i*2*math.pi/24;cx=math.cos(a);sy=math.sin(a)
        xx=math.copysign(abs(cx)**.67,cx);yy=math.copysign(abs(sy)**.67,sy)
        corner=abs(math.sin(2*a))**4
        vs.append((x+rx*xx,y+ry*yy,z+ht+kick*corner))
        if j:
            t=(j-1)*24;u=j*24;l=(i+1)%24;fs.append((t+i,t+l,u+l,u+i));col.append("434c43" if j>1 else "626954")
b.part(vs,fs,col);tube(b,(x,y,z+4.03),(x,y,z+4.37),.14,.033,"554737",8)
obj=b.make("FordPavilion");combined.collection.objects.link(obj);obj.data.materials.append(bpy.data.materials["原画 · 顶点墨色"])
# 松崖附近的支撑石沿真实水面伸出，缩短过尖的岩角；将三种踏石原形再压出扁椭、缺角和分叉。
for i in range(17):
    o=S.objects["Stone%02d"%i]
    for v in o.data.vertices:
        x,y,z=v.co
        if i%4==1 and x>.12: v.co.x*=.79;v.co.y+=.24*x
        if i%4==2:v.co.y+=.14*math.sin((x+.2)*3.1)
        if i%4==3 and x<-.45: v.co.x+=(x+.45)*.39
bpy.context.window.scene=S
bpy.ops.export_scene.gltf(filepath=str(root/"assets/world/creek_valley.glb"),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
bpy.data.libraries.write(str(root/"build/art-source/竹溪三维原景.blend"),{S},fake_user=True,compress=True)
bpy.context.window.scene=combined
bpy.data.libraries.write(str(root/"build/art-source/踏石过溪.blend"),{combined},fake_user=True,compress=True)
print("grounded groves",109-len(skip),"removed competing trees",skip,"pavilion base",z)

