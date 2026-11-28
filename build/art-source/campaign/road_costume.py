"""Fit the road costume to the creek swordsman's rig. Run with Blender in background."""
import json
import math
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WORLD = ROOT / "assets/world"
HUMAN = HERE / "anatomy"
TAU = math.tau


def ease(a, b, x):
    t = min(1., max(0., (x-a)/(b-a)))
    return t*t*(3.-2.*t)


import sys
sys.path.insert(0,str(HERE))
from tailored_seams import surface, sew_jacket, groom_scalp, fit_hat, riding_panels, taper_waist

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.import_scene.gltf(filepath=str(WORLD / "creek_traveler_astra.glb"), merge_vertices=True)
objects = bpy.data.objects
root = objects['Traveler']

# The waist stays sewn. The diagonal front exposes the leading knee, and the
# back tails keep the longer sweep. Fit the simulation cage using the same cut.
def fit(p, piece):
    x, y, z = p
    side = -1 if piece.endswith('L') else 1
    if piece.startswith('Front'):
        outer = ease(-.08, .20, x*side)
        hem = ease(.045, -.43, z)
        z += hem*(.040 if side < 0 else .105) + hem*(1.-outer)*(.105 if side < 0 else .17)
        x *= 1.-.055*hem
    elif piece.startswith('Back'):
        hem = ease(.03,-.50,z)
        y *= 1.-.14*hem
        x *= 1.-.065*hem
    elif piece.startswith('Sleeve'):
        waist = .08+.06*ease(.0,-.22,z)
        x *= 1.-waist
        y *= 1.-waist
    return Vector((x,y,z))


document = json.loads((WORLD / 'creek_cloth/traveler.json').read_text(encoding='utf8'))
for patch in document['patches']:
    for part_name in patch['parts']:
        part = objects[part_name]
        for vert in part.data.vertices:
            vert.co = fit(vert.co, patch['name'])
    for i,(x,y,z) in enumerate(patch['points']):
        p = fit((x,-z,y), patch['name'])
        patch['points'][i] = [round(p.x,6), round(p.z,6), round(-p.y,6)]
