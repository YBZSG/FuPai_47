"""Fit the night swordsman and fan master against the turnaround sheets."""
import bpy
import json
import math
import sys
from pathlib import Path
from mathutils import Vector, Matrix

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from figure_plates import assemble
from tailored_seams import night_hair, smooth, taper_waist
WORLD=HERE.parents[2]/'assets/world'
DST=WORLD/'campaign'

def import_file(path):
    bpy.ops.import_scene.gltf(filepath=str(path),merge_vertices=True)
    return list(bpy.context.selected_objects)

def tint(o,rgb):
    colors=o.data.color_attributes.active_color
    for c in colors.data:
        base=sum(c.color_srgb[:3])/3
        value=.86+.27*base
        c.color_srgb=(*[min(1,v*value) for v in rgb],1)

def export(name,root):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for o in [root]+list(root.children_recursive):o.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(DST/(name+'.glb')),use_selection=True,export_animations=False,
            export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True)

def night():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_file(DST/'road_traveler.glb')
    D=bpy.data.objects;root=D['Traveler'];root.name='NightSwordsman'
    for ob in list(root.children_recursive):
        if ob.type=='MESH' and ob.name.startswith(('Woven','Bound straw','Hat cord','Scarf','Worn bronze','Sword belt','Cinnabar','Braided girdle','Folded silk')):
            bpy.data.objects.remove(ob,do_unlink=True)
    mount=D['ScabbardMount']
    for child in list(mount.children_recursive):bpy.data.objects.remove(child,do_unlink=True)
    bpy.data.objects.remove(mount,do_unlink=True)
    night_hair(D)
    # A night patrol coat stops above the knee, with a narrow closed shoulder and free side vents.
    def cut(p,name):
        x,y,z=p
        if name.startswith(('Front','Back')):
            hem=min(1.,max(0.,-z/.52))
            z*=.64 if name.startswith('Back') else .69
            x*=1.-.13*hem;y*=1.-.13*hem
        elif name.startswith('Sleeve'):
            x*=.90;y*=.91
        return Vector((x,y,z))
    doc=json.loads((DST/'road_cloth.json').read_text(encoding='utf8'))
    doc['patches']=[p for p in doc['patches'] if not p['name'].startswith('Scarf')]
    for p in doc['patches']:
        for n in p['parts']:
            ob=D[n]
            for v in ob.data.vertices:v.co=cut(v.co,p['name'])
            tint(ob,(.28,.34,.36))
        for k,(x,y,z) in enumerate(p['points']):
            v=cut((x,-z,y),p['name']);p['points'][k]=[round(v.x,6),round(v.z,6),round(-v.y,6)]
    for n in ('Bias-cut bodice','Inner cloth at neckline','Gathered upper sleeve L','Gathered upper sleeve R'):tint(D[n],(.31,.33,.37))
    for side,sign in [('L',-1),('R',1)]:
        for v in D['Gathered upper sleeve '+side].data.vertices:
            t=smooth(.17,.30,1.387-v.co.z)*smooth(1.028,1.075,v.co.z)
            v.co.x+=(v.co.x-sign*.215)*.18*t
            v.co.y+=(v.co.y-.005)*.15*t
        for v in D['Wrapped bracer '+side].data.vertices:
            taper=1.-.08*(1.-smooth(.069,.145,-v.co.z))
            v.co.x*=taper;v.co.y*=taper
        tint(D['Anatomical hand '+side],(.20,.18,.169))
    for n in ('Folded lapel -1','Folded lapel 1'):tint(D[n],(.59,.58,.50))
    tint(D['Deep wrapped sash'],(.17,.19,.20))
    for s in 'LR':tint(D['Wrapped bracer '+s],(.21,.23,.23))
    # Keep the tang & guard together; shorten only the visible blade after the ricasso.
    for v in D['Dao'].data.vertices:
        v.co.y=.10+(v.co.y-.10)*(.54/.846);v.co.z*=.65
    (DST/'night_cloth.json').write_text(json.dumps(doc,separators=(',',':')),encoding='utf8')
    export('night_swordsman',root);assemble(root,'夜城短刀客',HERE)

