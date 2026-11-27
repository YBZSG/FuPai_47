"""Pattern-cut over-robe, joint-aware sleeves and four-panel cloth drape for the duel."""
import bpy, bmesh, sys, json, math
from math import sin, cos, pi, exp
from pathlib import Path
from mathutils import Vector

OUT=Path(__file__).resolve().parent
sys.path.insert(0,str(OUT.parent))
import creek_cast as art
sys.path.insert(0,str(OUT))
import accessories
TAU=2*pi
REPORT={}
def delete(name):
    obj=bpy.data.objects.get(name)
    if obj:bpy.data.objects.remove(obj,do_unlink=True)
def cub(t):return t*t*(3-2*t)
def color(h,k=1):return art.col(h,k)
def gettone(key,u,v):
    arr=art.PAINT[key]
    return float(arr[round(max(0,min(1,v))*(arr.shape[0]-1)),round(max(0,min(1,u))*(arr.shape[1]-1))])
def clothsurf(n,parent,x,y,fn,rev=False,th=.003):
    return art.surface(n,parent,x,y,fn,True,th,rev)
def weld(ob):
    if ob.data.shape_keys:return
    bm=bmesh.new();bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.00001)
    bmesh.ops.dissolve_degenerate(bm,edges=bm.edges[:],dist=.000003)
    bm.to_mesh(ob.data);bm.free();ob.data.update()
def shirt(master,body):
    # The torso has one complete bodice with armholes sewn beneath the shoulder.
    # Collar edges use this exact cut surface, not a second full overlapping torso.
    rows=[(-.034,.148,.092),(.025,.151,.096),(.115,.164,.113),(.200,.181,.123),(.282,.203,.131),(.351,.220,.132),(.391,.219,.127),(.431,.168,.101),(.463,.082,.073)]
    def loc(a,v):
        z,w,d=art.interp(rows,v)
        ca,sa=cos(a),sin(a)
        # Two bias folds run from the underarm into the tight sash. On the back
        # one shallow valley splits the scapulae and slopes out to the armhole.
        f=0
        for s in (-1,1):
            coords=ca*s
            h=z-.08-.20*coords
            f+=.013*exp(-(h/.027)**2)*max(0,coords)*(.4+.6*abs(sa))
            h=z-.20-.17*coords
            f-=.014*exp(-(h/.033)**2)*max(0,coords)*(.5+.5*abs(sa))
        f-=.008*exp(-((ca-.10*sin(v*3))/.16)**2)*max(0,-sa)*sin(pi*v)
        return Vector(((w+f)*ca,-.003+(d+f)*sa,z+.008*ca*sin(pi*v)))
    h='c2c3ae' if master else '939995'
    key='master_torso' if master else 'hero_torso'
    def base(u,v):
        a=u*TAU;p=loc(a,v)
        mark=gettone(key,.5+.47*cos(a),1-v)
        return p,color(h,.84+.16*mark+.065*cos(3*a+.6*v)*sin(pi*v))
    clothsurf('Bias-cut bodice',body,68,39,base,False,0)
    # Collar consists of narrow cut strips passing behind the neck and wrapping
    # around the front, anchored under the sash. No double layer of coincident fabric.
    for side in (-1,1):
        def collar(u,v):
            z=.021+(.463-.021)*v if side<0 else .264+.196*v
            lo,hi=0,1
            for _ in range(12):
                m=(lo+hi)/2
                if art.interp(rows,m)[0]<z:lo=m
                else:hi=m
            t=(lo+hi)*.5
            a=pi/2+( (.83*v-.49)*(1 if side<0 else -1) if side<0 else (-.62*v+.05))
            a+=(u-.5)*(.34 if side<0 else .25)*(1.20-.30*v)
            p=loc(a,t)
            p+=Vector((cos(a),sin(a),.09))*(.008+.004*sin(pi*u)+(.006 if side<0 else 0))
            hue=('777d6a' if master else 'b1afa1') if .08<u<.91 else ('444f45' if master else '686f69')
            return p,color(hue,.90+.10*gettone(key,u,1-v))
        clothsurf('Folded lapel '+str(side),body,12,37,collar)
    for s,label in ((-1,'L'),(1,'R')):
        def shoulder(u,v):
            # A saddle panel between neckline, acromion, and lower armhole.
            # The panel rotates nowhere at the collar; its outer edge laps the sleeve.
            a=(u-.5)*pi
            paths=[(.070,.060,.445),(.121,.093,.436),(.163,.108,.420),(.203,.112,.397),(.223,.102,.366),(.227,.091,.337)]
            x,w,z=art.interp(paths,v)
            return (s*(x-.031*(1-cos(a))),w*sin(a),z+.019*cos(a)-.033*sin(a)**2),color(h,.92+.075*cos(a)+.085*gettone(key,u,v))
        clothsurf('Dropped shoulder saddle '+label,body,28,22,shoulder,s>0)
