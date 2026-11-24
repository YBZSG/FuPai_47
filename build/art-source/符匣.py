"""Create the standalone, transparent opening shot from an empty Blender background session."""
import bpy
import math
import os
from mathutils import Vector
from pathlib import Path

root = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
s.name = '松烟符匣 · 开合'
s.render.engine = 'CYCLES'
s.cycles.samples = 3
s.cycles.use_denoising = False
s.render.film_transparent = True
s.render.resolution_x, s.render.resolution_y = 480, 384
s.render.resolution_percentage = 100
s.render.fps = 24
s.frame_end = 36
s.view_settings.view_transform = 'Standard'
s.render.image_settings.color_mode = 'RGBA'
s.render.filepath = str(Path(os.environ['TEMP']) / 'fupai-casket-film' / 'ink-')

def linear(h):
    return tuple(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))+(1,)

def pigment(name, shadow, half, light):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    geom=nodes.new('ShaderNodeNewGeometry')
    dot=nodes.new('ShaderNodeVectorMath'); dot.operation='DOT_PRODUCT'
    dot.inputs[1].default_value=(-.36,-.42,.80)
    links.new(geom.outputs['Normal'],dot.inputs[0])
    grain=nodes.new('ShaderNodeTexNoise'); grain.inputs['Scale'].default_value=2; grain.inputs['Detail'].default_value=2
    axis=nodes.new('ShaderNodeVectorMath'); axis.operation='MULTIPLY'; axis.inputs[1].default_value=(1,2,8)
    coords=nodes.new('ShaderNodeTexCoord'); links.new(coords.outputs['Generated'],axis.inputs[0]); links.new(axis.outputs[0],grain.inputs['Vector'])
    mix=nodes.new('ShaderNodeMath'); mix.operation='MULTIPLY_ADD'; mix.inputs[1].default_value=.50
    links.new(grain.outputs['Fac'],mix.inputs[0]); links.new(dot.outputs['Value'],mix.inputs[2])
    ramp=nodes.new('ShaderNodeValToRGB'); ramp.color_ramp.interpolation='EASE'
    a,b=ramp.color_ramp.elements; a.position=.10; a.color=linear(shadow); b.position=1; b.color=linear(light)
    mid=ramp.color_ramp.elements.new(.69); mid.color=linear(half)
    links.new(mix.outputs[0],ramp.inputs[0])
    ink=nodes.new('ShaderNodeEmission'); links.new(ramp.outputs[0],ink.inputs[0])
    out=nodes.new('ShaderNodeOutputMaterial'); links.new(ink.outputs[0],out.inputs[0])
    mat.diffuse_color=linear(half)
    return mat

wood=pigment('松烟 · 青墨罩染','172925','394b42','667464')
dark=pigment('积墨 · 线脚','131e1a','27362e','3a4941')
red=pigment('暗朱 · 口沿','532e27','91523c','ac7452')
brass=pigment('旧铜 · 薄金','705c40','b09564','d5ba7c')
silk=pigment('衬绢 · 青灰','354641','6a8070','9aa488')
paper=pigment('符心 · 牙纸','928366','d1c5a0','f1e1b7')

def mesh(name,verts,faces,mat,parent=None):
    me=bpy.data.meshes.new(name); me.from_pydata(verts,[],faces); me.update()
    ob=bpy.data.objects.new(name,me); s.collection.objects.link(ob); ob.data.materials.append(mat); ob.parent=parent
    return ob

def joint(name, parent=None, at=(0,0,0)):
    ob=bpy.data.objects.new(name,None); s.collection.objects.link(ob);ob.parent=parent;ob.location=at
    return ob

def ring(w,d,c,z):
    return [(x,y,z) for x,y in [(-w+c,-d),(w-c,-d),(w,-d+c),(w,d-c),(w-c,d),(-w+c,d),(-w,d-c),(-w,-d+c)]]

def profile(name, levels, mat, parent, offset=(0,0,0), caps=True):
    verts=sum([ring(*lv) for lv in levels],[])
    faces=[tuple(reversed(range(8)))] if caps else []
    for j in range(0,len(verts)-8,8):
        faces += [(j+i,j+(i+1)%8,j+(i+1)%8+8,j+i+8) for i in range(8)]
    if caps: faces.append(tuple(range(len(verts)-8,len(verts))))
    ob=mesh(name,verts,faces,mat,parent);ob.location=offset
    return ob

def stroke(name, coords, widths, mat, parent):
    cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.resolution_u=7;cu.bevel_depth=1;cu.bevel_resolution=2
    spl=cu.splines.new('BEZIER');spl.bezier_points.add(len(coords)-1)
    for bp,p,r in zip(spl.bezier_points,coords,widths):
        bp.co=p;bp.handle_left_type=bp.handle_right_type='AUTO';bp.radius=r
    ob=bpy.data.objects.new(name,cu);s.collection.objects.link(ob);ob.data.materials.append(mat);ob.parent=parent
    return ob