def painted_fan(fan):
    # One continuous folded leaf. Pigment follows the vertex as it closes.
    pts=[];closed=[];faces=[];dyes=[]
    def point(r,a,x,c):
        pts.append((x,r*math.cos(a),r*math.sin(a)))
        closed.append((x*.39,r*math.cos(.065*a),r*math.sin(.065*a)))
        dyes.append(c)
    def line(u,v,a,b):
        x,y=a;dx=b[0]-x;dy=b[1]-y
        t=max(0,min(1,((u-x)*dx+(v-y)*dy)/(dx*dx+dy*dy)))
        return math.hypot(u-x-t*dx,v-y-t*dy)
    stems=[((.15,.02),(.37,.43)),((.37,.43),(.63,.83)),((.37,.43),(.25,.64)),
           ((.47,.59),(.69,.55)),((.29,.27),(.15,.36)),((.57,.74),(.75,.83))]
    leaves=[(.25,.62,-.10,.19),(.26,.59,.025,.18),(.29,.54,-.13,.07),
            (.43,.52,-.035,.21),(.50,.62,.01,.20),(.56,.72,-.02,.16),(.62,.81,.11,.13),
            (.66,.55,.11,-.12),(.59,.57,.10,.06),(.72,.82,.09,-.055),(.18,.34,-.085,.08)]
    def ink_mark(u,v):
        dark=max(0,1-min(line(u,v,a,b) for a,b in stems)/.009)
        for x,y,dx,dy in leaves:
            t=((u-x)*dx+(v-y)*dy)/(dx*dx+dy*dy)
            if 0<t<1:
                width=.021*math.sin(t*math.pi)**.80
                distance=abs((u-x)*dy-(v-y)*dx)/math.hypot(dx,dy)
                dark=max(dark,max(0,min(1,(width-distance)/.006)))
        return dark
    rows,cols=35,128
    for j in range(rows+1):
        v=j/rows
        for i in range(cols+1):
            u=i/cols;a=(2*u-1)*1.04;fold=abs((i%8)-4)/4
            tone=(.94+.06*fold)*(.84 if j in (0,rows) else 1)
            d=ink_mark(u,v)*.82
            point(.105+.214*v,a,(.002+.004*v)*(2*fold-1),
                  tuple((paper*(1-d)+pig*d)*tone for paper,pig in zip((.90,.84,.71),(.24,.265,.22))))
            if i and j:
                k=len(pts)-1;faces.append((k-cols-2,k-cols-1,k,k-1))
    for i in range(17):
        a=(i/8-1)*1.04;start=len(pts)
        for r in (.004,.041,.108,.319 if i in (0,16) else .111):
            width=.0028 if i in (0,16) else .0018
            for side in (-1,1):point(r,a+side*width/max(r,.017),.006,(.42,.335,.22))
        for k in range(start,start+6,2):faces.append((k,k+1,k+3,k+2))
    old=fan.data;mesh=bpy.data.meshes.new('竹骨折扇 · 设色扇面')
    mesh.from_pydata(pts,[],faces);mesh.update();fan.data=mesh
    bpy.data.meshes.remove(old)
    fan.shape_key_add(name='Basis');key=fan.shape_key_add(name='Closed')
    for v,p in zip(key.data,closed):v.co=p
    color=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT')
    for v,c in zip(color.data,dyes):v.color_srgb=(*c,1)
    mesh.color_attributes.active_color=color

