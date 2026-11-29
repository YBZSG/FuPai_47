"""Fit the campaign fighters' clothes to their gameplay joint markers (Blender 5)."""
from math import cos, sin, pi
from pathlib import Path
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from tailor_details import refine
from night_cast_parts import dress_from_night

DEST = HERE.parents[2] / 'assets/world/campaign'
TAU = 2 * pi
COLORS = {
    'thrower': ('76877a', 'bcc3a9', '565f62', 'a69365'),
    'pole': ('97564b', 'd8c8a5', '46474c', 'bc985e'),
    'captain': ('a18a61', 'd5bf93', '3b4044', '735a42'),
    'general': ('4a5b5b', 'ab9675', '788b90', '864b3f'),
    'porter': ('967d5b', 'c8baa0', '515858', '756049'),
    'child': ('ada899', 'c8beab', '424641', '594c40'),
}


def smooth(a, b, v):
    t = max(0., min(1., (v-a)/(b-a)))
    return t*t*(3.-2.*t)


def profile(rows, t):
    for i in range(1, len(rows)):
        if t <= rows[i][0]:
            u = smooth(rows[i-1][0], rows[i][0], t)
            return [a+(b-a)*u for a,b in zip(rows[i-1][1:], rows[i][1:])]
    return rows[-1][1:]


def pair(a, b, t):
    return {a: 1.-t, b: t}


class Garment:
    def __init__(self):
        self.points, self.faces, self.weights, self.colors, self.uv = [], [], [], [], []

    def cloth(self, rows, cols, sample, color, closed=True):
        start = len(self.points)
        width = cols if closed else cols+1
        rgb = tuple(int(color[k:k+2], 16)/255. for k in (0,2,4))
        for j in range(rows+1):
            t = j/rows
            for k in range(width):
                u = k/cols
                point, weights, shade = sample(u, t)
                self.points.append(point)
                self.weights.append(weights)
                self.colors.append(tuple(min(1.,ch*shade) for ch in rgb)+(1.,))
                self.uv.append((u, .02+.96*t))
                if j and (closed or k<cols):
                    a = start+(j-1)*width+k
                    b = start+(j-1)*width+(k+1)%width
                    self.faces.append((a,b,b+width,a+width))

    def finish(self, name, arm, root):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        ob.parent = arm if arm else root
        colors = mesh.color_attributes.new(name='Ink', type='BYTE_COLOR', domain='POINT')
        for value, rgba in zip(colors.data, self.colors):
            value.color_srgb = rgba
        mesh.color_attributes.active_color = colors
        uv = mesh.uv_layers.new(name='BrushDirection')
        for poly in mesh.polygons:
            poly.use_smooth = True
            us = [self.uv[v][0] for v in poly.vertices]
            for li in poly.loop_indices:
                u,t = self.uv[mesh.loops[li].vertex_index]
                uv.data[li].uv = (1. if u==0. and max(us)-min(us)>.8 else u, t)
        if arm:
            groups = {bone.name[5:]: ob.vertex_groups.new(name=bone.name) for bone in arm.data.bones}
            for idx, weights in enumerate(self.weights):
                for key, weight in weights.items():
                    if weight>0.: groups[key].add([idx], weight, 'REPLACE')
            ob.modifiers.new('Follow the gameplay skeleton','ARMATURE').object = arm
        return ob


