"""Build the editable construction scene and photograph the actual game meshes."""
from pathlib import Path
import json
import math
import os
import tempfile

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector, Matrix

PARTS = {
    '01': ('头面与发髻','沿眉弓、鼻梁、下颌塑体，发片贴头皮，簪从发髻中央穿过。','Head'),
    '02': ('斗笠与帽绳','按头围旋出有厚度的竹胎，保留编条与包边，绳从两侧绕过下颌。','Head'),
    '03': ('围巾与飘带','颈圈在交领外，两条长度不同的布带由结点分出，末端单独控制。','Torso / RibbonL、R'),
    '04': ('交领上衣','从胸廓到腰身放样，前襟压住内领，肩顶到袖山保留搭接量。','Torso'),
    '05': ('左袖与护腕','按肩、肘、腕三截面裁袖；袖口和护腕压接，保持背手时的腕骨轮廓。','ShoulderL / ElbowL / WristL'),
    '06': ('右袖与护腕','袖山缝在肩点，肘外侧留量，收口对齐前臂；转腕时上口留在前臂。','ShoulderR / ElbowR / WristR'),
    '07': ('腰封与配饰','腰封沿身体截面卷绕，结绳与环独立建体，上压衣身、下压裙片。','Torso / Pelvis'),
    '08': ('前襟与衬里','左右衣片独立裁形，交叠处保持前后次序；前开衩给屈膝留空间。','ThighL、R 或 Pelvis'),
    '09': ('后摆与侧衩','从腰线下放宽度，折线沿斜裁方向过渡，短前襟与后摆各有自由边。','CoatL、R 或 Pelvis'),
    '10': ('连续裤腿与绑腿','髋、膝盖、腓肠肌和踝截面连续放样，膝前留体积，沿膝窝渐变蒙皮。','ThighL、R / ShinL、R'),
    '11': ('布靴','鞋底封闭，脚掌前宽、跟部收窄；靴口盖住裤脚，鞋底最低点落在基线。','AnkleL、R'),
    '12': ('左手','用左手原生拓扑连掌建五指，拇指向食指侧合拢，掌指关节逐级屈曲。','WristL'),
    '13': ('右手','用右手原生拓扑，按道具截面配置虎口，食指至小指逐根调整三节指骨。','WristR'),
    '14': ('手持道具','刀有刃脊、护手和椭圆柄；折扇围同一扇钉开合，掌和道具共用腕部坐标。','SwordGrip 或 WristR'),
    '15': ('刀鞘与吊带','用有厚度的扁椭圆截面扫掠鞘身，做出鞘口内壁、鞘尾与两条悬带。','ScabbardMount'),
}
def group(o):
    n=o.name.split('__')[-1]
    if n.startswith(('Woven','Hat cord','Bound straw')):return '02'
    if n.startswith(('Scarf','Folded silk collar')):return '03'
    if n.startswith(('Scabbard','Mouth ferrule','Chape','Suspension','SheathedGrip')):return '15'
    if n.startswith(('Dao','Braided sword handle','Grip lacing','PaperFan','Fan bamboo')):return '14'
    if n.startswith('Anatomical hand'):return '12' if n.endswith('L') else '13'
    if n.startswith(('Gathered upper sleeve','Hanging rectangular sleeve','Wrapped bracer')):return '05' if n.endswith('L') else '06'
    if n.startswith(('Bias-cut','Folded lapel','Inner cloth','Low crossed')):return '04'
    if n.startswith(('Braided girdle','Cinnabar','Crosswise','Deep wrapped','Girdle','Jade','Pendant','Scholar pendant','Stone ring','Sword belt','Worn bronze')):return '07'
    if n.startswith(('Front riding','Open robe')):return '08'
    if n.startswith('Back riding'):return '09'
    if n.startswith(('Tailored trouser','Gathered breeches','Wrapped gaiter')):return '10'
    if n.startswith('Soft boot'):return '11'
    if n.startswith(('Carved','Combed','helper-','Bound temple','Coiled bun','Hairpin','HighKnot','HeadBand','HairBun','BlackFace')):return '01'
    raise ValueError('Unassigned part: '+o.name)

