"""Tailored cloth, Blender collision simulation, and joint-local animation caches."""
from pathlib import Path
from math import sin, cos, pi
import bpy, json, sys, re, time
import numpy as np
from mathutils import Vector, Quaternion

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from tailor_details import refine
PROJECT=HERE.parents[2]
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['run']
CLIP=args[0]
FORM=args[1] if len(args)>1 else 'traveler'
KNIFE=FORM=='knife'
BRIDGE=FORM in ('thrower','pole')
ENEMY=KNIFE or BRIDGE
OUT=HERE/('cloth_'+FORM if ENEMY else 'cloth')
OUT.mkdir(exist_ok=True)
POSES=json.loads((HERE/(FORM+'_poses.json' if ENEMY else 'cloth_poses.json')).read_text())
bpy.ops.wm.open_mainfile(filepath=str(HERE/'五关人物.blend'))
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.name=({'knife':'短刀客','thrower':'投手','pole':'长杆头领'}.get(FORM,'主角'))+' · 裁衣与布料运动'
root=bpy.data.objects[FORM]
for ob in list(scene.objects):
    if ob!=root and ob not in root.children_recursive: bpy.data.objects.remove(ob,do_unlink=True)
root.location=(0,0,0)
rig={ob.name.split('__')[1]:ob for ob in root.children_recursive}
export_rest={name:rig[name].matrix_basis.copy() for name in POSES['clips'][CLIP][0]}
if BRIDGE:
    # Fit the panels around the actual combat stance before gravity starts.
    # Bending from the straight construction pose pushed the front into both thighs.
    for name,values in POSES['clips'][CLIP][0].items():
        ob=rig[name];ob.rotation_mode='QUATERNION'
        ob.location=(values[0],-values[2],values[1])
        ob.rotation_quaternion=(values[6],values[3],-values[5],values[4])
    bpy.context.view_layer.update()
remove=['CrossedTunic','CollarLeft','CollarRight','SleeveL','SleeveR','CuffL','CuffR','SplitHemL','SplitHemR','ScarfL','ScarfR','ScarfTipL','ScarfTipR']
for name in remove: bpy.data.objects.remove(rig[name],do_unlink=True)
refine(root)
mat=bpy.data.materials['矿物设色与墨骨']
nodes=mat.node_tree.nodes
nodes.clear()
paint=nodes.new('ShaderNodeVertexColor');paint.layer_name='Ink'
diffuse=nodes.new('ShaderNodeBsdfDiffuse');diffuse.inputs['Color'].default_value=(1,1,1,1)
rgb=nodes.new('ShaderNodeShaderToRGB')
ramp=nodes.new('ShaderNodeValToRGB');ramp.color_ramp.interpolation='CONSTANT'
ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
for pos,color in [(.0,(.26,.33,.34,1)),(.42,(.63,.68,.64,1)),(.72,(1.,.96,.84,1))]:
    e=ramp.color_ramp.elements[0] if pos==0 else ramp.color_ramp.elements.new(pos)
    e.position=pos;e.color=color
mix=nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.inputs[0].default_value=1
emit=nodes.new('ShaderNodeEmission');out=nodes.new('ShaderNodeOutputMaterial')
links=mat.node_tree.links
links.new(diffuse.outputs[0],rgb.inputs[0]);links.new(rgb.outputs[0],ramp.inputs[0])
links.new(paint.outputs['Color'],mix.inputs[1]);links.new(ramp.outputs[0],mix.inputs[2])
links.new(mix.outputs[0],emit.inputs[0]);links.new(emit.outputs[0],out.inputs['Surface'])
garments=[]