def scholar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_file(WORLD/'creek_fan_master_astra.glb')
    D=bpy.data.objects;root=D['FanMaster']
    pattern=json.loads((WORLD/'creek_cloth/fan_master.json').read_text(encoding='utf8'))
    # The source bust includes clavicles below the neckline. Taper the concealed
    # neck into the cross collar so bare skin never widens across the upper back.
    for v in D['Carved face and jaw'].data.vertices:
        t=max(0.,min(1.,(.060-v.co.z)/.090));t=t*t*(3.-2.*t)
        v.co.x*=1.-.54*t
        v.co.y*=1.-.38*t
    for ob in list(root.children_recursive):
        if ob.name.startswith(('Digit ','Palm ','Opposing thumb ')):bpy.data.objects.remove(ob,do_unlink=True)
    # Reuse native right and left anatomical surfaces with a smaller pinch at the fan pivot.
    before=set(D);import_file(DST/'road_traveler.glb')
    imported=set(D)-before
    for side in 'LR':
        hand=next(o for o in imported if o.name.startswith('Anatomical hand '+side))
        hand.parent=D['Wrist'+side];imported.remove(hand)
        for v in hand.data.vertices:
            if side=='R':
                w=max(0,min(1,(-v.co.z-.04)/.055));v.co.x+=w*(-.019-v.co.x)*.46
            v.co*=.94
        tint(hand,(.50,.405,.335))
    for ob in imported:bpy.data.objects.remove(ob,do_unlink=True)
    fan=D['PaperFan'];painted_fan(fan);fan.parent=D['WristR']
    fan.location=Matrix.Rotation(-.54,3,'X')@Vector((-.019,-.017,-.086))
    # Fan plane stays local YZ, centered on the pincer web, hinge under the thumb.
    fan.rotation_mode='XYZ';fan.rotation_euler=(-.54,0,0)
    for n in ('Bias-cut bodice','Hanging rectangular sleeve L','Hanging rectangular sleeve R','Back riding gore L','Back riding gore R'):
        tint(D[n],(.482,.489,.417))
    for n in ('Open robe facing L','Open robe facing R','Folded lapel -1','Folded lapel 1'):
        tint(D[n],(.76,.717,.615))
    for n in ('Front riding gore L','Front riding gore R'):tint(D[n],(.555,.548,.465))
    tint(D['Low crossed neckband'],(.65,.62,.54));tint(D['Deep wrapped sash'],(.26,.25,.22))
    taper_waist(D,pattern,scholar=True)
    for side in 'LR':
        sleeve=D['Hanging rectangular sleeve '+side]
        dye=sleeve.data.color_attributes.active_color
        grid=next(p for p in pattern['patches'] if p['name']=='Sleeve'+side)
        def ease_sleeve(p,drop,t):
            w=smooth(0.,.18,t)*(1.-.87*smooth(.48,1.,t))*(.12+.88*smooth(0.,.32,drop))
            return Vector((p.x*(1.-.23*w),p.y*(1.-.19*w),p.z))
        coords=sleeve.data.uv_layers[1].data
        pattern_uv={l.vertex_index:coords[l.index].uv.copy() for l in sleeve.data.loops}
        for v in sleeve.data.vertices:
            drop,along=pattern_uv[v.index];v.co=ease_sleeve(v.co,drop,1.-along)
            x,y,z=v.co; a=math.atan2(y,x);t=min(1,max(0,-z/.55))
            radial=Vector((x,y,0)).normalized()
            # Broad diagonal compression at the elbow releases into long hanging folds.
            fold=(.011*math.cos(3*a-3.1*t)+.006*math.cos(5*a+5.3*t))*math.sin(t*math.pi)
            for at,amplitude in [(.18,.012),(.25,-.011),(.32,.008)]:
                fold+=amplitude*math.exp(-((-z-at-.069*math.sin(a-.6))/.023)**2)
            v.co+=radial*fold
        anchor=D[grid['anchor']]
        for i,(x,y,z) in enumerate(grid['points']):
            drop=(i%grid['cols'])/(grid['cols']-1);t=(i//grid['cols'])/(grid['rows']-1)
            old=Vector((x,-z,y));new=ease_sleeve(old,drop,t)
            grid['points'][i]=[round(new.x,6),round(new.z,6),round(-new.y,6)]
            if str(i) in grid['pin_targets']:
                target=grid['pin_targets'][str(i)];joint=D[target['joint']]
                delta=joint.matrix_world.inverted().to_3x3()@anchor.matrix_world.to_3x3()@(new-old)
                p=target['local'];target['local']=[p[0]+delta.x,p[1]+delta.z,p[2]-delta.y]
        for loop in sleeve.data.loops:
            u,v=sleeve.data.uv_layers[0].data[loop.index].uv
            if v>.77:
                c=dye.data[loop.vertex_index if dye.domain=='POINT' else loop.index]
                c.color_srgb=(.69,.65,.55,1)
    # The bun, pin and two ties travel with the skull. Leave a short visible nape.
    for ob in D['Head'].children:
        if ob.name.startswith(('Coiled bun','HighKnot','Hairpin')):ob.location.z+=.013
    (DST/'creek_scholar_cloth.json').write_text(json.dumps(pattern,separators=(',',':')),encoding='utf8')
    export('creek_scholar',root);assemble(root,'溪上隐士',HERE)

for role in sys.argv[sys.argv.index('--')+1:]:
    {'night':night,'scholar':scholar}[role]()