def point_arm(rig,s,target,pole):
    a,b,c=(rig[n+s] for n in ('Shoulder','Elbow','Wrist'))
    base=a.matrix_world.translation
    diff=Vector(target)-base
    d=min(diff.length,b.location.length+c.location.length-.0005)
    axis=diff.normalized()
    along=(b.location.length_squared+d*d-c.location.length_squared)/(2*d)
    outward=Vector(pole)-base
    elbow=base+axis*along+(outward-axis*outward.dot(axis)).normalized()*math.sqrt(max(0,b.location.length_squared-along*along))
    for obj,child,vec in [(a,b,elbow-base),(b,c,base+axis*d-elbow)]:
        parent=obj.parent.matrix_world.to_quaternion()
        obj.rotation_mode='QUATERNION'
        obj.rotation_quaternion=child.location.rotation_difference(parent.inverted()@vec)
        bpy.context.view_layer.update()

def align_world(ob,rotation):
    ob.rotation_mode='QUATERNION'
    ob.rotation_quaternion=ob.parent.matrix_world.to_quaternion().inverted()@rotation.to_quaternion()

def surface_points(obs):
    dg=bpy.context.evaluated_depsgraph_get()
    for orig in obs:
        o=orig.evaluated_get(dg)
        for v in o.data.vertices:
            yield o.matrix_world@v.co

def bounds(obs):
    pts=list(surface_points(obs))
    return [[min(p[i] for p in pts) for i in range(3)],[max(p[i] for p in pts) for i in range(3)]]

