import bpy,math,json
from pathlib import Path
from mathutils import Vector
root=Path("F:/音游/FuPai_47")
pre=(root/"build/art-source/竹溪造景.py").read_text("utf8")
exec(pre[:pre.index("# 连续河床")].replace('S=bpy.data.scenes.new("竹溪 · 三维原景")','S=bpy.data.scenes["竹溪 · 三维原景"]'))
plan=json.loads((root/"data/story/routes.json").read_text("utf8"))[0];sp=[];base=750.
for i,(start,kind,rise) in enumerate(plan):
    end=plan[i+1][0] if i+1<len(plan) else 120000; a=start;j=0
    while a<end:
        step=1000 if kind=="stone" else ([2000,2500,1500,3000][j%4] if kind in ["pine","scaffold","roof"] else 2000)
        b=min(a+step,end);u=(b-start)/(end-start)
        h=base+rise*u+math.sin(math.pi*u)*math.sin(j*1.37+i)*44
        sp.append((a,b,sp[-1][3] if sp else base,h));a=b;j+=1
    base+=rise
def level(t):
    a,b,ya,yb=next(v for v in sp if v[0]<=t<v[1]);return ya+(yb-ya)*(t-a)/(b-a)
def tongue(name,exit_bank):
    b=Batch();pts=[];faces=[];tints=[]
    t0=64000 if exit_bank else 48000;speed=3.85 if exit_bank else 4.02
    z0=S.objects["Stone16" if exit_bank else "Stone00"].location.z
    anchor=62.4 if exit_bank else 0.
    for j in range(14):
        f=j/13;dx=(.13+7.1*f)*(1 if exit_bank else -1)
        y=anchor+dx;t=t0+dx/speed*1000;h=z0+(level(t0)-level(t))*.016
        reach=1.25+f*3.4
        row=[(-reach*1.15,-.31),(-reach,-.09),(-reach*.73,-.018),(-.44,0),(.46,0),(reach*.65,-.028),(reach*.88,-.14),(reach,-.46)]
        for k,(x,dz) in enumerate(row):
            shift=f*(2.4 if exit_bank else -.86);x+=shift
            pts.append((x,y+.12*sin(.73*j+k)*abs(x)*.17,h+dz))
        if j:
            for k in range(7):
                a=(j-1)*8+k;faces.append((a,a+1,a+9,a+8));tints.append("868b7b")
    b.part(pts,faces,tints)
    # 把主踏面同本岸融为一体，临水侧留出通向远谷的水路。
    root_y=anchor+(6.1 if exit_bank else -6.1)
    for j in range(4):
        side=1 if exit_bank else -1
        lump(b,(side*(4.8+2.2*j),root_y+.48*sin(j),-.12+.31*j),2.8,3.7,.95+j*.28,"929a85",861+j)
    return b.make(name)
combined=bpy.data.scenes["踏石过溪 · 总览"]
for o in [tongue("EntrySpur",False),tongue("FarSpur",True)]:
    combined.collection.objects.link(o);o.data.materials.append(bpy.data.materials["原画 · 顶点墨色"])
bpy.ops.export_scene.gltf(filepath=str(root/"assets/world/creek_valley.glb"),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
bpy.data.libraries.write(str(root/"build/art-source/竹溪三维原景.blend"),{S},fake_user=True,compress=True)
bpy.context.window.scene=combined;bpy.data.libraries.write(str(root/"build/art-source/踏石过溪.blend"),{combined},fake_user=True,compress=True)
print("terrain-matched entry and exit ledges")

