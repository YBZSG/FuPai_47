import bpy,math,csv,statistics,random
from mathutils import Vector
from pathlib import Path
out=Path(__file__).resolve().parent;root=out.parents[4]
def csv_file(name,header,rows):
    with (out/name).open('w',newline='') as f:
        w=csv.writer(f);w.writerow(header);w.writerows(rows)
land=[bpy.data.objects[n] for n in ['InkMountain','PineLanding','LowerLedge','FallsShelf','FallsFace','ListeningRock','PavilionIsle','EntrySpur','FarSpur']]
def hit(x,y):
    best=(-100,None)
    for o in land:
        ok,v,_,_=o.ray_cast((x,y,85),(0,0,-1))
        if ok and v.z>best[0]:best=(v.z,o.name)
    return best
def z(v):return hit(v.x,v.y)[0]
fold=bpy.data.objects['FarRidgeFolds'];m=fold.data
faces=[]
for p in m.polygons:
    coords=[m.vertices[i].co.copy() for i in p.vertices]
    faces.append([p.index,max((a-b).length for a in coords for b in coords),min(a.z for a in coords),max(a.z for a in coords),*[tuple(v) for v in coords]])
csv_file('removed_ridge_faces.csv',['face','diameter_m','minimum_z','maximum_z','v0','v1','v2','v3'],faces)
bpy.data.objects.remove(fold,do_unlink=True)
# Only retain short tufts growing on a broad, named rock shelf. At the base of
# each blade, fold the leaf into the rock along its central vein.
o=bpy.data.objects['BankSedges'];m=o.data;meshverts=[];meshfaces=[];colors=[];green=m.color_attributes.active_color
for p in m.polygons:
    pts=[m.vertices[i].co.copy() for i in p.vertices];base=(pts[0]+pts[1])/2
    center,owner=hit(base.x,base.y)
    if owner not in ('LowerLedge','PineLanding','FallsShelf','FarSpur','EntrySpur'):continue
    if abs(base.x+8.2)<3.1 and abs(base.y-75)<3.3:continue
    if any(hit(base.x+.40*math.cos(a),base.y+.40*math.sin(a))[0]<center-.12 for a in [k*math.pi/4 for k in range(8)]):continue
    # Keep the base sunk and curve the tip slightly downward for an asymmetric leaf, avoiding tiny isolated V marks.
    pts[0].z=center-.052;pts[1].z=center-.052;pts[3].z-=.035
    i=len(meshverts);meshverts.extend(pts);meshfaces.append([i+k for k in range(5)]);colors.append(green.data[p.loop_start].color[:])
new=bpy.data.meshes.new('GroundedSedgeBlades');new.from_pydata(meshverts,[],meshfaces);new.update()
a=new.color_attributes.new(name='Pigment',type='BYTE_COLOR',domain='CORNER')
for p,c in zip(new.polygons,colors):
    for j in p.loop_indices:a.data[j].color=c
new.materials.append(m.materials[0]);o.data=new
# Reuse canonical modeling topology. Each trunk's first shaft ring and each of
# its three root tubes is placed individually against the actual ink mountain.
with bpy.data.libraries.load(str(root/'build/art-source/竹溪三维原景.blend'),link=False) as (src,dst):
    dst.objects=['PineGroves']
source=dst.objects[0]
tree=bpy.data.objects['PineGroves'];tree.data=source.data.copy();bpy.data.objects.remove(source,do_unlink=True)
m=tree.data;v=m.vertices;assert len(v)%260==0
soil_v=[];soil_f=[];soil_c=[];audit=[];rs=random.Random(7723)
def mean(group):return sum([q.co for q in group],Vector())/len(group)
for j in range(len(v)//260):
    start=j*260;g=v[start:start+260];foot=mean(g[:7]);tree_h=(max(p.co.z for p in g)-foot.z)
    # The existing long tripod starts on the second trunk ring. Collapse its
    # attachment down to the actual root collar and shorten the projected toe.
    before=[p.co.z-z(p.co) for p in g[:7]]
    start_gaps=[];end_gaps=[]
    for p in g[:7]:p.co.z=z(p.co)-.12
    for k in range(3):
        at=84+k*12;stem=g[at:at+6];toe=g[at+6:at+12]
        start_gaps.extend(p.co.z-z(p.co) for p in stem);end_gaps.extend(p.co.z-z(p.co) for p in toe)
        for p in stem:
            p.co.x=foot.x+(p.co.x-foot.x)*.67;p.co.y=foot.y+(p.co.y-foot.y)*.67
            p.co.z=z(p.co)+.045
        for p in toe:
            p.co.x=foot.x+(p.co.x-foot.x)*.62;p.co.y=foot.y+(p.co.y-foot.y)*.62
            p.co.z=z(p.co)-.095
    # Soil discoloration breaks into an asymmetric ellipse, dark and strongest
    # only against the collar. Boundary is buried in the terrain to avoid a decal edge.
    ang=rs.uniform(0,2*math.pi);cnt=13;ring=[];mid=[]
    for i in range(cnt):
        a=2*math.pi*i/cnt;rad=tree_h*rs.uniform(.115,.168)
        dx=rad*math.cos(a);dy=rad*.62*math.sin(a)
        x=foot.x+dx*math.cos(ang)-dy*math.sin(ang);y=foot.y+dx*math.sin(ang)+dy*math.cos(ang)
        ring.append((x,y,hit(x,y)[0]-.035))
        x=(x+foot.x)/2;y=(y+foot.y)/2
        mid.append((x,y,hit(x,y)[0]+.022))
    center=(foot.x,foot.y,z(foot)+.042)
    for i in range(cnt):
        k=(i+1)%cnt
        for tri,c in [((center,mid[i],mid[k]),'6e765b'),((mid[i],ring[i],ring[k]),'858b71'),((mid[i],ring[k],mid[k]),'83896e')]:
            t=len(soil_v);soil_v.extend(tri);soil_f.append((t,t+1,t+2));soil_c.append(c)
    audit.append([j,*foot,hit(foot.x,foot.y)[1],min(before),max(before),max(start_gaps),max(end_gaps),max(p.co.z-z(p.co) for p in g[:7]),max(p.co.z-z(p.co) for k in range(3) for p in g[90+k*12:96+k*12])])
csv_file('tree_support.csv',['id','blender_x','blender_y','blender_z','ground','shaft_min_before','shaft_max_before','tripod_high_before','toe_max_before','shaft_max_after','toe_max_after'],audit)
soil=bpy.data.meshes.new('RootCollars');soil.from_pydata(soil_v,[],soil_f);soil.update()
a=soil.color_attributes.new(name='Pigment',type='BYTE_COLOR',domain='CORNER')
for p,c in zip(soil.polygons,soil_c):
    for i in p.loop_indices:a.data[i].color_srgb=tuple(int(c[j:j+2],16)/255 for j in [0,2,4])+(1,)
soil.materials.append(new.materials[0]);collar=bpy.data.objects.new('RootCollars',soil);bpy.context.collection.objects.link(collar)
objs=[bpy.data.objects[n] for n in ['BankShingle','BankSedges','PineSurfaceRoots','PavilionRafters','PineGroves','RootCollars']]+[bpy.data.objects['Stone%02d'%i] for i in range(17)]
bpy.ops.object.select_all(action='DESELECT')
for o in objs:o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(out/'creek_details.glb'),use_selection=True,export_vertex_color='ACTIVE',export_animations=False)
bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out/'creek_details.blend'),compress=True)
print('QA',len(audit),len(faces),max(f[1] for f in faces),min(f[2] for f in faces),len(meshfaces))
