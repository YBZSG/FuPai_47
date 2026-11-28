"""Mounted general and bay horse. The game animates the exported named pivots."""
from math import cos, sin, pi
from pathlib import Path
import bpy
import bmesh

here = Path(__file__).resolve().parent
world = here.parents[2]/'assets/world/campaign'
bpy.ops.wm.open_mainfile(filepath=str(here/'五关人物.blend'))
bpy.context.preferences.filepaths.save_version=0
horse=bpy.data.objects['horse']
general=bpy.data.objects['general']
horse.location=(0,0,0)
general.location=(0,0,0)
def part(root,name): return next(o for o in root.children_recursive if o.name==root.name+'__'+name)

def shape(root,name,parent,vs,fs,color,smooth=True):
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
    obj=bpy.data.objects.new(root.name+'__'+name,mesh);bpy.context.collection.objects.link(obj);obj.parent=parent
    mesh.materials.append(part(root,'Saddle' if root==horse else 'Helmet').data.materials[0])
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1.,)
    for value in ink.data:value.color_srgb=rgba
    for face in mesh.polygons:face.use_smooth=smooth
    if mesh.validate(): raise ValueError(name)
    return obj

def loft(root,name,parent,rows,color,axis='y',n=24):
    vs=[];fs=[]
    for i,(cx,cy,cz,w,h) in enumerate(rows):
        for k in range(n):
            a=k*2*pi/n
            vs.append((cx+w*cos(a),cy+(h*sin(a) if axis=='z' else 0),cz+(h*sin(a) if axis=='y' else 0)))
            if i:fs.append(((i-1)*n+k,(i-1)*n+(k+1)%n,i*n+(k+1)%n,i*n+k))
    fs.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
    return shape(root,name,parent,vs,fs,color)

for root,prefixes in ((horse,('Barrel','Chest','Haunch','Brow','Muzzle','Neck','Mane','TailInk','Ear')),
                      (general,('ArmorPlate','Scarf','SplitHem'))):
    for ob in list(root.children_recursive):
        if ob.type=='MESH' and ob.name.split('__')[-1].startswith(prefixes):
            bpy.data.objects.remove(ob,do_unlink=True)
body=part(horse,'HorseBody');neck=part(horse,'HorseNeck');head=part(horse,'HorseHead')
loft(horse,'Barrel',body,[(0,-.80,.11,.06,.12),(0,-.71,.10,.24,.30),(0,-.51,.08,.32,.38),
    (0,-.30,.05,.29,.35),(0,-.09,.04,.31,.36),(0,.16,.07,.325,.38),(0,.40,.14,.30,.38),
    (0,.55,.18,.23,.30),(0,.63,.23,.12,.20)],'463b36')
loft(horse,'Neck',neck,[(0,-.09,-.11,.23,.22),(0,-.02,.05,.235,.24),(0,.08,.25,.18,.22),
    (0,.16,.44,.135,.19),(0,.25,.60,.102,.155),(0,.31,.66,.085,.10)],'55433c','z')
loft(horse,'Face',head,[(0,-.10,.13,.075,.10),(0,-.055,.12,.125,.16),(0,.05,.08,.145,.18),
    (0,.14,.035,.114,.146),(0,.26,-.032,.085,.10),(0,.37,-.092,.091,.075),(0,.405,-.092,.069,.050)],'50413a')
for side in (-1,1):
    tag='L' if side<0 else 'R'
    loft(horse,'Ear'+tag,head,[(side*.07,-.036,.23,.036,.043),(side*.095,-.05,.32,.038,.042),
        (side*.113,-.055,.405,.008,.009)],'342f2e','z',12)
    loft(horse,'Eye'+tag,head,[(side*.117,.109,.11,.019,.015),(side*.125,.135,.11,.02,.016),
        (side*.115,.154,.105,.009,.007)],'171e20',n=12)
    loft(horse,'Nostril'+tag,head,[(side*.079,.338,-.084,.008,.022),
        (side*.086,.366,-.085,.009,.022),(side*.077,.380,-.09,.005,.010)],'242727',n=10)
loft(horse,'Crest',neck,[(0,-.26,.05,.047,.14),(0,-.20,.22,.052,.14),(0,-.09,.43,.04,.105),
    (0,.045,.63,.034,.088),(0,.18,.71,.026,.06),(0,.31,.72,.013,.026)],'282e2d','z',16)
tail=part(horse,'HorseTail')
tail.rotation_euler=(0,0,0)
loft(horse,'TailInk',tail,[(0,-.015,.04,.048,.055),(0,-.11,-.02,.084,.085),(0,-.18,-.15,.10,.10),
    (.015,-.27,-.36,.076,.09),(.025,-.305,-.52,.052,.065),(.035,-.40,-.61,.013,.019)],'272c2b','z',16)
torso=part(general,'Torso')
loft(general,'Brigandine',torso,[(0,0,.018,.214,.16),(0,.003,.10,.235,.172),
    (0,.003,.24,.246,.178),(0,.007,.32,.252,.166),(0,0,.385,.198,.135)],'485455','z')