def fit_costume(root, form):
    rig = {o.name.split('__')[1]:o for o in root.children_recursive}
    obsolete = ['Trouser','Gaiter','AnkleWrap','Forearm','Cuff','Sleeve','CharcoalSleeve']
    if form!='general':
        obsolete += ['SplitHem','WrapSkirt','CrossedTunic','WrapVest','Lapel','Collar','WaistSash','Scarf','HeadBand']
    for key, ob in list(rig.items()):
        if ob.type=='MESH' and key.startswith(tuple(obsolete)):
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.context.view_layer.update()
    names = ['Pelvis','Torso']
    for s in 'LR': names += [key+s for key in ('Thigh','Shin','Shoulder','Elbow','Coat')]
    if form=='child': names += ['RibbonL','RibbonR']
    arm_data = bpy.data.armatures.new('Fitted cloth')
    arm = bpy.data.objects.new(form+'__TrouserRig',arm_data)
    bpy.context.collection.objects.link(arm)
    arm.parent = root
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for key in names:
        bone = arm_data.edit_bones.new('Cloth'+key)
        bone.head = rig[key].matrix_world.translation
        bone.tail = bone.head+Vector((0,0,.12))
        parent = rig[key].parent
        if parent!=root: bone.parent = arm_data.edit_bones['Cloth'+parent.name.split('__')[1]]
    bpy.ops.object.mode_set(mode='OBJECT')
    main, trim, trouser, band = COLORS[form]
    g = Garment()
    broad = 1.06 if form in ('pole','general') else 1.
    body_profile = [(0,.176,.117),(.12,.157,.109),(.49,.202,.134),(.76,.212,.132),(.86,.185,.119),(1.,.078,.077)]

    def bodice(u,t):
        a = TAU*u
        w,d = profile(body_profile,t)
        fold = sin(pi*t)*(.005*cos(3*a-3*t)+.003*cos(5*a+4*t))
        z = .835+.504*t-.018*abs(cos(a))*sin(pi*t)
        return ((w*broad+fold)*cos(a),.008+(d+fold)*sin(a),z),pair('Pelvis','Torso',smooth(.84,1.,z)),1.+fold*4.

    if form!='general':
        if form=='child': g.cloth(23,48,bodice,main)
        for side in (-1,1):
            def lapel(u,t):
                height = .98-t*(.86 if side<0 else .34)
                w,d = profile(body_profile,height)
                x = side*(.074-(.216 if side<0 else .088)*t)+(u-.5)*.041
                y = .013+d*max(.04,1.-(x/(w*broad))**2)**.5+.009*sin(pi*u)
                if side<0: y+=.005*smooth(.12,.32,t)*(1.-smooth(.65,.90,t))
                z = .835+.504*height-.005
                return (x,y,z),pair('Pelvis','Torso',smooth(.84,1.,z)),.71+.25*sin(pi*u)
            g.cloth(22,5,lapel,trim,False)
        for upper,lower,color,edge in [(.927,.844,'373c39',0.),(.874,.855,band,.004)]:
            def belt(u,t):
                a=TAU*u
                return ((.184*broad+edge)*cos(a),.008+(.127+edge)*sin(a),lower+(upper-lower)*t+.010*cos(a-.4)),{'Pelvis':1.},.85+.13*sin(pi*t)
            g.cloth(4,48,belt,color)
    for side,s in [(-1,'L'),(1,'R')]:
        thigh, shin, shoulder, elbow = [k+s for k in ('Thigh','Shin','Shoulder','Elbow')]
        shoulder_x = rig[shoulder].matrix_world.translation.x
        leg_rows=[(0,.043,.047),(.15,.048,.052),(.39,.064,.068),(.48,.074,.079),
                  (.54,.088,.091),(.64,.108,.115),(.85,.117,.123),(1.,.097,.107)]
        if form=='child':
            leg_rows=[(0,.040,.043),(.28,.050,.053),(.35,.048,.053),(.37,.089,.091),
                      (.46,.102,.103),(.67,.110,.111),(.85,.109,.117),(1.,.097,.107)]
        def leg(u,t):
            a=TAU*u; z=.044+.821*t
            w,d=profile(leg_rows,t)
            fold=(.004*cos(5*a+3*t)+.005*sin(3*a-4*t))*sin(pi*t)+.004*cos(2*a+21*t)*sin(pi*t)**3
            weights=pair(shin,thigh,smooth(.338,.489,z)) if z<.74 else pair(thigh,'Pelvis',smooth(.74,.857,z)*.94)
            return (side*(.106+.005*sin(pi*t))+(w+fold)*cos(a),-.012*sin(pi*t)+(d+fold)*sin(a),z),weights,.93+5.*fold
        if form=='child': g.cloth(28,32,leg,trouser)
        for i in range(0 if form in ('child','porter','general') else 5):
            def puttee(u,t):
                a=TAU*u; z=.056+i*.045+.027*t+.012*cos(a+.73*i)
                w,d=profile(leg_rows,(z-.044)/.821)
                return (side*.106+(w+.009)*cos(a),-.007+(d+.009)*sin(a),z),{shin:1.},.91+.09*t
            g.cloth(3,24,puttee,'747b70' if form=='thrower' else '565855')
        if form=='general':
            # A split riding coat opens over the thigh; the back hem drapes
            # over the cantle. Both panels share the belt's bind position.
            def riding_coat(u,t):
                a=-.5*pi+u*pi
                back=(1.-sin(a))*.5
                z=.893-(.094+.135*back+.023*sin(pi*u))*t
                fold=.006*sin(3*a+.8*t)*t
                x=side*(.181+.025*t+fold)*cos(a)
                y=(.144+.034*t+fold)*sin(a)-.042*t*t
                return (x,y,z),pair('Pelvis',thigh,.55*t*t),.91+.06*cos(3*a+t)
            g.cloth(10,22,riding_coat,'4a5959',False)
        arm_rows=[(0,.041,.046),(.13,.044,.048),(.32,.057,.058),(.46,.062,.068),
                  (.56,.073,.079),(.76,.088,.091),(.91,.083,.087),(1.,.025,.034)]
        def sleeve(u,t):
            a=TAU*u; z=.738+.514*t
            w,d=profile(arm_rows,t)
            fold=.0044*(sin(3*a-2.5*t)+.55*sin(5*a+7*t))*sin(pi*t)
            cap=smooth(.77,1.,t)
            x=shoulder_x+side*(.012*(1-t)-.085*cap)
            weights=pair(elbow,shoulder,smooth(.905,1.039,z)) if t<.76 else pair(shoulder,'Torso',.96*cap)
            return (x+(w+fold)*cos(a),(d+fold)*sin(a),z+.021*cap),weights,.94+4.*fold
        if form=='child': g.cloth(26,32,sleeve,main)
        def bracer(u,t):
            a=TAU*u; z=.741+.176*t+.009*t*cos(a)
            w,d=profile(arm_rows,(z-.738)/.514)
            flare=.012+.004*t
            return (shoulder_x+side*.010+(w+flare)*cos(a),(d+flare)*sin(a),z),{elbow:1.},.82+.14*t
        g.cloth(11,28,bracer,trim if form in ('child','porter') else '424e49')
        for i in range(0 if form in ('child','porter') else 3):
            def binding(u,t):
                a=TAU*u; z=.756+.057*i+.012*t+.011*cos(a)
                w,d=profile(arm_rows,(z-.738)/.514)
                rim=.019+.004*(z-.741)/.176
                return (shoulder_x+side*.010+(w+rim)*cos(a),(d+rim)*sin(a),z),{elbow:1.},1.
            g.cloth(2,24,binding,band if form=='pole' else '83867a')
        if form!='general':
            def skirt(u,t):
                # Vents face fore and aft. The lining follows the loaded thigh below the hip.
                a=(u-.5)*pi*.98+(0 if side>0 else pi)
                fold=.012*sin(3*a+1.1*t)*t+.006*cos(7*a-2*t)*t
                depth=(.20 if form=='child' else .27 if form=='porter' else .23 if form=='thrower' else .34 if form=='pole' else .48)
                z=.861-t*(depth+.047*sin(pi*u))+.020*t*cos(3*a)
                pt=(cos(a)*(.178*broad+.072*t+.042*sin(pi*t)+fold),(.131+.069*t+.016*sin(pi*t)+fold)*sin(a)-.042*t*t,z)
                hem = smooth(.04,1.,t)
                return pt,{'Pelvis':1.-hem,'Coat'+s:.42*hem,thigh:.58*hem},.95+4.*fold
            g.cloth(16,26,skirt,main,False)
            def sash_end(u,t):
                x=side*(.145+.087*t+.022*sin(pi*t))+(u-.5)*(.043-.022*t)
                pt=(x,-.082-.087*t+.014*sin(pi*t),.873-.21*t+.022*sin(TAU*t))
                return pt,pair('Pelvis','Coat'+s,t),.85+.13*sin(pi*u)
            g.cloth(10,4,sash_end,band,False)
    if form=='child':
        def neckerchief(u,t):
            a=TAU*u
            return ((.078+.017*t)*cos(a),.017+(.079+.011*t)*sin(a),1.326-.054*t-.039*t*max(0.,sin(a))**3),{'Torso':1.},.95+.05*cos(a)
        g.cloth(6,32,neckerchief,'a14e39')
        for side,s in [(-1,'L'),(1,'R')]:
            def streamer(u,t):
                x=side*(.024+.066*t)+(u-.5)*(.048-.031*t)
                return (x,-.047-t*(.27 if s=='L' else .21),1.307+.026*sin(pi*t)-.075*t*t+.008*sin(pi*u)),pair('Torso','Ribbon'+s,smooth(0.,.8,t)),.92+.08*sin(pi*u)
            g.cloth(12,4,streamer,'ad5540',False)
    g.finish(form+'__FittedGarments',arm,root)
    if form=='porter':
        # A sleeveless indigo working jacket over the same short hemp shirt. The
        # V opening, shoulder cutouts and short hem stay legible at ferry distance.
        vest=Garment()
        def boat_jacket(u,t):
            gap=.16+.55*smooth(.52,1.,t)
            a=pi*.5+gap+(TAU-2*gap)*u
            w,d=profile(body_profile,t)
            drop=.18*abs(cos(a))**5
            h=.64+.67*t-drop*t**4
            flare=.053*(1.-smooth(.0,.42,t))
            w,d=profile(body_profile,max(0.,min(1.,(h-.835)/.504)))
            x=(w+.031+flare)*cos(a)
            y=.008+(d+.029+.020*(1.-t))*sin(a)
            return (x,y,h),pair('Pelvis','Torso',smooth(.84,1.,h)),.89+.09*cos(3*a+2*t)
        vest.cloth(20,38,boat_jacket,'425e67',False)
        for edge in (0.,1.):
            def piping(u,t):
                at=.013*u if edge==0. else 1.-.013+.013*u
                (x,y,z),weights,shade=boat_jacket(at,t)
                return (x*1.015,y*1.025,z),weights,shade
            vest.cloth(20,2,piping,'8ba096',False)
        vest.finish('porter__BoatJacket',arm,root)
    dress_from_night(root,rig,arm,form,COLORS[form],DEST/'night_swordsman.glb')
    # Group hardware carried by a single marker. Keep each gameplay pivot and boot mesh.
    for marker in (rig.get('SwordGrip'),rig.get('Pole')):
        if not marker: continue
        parts=[o for o in marker.children if o.type=='MESH' and o.name.split('__')[1]!='Blade']
        if len(parts)<2: continue
        bpy.ops.object.select_all(action='DESELECT')
        for ob in parts: ob.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        bpy.ops.object.join()
    return len(g.points)


