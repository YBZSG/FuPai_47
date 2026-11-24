import bpy,json,math
from pathlib import Path
from mathutils import Vector
root=Path("F:/音游/FuPai_47")
s=bpy.data.scenes["竹溪 · 三维原景"];bpy.context.window.scene=s
bank=s.objects["ShaleBanks"].data
bounds=json.loads((root/"assets/art/creek_rocks.json").read_text())["wash_bounds"]
uv=bank.uv_layers.new(name="ShaleWash")
for poly in bank.polygons:
    k=poly.vertices[0]//36
    points=[bank.vertices[k*36+j].co for j in range(36)]
    low=[min(v[i] for v in points) for i in range(3)];hi=[max(v[i] for v in points) for i in range(3)]
    for li in poly.loop_indices:
        v=bank.vertices[bank.loops[li].vertex_index].co
        x,y,z=[(v[i]-low[i])/(hi[i]-low[i]) for i in range(3)]
        a=max(0,min(1,.06+.88*x))*24.;j=int(a);f=a-j
        band=[(1-f)*x0+f*x1 for x0,x1 in zip(bounds[k%3][j],bounds[k%3][min(24,j+1)])]
        vpos=max(.02,min(.97,.16+.23*(1-y)+.57*(1-z)))
        uv.data[li].uv=(band[0],1.-((1-vpos)*band[1]+vpos*band[2]))
bamboo=s.objects["BambooBanks"].data
for v in bamboo.vertices:
    if v.co.x>0 and v.co.y>53: v.co.x+=5.;v.co.z+=1.0
for v in s.objects["InkMountain"].data.vertices:
    x,y,z=v.co
    if y>93:
        w=min(1.,(y-93)/14.)*math.exp(-(x/40.)**2)
        v.co.z-=max(0,z)*w*.42
# 材质工作用的主角衣褶、腰包和带扣。站立时有安静的大墨面，跳起来能看见分开的腿。
a=bpy.data.scenes["竹溪 · 斗笠侠客"]
bpy.context.window.scene=a
pre=(root/"build/art-source/竹溪造景.py").read_text("utf8")
exec(pre[:pre.index("# 连续河床")].replace('S=bpy.data.scenes.new("竹溪 · 三维原景")','S=bpy.data.scenes["竹溪 · 斗笠侠客"]'))
b=Batch()
# 带扣和敛在背后的短甲片，按衣身弧度弯曲。
rings(b,[(0,-.013,-.028,.237,.165),(0,-.013,.038,.247,.170)],"302623",14)
b.part([(-.08,-.172,.037),(.049,-.177,.035),(.055,-.175,-.022),(-.079,-.17,-.021)],[(0,1,2,3)],"97794e")
b.part([(-.244,-.08,.37),(-.113,-.145,.45),(.215,-.074,.26),(.216,-.090,.22),(-.098,-.159,.37)],[(0,1,4),(1,2,3,4)],"737b70")
b.make("BackBinding",a.objects["Torso"])
for side,suf in [(-1,"L"),(1,"R")]:
    b=Batch();b.part([(side*.052,-.15,.004),(side*.086,-.147,.006),(side*.154,-.199,-.28),(side*.225,-.234,-.48),(side*.182,-.240,-.44)],[(0,1,2),(0,2,4),(4,2,3)],"858e80");b.make("CoatFold"+suf,a.objects["Coat"+suf])
def export(scene,name):
    bpy.context.window.scene=scene
    bpy.ops.export_scene.gltf(filepath=str(root/"assets/world"/name),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
export(a,"creek_traveler.glb");export(s,"creek_valley.glb")
print("art revision",len(bank.polygons))