base=joint('落榻')
profile('束腰底足',[(1.40,.81,.12,.02),(1.49,.89,.12,.09),(1.46,.88,.10,.16)],dark,base)
profile('斜肩八方匣身',[(1.39,.82,.12,.11),(1.48,.89,.12,.19),(1.56,.95,.14,.77),(1.50,.89,.13,.80),(1.36,.75,.14,.80),(1.29,.68,.12,.30)],wood,base)
profile('匣内青绢',[(1.30,.68,.12,.295),(1.30,.68,.12,.315)],silk,base)
profile('朱砂沿唇',[(1.55,.94,.14,.735),(1.57,.96,.15,.764),(1.56,.95,.14,.80),(1.39,.77,.13,.80),(1.39,.77,.13,.73),(1.38,.76,.12,.755)],red,base,caps=False)
hinge=joint('后枢 · 启盖',base,(0,.91,.83))
profile('攒边盖 · 内外双面',[(1.38,.77,.14,.035),(1.55,.94,.15,0),(1.62,1.01,.18,.055),(1.61,1,.18,.16),(1.49,.88,.16,.23),(1.30,.70,.15,.27)],wood,hinge,(0,-.91,0))
profile('盖底朱线',[(1.375,.77,.16,.018),(1.42,.80,.15,.009),(1.41,.79,.14,-.018)],red,hinge,(0,-.91,0))
profile('盖里墨青绢面',[(1.37,.75,.13,-.016),(1.32,.70,.12,-.028)],silk,hinge,(0,-.91,0))
# The rim traces are broken at the corners like short gilded brushstrokes.
for side in (-1,1):
    for name,z,mat in [('下沿短金线',.28,brass),('朱漆回纹',.48,red)]:
        xs=[1.40,1.24,1.24,1.11,1.11,1.18] if mat==red else [1.34,1.23,1.04]
        zs=[z,z,z+.11,z+.11,z+.035,z+.035] if mat==red else [z,z+.008,z+.01]
        stroke(name,[(x*side,-(.887+.10*(v-.18)),v) for x,v in zip(xs,zs)],[.012]*len(xs),mat,base)
# Draw one bamboo bough on the lid in broad, tapered leaf shapes.
def sprig(name, parent, x,y,z,scale, materials):
    def pt(a,b): return (x+a*scale,y+b*scale,z)
    stem,leaves=materials
    stroke(name+' · 梗',[pt(-.95,-.28),pt(-.35,-.09),pt(.18,.06),pt(.85,.28)],[.014*scale,.021*scale,.016*scale,.002],stem,parent)
    for a,b,dx,dy,width in [(-.53,-.16,-.24,.31,.066),(-.38,-.10,.12,-.34,.082),(-.15,-.03,.27,.36,.084),(.08,.03,.17,-.31,.069),(.30,.12,.28,.29,.073),(.47,.17,.28,-.19,.061),(.69,.24,.29,.10,.05)]:
        nx,ny=-dy,dx
        n=math.hypot(nx,ny); nx*=width/n;ny*=width/n
        v=[pt(a,b),pt(a+dx*.43+nx,b+dy*.43+ny),pt(a+dx,b+dy),pt(a+dx*.52-nx*.65,b+dy*.52-ny*.65)]
        mesh(name+' · 撇叶',v,[(0,1,2,3)],leaves,parent)
sprig('盖面写竹',hinge,-.16,-.91,.284,1.25,(dark,dark))
# Suspended quatrefoil latch and loose ring are carried by the opening lid.
latch=joint('提环合页',hinge,(0,-1.914,.12))
def frontplate(name,poly,y,mat,parent):
    v=[(x,y,z) for x,z in poly]; return mesh(name,v,[tuple(range(len(v)))],mat,parent)
frontplate('如意铜扣',[(-.12,0),(-.13,-.07),(-.09,-.13),(-.14,-.21),(-.09,-.27),(0,-.30),(.09,-.27),(.14,-.21),(.09,-.13),(.13,-.07),(.12,0)],-.012,brass,latch)
stroke('圆扣环',[(.070*math.cos(a),-.050,-.23+.086*math.sin(a)) for a in [k*math.tau/12 for k in range(13)]],[.017]*13,dark,latch)
# A folded ivory seal rises clear of the silk, opens to show a little red stamped blossom.
tally=joint('花押 · 符印出匣',base)
profile('符印朱边',[(.36,.52,.095,0),(.36,.52,.095,.045)],red,tally)
profile('牙色符纸',[(.332,.49,.082,.045),(.332,.49,.082,.051)],paper,tally)
def petal(angle):
    verts=[]
    for k in range(20):
        u=k*math.tau/20
        v=.115*(1-math.cos(u)); w=.055*math.sin(u)*(1+.3*math.cos(u))
        verts.append((w*math.cos(angle)-v*math.sin(angle),w*math.sin(angle)+v*math.cos(angle),.055))
    mesh('五出花押',verts,[tuple(range(len(verts)))],red,tally)