def build(form):
    sources = {'captain':'寨主_衣装与佩刀.blend', 'general':'水门_敌将与战马.blend'}
    bpy.ops.wm.open_mainfile(filepath=str(HERE/sources.get(form,'五关人物.blend')))
    root = bpy.data.objects[form]
    for ob in list(bpy.context.scene.objects):
        if ob != root and ob not in root.children_recursive: bpy.data.objects.remove(ob, do_unlink=True)
    root.location = (0,0,0)
    if form in ('thrower','pole'): refine(root)
    if form=='thrower':
        stone=bpy.data.objects['thrower__StoneHeld']
        from mathutils import Matrix
        stone.data.transform(Matrix.Diagonal((*stone.scale,1.)))
        stone.scale=(1.,1.,1.)
    if form=='pole':
        # Seat the shaft just inside the metal ferrules at both ends.
        shaft=bpy.data.objects['pole__AshShaft']
        length_axis=max(range(3),key=lambda i:max(v.co[i] for v in shaft.data.vertices)-min(v.co[i] for v in shaft.data.vertices))
        middle=sum(v.co[length_axis] for v in shaft.data.vertices)/len(shaft.data.vertices)
        for v in shaft.data.vertices:
            v.co[length_axis]=middle+(v.co[length_axis]-middle)*.993
    # The mounted source already contains the fitted rider beside the horse.
    count = len(bpy.data.objects['general__FittedGarments'].data.vertices) if form=='general' else fit_costume(root,form)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for ob in [root]+list(root.children_recursive): ob.select_set(True)
    bpy.context.view_layer.objects.active=root
    name='harbour_general' if form=='general' else form
    bpy.ops.export_scene.gltf(filepath=str(DEST/(name+'.glb')),use_selection=True,export_animations=False,
                              export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
                              export_all_influences=False,export_apply=True)
    print('FITTED',name,count,'garment vertices',flush=True)


if __name__=='__main__':
    for name in ('thrower','pole','captain','general'):
        build(name)