def garment(name,parent,rows,columns,at,pin,color,closed=False):
    verts=[at(j/columns,k/rows) for k in range(rows+1) for j in range(columns if closed else columns+1)]
    width=columns if closed else columns+1
    faces=[]
    for k in range(rows):
        for j in range(columns):
            a=k*width+j;b=k*width+(j+1)%width
            faces.append((a,b,b+width,a+width) if name=='LinenTunic' else (a+width,b+width,b,a))
    if name.startswith('LinenSleeve'): faces.append(tuple(range(width)))
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces);data.update()
    ob=bpy.data.objects.new(FORM+'__'+name,data)
    scene.collection.objects.link(ob);ob.parent=rig[parent]
    data.materials.append(mat)
    ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
    data.color_attributes.active_color=ink
    rgb=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))
    uv=data.uv_layers.new(name='BrushDirection')
    for face in data.polygons:
        face.use_smooth=True
        for li in face.loop_indices:
            idx=data.loops[li].vertex_index
            u=(idx%width)/columns;t=(idx//width)/rows
            uv.data[li].uv=(u,.02+.96*t)
            trim=BRIDGE and ((name.startswith('LinenSleeve') and t>.91) or (name.startswith('WrapPanel') and t>.975))
            ink.data[li].color_srgb=(*((.72,.70,.60) if trim else rgb),1)
    group=ob.vertex_groups.new(name='Stitched edges')
    for k in range(rows+1):
        for j in range(width):
            weight=pin(j/columns,k/rows)
            if weight>0:group.add([k*width+j],weight,'REPLACE')
    cloth=ob.modifiers.new('Linen · simulated drape','CLOTH')
    settings=cloth.settings
    settings.quality=8;settings.mass=.22
    settings.tension_stiffness=32;settings.compression_stiffness=25
    settings.shear_stiffness=18;settings.bending_stiffness=.45
    settings.tension_damping=12;settings.compression_damping=12
    settings.shear_damping=10;settings.bending_damping=1.2
    settings.air_damping=3
    settings.vertex_group_mass=group.name;settings.pin_stiffness=1
    settings.effector_weights.wind=.25
    if not KNIFE and not name.startswith('SilkTail'):
        # Stout linen keeps broad folds instead of crushing into many small creases.
        settings.tension_stiffness=80;settings.compression_stiffness=70
        settings.shear_stiffness=35
        settings.bending_stiffness=2.2 if name.startswith('WrapPanel') else 5.0
        settings.bending_damping=2.5
    if name.startswith('SilkTail'):
        settings.tension_stiffness=80
        settings.compression_stiffness=60
        settings.bending_stiffness=1.5 if KNIFE else 6
        settings.bending_damping=3 if KNIFE else 6
        settings.effector_weights.gravity=.65 if KNIFE else .35
        if not KNIFE:
            settings.mass=.10
            settings.effector_weights.wind=.55
    collision=cloth.collision_settings
    collision.use_collision=True;collision.distance_min=.009
    collision.collision_quality=5;collision.friction=8
    if not KNIFE and name.startswith('WrapPanel'): collision.friction=2
    collision.use_self_collision=True;collision.self_distance_min=.002 if ENEMY and name.startswith('SilkTail') else .008
    collision.self_friction=8
    cloth.point_cache.frame_start=1;cloth.point_cache.frame_end=300
    smooth=ob.modifiers.new('Broad fold interpolation','SUBSURF');smooth.levels=1;smooth.render_levels=1
    garments.append((ob,parent,color))
    return ob

def tunic(u,t):
    # Ease gathers into the waist; upper section follows the shoulder slope.
    a=2*pi*u
    z=-.055+.485*t
    shoulder=sin(pi*t)**.6
    neck=max(0.,(t-.72)/.28);neck=neck*neck*(3-2*neck)
    rx=(.228 if FORM=='pole' else .207)+(.035 if BRIDGE else .048 if KNIFE else .023)*shoulder-.087*neck
    ry=.150+(.020 if KNIFE else .012)*shoulder-.038*neck
    z-=.047*abs(cos(a))*t**7
    return (rx*cos(a),.008+ry*sin(a),z)

garment('LinenTunic','Torso',16,40,tunic,
        lambda u,t:1. if t<.10 or t>.92 else .30 if t>.87 else 0.,'8c9586' if FORM=='thrower' else 'a96850' if FORM=='pole' else '697c82' if KNIFE else 'b3b3a0',True)

for side in (-1,1):
    suffix='L' if side<0 else 'R'
    def sleeve(u,t,s=side):
        a=2*pi*u
        radius=(.088+.023*sin(pi*t)-.004*t) if BRIDGE else (.085+.013*sin(pi*t)-.004*t) if KNIFE else (.088+.030*sin(pi*t)-.004*t)
        return (s*.015*t+radius*cos(a),-.018*t+radius*1.08*sin(a),.025-(.29 if BRIDGE else .26 if KNIFE else .31)*t)
    garment('LinenSleeve'+suffix,'Shoulder'+suffix,16,32,sleeve,
            lambda u,t:1. if t<.10 or t>.94 else .65 if t>.87 else .22 if t<.17 else 0.,'8c9586' if FORM=='thrower' else 'a96850' if FORM=='pole' else '697c82' if KNIFE else 'b3b3a0',True)
    def skirt(u,t,s=side):
        # Separate wrap panels: seam at the side/back, diagonal front opening.
        if BRIDGE:
            a=(-.44*pi if s>0 else .54*pi)+u*pi*.90
            length=.26+.15*sin(pi*u)**.65
            p=Vector(((.225+.10*t)*cos(a),-.01+(.165+.12*t)*sin(a),.055-length*t))
            direction=Vector((p.x,p.y,0)).normalized()
            for suffix in ('L','R'):
                transform=rig['Thigh'+suffix].matrix_world.inverted() @ rig['Pelvis'].matrix_world
                center=transform @ Vector((0,0,p.z))-Vector((0,0,-.17))
                ray=transform.to_3x3() @ direction
                radii=(.148,.155,.25)
                aa=sum((ray[i]/radii[i])**2 for i in range(3))
                bb=2*sum(center[i]*ray[i]/radii[i]**2 for i in range(3))
                cc=sum((center[i]/radii[i])**2 for i in range(3))-1
                discriminant=bb*bb-4*aa*cc
                if discriminant>0:
                    extent=(-bb+discriminant**.5)/(2*aa)+.028
                    original=Vector((p.x,p.y,0)).length
                    ease=min(1.,max(0.,(t-.08)/.16))
                    radius=original+max(0.,extent-original)*ease
                    p.x=direction.x*radius;p.y=direction.y*radius
            return p
        a=((- .48*pi+u*pi*1.07) if s>0 else (.48*pi+u*pi*1.07)) if KNIFE else ((0 if s>0 else pi)+(u-.5)*pi*.70)
        radius_x=.215+(.12 if KNIFE else .13)*t+.045*sin(pi*t)
        radius_y=.160+(.12 if KNIFE else .10)*t
        length=(.25+.17*sin(pi*u)**.65) if BRIDGE else (.25+.25*sin(pi*u)**.65) if KNIFE else (.30+.29*sin(pi*u)**.65)
        return (radius_x*cos(a),-.01+radius_y*sin(a),(.025 if KNIFE else -.012)-length*t)
    garment('WrapPanel'+suffix,'Pelvis',20,24,skirt,
            lambda u,t:(1. if t<.07 else .25 if t<.12 else 0.) if KNIFE else (1. if t<.12 else .40 if t<.18 else .18-.06*t),'7f8b7a' if FORM=='thrower' else '9b5b45' if FORM=='pole' else '5e7278' if KNIFE else 'a5a590')
    def scarf(u,t,s=side):
        if BRIDGE:
            return (s*.085+(u-.5)*(.038-.015*t),-.12-.38*t,.20-.11*t+.025*sin(pi*t))
        return (s*.055+(u-.5)*(.038-.012*t if ENEMY else .07-.018*t),(-.080 if ENEMY else -.145)-(.40 if ENEMY else .70)*t,(.19 if ENEMY else .37)+.06*sin(pi*t)-(.18 if ENEMY else .40)*t+(u-.5)*.025*sin(pi*t))
    garment('SilkTail'+suffix,'Head' if ENEMY else 'Torso',25,5,scarf,
            # The long hero scarf uses a soft pose goal along its length;
            # body movement and collisions still produce the secondary motion.
            lambda u,t:1. if t<.17 else .90-.10*t if BRIDGE else (.45 if t<.24 else 0.) if KNIFE else .76-.30*t,
            'b4aa88' if BRIDGE else '899b9b' if KNIFE else 'a83b30')

# Thick crossed lapels, independent of the simulated ease underneath.
def lapel(name,a,b,width,color):
    along=Vector(b)-Vector(a)
    across=Vector((-along.z,0,along.x)).normalized()*width
    verts=[]
    for k in range(13):
        p=Vector(a)+along*(k/12)
        p.y+=(.060 if KNIFE else .023)*sin(pi*k/12)
        verts.extend([p-across*.5,p+across*.5])
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],[(2*k,2*k+1,2*k+3,2*k+2) for k in range(12)])
    ob=bpy.data.objects.new(FORM+'__'+name,data);scene.collection.objects.link(ob);ob.parent=rig['Torso']
    data.materials.append(mat)
    ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');data.color_attributes.active_color=ink
    rgb=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))
    for v in ink.data:v.color_srgb=(*rgb,1)
    solid=ob.modifiers.new('Turned collar edge','SOLIDIFY');solid.thickness=.008
    bevel=ob.modifiers.new('Soft woven edge','BEVEL');bevel.width=.003;bevel.segments=2
