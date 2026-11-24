"""Build the fan master from the editable creek rig, in a fresh Blender process."""
from math import cos, sin, pi
from pathlib import Path
import bpy

folder = Path(__file__).resolve().parent
project = folder.parent.parent
bpy.ops.wm.open_mainfile(filepath=str(folder / "踏溪侠客.blend"))
scene = bpy.context.scene
scene.name = "溪上试扇"
objects = bpy.data.objects
for name in ["StrawHat","DryBrim","ScarfKnot","ScabbardMount","SwordGrip","HairTie"]:
    obj = objects[name]
    for child in reversed(list(obj.children_recursive)):
        objects.remove(child, do_unlink=True)
    objects.remove(obj, do_unlink=True)

def color(mesh, hues):
    ink = mesh.color_attributes.active_color
    for face in mesh.polygons:
        shade = hues[face.index % len(hues)]
        v = tuple(int(shade[i:i+2],16)/255 for i in (0,2,4))+(1.,)
        for idx in face.loop_indices: ink.data[idx].color_srgb = v

def new_mesh(name, parent, verts, faces, hues):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    mesh.color_attributes.new(name="Ink",type='BYTE_COLOR',domain='CORNER')
    color(mesh,hues)
    obj = objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.parent = parent
    mesh.materials.append(objects['CrossedTunic'].data.materials[0])
    return obj

def ellipsoid(name,parent,location,scale,hue):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12)
    obj=bpy.context.object
    obj.name=name
    obj.parent=parent
    obj.location=location
    obj.scale=scale
    obj.data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
    color(obj.data,[hue])
    obj.data.materials.append(objects['CrossedTunic'].data.materials[0])
    for p in obj.data.polygons: p.use_smooth=True

objects['Traveler'].name='FanMaster'
head=objects['Head']
ellipsoid('GatheredHair',head,(0,-.015,.19),(.182,.17,.202),'232825')
ellipsoid('HighKnot',head,(.016,-.083,.423),(.096,.095,.136),'222825')
ellipsoid('KnotBand',head,(0,-.058,.344),(.087,.093,.034),'8c886e')
# A wrapped knot, a long slanting pin, and loose brush tips give the scholar
# an asymmetric profile even when seen from the far side of the river.
ellipsoid('WrappedBun',head,(0,-.102,.374),(.133,.110,.069),'303832')
new_mesh('HairPin',head,[(-.23,-.11,.329),(-.245,-.111,.343),(.187,-.071,.437),
         (.23,-.066,.433),(.20,-.069,.418)],[(0,1,2,4),(2,3,4)],['726d56','81795a'])
for side in (-1,1):
    for strand in range(3):
        x=side*(.11+.023*strand)
        new_mesh('FallingLock%d%d'%(side,strand),head,[(x,-.10,.212),(x+side*.052,-.08,.175),
            (x+side*.035,-.034,.045),(x+side*.018,.021,-.018-.03*strand),
            (x+side*.004,-.020,.081)],[(0,1,2,4),(4,2,3)],['292e2b','292e2b'])
for name,hue in [('CrossedTunic','acb4a4'),('CollarBrush','424c42'),('ShoulderFold','d5d6c5'),
                 ('ShoulderShadow','737e71'),('Sash','465248')]:
    ob=objects[name]
    if name == "CrossedTunic":
        ink=ob.data.color_attributes.active_color
        for c in ink.data:
            v=c.color_srgb
            c.color_srgb=(min(1.,v[0]*1.36),min(1.,v[1]*1.40),min(1.,v[2]*1.30),1.)
    else:
        color(ob.data,[hue])