if os.environ.get('FUPAI_CASKET_PRINT') == 'flower':
    for i in range(5):
        petal(i*math.tau/5)
        pet=bpy.data.objects.get('五出花押' if i==0 else '五出花押.%03d'%i)
        for frame,scale in [(13+i, .01),(19+i,1)]:
            pet.scale=(scale,scale,1)
            pet.keyframe_insert(data_path='scale',frame=frame)
else:
    # Engrave a bamboo stem and reveal five tapered leaves with a traveling brush tip.
    stem=stroke('竹叶符 · 竹节',[(-.18,-.29,.057),(-.08,-.12,.057),(.035,.07,.057),(.17,.31,.057)],[.006,.014,.011,.002],dark,tally)
    for frame,end in [(14,0.),(21,1.)]:
        stem.data.bevel_factor_end=end
        stem.data.keyframe_insert(data_path='bevel_factor_end',frame=frame)
    for i,(x,y,dx,dy) in enumerate([(-.12,-.18,-.11,.23),(-.075,-.11,.23,.12),(-.025,-.015,-.105,.245),(.028,.07,.196,.14),(.075,.15,-.06,.205)]):
        nx,ny=-dy*.16,dx*.16
        points=[(0,0,0),(dx*.42+nx,dy*.42+ny,0),(dx,dy,0),(dx*.55-nx,dy*.55-ny,0)]
        leaf=mesh('竹叶符 · 撇叶',points,[(0,1,2,3)],dark,tally)
        leaf.location=(x,y,.058)
        for frame,extent in [(15+i,.001),(19+i,1.)]:
            leaf.scale=(extent,extent,1.)
            leaf.keyframe_insert(data_path='scale',frame=frame)
# The front panel carries two mountain silhouettes brushed directly onto the wood.
for line,hue in [([(-1.29,.28),(-1.07,.35),(-.95,.42),(-.85,.38),(-.72,.45),(-.60,.44),(-.43,.54),(-.36,.55),(-.27,.49),(-.1,.40),(.12,.37),(.29,.44),(.37,.42),(.54,.49),(.68,.47),(.82,.39),(1.05,.36),(1.27,.31)],silk),
                 ([(-1.29,.27),(-1.08,.29),(-.92,.34),(-.76,.32),(-.61,.36),(-.53,.35),(-.32,.41),(-.20,.4),(.04,.29),(.22,.32),(.4,.30),(.59,.35),(.67,.34),(.83,.38),(1.03,.31),(1.27,.28)],dark)]:
    path=line+[(1.27,.264),(-1.29,.264)]
    mesh('匣身 · 烟岫',[(x,-(.89+(z-.19)*.104)-(.005 if hue==silk else .009),z) for x,z in path],[tuple(range(len(path)))],hue,base)

for y in [-.36,.35]:
    stroke('印边游丝',[(-.19,y,.056),(0,y+.012,.056),(.19,y,.056)],[.006,.009,.003],brass,tally)

def key(ob, prop, keys):
    for frame,val in keys:
        setattr(ob,prop,val); ob.keyframe_insert(data_path=prop,frame=frame)
key(hinge,'rotation_euler',[(i,(math.radians(a),0,0)) for i,a in [(1,0),(5,0),(8,-12),(13,-86),(18,-104),(24,-95),(31,-98),(36,-98)]])
key(latch,'rotation_euler',[(i,(-math.radians(a),0,0)) for i,a in [(1,0),(3,0),(6,56),(10,20),(16,4),(23,13),(32,10)]])
key(base,'scale',[(1,(1,1,1)),(5,(1.005,1.005,.979)),(11,(1,1,1.012)),(20,(1,1,1))])
key(tally,'location',[(1,(0,0,.31)),(11,(0,0,.31)),(16,(0,-.04,.55)),(23,(0,-.23,1.59)),(29,(0,-.21,1.45)),(36,(0,-.21,1.48))])
key(tally,'rotation_euler',[(i,(math.radians(a),0,math.radians(b))) for i,a,b in [(1,0,-18),(12,0,-18),(21,64,6),(29,71,14),(36,69,12)]])
cam=bpy.data.cameras.new('正交镜'); camera=bpy.data.objects.new('松烟符匣 · 三分之四',cam);s.collection.objects.link(camera)
camera.location=(4,-7,4.35);camera.rotation_euler=(Vector((0,0,1.45))-camera.location).to_track_quat('-Z','Y').to_euler()
cam.type='ORTHO';cam.ortho_scale=4.88;s.camera=camera
s.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'松烟符匣.blend'),compress=True)
