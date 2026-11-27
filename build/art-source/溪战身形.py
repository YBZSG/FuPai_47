"""Re-cut the creek cast on adult proportions, retaining the gameplay joint names."""
from pathlib import Path
from math import sin, cos, pi, exp, atan2, copysign
import json
import bpy

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent


def make_mesh(name, parent, vertices, faces, colors, uvs, thickness=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = parent
    data.materials.append(pigment)
    ink = data.color_attributes.new(name='Ink', type='BYTE_COLOR', domain='CORNER')
    data.color_attributes.active_color = ink
    uv = data.uv_layers.new(name='BrushDirection')
    for poly in data.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            idx = data.loops[li].vertex_index
            ink.data[li].color_srgb = colors[idx]
            uv.data[li].uv = uvs[idx]
    # These are open garment surfaces, so retain their explicitly outward winding.
    if thickness:
        solid = ob.modifiers.new('折边与布厚', 'SOLIDIFY')
        solid.thickness = thickness
        solid.offset = -1
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=solid.name)
    return ob


def hue(hex_value, factor=1.):
    return tuple(min(1., int(hex_value[i:i+2], 16)/255*factor) for i in (0, 2, 4)) + (1.,)


def sample(sections, t):
    k = min(int(t*(len(sections)-1)), len(sections)-2)
    u = t*(len(sections)-1)-k
    u = u*u*(3.-2.*u)
    return tuple(a+(b-a)*u for a, b in zip(sections[k], sections[k+1]))


def cloth(name, parent, sections, color, creases=(), power=.88, count=64, rows=41, thick=.004):
    verts, faces, colors, uv = [], [], [], []
    for row in range(rows):
        t = row/(rows-1)
        cx, cy, z, rx, ry = sample(sections, t)
        for j in range(count+1):
            a = 2*pi*j/count
            fold = 0.
            for center, depth, drift in creases:
                d = atan2(sin(a-center-drift*t), cos(a-center-drift*t))
                tension = sin(pi*(.12+.80*t))
                fold += depth*tension*(-exp(-(d/.12)**2)+.42*exp(-((d-.18)/.14)**2))
            x = cx+rx*copysign(abs(cos(a))**power, cos(a))*(1.+fold)
            y = cy+ry*copysign(abs(sin(a))**power, sin(a))*(1.+fold)
            verts.append((x, y, z))
            # Broad pigment follows the cloth grain, without detached decoration planes.
            shade = 1.+fold*.60-.035*(1.+cos(a*2+.3))/2
            colors.append(hue(color, shade))
            uv.append((j/count, .025+.95*t))
            if row and j:
                i = row*(count+1)+j
                faces.append((i-count-2, i-count-1, i, i-1))
    return make_mesh(name, parent, verts, faces, colors, uv, thick)


def lapel(name, parent, sections, path, width, color):
    verts, faces, colors, uv = [], [], [], []
    for i in range(49):
        t = i/48
        z, x = sample(path, t)
        # The collar is sampled from the same chest shell, including its section easing.
        lo, hi = 0., 1.
        for _ in range(18):
            mid = (lo+hi)/2
            if sample(sections, mid)[2] < z: lo = mid
            else: hi = mid
        cx, cy, _, rx, ry = sample(sections, (lo+hi)/2)
        for side in (-1, 1):
            px = x+side*width/2
            py = cy+ry*max(0., 1.-(abs(px-cx)/rx)**(2/.88))**(.88/2)+.005
            verts.append((px, py, z))
            colors.append(hue(color, 1.-.07*(side<0)))
            uv.append(((side+1)/2, .025+.95*t))
        if i: faces.append((2*i-2, 2*i, 2*i+1, 2*i-1))
    return make_mesh(name, parent, verts, faces, colors, uv, .004)


