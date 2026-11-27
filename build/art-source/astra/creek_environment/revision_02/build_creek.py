import bpy, math, random
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi
out=Path(__file__).resolve().parent
root=out.parents[4]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/'assets/world/creek_valley.glb'))
base=list(bpy.context.scene.objects)
ground=[bpy.data.objects[n] for n in ('InkMountain','PineLanding','LowerLedge','FallsShelf','ListeningRock','PavilionIsle','EntrySpur','FarSpur')]
rng=random.Random(3501)
def top(x,y):
    result=-100
    for obj in ground:
        hit,pt,_,_=obj.ray_cast((x,y,85),(0,0,-1))
        if hit:result=max(result,pt.z)
    return result
class Batch:
    def __init__(self): self.v=[];self.f=[];self.c=[]
    def face(self,pts,color):
        i=len(self.v);self.v.extend(pts);self.f.append(tuple(range(i,len(self.v))));self.c.append(color)
    def mesh(self,name):
        m=bpy.data.meshes.new(name);m.from_pydata(self.v,[],self.f);m.update()
        a=m.color_attributes.new(name='Pigment',type='BYTE_COLOR',domain='CORNER')
        for p,color in zip(m.polygons,self.c):
            rgb=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))+(1,)
            for j in p.loop_indices:a.data[j].color_srgb=rgb
        m.materials.append(mat);return m
    def object(self,name):
        o=bpy.data.objects.new(name,self.mesh(name));bpy.context.collection.objects.link(o);return o
mat=bpy.data.materials.new('Creek mineral and vegetation pigment');mat.use_nodes=True
nodes=mat.node_tree.nodes; col=nodes.new('ShaderNodeVertexColor');col.layer_name='Pigment'
mat.node_tree.links.new(col.outputs[0],nodes.get('Principled BSDF').inputs['Base Color'])
support=[]
def rock(b,x,y,z,rx,ry,h,turn,wet=False):
    # Broken wedges have a steep heel, oblique crown and a narrow toe.
    # Examine the footprint against the continuous bed and the landmark meshes.
    if abs(x+8.2)<2.9 and abs(y-75)<3:return
    cnt=rng.randint(5,8);rim=[]
    for i in range(cnt):
        a=2*pi*(i+rng.uniform(-.20,.20))/cnt
        u=cos(a)*rx*rng.uniform(.78,1.05);v=sin(a)*ry*rng.uniform(.83,1.04)
        rim.append(Vector((x+u*cos(turn)-v*sin(turn),y+u*sin(turn)+v*cos(turn),0)))
    pivot=Vector((x,y,0));probes=[(x,y)]
    for i,a in enumerate(rim):
        bpt=rim[(i+1)%cnt]
        for steps in range(1,13):
            for along in range(steps+1):
                v=pivot+(a-pivot)*((steps-along)/12)+(bpt-pivot)*(along/12)
                probes.append((v.x,v.y))
    heights=[top(px,py) for px,py in probes];low=min(heights);high=max(heights)
    # Omit cliff lips and isolated high anchors. Keep each wedge rooted in one continuous shelf.
    if high-low>max(.19,h*.86) or max(heights)<-.21:return
    foot=low-max(.08,.32*h)
    crown=high+h*rng.uniform(.24,.54)
    side=rng.uniform(0,2*pi);tilt=rng.uniform(.12,.26)
    top_ring=[];mid_ring=[];foot_ring=[]
    for i,v in enumerate(rim):
        a=2*pi*i/cnt;rad=rng.uniform(.66,.94)
        top_ring.append(Vector((x+(v.x-x)*rad,y+(v.y-y)*rad,crown+h*(tilt*cos(a-side)+rng.uniform(-.08,.08)))))
        mid_ring.append(Vector((v.x,v.y,foot+(crown-foot)*rng.uniform(.27,.66))))
        foot_ring.append(Vector((v.x,v.y,foot)))
    apex=pivot.lerp(top_ring[rng.randrange(cnt)],.34);apex.z=crown+h*.18
    stone=rng.choice(['858c7b','929383','919880','7c897c']);shadow=rng.choice(['626e66','6e7568','72796d'])
    for i in range(cnt):
        j=(i+1)%cnt;A,B=mid_ring[i],mid_ring[j];C,D=top_ring[j],top_ring[i]
        b.face([foot_ring[i],foot_ring[j],B,A],shadow)
        if i%3==1:
            b.face([A,B,D],shadow);b.face([B,C,D],stone)
        else:b.face([A,B,C,D],stone)
        b.face([D,C,apex],stone if i%4 else '8c9582')
    b.face(foot_ring[::-1],shadow)
    support.append([len(support),x,y,rx,ry,foot,low,high,low-foot,len(probes)])
def tube(b,p,q,r1,r2,color):
    p,q=Vector(p),Vector(q);axis=(q-p).normalized()
    u=axis.cross(Vector((0,1,0))).normalized();v=axis.cross(u)
    for i in range(6):
        a=i*pi/3;d=(i+1)*pi/3;s=u*cos(a)+v*sin(a);t=u*cos(d)+v*sin(d)
        b.face([p+r1*s,p+r1*t,q+r2*t,q+r2*s],color)