lapel('FoldedLapel',(-.107,.125,.425),(.145,.153,-.008),.054,'ded3b9')
lapel('InnerLapel',(.112,.125,.425),(-.065,.167,.227),.038,'a39e88')

def collider(name,parent,location,scale):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12)
    ob=bpy.context.object;ob.name='collision_'+name
    ob.parent=rig[parent];ob.location=location;ob.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.modifiers.new('Body contact','COLLISION')
    ob.collision.thickness_outer=.009;ob.collision.thickness_inner=.006
    ob.collision.cloth_friction=10
    if not KNIFE and name.startswith('thigh'): ob.collision.cloth_friction=2.5
    ob.hide_render=True;ob.display_type='WIRE'
collider('torso','Torso',(0,.002,.19),(.203,.126,.245))
collider('pelvis','Pelvis',(0,0,.015),(.183,.13,.14))
collider('neck','Torso',(0,0,.41),(.102,.100,.115))
collider('head','Head',(0,.045,.13) if ENEMY else (0,0,.19),(.105,.115,.135) if ENEMY else (.12,.13,.17))
if not ENEMY:
    collider('hat_brim','Head',(0,-.013,.209),(.342,.328,.032))
for side in (-1,1):
    s='L' if side<0 else 'R'
    collider('upper_arm'+s,'Shoulder'+s,(0,0,-.115),(.068,.072,.147))
    collider('forearm'+s,'Elbow'+s,(0,0,-.10),(.052,.055,.131))
    collider('thigh'+s,'Thigh'+s,(0,0,-.17),(.148,.155,.25))