def arms(master,upper,elbow,s,l):
    h='bcc0ac' if master else '929891'
    key='master_sleeve' if master else 'hero_sleeve'
    def upper_cut(u,v):
        a=TAU*u
        # Blend a shallow square armhole to the linen folded on the elbow.
        top=cub(min(1,(1-v)*5));ca,sa=cos(a),sin(a)
        w=(.092+.010*sin(pi*v))*(.32+.68*top);d=(.103+.009*(1-v))*(.35+.65*top)
        if master:w*=.87
        else:w*=.91
        fold=.008*sin(3*a+v*3)*sin(pi*v)
        gathers=0
        for pivot,tilt in ((.19,.077),(.40,-.095)):
            distance=v-pivot-tilt*cos(a-.7*s)
            gathers+=.007*exp(-(distance/.054)**2)-.004*exp(-((distance+.055)/.048)**2)
        cr=fold+gathers
        x=s*(.012*(1-v)-.025*v*v)+(w+cr)*math.copysign(abs(ca)**.86,ca)
        y=-.006+(d+cr)*math.copysign(abs(sa)**.86,sa)
        z=.054-.32*(1-v)-(.02 if master else .036)*max(0,-sa)*(1-v)+.016*ca*s*(1-v)
        tone=.68+.32*gettone(key,.5+.49*ca,1-v)+3*cr
        return (x,y,z),color(h if v>.045 else '697465',tone)
    clothsurf('Gathered upper sleeve '+l,upper,52,33,upper_cut,False)
    def forearm(u,v):
        # Pattern is folded along the upper arm and sewn under the arm.
        # Its lower rear corner lies farther from the wrist than its top edge:
        # relaxed it falls behind the hand; raised, it drops under the fan.
        a=u*TAU;ca,sa=cos(a),sin(a);outer=(1-sa)*.5
        wave=.008*cos(3*a+1.3*v)*sin(pi*v)
        if master:
            w=.052+.012*sin(pi*v)+.008*v
            back=.045+.107*sin(pi*v*.84)+.127*v
            front=.067+.014*sin(pi*v)
            y=(front if sa>=0 else back)*math.copysign(abs(sa)**.80,sa)+wave*sa
            z=.025-.262*v-.111*outer*v**.7+.022*sin(a)*v
            underside=outer**2*v
            z-=.050*underside
        else:
            w=.060+.015*sin(pi*v)-.017*v;front=.063+.01*sin(pi*v)-.011*v
            longfold=v-.51-.14*cos(a-.3*s)
            wave+=.009*exp(-(longfold/.10)**2)-.005*exp(-((longfold+.12)/.09)**2)
            y=(front+wave)*sa;z=.037-.154*v-.022*(1-sa)*v
        x=s*.012*(1-v)+(w+wave)*math.copysign(abs(ca)**.87,ca)
        hue=('687562' if master else '515e59') if v>.94 else h
        return (x,y,z),color(hue,.70+.30*gettone(key,.5+.49*cos(a-.18),v)+wave*3)
    clothsurf('Hanging rectangular sleeve '+l if master else 'Rolled sleeve extension '+l,elbow,48,28,forearm,True)
    if master:
        # Sew the lower portion of the outer sleeve end together. The remaining
        # wrist-height slot has the hand's breadth, unlike a flared trumpet mouth.
        def cuff(u,v):
            ang=-.13-(pi-.26)*u
            edge,_=forearm((ang%TAU)/TAU,1)
            x,y,z=edge
            return (x*(1-v),y+.004*sin(pi*v),z+.004*v),color('a5ae9c',.88+.12*v)
        clothsurf('Sewn lower sleeve end '+l,elbow,28,6,cuff,False,.002)