# Both tails leave ONE knot at the left back shoulder. The grid, the visible
# strips, and the outliner use the same curve in the knot's local space.
for patch in document['patches']:
    if not patch['name'].startswith('Scarf'): continue
    side=patch['name'][-1];upper=side=='L'
    anchor=objects['Ribbon'+side];end=objects['RibbonEnd'+side]
    anchor.location=Vector((-.060,-.083,.471))+Vector((0,.004,.004 if upper else -.004))
    def ribbon_point(u,t):
        arch=math.sin(math.pi*t)
        height=(.069*math.sin(1.50*math.pi*t)+.040*t+.036*ease(.72,1.,t) if upper
                else -.100*t+.027*math.sin(2.1*math.pi*t))
        width=(.017+.030*math.sin(math.pi*t)**.60)*(1.-t)**.45+.001
        twist=.54+.55*math.sin(4.6*t+(.38 if upper else -.46))
        roll=(u-.5)*2*width
        return Vector((-(.52 if upper else .46)*t-.025*arch-roll*.32,
                       -(.34 if upper else .29)*t+roll*math.cos(twist),
                       height*min(1.,t*9)+roll*math.sin(twist)+.005*arch*math.cos(math.pi*u)))
    end.location=ribbon_point(.5,.48)
    for j,n in enumerate(patch['parts']):
        bpy.data.objects.remove(objects[n],do_unlink=True)
        verts=[]; faces=[]; cols=[];uvs=[]
        for row in range(33):
            t=(.48*row/32) if j==0 else .48+.52*row/32
            for col in range(9):
                u=col/8
                verts.append(ribbon_point(u,t)-(end.location if j else Vector()))
                v=.87+.13*math.cos(u*math.pi*2+t*3)
                cols.append(tuple(k*v for k in (.65,.275,.19)))
                uvs.append((u,1.-t))  # glTF's V origin is the top of the cloth grid.
                if row and col:
                    i=len(verts)-1;faces.append((i-10,i-1,i,i-9))
        ob=surface(n,end if j else anchor,verts,faces,cols)
        for uv_name in ('织向','布料坐标'):
            layer=ob.data.uv_layers.new(name=uv_name)
            for loop in ob.data.loops:layer.data[loop.index].uv=uvs[loop.vertex_index]
    for i in range(len(patch['points'])):
        p=ribbon_point((i%patch['cols'])/(patch['cols']-1),(i//patch['cols'])/(patch['rows']-1))
        patch['points'][i]=[round(p.x,6),round(p.z,6),round(-p.y,6)]
bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12)
knot=bpy.context.object;knot.name='Scarf knot';knot.parent=objects['Torso'];knot.location=(-.060,-.079,.472)
for v in knot.data.vertices:
    x,y,z=v.co;v.co=(x*.032,y*.027,z*.028)
    v.co.z+=.005*math.sin(x*5+y*2)
cl=knot.data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT')
for c in cl.data:c.color_srgb=(.47,.172,.118,1)
# Pinned targets on other joints remain the actual wrist and waist stitches.
(WORLD/'campaign/road_cloth.json').write_text(json.dumps(document,separators=(',',':')),encoding='utf8')
# The old glTF included a tailor's hidden shoulder dummy down between the shins.
bpy.data.objects.remove(objects['HM08 shoulder fitting form'],do_unlink=True)
for name in ['Bias-cut bodice','Inner cloth at neckline']:
    for v in objects[name].data.vertices:
        v.co.x *= .95+.035*ease(.14,.42,v.co.z)
        v.co.y *= .94
for name in ['Folded lapel -1','Folded lapel 1']:
    for v in objects[name].data.vertices:
        v.co.y *= .945

# Shape the brim and all its bindings as one fitted assembly. Leave space
# over the eyes and dip the far edge over the nape. The cords still meet the jaw.
for part in objects['Head'].children:
    if not part.name.startswith(('Woven','Bound straw','Hat cord')): continue
    for v in part.data.vertices:
        x,y,z = v.co
        weight = 1. if not part.name.startswith('Hat cord') else ease(.03,.135,z)
        v.co.x *= 1.-.25*weight
        v.co.y *= 1.-.23*weight
        v.co.z += weight*(.043*y-.006+.010*ease(.14,.35,abs(x)))

mount=objects['ScabbardMount']
mount.rotation_mode='XYZ'
mount.rotation_euler=(math.radians(-20),math.radians(13),math.radians(-17))
cap=objects['Chape closed toe'].data
bm=bmesh.new();bm.from_mesh(cap)
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
bm.to_mesh(cap);bm.free();cap.update()
for v in objects['Grip lacing'].data.vertices:
    v.co.x*=.961;v.co.z*=.961
for name in ['Bias-cut bodice','Gathered upper sleeve L','Gathered upper sleeve R']:
    piece=objects[name]
    for v in piece.data.vertices:
        x,y,z=v.co
        if name.startswith('Gathered'):
            a=math.atan2(y,x)
            depth=-z
            crease=sum(amp*math.exp(-((depth-at-.042*math.sin(a+phase))/width)**2)
                       for at,amp,width,phase in [(.17,.011,.026,.4),(.245,-.012,.018,-.7),(.30,.014,.023,1.),(.36,-.008,.012,.8)])
            v.co.x+=crease*math.cos(a)
            v.co.y+=crease*math.sin(a)
        elif y>.02:
            fade=ease(.02,.09,y)*ease(.08,.16,z)*(1.-ease(.34,.42,z))
            v.co.y+=fade*(.008*math.sin(32*z+17*x)+.003*math.sin(55*z-26*x))

# A single deformable surface for each leg joins thigh, kneecap, calf and ankle.
# Cross sections follow the front of the knee and the back of the calf.
for side in 'LR':
    for stem in ['Gathered breeches ', 'Wrapped gaiter ']:
        bpy.data.objects.remove(objects[stem+side], do_unlink=True)
armature = bpy.data.armatures.new('Trouser deformation')
legs = bpy.data.objects.new('TrouserRig',armature)
bpy.context.collection.objects.link(legs)
legs.parent = root
bpy.context.view_layer.objects.active = legs
legs.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for side in 'LR':
    for stem, end in [('Thigh','Shin'),('Shin','Ankle')]:
        b = armature.edit_bones.new(stem+side)
        b.head = objects[stem+side].matrix_world.translation
        b.tail = objects[end+side].matrix_world.translation
        if stem=='Shin':
            b.parent=armature.edit_bones['Thigh'+side]
            b.use_connect=True
bpy.ops.object.mode_set(mode='OBJECT')
profile = [
    (-.035,.096,.103,.000),(.065,.107,.119,-.008),(.17,.106,.116,-.011),
    (.28,.095,.107,-.006),(.38,.083,.092,.004),(.445,.073,.078,.013),
    (.49,.071,.077,.012),(.55,.062,.067,-.001),(.64,.075,.083,-.016),
    (.70,.068,.077,-.020),(.82,.051,.059,-.012),(.92,.041,.047,-.001),
    (.952,.040,.044,.003)]

for side,sgn in [('L',-1),('R',1)]:
    hip = objects['Thigh'+side].matrix_world.translation
    vertices, faces, colors, weights, uv = [],[],[],[],[]
    rows,cols = 68,48
    knots = np.array(profile)
    for j in range(rows):
        depth = -.035+.987*j/(rows-1)
        rx,ry,cy = [np.interp(depth,knots[:,0],knots[:,i]) for i in (1,2,3)]
        for i in range(cols):
            a=TAU*i/cols
            bias=.020*math.sin(a+.45*sgn)+.007*math.sin(2*a)
            fold=sum(k*math.exp(-((depth-h-bias)/w)**2) for k,h,w in
                [(.006,.211,.024),(-.006,.307,.015),(.009,.383,.019),(-.008,.422,.014),(.008,.468,.017)])
            gathering=max(0.,1.-abs(depth-.31)*3.)
            fold+=.007*math.cos(5*a+depth*8)*gathering
            bound=ease(.55,.58,depth)*(1.-ease(.87,.92,depth))
            wrap=bound*max(0.,math.cos(TAU*(depth/.055-i/cols)))**3
            fold+=.0043*wrap
            # Breeches fit under the hip panels and gain their volume above the knee.
            upper=1.-ease(.16,.41,depth)
            dx=(rx+fold)*math.cos(a)*(1.-.33*upper)-sgn*.030*upper
            dy=(cy+(ry+fold)*math.sin(a))*(1.-.31*upper)
            vertices.append(tuple(hip+Vector((dx,dy,-depth))))
            # Wide changes of dye reveal the shaped knee at gameplay size.
            trouser=np.array((.286,.280,.253)); gaiter=np.array((.168,.205,.204))
            mix=ease(.51,.56,depth+.014*math.cos(a))
            colors.append(tuple((trouser*(1-mix)+gaiter*mix)*(1.+fold*2.8+.24*wrap+.035*math.cos(3*a+depth*5))))
            weights.append(ease(.396,.573,depth))
            uv.append((i/cols,j/(rows-1)))
            if j:
                k=j*cols+i;n=j*cols+(i+1)%cols
                faces.append((k-cols,k,n,n-cols))
    faces += [tuple(range(cols)), tuple(reversed(range((rows-1)*cols,rows*cols)))]
    leg=surface('Tailored trouser '+side,legs,vertices,faces,colors)
    layer=leg.data.uv_layers.new(name='Cloth direction')
    for loop in leg.data.loops: layer.data[loop.index].uv=uv[loop.vertex_index]
    upper=leg.vertex_groups.new(name='Thigh'+side)
    lower=leg.vertex_groups.new(name='Shin'+side)
    for i,w in enumerate(weights):
        if w<1.: upper.add([i],1.-w,'REPLACE')
        if w>0.: lower.add([i],w,'REPLACE')
    modifier=leg.modifiers.new('Knee flexion','ARMATURE')
    modifier.object=legs

# Use the anatomical left and right surfaces of HM08 with rotations of positive
# determinant. Index is on the thumb side; the palm of each hand faces the thigh.
source,skin=[],[]
group=''
for line in (HUMAN/'base.obj').read_text(encoding='utf8').splitlines():
    if line.startswith('v '): source.append([float(v) for v in line.split()[1:4]])
    elif line.startswith('g '): group=line[2:]
    elif group=='body' and line.startswith('f '): skin.append([int(v.split('/')[0])-1 for v in line.split()[1:]])
source=np.array(source)
base_rig=json.loads((HUMAN/'default.mhskel').read_text(encoding='utf8'))
influences=json.loads((HUMAN/'default_weights.mhw').read_text(encoding='utf8'))['weights']
centers={n:source[indices].mean(0) for n,indices in base_rig['joints'].items()}
for side in 'LR':
    def joint(name,end='head'):
        return centers[base_rig['bones'][name+'.'+side][end]]
    wrist=objects['Wrist'+side]
    knuckles=np.array([joint(f'finger{k}-1') for k in range(2,6)])
    down=knuckles.mean(0)-joint('wrist'); down/=np.linalg.norm(down)
    radial=knuckles[0]-knuckles[-1]; radial-=down*(radial@down); radial/=np.linalg.norm(radial)
    basis=np.array([-np.cross(radial,down),radial,-down])
    assert np.linalg.det(basis)>.999
    def local(point): return Vector(basis@(point-joint('wrist')))*.103
    rest=np.array([local(p) for p in source])
    mask=np.zeros(len(rest)); bones={}
    for n,ws in influences.items():
        if n.endswith('.'+side) and n.startswith(('meta','finger','wrist')):
            for i,w in ws: mask[i]+=w; bones.setdefault(i,[]).append((n,w))
    boundary=(rest[:,2]>-.025)&(rest[:,2]<.044)&(np.linalg.norm(rest[:,:2],axis=1)<.060)
    faces=[f for f in skin if all(mask[i]>.045 or boundary[i] for i in f)]
    ids=sorted(set(i for face in faces for i in face)); remap={old:i for i,old in enumerate(ids)}
    transforms={}; landmarks={}
    hilt=Vector((-.024,0,-.093))
    # Keep the grip bias at the carpus; the visible cuff follows the forearm.
    tilt=Matrix.Rotation(-.54,3,'X')
    for digit in range(1,6):
        chain=Matrix.Identity(4)
        for segment in range(1,4):
            name=f'finger{digit}-{segment}'
            base=local(joint(name)); tip=local(joint(name,'tail'))
            start=chain@base; direction=chain.to_3x3()@(tip-base)
            if side=='L':
                # Adduct the fingers at the knuckles. Curl increases towards the
                # little finger while the thumb lies beside the index web.
                if digit==1:
                    goal=Vector([(.34,.45,-.83),(.21,.26,-.94),(-.11,-.11,-.99)][segment-1])
                else:
                    flex=math.radians([8,21,33][segment-1]+(digit-2)*5)
                    goal=Vector((math.sin(flex),(.08 if digit==5 else -.07 if digit==2 else 0),-math.cos(flex)))
            elif digit==1:
                targets=[Vector((-.031,.043,-.043)),Vector((-.046,.044,-.072)),Vector((-.046,.028,-.090))]
                goal=targets[segment-1]-start
            else:
                dx=start.x-hilt.x; dz=start.z-hilt.z
                radius=math.hypot(dx,dz); end_radius=[.026,.025,.022][segment-1]
                ds=(tip-base).length
                sweep=math.acos(max(-.995,min(.995,(radius*radius+end_radius**2-ds*ds)/(2*radius*end_radius))))
                angle=math.atan2(dz,dx)-sweep
                goal=Vector((hilt.x+end_radius*math.cos(angle),start.y+.0008*(3-digit),hilt.z+end_radius*math.sin(angle)))-start
            rot=direction.rotation_difference(goal)
            chain=Matrix.Translation(start)@rot.to_matrix().to_4x4()@Matrix.Translation(-start)@chain
            transforms[name+'.'+side]=chain
            if segment==3: landmarks[digit]=chain@tip
    points=[];colors=[]
    for i in ids:
        p=Vector(rest[i]);mix=bones.get(i,[])
        total=sum(w for _,w in mix)
        posed=sum(((transforms[n]@p if n in transforms else p)*w for n,w in mix),Vector())/total if total else p
        if side=='R': posed=posed.lerp(tilt@posed,ease(.012,-.032,p.z))
        points.append(posed)
        shade=.94+.06*ease(.0,.17,-p.z)
        colors.append(tuple(shade*v for v in (.55,.44,.345)))
    old=objects['Anatomical hand '+side]
    bpy.data.objects.remove(old,do_unlink=True)
    hand=surface('Anatomical hand '+side,wrist,points,[[remap[v] for v in face] for face in faces],colors)
    # Subdivision preserves the separate web spaces and the continuous palm skin.
    smooth=hand.modifiers.new('Finger contours','SUBSURF');smooth.levels=1
    bpy.context.view_layer.objects.active=hand;bpy.ops.object.modifier_apply(modifier=smooth.name)
    if side=='R':
        grip=objects['SwordGrip']
        grip.location=tilt@(hilt+Vector((0,-.020,.002)))
        grip.rotation_mode='QUATERNION'
        grip.rotation_quaternion=tilt.to_quaternion()
    print('HAND',side,'anatomical basis',np.linalg.det(basis),'tips',[(k,tuple(round(x,3) for x in v)) for k,v in landmarks.items()])

    # A leather cuff follows the ulna, with its distal edge overlapping the
    # wrist. Its grip and its attachment must not rotate with the sword.
    bpy.data.objects.remove(objects['Wrapped bracer '+side],do_unlink=True)
    points=[]; faces=[]; colors=[]
    # The hide turns over the upper edge and grips the sleeve inside the bracer.
    rim=[(.031,.034,-.082),(.033,.036,-.068),(.043,.047,-.066)]
    for j in range(-len(rim),29):
        t=j/28
        for i in range(48):
            a=TAU*i/48
            binding=max(0.,math.cos(TAU*(t*4.4-i/48)))**5
            rx=.049-.015*t+.0025*binding
            ry=.055-.017*t+.0025*binding
            z=-.069-.172*t
            if j<0:rx,ry,z=rim[j]
            points.append((rx*math.cos(a),.005*max(0,t)+ry*math.sin(a),z))
            colors.append(tuple(c*(.85+.23*binding) for c in (.28,.255,.212)))
            if j>-len(rim):
                k=(j+len(rim))*48+i;n=(j+len(rim))*48+(i+1)%48
                faces.append((k-48,k,n,n-48))
    surface('Wrapped bracer '+side,objects['Elbow'+side],points,faces,colors)

for name,amount in [('Folded lapel 1',1.27),('Folded lapel -1',1.34),('Woven rain hat',1.18)]:
    ink=objects[name].data.color_attributes.active_color
    for c in ink.data:
        r,g,b,a=c.color_srgb;c.color_srgb=(r*amount,g*amount,b*amount,a)

groom_scalp(objects)
sew_jacket(objects,legs,surface)
for name in ('Braided girdle','Sword belt braid 1','Cinnabar knot cord 0','Cinnabar knot cord 1'):
    bpy.data.objects.remove(objects[name],do_unlink=True)
ring=objects['Worn bronze belt ring']
bounds=[ring.matrix_local@Vector(corner) for corner in ring.bound_box]
cx=sum(p.x for p in bounds)/8;cy=sum(p.y for p in bounds)/8;cz=max(p.z for p in bounds)-.004
# A folded leather thong threads the top of the pendant and disappears into the sash.
for strand in range(2):
    v=[];f=[];c=[]
    for j in range(31):
        t=j/30;a=math.pi*t
        p=Vector((cx+.010*t+(.0035+.004*math.sin(a))*(1 if strand else -1),
                  cy-.033*t+.006*math.cos(2.5*a)*(1 if strand else -1),
                  cz+.092*t*t+.002*math.sin(a)))
        for i in range(8):
            phi=TAU*i/8
            v.append(p+Vector((.0022*math.cos(phi),.0022*math.sin(phi),0)))
            c.append((.41,.193,.136))
            if j:
                k=j*8+i;m=j*8+(i+1)%8;f.append((k-8,m-8,m,k))
    surface('Cinnabar knot cord '+str(strand),ring.parent,v,f,c)
fit_hat(objects,surface)
riding_panels(objects,document,surface)
taper_waist(objects,document)
document['patches']=[p for p in document['patches'] if not p['name'].startswith('Sleeve')]
(WORLD/'campaign/road_cloth.json').write_text(json.dumps(document,separators=(',',':')),encoding='utf8')
bpy.context.scene.name='行旅侠客'
bpy.ops.export_scene.gltf(filepath=str(WORLD/'campaign/road_traveler.glb'),export_animations=False,
    export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True)
from figure_plates import assemble
assemble(root,'行旅侠客',HERE)
