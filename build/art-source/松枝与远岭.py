from pathlib import Path
source=Path("F:/音游/FuPai_47/build/art-source/竹溪造景.py").read_text("utf8")
exec(source[:source.index("# 连续河床")].replace('S=bpy.data.scenes.new("竹溪 · 三维原景")','S=bpy.data.scenes["竹溪 · 三维原景"]'))
exec(source[source.index("peaks="):source.index("b=Batch(); vs=[]")])
land=S.objects["InkMountain"].data
for v in land.vertices:
    x,y,z=v.co
    if y>86:
        a=exp(-((y-119.0-9*sin(x*.044))/12.0)**2)*(8.0+5.5*cos(x*.091+.7)+4*sin(x*.21))
        b=exp(-((y-151.0+8*cos(x*.055))/18.0)**2)*(20+10*cos(x*.132)+4*sin(x*.26))
        c=exp(-((y-179.0)/11.0)**2)*(28+14*sin(x*.10+.9))
        v.co.z+=a+b+c
land.update()
old=S.objects["PineGroves"];bpy.data.objects.remove(old,do_unlink=True)
trunk=Batch();leaves=Batch();uvs=[]
def plume(q,rx,ht,angle,seed):
    rg=random.Random(seed); across=Vector((cos(angle),sin(angle),0)); along=Vector((-sin(angle),cos(angle),0))
    pts=[];f=[];st=[]
    for j in range(3):
        v=j*.5
        for i in range(5):
            u=i*.25
            p=q+(u-.5)*rx*2*across+along*(sin(pi*u)*ht*.64+(v-.5)*ht*.55)
            p.z+=(v-.5)*ht+sin(pi*u)*ht*.24+(u-.5)*ht*.17
            pts.append(p);st.append((u,v))
    for j in range(2):
        for i in range(4):
            a=j*5+i;f.append((a,a+1,a+6,a+5))
    leaves.part(pts,f,"778467")
    uvs.extend([[st[t] for t in face] for face in f])
def tree(x,y,z,h,seed):
    rg=random.Random(seed); rot=rg.uniform(-2.8,2.8)
    lateral=Vector((cos(rot),sin(rot),0));depth=Vector((-sin(rot),cos(rot),0))
    foot=Vector((x,y,z-.07));arm=rg.uniform(.60,1.20)
    points=[foot+h*(lateral*a*arm+depth*d+Vector((0,0,t))) for a,d,t in [(0,0,0),(.038,-.018,.18),(.12,.008,.34),(.02,.037,.49),(-.11,.048,.67),(-.15,0,.85),(-.045,.02,.99)]]
    for i in range(6):tube(trunk,points[i],points[i+1],h*(.05-.0068*i),h*(.047-.0068*i),"504c40",7)
    for k in range(3):
        a=k*2.1+rot;v=foot+Vector((cos(a)*.16,sin(a)*.16,-.018))*h
        tube(trunk,points[1],v,h*.04,h*.012,"575244",6)
    for k in range(7):
        pin=points[2+min(4,int(k*.69))];ang=k*2.40+rot
        axis=Vector((cos(ang),sin(ang),0));reach=h*rg.uniform(.21,.39)*(1.-.065*k)
        joint=pin+axis*reach*.45+Vector((0,0,-.023*h))
        end=pin+axis*reach+Vector((0,0,.074*h))
        tube(trunk,pin,joint,h*.023,h*.012,"4a4d3e",5);tube(trunk,joint,end,h*.013,h*.005,"4b4d3e",5)
        for j in range(3):
            a=ang+(j-1)*.85;tip=end+Vector((cos(a)*.082,sin(a)*.082,.027*j))*h
            plume(tip,h*(.17+.025*j),h*(.115+.017*j),a+.75,seed+j)
        plume(end+Vector((0,0,.055*h)),h*.22,h*.105,ang-.82,seed+10)
    for a in [.4,1.6,2.8]:plume(points[-1],h*.21,h*.15,rot+a,seed)
r.seed(3885)
for i in range(109):
    y=r.uniform(-26,128);side=r.choice([-1,1]);x=center(y)+side*(shore(y,side*20)+r.uniform(.9,21))
    tree(x,y,height(x,y),r.uniform(2.8,7.),i+33)
trunk.make("PineGroves")
fol=leaves.make("NeedleBoughs")
uv=fol.data.uv_layers.new(name="BranchInk")
for p,coords in zip(fol.data.polygons,uvs):
    for j,c in zip(p.loop_indices,coords):uv.data[j].uv=c
# 木亭安排在露出水面的同一块岩台上。
pav=S.objects["FordPavilion"];pav.location.z+=.19
bpy.ops.export_scene.gltf(filepath=str(out/"creek_valley.glb"),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
bpy.data.libraries.write(str(src/"竹溪三维原景.blend"),{S},fake_user=True,compress=True)
print("pine boughs",len(fol.data.polygons),"mountain crests",max(v.co.z for v in land.vertices))