def drape(master,D):
    panels=[]; targets=[]
    for s,l in ((-1,'L'),(1,'R')):
        coat=D['Coat'+l]
        for back in (False,True):
            def panel(u,v):
                # Four independently cut gores share a hip seam. The front lap
                # cuts away diagonally above the knee. Rear gores have excess
                # length on the outer corners and fold toward the sacrum.
                if back:
                    a=.08-(pi*.51+.012)*u
                else:
                    a=pi*.5+.12-(pi*.5+.13)*u
                ca,sa=cos(a),sin(a)
                bend=.5+.5*sin(pi*v-.35)
                pleat=0
                for idx,(axis,depth) in enumerate(((.24,.016),(.51,.012),(.82,.019))):
                    d=u-axis+.06*sin(v*2+.8*idx)*v
                    pleat+=(-exp(-(d/.047)**2)+.55*exp(-((d+.06)/.058)**2))*depth
                extra=(.02 if back else .003)
                r=.163+.082*v**.68+.043*sin(pi*min(1,v*1.38))**.62+extra+pleat*bend
                depth=.115+.080*v+.020*sin(pi*v)+extra+pleat*bend
                if master:length=(.72+.114*u+.033*s) if not back else (.88+.065*cos(3*u)+.034*s)
                else:length=(.27+.18*u+.070*s+.058*sin(4*u)) if not back else (.46+.21*u+.052*s+.045*cos(4*u))
                x=s*r*ca-s*.077+s*(.069 if back else .026)*v**1.65
                y=depth*sa+.005-(.147 if back else .019)*v*v
                z=.019-v*length+.014*sin(4*u)*v*v
                key='master_skirt' if master else 'hero_skirt'
                tone=.76+.24*gettone(key,u, v)+pleat*4+.055*cos(pi*u)
                hue=('bec1ae' if master else ('8f9590' if not back else '778480')) if v<.975 else ('6a7767' if master else '5b6764')
                return (x,y,z),color(hue,tone)
            n=('Back' if back else 'Front')+' riding gore '+l
            p=clothsurf(n,coat,26,29,panel,s<0,0);panels.append(p)
            group=p.vertex_groups.new(name='Pinned waist')
            for vtx in p.data.vertices:
                t=(vtx.index//27)/29
                # Waist and fitted hip stay on the body. Free lower fabric takes
                # its final gravity-set shape from the short cloth relaxation.
                w=max(0,1-(t/.68)**2)
                if w:group.add([vtx.index],w,'REPLACE')
            mod=p.modifiers.new('Pinned cloth relaxation','CLOTH')
            sett=mod.settings;sett.quality=7;sett.mass=.15;sett.tension_stiffness=18;sett.compression_stiffness=18;sett.shear_stiffness=10;sett.bending_stiffness=.65;sett.vertex_group_mass=group.name
            mod.collision_settings.use_self_collision=False;mod.collision_settings.distance_min=.003
            targets.append((p,[v.co.copy() for v in p.data.vertices]))
    for l in ('L','R'):
        ob=D['Gathered breeches '+l]
        ob.modifiers.new('Leg collision','COLLISION');ob.collision.thickness_outer=.003
    scene=bpy.context.scene;scene.render.fps=30
    for n in range(1,12):
        scene.frame_set(n);bpy.context.view_layer.update()
        for p in panels:p.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices[0].co
    measurements={}
    evaluated=[]
    for p,original in targets:
        ev=p.evaluated_get(bpy.context.evaluated_depsgraph_get());v=[i.co.copy() for i in ev.data.vertices]
        evaluated.append((p,original,v))
    for p,original,positions in evaluated:
        p.modifiers.clear()
        # Art-direct the settled silhouette against the moving leg envelope.
        for i,(a,b) in enumerate(zip(original,positions)):
            p.data.vertices[i].co=a.lerp(b,.54)
        d=[(p.data.vertices[i].co-a).length for i,a in enumerate(original)]
        measurements[p.name]={'mean_m':sum(d)/len(d),'max_m':max(d)}
        m=p.modifiers.new('Woven thickness','SOLIDIFY');m.thickness=.004;m.offset=-1
    for l in ('L','R'):D['Gathered breeches '+l].modifiers.remove(D['Gathered breeches '+l].modifiers['Leg collision'])
    scene.frame_set(1)
    return measurements

def make(master):
    tag='fan_master' if master else 'traveler'
    bpy.ops.wm.open_mainfile(filepath=str(OUT.parent/(tag+'.blend')))
    scene=bpy.context.scene;D=bpy.data.objects
    art.scene=scene;art.mat=D['Carved face and jaw'].data.materials[0];art.is_master=master
    for n in list(D.keys()):
        if n.startswith(('Overlapping front','Quilted undercoat','Folded shoulder stole','Bias sleeve','Vented riding coat')):delete(n)
    shirt(master,D['Torso'])
    for s,l in ((-1,'L'),(1,'R')):arms(master,D['Shoulder'+l],D['Elbow'+l],s,l)
    REPORT[tag]=drape(master,D)
    accessories.obi(D,master);accessories.streamers(D,master)
    if master:accessories.fan(D)
    else:accessories.scabbard(D)
    for ob in list(scene.objects):
        if ob.type!='MESH':continue
        weld(ob)
        if ob.name.startswith('Vambrace binding'):
            for v in ob.data.vertices:v.co.x*=1.09;v.co.y*=1.09
        if ob.name.startswith('Cross wrap'):
            for v in ob.data.vertices:v.co.x*=1.055;v.co.y*=1.055
        if ob.name=='Swept hairline':
            for v in ob.data.vertices:v.co.x*=1.026;v.co.y*=1.026
        if ob.name=='Woven rain hat':
            m=ob.modifiers.new('Retain brim and crown silhouette','DECIMATE');m.ratio=.43
        if ob.name.startswith('Woven hat binding'):
            m=ob.modifiers.new('Reed profile reduction','DECIMATE');m.ratio=.19
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/('creek_'+tag+'_tailored.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
for hero in (False,True):make(hero)
(OUT/'cloth-settle.json').write_text(json.dumps(REPORT,indent=2),encoding='utf-8')