def skirt(parent, side, master):
    verts, faces, colors, uv = [], [], [], []
    # Open half-wraps give front/back slits, not two closed balloon-shaped lobes.
    for row in range(27):
        t = row/26
        for j in range(41):
            a = (-pi/2+.12)+(pi-.24)*j/40
            a = a if side>0 else pi-a
            fold = .012*sin(5*a+.55*t)*sin(pi*t*.9)
            rx = .155+.077*t
            ry = .105+.077*t
            x = (rx+fold)*cos(a)-side*.077
            y = (ry+fold*.6)*sin(a)+.005-.055*t*t
            length = (.45 if master else .34)+.13*max(0.,-sin(a))+.045*(1.-cos(a*2))
            z = .005-length*t+.012*sin(a*2)*t
            verts.append((x, y, z))
            shade = .94+.06*cos(a*2+.6)+fold*2.4
            if j in (0,40) or row==26: shade*=.82
            colors.append(hue('a6b0a2' if master else '858b88', shade))
            uv.append((j/40, .025+.95*(1.-t)))
            if row and j:
                i=row*41+j
                f=(i-42,i-41,i,i-1)
                # row runs from waist down, with the left half traversed in reverse.
                faces.append(f if side<0 else tuple(reversed(f)))
    return make_mesh('RobePanel'+('L' if side<0 else 'R'),parent,verts,faces,colors,uv,.005)