# A single cut cloak expands from the collar and follows an articulated trailing hem.
cloak=bpy.data.objects.new('general__Cape',None);bpy.context.collection.objects.link(cloak);cloak.parent=torso;cloak.location=(0,-.105,.37)
vs=[];fs=[]
for j in range(13):
    u=j/12
    for i in range(15):
        s=(i-7)/7
        x=s*(.16+.27*u)+.04*u*u
        y=-.04-(.21+.23*u)*u+.055*s*s+.023*cos(s*3*pi+u)*(.2+.8*u)
        z=-.53*u-.065*(1-s*s)*u+.028*cos(s*2*pi)*u*u
        vs.append((x,y,z))
        if i and j:
            q=j*15+i;fs.append((q-16,q-15,q,q-1))
shape(general,'Mantle',cloak,vs,fs,'743e35')
helmet=part(general,'Head')
loft(general,'HelmPlume',helmet,[(0,-.03,.405,.018,.024),(0,-.06,.48,.040,.046),
    (.015,-.14,.50,.035,.075),(.035,-.225,.465,.011,.025)],'955346','z',14)
for side in (-1,1):
    tag='L' if side<0 else 'R'
    shoulder=part(general,'Shoulder'+tag)
    loft(general,'ShoulderGuard'+tag,shoulder,[(0,0,.022,.084,.105),(side*.012,0,-.005,.107,.12),
        (side*.022,-.004,-.10,.114,.12),(side*.027,-.01,-.135,.106,.11)],'59605b','z')
    coat=part(general,'Coat'+tag)
    loft(general,'SaddleCoat'+tag,coat,[(side*.04,0,.0,.13,.15),(side*.09,-.045,-.13,.13,.17),
        (side*.10,-.095,-.245,.123,.17),(side*.095,-.12,-.31,.11,.15)],'4e5551','z')
    # The tread passes beneath the instep. The branches and leather sit on
    # its outside edge, so the bent leg reads against the horse's dark flank.
    ankle=part(general,'Ankle'+tag)
    def side_band(name,parent,points,width,color):
        vs=[]
        for i,(x,y,z) in enumerate(points):
            before=points[max(i-1,0)];after=points[min(i+1,len(points)-1)]
            dy,dz=after[1]-before[1],after[2]-before[2]
            scale=width*.5/max(.0001,(dy*dy+dz*dz)**.5)
            vs.extend([(x,y-dz*scale,z+dy*scale),(x,y+dz*scale,z-dy*scale)])
        return shape(general,name+tag,parent,vs,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(points)-1)],color)
    outer=side*.066
    side_band('Stirrup',ankle,[(outer,.02,.103),(outer,.080,.033),(outer,.109,-.032),
                               (outer,.098,-.051),(outer,-.037,-.051),(outer,-.050,-.030),
                               (outer,-.030,.036),(outer,.02,.103)],.019,'ba9d70')
    shape(general,'StirrupTread'+tag,ankle,[(x,y,-.050) for x,y in
          [(outer,-.037),(outer,.098),(-outer,.098),(-outer,-.037)]],[(0,1,2,3)],'8b7859')
    shin=part(general,'Shin'+tag)
    side_band('BootFacing',shin,[(side*.070,.044,-.025),(side*.064,.043,-.14),
                                (side*.050,.035,-.30),(side*.048,.028,-.39)],.043,'82745e')
    thigh=part(general,'Thigh'+tag)
    loft(general,'KneeGuard'+tag,thigh,[(side*.043,.014,-.31,.085,.085),
         (side*.060,.024,-.356,.090,.098),(side*.057,.018,-.416,.085,.09),
         (side*.043,.01,-.454,.058,.061)],'797c6e','z',18)
    # A saddlecloth with a woven ochre welt provides a mid-value plane
    # behind the greave. Its lower edge follows the belly rather than the boots.
    vs=[]
    for y,dip in [(-.47,.01),(-.34,.00),(-.10,-.055),(.13,-.026),(.26,.035)]:
        for x,z in [(.23,.35),(.32,.20),(.334,.045+dip)]:
            vs.append((side*x,y,z))
    fs=[(i*3+j,(i+1)*3+j,(i+1)*3+j+1,i*3+j+1) for i in range(4) for j in range(2)]
    shape(horse,'SaddleSkirt'+tag,body,vs,fs,'783e35')
    trim=[]
    for x,y,z in vs[2::3]:trim.extend([(x+side*.004,y,z),(x+side*.004,y,z+.022)])
    shape(horse,'SaddleWelt'+tag,body,trim,[(i*2,i*2+2,i*2+3,i*2+1) for i in range(4)],'ae9269')

for root,filename in [(horse,'harbour_horse.glb'),(general,'harbour_general.glb')]:
    bpy.ops.object.select_all(action='DESELECT')
    root.select_set(True)
    for o in root.children_recursive:o.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(world/filename),use_selection=True,export_materials='NONE',
        export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_animations=False)
    print('MOUNTED_SOURCE',root.name,sum(len(o.data.polygons) for o in root.children_recursive if o.type=='MESH'),flush=True)
# Keep just the two mounted cast members in this source, at their exported origins.
for root in [o for o in bpy.context.scene.objects if o.parent is None and o not in (general,horse)]:
    for o in reversed(list(root.children_recursive)):bpy.data.objects.remove(o,do_unlink=True)
    bpy.data.objects.remove(root,do_unlink=True)
bpy.context.scene.name='水门 · 敌将与战马'
general.location.x=1.45
bpy.ops.wm.save_as_mainfile(filepath=str(here/'水门_敌将与战马.blend'),compress=True)