for side in ['L','R']:
    s=-1 if side=='L' else 1
    for prefix,hue in [('LooseSleeve','c3c8b6'),('RobePanel','969f90'),('SleeveBrush','e1dfcb'),
                       ('HemBrush','c3c7b4'),('ScarfFold','555f54'),('ScarfFly','434d43')]:
        obj=objects[prefix+side]
        if prefix in ["LooseSleeve","RobePanel"]:
            paint=obj.data.color_attributes.active_color
            for c in paint.data:
                r,g,b,_=c.color_srgb
                c.color_srgb=(min(1.,r*1.46),min(1.,g*1.51),min(1.,b*1.39),1.)
        else:
            color(obj.data,[hue])
    sleeve=objects['LooseSleeve'+side]
    for v in sleeve.data.vertices:
        k=max(0,min(1,-v.co.z/.26))
        v.co.x*=1.+.69*k; v.co.y*=1.+.72*k
        v.co.z=v.co.z*1.18-.15*k*k*max(0.,-v.co.y/.21)
    objects['RobePanel'+side].scale=(1.30,1.12,1.43)
    new_mesh('BackLapel'+side,objects['Torso'],[(s*.17,-.095,.434),(s*.135,-.127,.430),
             (s*.054,-.174,.240),(0,-.164,.133),(s*.077,-.167,.249)],[(0,1,2,4),(2,3,4)],['535f53'])
    ribbon=objects['Ribbon'+side]
    ribbon.parent=head; ribbon.location=(s*.035,-.11,.39)
    # Tied silk trails behind the bun in two long, tapered, overlapping strokes.
    ribbon.scale=(.87,1.32,.81)
    new_mesh('InkCollar'+side,objects['Torso'],
             [(s*.175,.103,.45),(s*.102,.167,.452),(-s*.13,.141,.064),(-s*.17,.105,.054)],
             [(0,1,2,3)],['596257'])
    # A dark binding and a broad wash turn with the flared sleeve.
    new_mesh('SleeveWash'+side,objects['Shoulder'+side],
             [(s*.111,-.061,-.055),(s*.128,-.076,-.078),(s*.204,-.130,-.269),
              (s*.174,-.169,-.325),(s*.164,-.144,-.245)],[(0,1,4),(1,2,3,4)],['8c9889'])

# Alternating facets make the paper fan read both open and edge-on.
# The shape key compresses each sector about the brass pin.
vertices=[];closed=[];faces=[];shades=[]
def panel(points,hue):
    first=len(vertices)
    for radius,angle,depth in points:
        a=angle*pi/180
        vertices.append((depth,radius*cos(a),radius*sin(a)))
        closed.append((depth*.7,radius*cos(a*.075),radius*sin(a*.075)))
    faces.append(tuple(range(first,len(vertices))))
    shades.append(hue)
for i in range(12):
    a=-58+i*116/12; b=a+116/12; ridge=.013 if i%2 else -.013
    panel([(.19,a,ridge),(.53,a,ridge),(.53,b,-ridge),(.19,b,-ridge)],'ddbb81' if i%2 else 'a48b66')
    panel([(.055,a,ridge+.004),(.535,a,ridge+.004),(.535,a+1.35,ridge+.004)],'696346')
    panel([(.488,a,ridge+.005),(.513,a,ridge+.005),(.513,b,-ridge+.005),(.488,b,-ridge+.005)],'8d5740')
# A single negative-space mountain and cinnabar seal on the leaves.
    mid=(a+b)*.5
    height=.28+.072*cos((mid+18)*pi/58)+.045*cos((mid-10)*pi/27)
    panel([(height,a,ridge+.009),(height+.025,a,ridge+.009),
           (height+.040,b,-ridge+.009),(height+.010,b,-ridge+.009)],'67766a')
    if i in (8,9):
        panel([(.392,a,ridge+.010),(.438,a,ridge+.010),(.438,b,-ridge+.010),(.392,b,-ridge+.010)],'a25242')
panel([(.015,-5,.02),(.22,-4,.02),(.22,4,.02),(.015,5,.02)],'735b42')
fan=new_mesh('PaperFan',objects['WristL'],vertices,faces,shades)
fan.location=(0,.01,-.075)
fan.shape_key_add(name='Basis')
key=fan.shape_key_add(name='Closed')
for p,v in zip(key.data,closed): p.co=v
key.value=.4
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'溪上试扇.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(project/'assets/world/creek_fan_master.glb'),
    use_active_scene=True,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
    export_materials='NONE',export_animations=False,export_morph=True)
