"""Rebuild the campaign cast as editable, articulated volumes in Blender 5.
Axes in Blender: +Y faces forward, Z up. Runtime joints use glTF's Y up.
The generated motion sheets define costume, silhouette and contact poses.
"""
from pathlib import Path
from math import sin, cos, pi
import bpy
import re
import json
from mathutils import Vector

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2]
ANATOMY=json.loads((HERE/'anatomy/parts.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.name = '符拍 · 五关人物重塑'
mat = bpy.data.materials.new('矿物设色与墨骨')
mat.use_nodes = True
bs = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
col = mat.node_tree.nodes.new('ShaderNodeVertexColor')
col.layer_name = 'Ink'
mat.node_tree.links.new(col.outputs['Color'], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = 1

def node(name, parent=None, pos=(0,0,0)):
    ob = bpy.data.objects.new(name, None)
    scene.collection.objects.link(ob)
    ob.parent = parent
    ob.location = pos
    return ob

def mesh(name, parent, vertices, faces, color, smooth=False):
    data=bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    ob=bpy.data.objects.new(name,data)
    scene.collection.objects.link(ob)
    ob.parent=parent
    data.materials.append(mat)
    ink=data.color_attributes.new(name='Ink', type='BYTE_COLOR', domain='CORNER')
    data.color_attributes.active_color=ink
    rgb=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))
    for p in data.polygons:
        p.use_smooth=smooth
        for li in p.loop_indices:
            ink.data[li].color_srgb=(*rgb,1)
    return ob

def shell(name, parent, rings, color, folds=.0, n=32):
	# Fold channels twist and weaken at seams, rather than becoming fluted tubes.
    if folds:
        refined=[]
        for i in range(len(rings)-1):
            for j in range(5):
                t=j/5
                refined.append(tuple(a+(b-a)*t for a,b in zip(rings[i],rings[i+1])))
        rings=refined+[rings[-1]]
        n=56
    verts=[]; faces=[]
    for k,(x,y,z,rx,ry) in enumerate(rings):
        t=k/(len(rings)-1)
        for j in range(n):
            a=2*pi*j/n
            u=a+.32*sin(t*pi)+.16*t
            f=1+folds*(.48*cos(5*u+.8*t)+.34*cos(3*u-3*t)+.18*sin(8*u+2*t))*(.25+.75*sin(pi*t)**.6)
            verts.append((x+rx*cos(a)*f,y+ry*sin(a)*f,z))
            if k:
                q=k*n+j; p=k*n+(j+1)%n
                faces.append((q-n,p-n,p,q))
    faces += [tuple(reversed(range(n))), tuple(range(len(verts)-n,len(verts)))]
    ob=mesh(name,parent,verts,faces,color,True)
    uv=ob.data.uv_layers.new(name='BrushDirection')
    ink=ob.data.color_attributes.active_color
    for p in ob.data.polygons:
        seam=any(ob.data.loops[i].vertex_index%n==0 for i in p.loop_indices) and any(ob.data.loops[i].vertex_index%n==n-1 for i in p.loop_indices)
        for li in p.loop_indices:
            idx=ob.data.loops[li].vertex_index
            u=(idx%n)/n
            if seam and u==0: u=1
            t=(idx//n)/(len(rings)-1)
            uv.data[li].uv=(u,.02+.96*t) if folds else (0,0)
            shade=1-.16*max(0.,-cos(5*u*2*pi+.8*t)) if folds else 1
            r,g,b,a=ink.data[li].color_srgb
            ink.data[li].color_srgb=(r*shade,g*shade,b*shade,a)
    return ob

def ribbon(name,parent,length,width,color):
    vs=[];fs=[]
    for k in range(9):
        t=k/8
        for side in (-1,1):
            vs.append((side*width*(1-.78*t),-length*t,.06*sin(t*pi)-.08*t+side*.013*sin(3*t)))
        if k: fs.append((2*k-2,2*k-1,2*k+1,2*k))
    return mesh(name,parent,vs,fs,color,True)

def ellipsoid(name,parent,center,scale,color):
    x,y,z=center; sx,sy,sz=scale
    rings=[]
    for k in range(13):
        a=pi*k/12
        rings.append((x,y,z-sz*cos(a),max(.001,sx*sin(a)),max(.001,sy*sin(a))))
    return shell(name,parent,rings,color,n=24)

def stick(name,parent,a,b,r,color):
    d=Vector(b)-Vector(a)
    ob=shell(name,parent,[(0,0,0,r,r),(0,0,d.length,r*.92,r*.92)],color,n=12)
    ob.location=a
    ob.rotation_euler=d.to_track_quat('Z','Y').to_euler()
    return ob

def blade(parent,short=False):
    length=.64 if short else .98
    # A closed blade with a thick spine, thin bevel and a distinct curved tip.
    outline=[(-.032,.12),(.033,.12),(.051,length*.76),(.025,length),(-.025,length*.90),(-.039,.30)]
    vs=[]
    for side in (-1,1):
        vs.extend([(x,y,side*(.006 if i<2 else .009)) for i,(x,y) in enumerate(outline)])
    fs=[tuple(range(6)),tuple(reversed(range(6,12)))]
    fs += [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
    mesh('Blade',parent,vs,fs,'b2c4bc')
    stick('WrappedGrip',parent,(0,-.11,0),(0,.13,0),.025,'383333')
    stick('Guard',parent,(-.086,.115,0),(.086,.115,0),.020,'b29b6e')
    for i in range(5):
        stick('GripBinding',parent,(-.024,-.09+i*.04,-.023),(.024,-.074+i*.04,-.023),.005,'93816b')

def person(form):
    colors={'traveler':('8b8d83','343a3b','a94436'), 'thrower':('73776b','3a4246','867853'),
            'pole':('874b3e','34383e','aba18c'), 'captain':('a0885e','333938','6a5642'),
            'knife':('414e53','282e32','9b9e91'), 'general':('546164','343a3d','8e4235')}
    cloth,trouser,accent=colors[form]
    root=node(form)
    hips=node('Pelvis',root,(0,0,.84))
    body=node('Torso',hips,(0,0,.06))
    broad=1.10 if form in ('pole','general') else .94 if form=='knife' else 1
    shell('CrossedTunic',body,[(0,-.014,-.07,.18*broad,.125),(0,0,.04,.20*broad,.135),
          (0,.012,.19,.21*broad,.14),(0,.014,.34,.25*broad,.15),(0,.02,.43,.14,.11)],cloth,.075)
    shell('WaistSash',body,[(0,0,-.055,.20*broad,.14),(0,.002,.03,.21*broad,.144)],'302d2d',.03)
    # Both halves of the crossed collar are actual strips across the chest.
    mesh('CollarLeft',body,[(-.125,.105,.435),(-.082,.144,.438),(.145,.136,.018),(.102,.151,.03)],[(0,1,2,3)],'beb6a2')
    mesh('CollarRight',body,[(.12,.11,.435),(.08,.145,.438),(-.046,.151,.255),(-.079,.14,.28)],[(0,1,2,3)],'9f9f91')
    head=node('Head',body,(0,.018,.43))
    mesh('BlackFace',head,ANATOMY['head']['vertices'],ANATOMY['head']['faces'],'202526',True)
    if form=='traveler':
        shell('StrawHat',head,[(0,-.02,.215,.50,.48),(0,-.02,.23,.52,.50),(-.016,-.05,.28,.44,.42),
              (-.025,-.07,.41,.21,.21),(-.04,-.075,.50,.015,.02)],'303832',.025,64)
        shell('ScarfKnot',body,[(0,.008,.36,.14,.13),(0,.01,.425,.15,.14)],accent,.02)
    else:
        ellipsoid('HairBun',head,(0,-.05,.338),(.072,.072,.073),'24292a')
        shell('HeadBand',head,[(0,-.005,.22,.126,.126),(0,-.005,.25,.12,.125)],accent)
    if form=='general':
        shell('Helmet',head,[(0,-.015,.16,.14,.14),(0,-.015,.27,.15,.145),(0,-.026,.39,.055,.065),(0,-.03,.43,.018,.022)],'6f7773',.0)
        for k in range(4):
            shell('ArmorPlate',body,[(0,.004,.04+k*.075,.214*broad,.151),(0,.006,.095+k*.075,.23*broad,.155)],'596866',.015)
    for side in (-1,1):
        s='L' if side<0 else 'R'
        thigh=node('Thigh'+s,hips,(side*.102,0,0))
        shin=node('Shin'+s,thigh,(0,0,-.43))
        ankle=node('Ankle'+s,shin,(0,0,-.40))
        shell('Trouser'+s,thigh,[(0,0,.025,.105,.11),(0,-.01,-.12,.14,.14),
              (0,-.014,-.29,.11,.118),(0,0,-.43,.071,.076)],trouser,.10)
        shell('Gaiter'+s,shin,[(0,0,.02,.075,.082),(0,-.01,-.14,.067,.073),(0,0,-.30,.049,.055),(0,0,-.405,.045,.049)],trouser,.055)
        shell('Shoe'+s,ankle,[(0,.055,-.04,.059,.115),(0,.065,-.02,.062,.135),(0,.04,.022,.061,.10),(0,0,.052,.045,.05)],'242a29',.0)
        for k in range(3):
            shell('AnkleWrap'+s,shin,[(0,0,-.30+k*.048,.05+k*.003,.057+k*.003),(0,0,-.282+k*.048,.05+k*.003,.057+k*.003)],'626660')
        shoulder=node('Shoulder'+s,body,(side*.211*broad,0,.32))
        elbow=node('Elbow'+s,shoulder,(side*.012,0,-.255))
        wrist=node('Wrist'+s,elbow,(0,0,-.225))
        shell('Sleeve'+s,shoulder,[(0,0,.035,.09,.10),(side*.01,0,-.04,.12,.13),
              (side*.02,-.025,-.15,.135,.145),(side*.02,-.035,-.275,.12,.14)],cloth,.10)
        shell('Cuff'+s,shoulder,[(side*.02,-.035,-.26,.124,.144),(side*.02,-.032,-.284,.12,.14)],'a6a796',.035)
        shell('Forearm'+s,elbow,[(0,0,0,.062,.063),(0,0,-.12,.048,.052),(0,0,-.23,.037,.045)],'2c3432',.045)
        hand=[]
        for xx,yy,zz in ANATOMY['hand']['vertices']:
            if side>0 and form!='thrower' and zz<-.075:
                turn=min(2.2,(-zz-.075)*19.)
                zz=-.075-.042*sin(turn)
                yy+=.035*(1-cos(turn))
            hand.append((xx*side,yy,zz))
        hand_faces=ANATOMY['hand']['faces'] if side>0 else [list(reversed(f)) for f in ANATOMY['hand']['faces']]
        mesh('Hand'+s,wrist,hand,hand_faces,'232a29',True)
        coat=node('Coat'+s,hips,(side*.065,-.015,.065))
        shell('SplitHem'+s,coat,[(side*.035,0,0,.115,.128),(side*.06,-.025,-.13,.13,.14),
              (side*.09,-.07,-.31,.14,.16),(side*.105,-.10,-.405 if form!='knife' else -.30,.115,.145)],cloth,.12)
        tail=node('Ribbon'+s,body,(side*.06,-.125,.39))
        ribbon('Scarf'+s,tail,.46 if form=='traveler' else .26,.045,accent)
        end=node('RibbonEnd'+s,tail,(0,-(.46 if form=='traveler' else .26),-.08))
        ribbon('ScarfTip'+s,end,.22,.016,accent)
        if side>0 and form not in ('pole','thrower'):
            grip=node('SwordGrip',wrist,(0,0,-.045))
            blade(grip,form=='knife')
    if form=='pole':
        staff=node('Pole',root,(0,.5,1.0))
        stick('AshShaft',staff,(0,-1.30,0),(0,1.42,0),.028,'7f6847')
        for end in (-1.30,1.32): stick('Ferrule',staff,(0,end,0),(0,end+.10,0),.031,'464c48')
    if form=='thrower':
        pouch=node('Pouch',hips,(-.22,-.04,0))
        ellipsoid('GrainCloth',pouch,(0,0,-.12),(.11,.09,.15),'978970')
    if form=='traveler':
        sheath=node('Scabbard',hips,(-.18,-.04,.07))
        sheath.rotation_euler.x=-.65
        shell('Sheath',sheath,[(0,0,-.70,.018,.025),(0,0,-.66,.027,.035),(0,0,0,.03,.04)],'363c38')
    return root

def horse():
    root=node('horse')
    hips=node('HorseBody',root,(0,0,1.10))
    ellipsoid('Barrel',hips,(0,-.04,.04),(.32,.69,.38),'645044')
    ellipsoid('Chest',hips,(0,.42,.12),(.29,.32,.39),'6f5948')
    ellipsoid('Haunch',hips,(0,-.51,.10),(.32,.33,.36),'58483f')
    neck=node('HorseNeck',hips,(0,.48,.17))
    shell('Neck',neck,[(0,0,0,.26,.25),(0,.10,.24,.20,.20),(0,.20,.51,.13,.14),(0,.25,.67,.11,.13)],'6f5948',.02)
    head=node('HorseHead',neck,(0,.26,.61))
    ellipsoid('Brow',head,(0,.05,0),(.13,.20,.17),'645044')
    ellipsoid('Muzzle',head,(0,.25,-.15),(.108,.22,.11),'51433a')
    for s in (-1,1):
        shell('Ear',head,[(s*.084,-.01,.11,.046,.045),(s*.096,-.01,.26,.026,.025),(s*.10,0,.30,.001,.002)],'3d3833')
        stick('CheekStrap',head,(s*.134,-.04,.08),(s*.106,.37,-.18),.012,'a49066')
        stick('Rein',hips,(s*.20,.84,.60),(s*.19,-.10,.45),.009,'a49066')
    for rear in (False,True):
        for s in (-1,1):
            suffix=('Back' if rear else 'Front')+('L' if s<0 else 'R')
            thigh=node(suffix,hips,(s*.21,-.50 if rear else .44,-.10))
            shin=node(suffix+'Shin',thigh,(0,0,-.47))
            hoof=node(suffix+'Hoof',shin,(0,0,-.48))
            shell('Muscle'+suffix,thigh,[(0,0,.08,.125,.155),(0,0,-.20,.093,.10),(0,0,-.47,.055,.059)],'645044')
            shell('Cannon'+suffix,shin,[(0,0,0,.058,.065),(0,0,-.36,.034,.04),(0,.012,-.48,.04,.045)],'4f443b')
            shell('Hoof'+suffix,hoof,[(0,.03,-.07,.063,.086),(0,.022,-.02,.067,.08),(0,0,.04,.044,.05)],'292d2b')
    tail=node('HorseTail',hips,(0,-.71,.16))
    ribbon('TailInk',tail,.65,.12,'292e2b')
    tail.rotation_euler.x=1.12
    for i in range(9):
        mesh('Mane',neck,[(-.01,-.13+i*.032,.07+i*.066),(.015,-.13+i*.032,.07+i*.066),
             (0,-.30+i*.027,.02+i*.066)],[(0,1,2)],'30322d')
    shell('SaddleBlanket',hips,[(0,-.05,.20,.35,.41),(0,-.04,.36,.27,.34)],'8d483c',.03)
    shell('Saddle',hips,[(0,-.06,.31,.27,.31),(0,-.06,.40,.23,.29)],'3d3630')
    return root

cast=[]
for form in ('traveler','thrower','pole','captain','knife','general'):
    root=person(form)
    for ob in root.children_recursive: ob.name=form+'__'+re.sub(r'\.\d+$','',ob.name)
    cast.append(root)
root=horse()
for ob in root.children_recursive: ob.name='horse__'+re.sub(r'\.\d+$','',ob.name)
cast.append(root)
for root in cast:
    bpy.ops.object.select_all(action='DESELECT')
    root.select_set(True)
    for ob in root.children_recursive: ob.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world/campaign'/f'{root.name}.glb'),use_selection=True,
        export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
for i,root in enumerate(cast): root.location.x=i*2.4
scene.world=bpy.data.worlds.new('Warm paper')
scene.world.color=(.8,.78,.7)
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'五关人物.blend'),compress=True)
print('CAST_COMPLETE',len(cast),len(bpy.data.meshes))