def assemble(root,title,here):
    sc=bpy.context.scene; D=bpy.data.objects
    gallery=here/'角色定稿';gallery.mkdir(exist_ok=True)
    cache=Path(tempfile.gettempdir())/'fupai_model_plates'/title;cache.mkdir(parents=True,exist_ok=True)
    role={'行旅侠客':'侠客','溪上隐士':'隐士','夜城短刀客':'短刀客'}[title]
    descriptions={code:part[1] for code,part in PARTS.items()}
    if role!='隐士':
        descriptions['04']='按胸、腰和肩斜放样，在左右袖窿留出环边，交领沿胸前曲面延至腰封。'
        for code in ('05','06'):
            descriptions[code]='袖山与衣身袖窿逐点同位、同权，袖筒随肩肘骨变形；护腕固定于前臂，盖过腕根。'
    def coll(name,parent):
        value=bpy.data.collections.new(name);parent.children.link(value);return value
    model=coll(title+' · 可装配部件',sc.collection)
    ctrls=coll('00 · 枢轴与变形骨架',model)
    cameras=coll('检视 · 正交相机',sc.collection)
    refs=coll('对照 · 原画与仿三维设定',sc.collection)
    dye=bpy.data.materials.new('墨色 · 顶点设色')
    dye.use_nodes=True
    nodes=dye.node_tree.nodes
    bsdf=next(node for node in nodes if node.type=='BSDF_PRINCIPLED')
    bsdf.inputs['Roughness'].default_value=.95
    bsdf.inputs['Specular IOR Level'].default_value=0.
    color=nodes.new('ShaderNodeVertexColor')
    dye.node_tree.links.new(color.outputs['Color'],bsdf.inputs['Base Color'])
    by_group={}; collections={};meta={}
    rig={o.name.split('__')[-1]:o for o in [root]+list(root.children_recursive)}
    for o in list(rig.values()):
        if o.type=='MESH':
            o.data.materials.clear()
            o.data.materials.append(dye)
            code=group(o)
            if code not in by_group:
                by_group[code]=[]
                collections[code]=coll(code+' · '+PARTS[code][0],model)
                collections[code]['装配']=descriptions[code]
            dest=collections[code];by_group[code].append(o)
        else:dest=ctrls
        for old in list(o.users_collection):old.objects.unlink(o)
        dest.objects.link(o)
    bpy.context.view_layer.update()
    for code,obs in by_group.items():
        visible=[o for o in obs if o.name!='SheathedGrip']
        bb=bounds(visible);anchors=sorted({o.parent.name for o in obs})
        meta[code]={'part':PARTS[code][0],'build':descriptions[code],'anchors':anchors,'meshes':[o.name for o in obs],
                     'cm':[round(100*(bb[1][i]-bb[0][i]),1) for i in range(3)]}
    # Blender's inspection poses and Godot's IK share the empties as joint references.
    # Targets store the roll of the bind bones so standing and bent knees both skin correctly.
    if 'TrouserRig' in rig:
        ar=rig['TrouserRig']
        for b in ar.pose.bones:
            target=D.new('Bind · '+b.name,None);ctrls.objects.link(target);target.parent=rig[b.name.removeprefix('Cloth')]
            target.matrix_world=ar.matrix_world@b.bone.matrix_local
            co=b.constraints.new('COPY_TRANSFORMS');co.target=target;co.owner_space='WORLD';co.target_space='WORLD'
            target.empty_display_size=.016
    for s in 'LR':
        sleeve=rig.get('Hanging rectangular sleeve '+s) or rig['Gathered upper sleeve '+s]
        if any(mod.type=='ARMATURE' for mod in sleeve.modifiers):continue
        elbow=rig['Elbow'+s]
        vg=sleeve.vertex_groups.new(name='肘下袖身 '+s)
        for v in sleeve.data.vertices:
            z=-v.co.z;w=min(1,max(0,(z-.18)/.19));w=w*w*(3-2*w)
            if w:vg.add([v.index],w,'REPLACE')
        hook=sleeve.modifiers.new('量体动作 · 袖随肘','HOOK');hook.object=elbow;hook.vertex_group=vg.name
        hook.matrix_inverse=elbow.matrix_world.inverted()@sleeve.matrix_world
        if role=='隐士':
            # The top of the broad sleeve is sewn to the body; the live cloth
            # pins this row to Torso. Preserve the same shoulder in the plates.
            top=sleeve.vertex_groups.new(name='袖山固定缝')
            for v in sleeve.data.vertices:
                t=min(1.,max(0.,(v.co.z+.13)/.15))
                if t:top.add([v.index],t*t*(3.-2*t),'REPLACE')
            shoulder=sleeve.modifiers.new('量体动作 · 袖山随肩缝','HOOK')
            shoulder.object=rig['Torso'];shoulder.vertex_group=top.name
            shoulder.matrix_inverse=rig['Torso'].matrix_world.inverted()@sleeve.matrix_world
    if 'SheathedGrip' in rig:rig['SheathedGrip'].hide_render=True;rig['SheathedGrip'].hide_viewport=True
    sc.unit_settings.system='METRIC'; sc.unit_settings.scale_length=1
    for o in rig.values():
        if o.type=='EMPTY':o.empty_display_size=.024
    if role=='隐士':
        point_arm(rig,'R',(.067,.204,1.177),(.265,.12,1.075))
        point_arm(rig,'L',(-.045,-.208,1.09),(-.28,-.15,1.15))
        # The fan's local Y runs from the rivet to the outer leaf; X is its face normal.
        fan=rig['PaperFan']
        axes=Matrix(((0,-.54,.842),(1,0,0),(0,.842,.54))).to_quaternion().to_matrix()
        align_world(rig['WristR'],axes@fan.matrix_local.to_3x3().normalized().inverted())
        align_world(rig['WristL'],Matrix.Rotation(math.radians(-76),3,'Y')@Matrix.Rotation(math.radians(78),3,'Z'))
        fan.data.shape_keys.key_blocks[1].value=.16
    else:
        point_arm(rig,'L',(-.222,.058,.965),(-.31,-.065,1.17))
        rig['WristL'].rotation_mode='XYZ'
        rig['WristL'].rotation_euler=(.03,-.11,.12)
        point_arm(rig,'R',(.305,.053,.884),(.285,-.05,1.12))
        align_world(rig['WristR'],Matrix.Rotation(-.41,3,'Z')@Matrix.Rotation(-.34,3,'X'))
    for s,m in [('L',-1),('R',1)]:
        for n,rot in [('Thigh',(-.035,-m*(.083 if role!='隐士' else .028),0)),('Shin',(.07,0,0)),('Ankle',(-.035,m*(.083 if role!='隐士' else .028),0))]:
            o=rig[n+s];o.rotation_mode='XYZ';o.rotation_euler=rot
    bpy.context.view_layer.update()
    if role=='隐士':
        # The hanging bag drops vertically even when the forearm is lifted. The
        # engine's cloth solver does this live. Keep an editable elbow corrective
        # on the Blender presentation rig so the two fits can be inspected alike.
        for s in 'LR':
            sleeve=rig['Hanging rectangular sleeve '+s];elbow=rig['Elbow'+s]
            if not sleeve.data.shape_keys:sleeve.shape_key_add(name='Basis')
            key=sleeve.shape_key_add(name='悬袖 · 屈肘垂量')
            pattern={}
            for l in sleeve.data.loops:
                pattern[l.vertex_index]=sleeve.data.uv_layers[1].data[l.index].uv.copy()
            for i,(drop,along) in pattern.items():
                t=1-along;v=sleeve.data.vertices[i]
                w=min(1.,max(0.,(-v.co.z-.18)/.19));w=w*w*(3-2*w)
                q=sleeve.matrix_world.to_quaternion().slerp(elbow.matrix_world.to_quaternion(),w)
                extra=.225*max(0.,drop)**1.30*t**1.24
                key.data[i].co+=(q.inverted()@Vector((0,0,-extra))-Vector((0,0,-extra)))
            key.value=1.
            driver=key.driver_add('value').driver
            var=driver.variables.new();var.name='bend';var.type='TRANSFORMS'
            target=var.targets[0];target.id=elbow;target.transform_type='ROT_W';target.rotation_mode='QUATERNION';target.transform_space='LOCAL_SPACE'
            w=abs(elbow.matrix_basis.to_quaternion().w)
            driver.expression=f'min(1,max(0,(1-abs(bend))/{max(.02,1-w):.5f}))'
    floor=bounds(by_group['11'])[0][2]
    root.location.z-=floor
    bpy.context.view_layer.update()
    meshes=[ob for obs in by_group.values() for ob in obs if not ob.hide_render]
    # Save the fitted reference sheets inside the source file; toggle the collection to consult them.
    for typ,filesuffix in [('原画','二维动作' if role=='短刀客' else '用户原画'),('设定','仿三维设定')]:
        fp=gallery/(role+'-'+filesuffix+'.png')
        if fp.is_file():
            img=bpy.data.images.load(str(fp));img.pack()
            ref=D.new(typ,None);refs.objects.link(ref);ref.empty_display_type='IMAGE';ref.data=img
            ref.rotation_euler.x=math.pi/2;ref.location=(0,-1,.90);ref.empty_display_size=2.5
    refs.hide_viewport=True;refs.hide_render=True
    sc.render.engine='BLENDER_WORKBENCH';sh=sc.display.shading
    sh.light='STUDIO';sh.color_type='VERTEX';sh.show_shadows=True;sh.shadow_intensity=.22
    sh.show_cavity=True;sh.cavity_type='BOTH';sh.cavity_ridge_factor=.65;sh.cavity_valley_factor=.7
    sh.curvature_ridge_factor=.8;sh.curvature_valley_factor=.68
    sh.show_specular_highlight=False;sc.view_settings.view_transform='Standard'
    sc.render.film_transparent=True;sc.render.resolution_percentage=100
    def cam(n,at,ray,scale):
        data=bpy.data.cameras.new(n);ob=D.new(n,data);cameras.objects.link(ob);data.type='ORTHO';data.ortho_scale=scale;data.clip_start=.02
        ob.location=Vector(at)+Vector(ray).normalized()*5;ob.rotation_euler=(-Vector(ray)).to_track_quat('-Z','Y').to_euler();return ob
    def shoot(ob,n,w,h):
        sc.camera=ob;sc.render.resolution_x=w;sc.render.resolution_y=h;sc.render.filepath=str(cache/(n+'.png'))
        bpy.context.view_layer.update();bpy.ops.render.render(write_still=True)
    height=bounds(meshes)[1][2]
    center=(0,0,.92);scale=2.08
    views=[cam(n,center,ray,scale) for n,ray in [('正面',(0,1,0)),('角色右侧',(1,0,0)),('背面',(0,-1,0))]]
    for key,camera in zip(['front','right','back'],views):shoot(camera,key,800,1060)
    marks={}
    for n in ('Head','ShoulderR','ElbowR','Pelvis','ShinR','AnkleR'):
        p=rig[n].matrix_world.translation
        marks[n]=round(p.z*100,1)
    zero=world_to_camera_view(sc,views[0],Vector((0,0,0))).y
    one=world_to_camera_view(sc,views[0],Vector((0,0,1))).y
    meta_doc={'name':title,'height_cm':round(height*100,1),'marks_cm':marks,'baseline':zero,'metre':one-zero,'parts':meta}
    (cache/'measure.json').write_text(json.dumps(meta_doc,ensure_ascii=False,indent=2),encoding='utf8')
    sc.camera=views[0]
    for scr in bpy.data.screens:
        for area in scr.areas:
            if area.type=='VIEW_3D':
                sp=area.spaces.active;sp.region_3d.view_perspective='CAMERA';sp.overlay.show_overlays=False;sp.shading.color_type='VERTEX';sp.shading.light='STUDIO'
                sp.shading.show_specular_highlight=False
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(here/(title+'.blend')),compress=True)
    detail=cam('近检',center,(1,1,0),1)
    def isolate(selected):
        for ob in meshes:ob.hide_render=ob not in selected
    for s,sign in [('L',-1),('R',1)]:
        selected=set(by_group['12' if s=='L' else '13']+[rig['Wrapped bracer '+s]])
        if s=='R':selected.update(by_group['14'])
        isolate(selected)
        hand=rig['Anatomical hand '+s];bb=bounds([hand]);at=(Vector(bb[0])+Vector(bb[1]))*.5
        frame=rig['Wrist'+s].matrix_world.to_quaternion()
        for label,local in [('out',(sign,.42,.10)),('in',(-sign,.30,-.05))]:
            ray=frame@Vector(local);detail.location=at+ray.normalized()*5
            detail.rotation_euler=(-ray).to_track_quat('-Z','Y').to_euler();detail.data.ortho_scale=.285
            shoot(detail,s+label,550,600)
    for code,obs in by_group.items():
        visible=[o for o in obs if o in meshes];isolate(set(visible))
        bb=bounds(visible);at=(Vector(bb[0])+Vector(bb[1]))*.5
        ray=Vector((.55,1,.26));detail.location=at+ray.normalized()*5;detail.rotation_euler=(-ray).to_track_quat('-Z','Y').to_euler()
        qb=detail.rotation_euler.to_quaternion().inverted()
        pts=[qb@(x-at) for x in surface_points(visible)]
        w=max(p.x for p in pts)-min(p.x for p in pts);h=max(p.y for p in pts)-min(p.y for p in pts)
        detail.data.ortho_scale=max(w,h)*1.20
        shoot(detail,'part'+code,350,350)
    print('ASSEMBLY_READY',title,cache)