report = []
for master, source in ((False,'踏溪侠客.blend'), (True,'溪上试扇.blend')):
    bpy.ops.wm.open_mainfile(filepath=str(HERE/source))
    bpy.context.preferences.filepaths.save_version=0
    objects=bpy.data.objects
    pigment=objects['CrossedTunic'].data.materials[0]
    replace=('CrossedTunic','CollarBrush','ShoulderFold','ShoulderShadow','Sash',
             'LooseSleeve','GatheredTrouser','Bootleg','RobePanel','HemBrush','SleeveBrush',
             'SleeveWash','InkCollar','BackLapel','Armguard')
    for ob in list(bpy.context.scene.objects):
        if ob.type=='MESH' and ob.name.startswith(replace): objects.remove(ob,do_unlink=True)
    pelvis=objects['Pelvis']; torso=objects['Torso']; head=objects['Head']
    pelvis.location.z=.945
    head.location=(0,.022,.470)
    head.scale=(.62,.61,.63)
    # The brim remains broad enough to identify the traveler, but no longer dominates the body.
    if not master:
        for name in ('StrawHat','DryBrim'):
            objects[name].scale=(1.04,1.02,.86)
        objects['ScarfKnot'].location.z=.047
        objects['ScarfKnot'].scale=(.91,.88,.94)
    for v in objects['InkFace'].data.vertices:
        v.co.x*=.91
        if v.co.z<.10: v.co.y*=.94
    chest=[(0,-.005,-.065,.158,.106),(0,-.008,.03,.165,.113),
           (0,-.010,.20,.205,.125),(0,.002,.36,.240,.133),
           (0,.012,.425,.219,.119),(0,.016,.483,.112,.093)]
    cloth('CrossedTunic',torso,chest,'abb5a7' if master else '919894',
          ((.65,.055,.16),(2.45,.048,-.25),(4.65,.068,.34)), rows=61)
    lapel('LappedCollar',torso,chest,[(.016,.123),(.20,.025),(.36,-.088),(.466,-.101)],.039,'505c52' if master else 'c0bdb1')
    lapel('UnderCollar',torso,chest,[(.255,-.012),(.363,.070),(.462,.095)],.025,'707b6e' if master else 'b0b3a8')
    cloth('Sash',torso,[(0,-.007,-.062,.164,.114),(0,-.007,.015,.170,.119)],'344039' if master else '343a3b',thick=.006,rows=5)
    cloth('NeckWrap',head,[(0,0,-.09,.083,.091),(0,0,.065,.088,.092)],'23292a',count=24,rows=5)
    for side in (-1,1):
        tail='L' if side<0 else 'R'
        thigh=objects['Thigh'+tail]; shin=objects['Shin'+tail]; ankle=objects['Ankle'+tail]
        thigh.location.x=side*.102
        shin.location=(0,0,-.490)
        ankle.location=(0,0,-.455)
        cloth('GatheredTrouser'+tail,thigh,
              [(0,-.008,-.490,.063,.069),(0,-.015,-.385,.077,.083),
               (0,-.017,-.20,.092,.099),(0,-.012,.015,.094,.104)],'343b3d',
              ((.45,.065,-.5),(2.4,.072,.3),(4.9,.055,-.2)),thick=.003)
        cloth('Bootleg'+tail,shin,
              [(0,0,-.456,.043,.049),(0,-.007,-.33,.046,.057),
               (0,-.012,-.16,.065,.067),(0,0,.014,.069,.072)],'2b3336',
              ((.8,.035,.3),(3.1,.04,-.1)),rows=25)
        # Narrow cloth binding at the top of the fitted gaiter.
        cloth('GaiterBinding'+tail,shin,[(0,-.002,-.046,.071,.074),(0,0,.011,.071,.073)],'535d58',rows=4,thick=.003)
        objects['ClothShoe'+tail].scale=(.92,1.02,1.)
        shoulder=objects['Shoulder'+tail]; elbow=objects['Elbow'+tail]; wrist=objects['Wrist'+tail]
        shoulder.location=(side*.220,.006,.382)
        elbow.location=(side*.021,0,-.282)
        wrist.location=(0,.005,-.237)
        sleeve_width=.145 if master else .105
        cloth('LooseSleeve'+tail,shoulder,
              [(side*.020,-.040,-.298,sleeve_width,.126 if not master else .177),
               (side*.012,-.027,-.21,sleeve_width*1.04,.121 if not master else .158),
               (0,-.006,-.09,.105,.110),(0,.007,.018,.096,.098),
               (-side*.025,.006,.070,.058,.061),(-side*.034,.004,.080,.018,.023)],
              'bcc4b4' if master else '919894',
              ((.65,.09,-.4),(2.80,.07,.35),(4.6,.11,.2)),thick=.005)
        cloth('CuffBinding'+tail,shoulder,
              [(side*.02,-.04,-.298,sleeve_width+.002,.128 if not master else .179),
               (side*.019,-.038,-.282,sleeve_width+.002,.128 if not master else .179)],
              '697768' if master else '5e6866',rows=4,thick=.004)
        cloth('Armguard'+tail,elbow,
              [(0,.004,-.239,.039,.046),(0,0,-.17,.043,.049),
               (0,0,-.064,.052,.057),(0,0,.008,.056,.063)],'30393b',
              ((.4,.045,.2),(3.5,.025,0)),rows=23)
        for name in ('Fist'+tail,'Thumb'+tail): objects[name].scale=(.86,.87,.94)
        if side<0:
            for digit in range(3): objects['Finger%d'%digit].scale=(.86,.87,.90)
        objects['Coat'+tail].location.z=.045
        skirt(objects['Coat'+tail],side,master)
        if not master:
            objects['Ribbon'+tail].location.z=.446
            objects['Ribbon'+tail].scale=(.88,.91,.88)
    if master:
        objects['HighKnot'].scale*=.78
        objects['WrappedBun'].scale*=.86
        # Flatten the gathered hair at the temples and narrow the lower jaw silhouette.
        objects['GatheredHair'].scale.x*=.92
    # Verify actual imported proportions independently of the runtime animation offsets.
    bpy.context.view_layer.update()
    face=objects['InkFace']
    points=[face.matrix_world@v.co for v in face.data.vertices]
    head_height=max(v.z for v in points)-min(v.z for v in points)
    sole=objects['AnkleL'].matrix_world.translation.z-.055
    height=max(v.z for v in points)-sole
    report.append({'character':'隐士' if master else '主角','height_without_hat':height,
                   'head_height':head_height,'heads_tall':height/head_height,
                   'thigh':.49,'shin':.455,'waist_width':.33,'shoulder_width':.48})
    label='溪上隐士_修长衣装' if master else '踏溪侠客_修长衣装'
    bpy.context.scene.name=label
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(label+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world'/('creek_fan_master_act.glb' if master else 'creek_traveler_act.glb')),
         use_active_scene=True,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
         export_materials='NONE',export_animations=False,export_morph=True)
    print('ADULT_RIG',report[-1],flush=True)
(HERE/'溪战身形.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