bpy.ops.object.effector_add(type='WIND',location=(0,3,1))
wind=bpy.context.object;wind.name='Relative running air'
wind.rotation_euler.x=pi/2;wind.field.strength=.6 if ENEMY else 3

# Animate the very same local joint transforms sampled from the game.
frames=POSES['clips'][CLIP]
rest={k:(rig[k].location.copy(),rig[k].rotation_quaternion.copy()) for k in frames[0]}
for name in frames[0]: rig[name].rotation_mode='QUATERNION'
for frame in range(1,301):
    if not ENEMY:
        seconds=(frame-1)/60
        distance=(seconds**3-.5*seconds**4) if seconds<1 else seconds-.5
        root.location.y=(1.8 if CLIP=='walk' else 2.46 if CLIP=='advance' else 3.6)*distance
        root.keyframe_insert(data_path='location',frame=frame)
    sample=frames[max(0,frame-61)]
    t=min(1.,(frame-1)/60);t=t*t*(3-2*t)
    for name,values in sample.items():
        p=Vector((values[0],-values[2],values[1]))
        q=Quaternion((values[6],values[3],-values[5],values[4]))
        ob=rig[name]
        ob.location=rest[name][0].lerp(p,t)
        ob.rotation_quaternion=rest[name][1].slerp(q,t)
        ob.keyframe_insert(data_path='location',frame=frame)
        ob.keyframe_insert(data_path='rotation_quaternion',frame=frame)
scene.render.fps=60;scene.frame_start=1;scene.frame_end=300

# Matte, stepped light in Blender for garment review; game uses its ink shader.
scene.render.engine='BLENDER_EEVEE'
scene.world.color=(.7,.68,.61)
for name,pos,power,size in [('Key',(3,4,5),850,4),('Fill',(-3,2,2),450,3)]:
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size
    ob=bpy.data.objects.new(name,data);scene.collection.objects.link(ob);ob.location=pos
    if not ENEMY: ob.parent=root
    ob.rotation_euler=(Vector((0,0,.9))-ob.location).to_track_quat('-Z','Y').to_euler()
