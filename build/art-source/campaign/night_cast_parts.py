"""Wardrobe fittings for the same head, hands, boots and sewn clothes used in night combat."""
from mathutils import Matrix, Vector
import bpy


def dress_from_night(root, rig, arm, form, palette, master):
    main, trim, trousers, band = palette
    material = rig['BlackFace'].data.materials[0]
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(master), merge_vertices=True)
    imported = set(bpy.context.scene.objects) - before
    pattern = {ob.name: ob for ob in imported}
    for key in ('BlackFace', 'HairBun', 'HeadBand', 'ShoeL', 'ShoeR', 'HandL', 'HandR'):
        old = bpy.data.objects.get(form+'__'+key)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)

    def fit(source, label, parent, transform, color=None, fraction=.64, skinned=False):
        original = pattern[source]
        ob = original.copy()
        ob.data = original.data.copy()
        ob.name = form + '__' + label
        bpy.context.collection.objects.link(ob)
        ob.modifiers.clear()
        ob.parent = parent
        ob.matrix_parent_inverse = Matrix.Identity(4)
        ob.matrix_basis = Matrix.Identity(4)
        ob.data.transform(transform)
        if transform.to_3x3().determinant() < 0:
            ob.data.flip_normals()
        ob.data.materials.clear()
        ob.data.materials.append(material)
        ob.data.color_attributes.active_color.name='Ink'
        if ob.data.uv_layers.active:
            ob.data.uv_layers.active.name='BrushDirection'
        if color:
            rgb = tuple(int(color[i:i+2], 16)/255 for i in (0, 2, 4))
            ink = ob.data.color_attributes.active_color
            values = [sum(point.color_srgb[:3])/3 for point in ink.data]
            average = sum(values)/len(values)
            for point, value in zip(ink.data, values):
                point.color_srgb = (*[min(1., c*(.56+.44*value/max(.001,average))) for c in rgb], 1.)
        bpy.context.view_layer.objects.active = ob
        if fraction < 1.:
            decimate = ob.modifiers.new('Preserve the painted silhouette', 'DECIMATE')
            decimate.ratio = fraction
            bpy.ops.object.modifier_apply(modifier=decimate.name)
        if skinned:
            for group in ob.vertex_groups:
                if group.name.startswith(('Thigh','Shin')):
                    group.name = 'Cloth' + group.name
            ob.modifiers.new('Costume joints','ARMATURE').object = arm
        return ob

    def join(parts):
        bpy.ops.object.select_all(action='DESELECT')
        for ob in parts: ob.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        bpy.ops.object.join()

    mounted = form == 'general'
    head = (Matrix.Translation((0.,.055,.014)) @ Matrix.Diagonal((1.24,1.20,1.03,1.))
            if mounted else Matrix.Translation((0., .037, .039)))
    face = fit('Carved face and jaw','BlackFace',rig['Head'],head, fraction=.36)
    eyes = [fit('helper-'+s+'-eye','Eye'+s,rig['Head'],head, fraction=.45) for s in ('l','r')]
    if mounted:
        # Tuck the donor bust into the collar. Keep the sculpted brow, nose
        # and jaw on separate ink values so they survive a 20-pixel portrait.
        for v in face.data.vertices:
            tuck=max(0.,min(1.,(.035-v.co.z)/.069))
            v.co.x*=1.-.52*tuck
            v.co.y=.010+(v.co.y-.010)*(1.-.43*tuck)
        ink=face.data.color_attributes.active_color
        for loop in face.data.loops:
            x,y,z=face.data.vertices[loop.vertex_index].co
            front=max(0.,min(1.,(y-.037)/.105))
            cheek=max(0.,1.-abs(z-.093)/.044)*min(1.,abs(x)/.041)
            brow=max(0.,1.-abs(z-(.146+.10*abs(x)))/.009)*max(0.,1.-abs(abs(x)-.043)/.034)
            beard=max(0.,min(1.,(.061-z)/.022))
            value=.108+.052*front+.028*front*cheek-.045*brow-.020*beard
            ink.data[loop.index].color_srgb=(value*.93,value,value*.97,1.)
        for eye in eyes:
            mid=sum((v.co for v in eye.data.vertices),Vector())/len(eye.data.vertices)
            pigment=eye.data.color_attributes.active_color
            for loop in eye.data.loops:
                x,y,z=eye.data.vertices[loop.vertex_index].co-mid
                pupil=(x/.007)**2+(z/.010)**2 < 1. and y>0.
                pigment.data[loop.index].color_srgb=(.065,.071,.070,1.) if pupil else (.275,.294,.279,1.)
    join([face]+eyes)
    hair = [fit('Combed scalp hair','Headcloth',rig['Head'],head, fraction=.39)]
    if form != 'general':
        hair.append(fit('HairBun','HairBun',rig['Head'],head, fraction=.70))
        for i in (1,2):
            tie = Matrix.Translation((0.,.037,.039)) @ Matrix.Diagonal((.54,.64,1.,1.))
            hair.append(fit('HeadBand tie '+str(i),'Tie'+str(i),rig['Head'],tie))
    join(hair)

    # Transform in the master mesh's bind space. The open hand is mirrored for the
    # off-hand. Closed hands retain the same grip axis relative to the knuckles.
    grip = pattern['SwordGrip'].matrix_basis
    centre = grip @ Vector((0.,.030,0.))
    fitted_grip = Matrix.Translation((0,.017,-.098)) @ grip.to_3x3().inverted().to_4x4() @ Matrix.Translation(-centre)
    sleeve_width = abs(rig['ShoulderL'].location.x)/.204
    jacket = Matrix.Translation((0,.006,.031)) @ Matrix.Diagonal((sleeve_width,1.02,.855,1.))
    pants = Matrix.Translation((0.,0.,.011)) @ Matrix.Diagonal((1.04,1.03,.879,1.))
    grown = form != 'child'
    cloth = []
    if grown and form != 'general':
        cloth.append(fit('Bias-cut bodice','TailoredCoat',arm,jacket,main,.74,True))
    for s in 'LR':
        mirror = Matrix.Diagonal((-1.,1.,1.,1.))
        closed = form=='pole' or (s=='R' and form in ('captain','general')) or (s=='L' and form in ('porter','general'))
        if closed:
            fit('Anatomical hand R','Hand'+s,rig['Wrist'+s],fitted_grip if s=='R' else mirror @ fitted_grip, fraction=.48)
        if not closed or (s=='L' and form=='porter'):
            fit('Anatomical hand L','OpenHandL' if closed else 'Hand'+s,rig['Wrist'+s],
                Matrix.Identity(4) if s=='L' else mirror, fraction=.43)
        sole = Matrix.Translation((0.,0.,.013)) @ Matrix.Diagonal((1.,1.,.98,1.))
        fit('Soft boot '+s,'Shoe'+s,rig['Ankle'+s],sole,'59594f' if mounted else '49483e',.59)
        if grown:
            leg=fit('Tailored trouser '+s,'Trouser'+s,arm,pants,trousers,.62,True)
            if mounted:
                # Riding breeches are tucked *inside* the high boot. They
                # broaden over the thigh and gather again below the knee.
                axis=rig['Thigh'+s].location.x
                for v in leg.data.vertices:
                    ease=max(0.,min(1.,(v.co.z-.348)/.080))
                    hip=max(0.,min(1.,(v.co.z-.66)/.14))
                    scale=.57+.60*ease-.20*hip
                    v.co.x=axis+(v.co.x-axis)*scale
                    v.co.y*=scale
            cloth.append(leg)
            cloth.append(fit('Gathered upper sleeve '+s,'Sleeve'+s,arm,jacket,main,.71,True))
    if cloth:
        # One skinned batch for the entire outfit, including the new lapels and hem.
        join([bpy.data.objects[form+'__FittedGarments']]+cloth)
    if form=='general':
        socket=rig['SwordGrip']
        for old in list(socket.children):
            if old.type=='MESH': bpy.data.objects.remove(old,do_unlink=True)
        blade=fit('Dao','Blade',socket,Matrix.Identity(4),fraction=1.)
        length=max(v.co.y for v in blade.data.vertices)
        for v in blade.data.vertices:
            if v.co.y>.09: v.co.y=.09+(v.co.y-.09)*(.92-.09)/(length-.09)
        pieces=[fit(n,n,socket,Matrix.Identity(4),fraction=.65) for n in
                ('Braided sword handle','Dao guard','Dao pommel','Grip lacing')]
        join(pieces)
    for ob in imported:
        bpy.data.objects.remove(ob,do_unlink=True)