stone_objs=[bpy.data.objects['Stone%02d'%i] for i in range(17)]
scree=Batch();herbs=Batch();roots=Batch();joinery=Batch();ridges=Batch()
for j in range(156):
    side=rng.choice([-1,1]);y=rng.uniform(-7,81); x=side*rng.uniform(5.2,18.3)
    z=top(x,y)
    if not -.36<z<3.5:continue
    for k in range(rng.randint(2,5)):
        px=x+rng.uniform(-1,1);py=y+rng.uniform(-.6,.6);basez=top(px,py)
        if not -.44<basez<3.5:continue
        r=rng.uniform(.13,.63);ht=r*rng.uniform(.34,.72)
        rock(scree,px,py,basez+ht*.62,r,r*rng.uniform(.42,.82),ht,rng.uniform(-.65,.65),basez<.03)
    # Damp crevices carry clustered, tapering sedges; each foot sampled on actual terrain.
    if z<.05 or rng.random()<.28:continue
    for t in range(rng.randint(4,10)):
        px=x+rng.uniform(-.45,.45);py=y+rng.uniform(-.32,.32);basez=top(px,py)
        if basez<.04 or abs(basez-z)>.23:continue
        for k in range(rng.randint(5,9)):
            a=rng.uniform(0,2*pi);h=rng.uniform(.09,.34);d=h*rng.uniform(.42,1);w=rng.uniform(.009,.028)
            p=Vector((px,py,basez-.012));wvec=Vector((-sin(a)*w,cos(a)*w,0))
            bent=p+Vector((d*cos(a)*.36,d*sin(a)*.36,h*.79));end=p+Vector((d*cos(a),d*sin(a),h))
            c=rng.choice(['606b43','7c8254','88905c','717849'])
            herbs.face([p-wvec*.34,p+wvec*.34,bent+wvec,end,bent-wvec],c)
# Fractured bedding exposed along the creek-facing bluffs. Place the backs into
# the measured rock walls and the lowest shelves partially beneath the water.
for side,cy,cx,span in [(-1,25.6,-7.15,4.6),(-1,52.9,-8.7,3.7),(1,43.7,9.4,3.6),(-1,75,-5.8,2.0)]:
    for j in range(17):
        py=cy+rng.uniform(-span,span)
        target=rng.uniform(.03,1.6);px=cx-side*3.5
        for step in range(55):
            px+=side*.14
            if top(px,py)>=target:break
        else:continue
        width=rng.uniform(.34,.83);ht=rng.uniform(.42,.88)
        rock(scree,px+side*.16,py,target+.22,width,width*rng.uniform(.7,1.6),ht,rng.uniform(-.8,.8))
for x,y in [(-9,27.6),(-8.4,27.1),(-9.7,28.2)]:
    for k in range(5):
        a=rng.uniform(0,2*pi);length=rng.uniform(.75,2.1);last=None
        for s in range(7):
            t=s/6;px=x+length*t*cos(a+.28*sin(t*4));py=y+length*t*sin(a+.28*sin(t*4));h=top(px,py)+.028*(1-t)
            if h<0:break
            q=(px,py,h)
            if last:tube(roots,last,q,.095*(1-(s-1)/7),.095*(1-s/7),'5a5544')
            last=q
# Roof rafters and bracket arms trace the original hip roof without altering its silhouette.
x,y=-8.2,75;z=5.44928455-4.37
for side in [-1,1]:
    for k in [-1,-.5,0,.5,1]:
        tube(joinery,(x+side*1.48,y+1.22*k,z+2.54),(x+side*2.57,y+1.66*k,z+2.72+.15*abs(k)),.055,.043,'68543e')
        tube(joinery,(x+1.48*k,y+side*1.22,z+2.54),(x+1.93*k,y+side*2.17,z+2.73+.16*abs(k)),.055,.043,'68543e')
    for s in [-1,1]:
        p=(x+1.51*side,y+1.26*s,z+2)
        tube(joinery,p,(p[0]-.54*side,p[1],z+2.52),.052,.066,'735a40')
        tube(joinery,p,(p[0],p[1]-.47*s,z+2.52),.052,.066,'735a40')
# Far ridge folds taper along real mountain surfaces, behind the pavilion.
for k in range(48):
    x=rng.choice([-1,1])*rng.uniform(17,60);y=rng.uniform(85,171);z=top(x,y)
    if z<7:continue
    pts=[]
    for j in range(6):
        px=x+j*.85;py=y+j*1.25;w=.55*sin(pi*j/5)
        pts.append(((px-w,py,top(px-w,py)+.075),(px+w,py,top(px+w,py)+.075)))
    for (l,r),(ll,rr) in zip(pts,pts[1:]):ridges.face([l,r,rr,ll],'929c88')
extra=[b.object(n) for b,n in [(scree,'BankShingle'),(herbs,'BankSedges'),(roots,'PineSurfaceRoots'),(joinery,'PavilionRafters'),(ridges,'FarRidgeFolds')]]
bpy.ops.object.select_all(action='DESELECT')
for o in stone_objs+extra:o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(out/'creek_details.glb'),use_selection=True,export_vertex_color='ACTIVE',export_animations=False)
# Keep the current original landscape in the working file for ground contact and contextual editing.
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'creek_details.blend'),compress=True)
import csv
with (out/'bank_contact.csv').open('w',newline='') as stream:
    w=csv.writer(stream);w.writerow(['index','blender_x','blender_y','radius_x','radius_y','bottom_z','minimum_ground_z','maximum_ground_z','minimum_embed_m','probe_count']);w.writerows(support)
print('DETAILS',[(o.name,len(o.data.polygons)) for o in extra],flush=True)