data=bpy.data.cameras.new('Garment camera');cam=bpy.data.objects.new('Garment camera',data);scene.collection.objects.link(cam)
cam.location=(3.1,4.5,1.9);cam.rotation_euler=(Vector((0,0,.85))-cam.location).to_track_quat('-Z','Y').to_euler()
if not ENEMY: cam.parent=root
data.type='ORTHO';data.ortho_scale=2.2;scene.camera=cam
scene.render.resolution_x=960;scene.render.resolution_y=960;scene.render.resolution_percentage=100
scene.view_settings.view_transform='Standard'
scene.render.image_settings.file_format='PNG'
scene.render.film_transparent=True
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/f'{CLIP}.blend'),compress=True)
cache_run=str(time.time_ns())
for ob,_,_ in garments:
    cache=ob.modifiers[0].point_cache
    cache.use_disk_cache=True
    cache.name=CLIP+'_'+cache_run+'_'+ob.name.split('__')[1]

start=61 if ENEMY else 261 if CLIP in ('run','walk','advance','guard','push') else 221
end=300
samples={ob.name:[] for ob,_,_ in garments}
topology={}
for frame in range(1,end+1):
    scene.frame_set(frame)
    graph=bpy.context.evaluated_depsgraph_get()
    for ob,parent,color in garments:
        evaluated=ob.evaluated_get(graph)
        data=evaluated.to_mesh()
        if frame>=start:
            xyz=np.empty(len(data.vertices)*3,dtype=np.float32);data.vertices.foreach_get('co',xyz)
            normal=np.empty(len(data.vertices)*3,dtype=np.float32);data.vertices.foreach_get('normal',normal)
            xyz=xyz.reshape(-1,3)[:,[0,2,1]];xyz[:,2]*=-1
            normal=normal.reshape(-1,3)[:,[0,2,1]];normal[:,2]*=-1
            samples[ob.name].append(np.concatenate((xyz,normal),axis=1))
            if ob.name not in topology:
                data.calc_loop_triangles()
                uv=np.zeros((len(data.vertices),2),dtype=np.float32)
                for loop in data.loops:uv[loop.vertex_index]=data.uv_layers.active.data[loop.index].uv
                topology[ob.name]={'parent':parent,'color':color,'uv':uv.tolist(),
                    'triangles':[[int(i) for i in tri.vertices] for tri in data.loop_triangles]}
        evaluated.to_mesh_clear()
    if frame%20==0:print('CLOTH_FRAME',CLIP,frame,flush=True)
    if frame in ((185,205,209,218,235) if ENEMY else (261,271,281,291,300)):
        scene.render.filepath=str(OUT/f'{CLIP}_{frame}.png')
        bpy.ops.render.render(write_still=True)
for name,data in samples.items():
    values=np.asarray(data,dtype=np.float32)
    assert np.isfinite(values).all(),name
    assert np.max(np.abs(values[:,:,:3]))<5,(name,'unstable cloth')
    values.tofile(OUT/f'{CLIP}_{name}.bin')
    topology[name]['frames']=len(values);topology[name]['vertices']=values.shape[1]
(OUT/f'{CLIP}.json').write_text(json.dumps({'clip':CLIP,'fps':60,'frame_start':start-61,'pieces':topology},separators=(',',':')),encoding='utf-8')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/f'{CLIP}.blend'),compress=True)
if CLIP==('guard' if ENEMY else 'run'):
    scene.frame_set(1)
    if BRIDGE:
        for name,transform in export_rest.items():
            rig[name].matrix_basis=transform
        bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    cloth_objects={ob for ob,_,_ in garments}
    root.select_set(True)
    for ob in root.children_recursive:
        ob.select_set(ob not in cloth_objects and not ob.name.startswith('collision_') and ob.type not in ('LIGHT','CAMERA'))
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str((OUT if ENEMY else PROJECT/'assets/world/campaign')/f'{FORM}.glb'),use_selection=True,
        export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',
        export_animations=False,export_apply=True)
print('CLOTH_COMPLETE',CLIP,len(garments),flush=True)
