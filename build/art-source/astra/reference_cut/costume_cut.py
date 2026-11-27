"""Reference-based creek costumes: asymmetrical wrap, gathered trousers, wide scholar sleeve."""
from pathlib import Path
import bpy,bmesh,numpy as np,math,sys
from math import cos,sin,pi,exp
from mathutils import Vector
OUT=Path(__file__).resolve().parent
sys.path.insert(0,str(OUT.parent))
import creek_cast as art
sys.path.insert(0,str(OUT))
import continuous
TAU=2*pi
tones=np.load(OUT/'costume-tones.npz')
def ease(t):
    t=max(0,min(1,t));return t*t*(3-2*t)
def lum(name,u,v):
    a=tones[name]
    return float(a[round(np.clip(v,0,1)*(a.shape[0]-1)),round(np.clip(u,0,1)*(a.shape[1]-1))])
def fold(d,w):
    # Unequal valley and convex plane widths give drawn linen its chisel-like turn.
    return max(0,1-abs(d)/w)**1.35
def hue(h,t):return art.col(h,max(.25,min(1.2,t)))
def change(obj,fn):
    data=obj.data;positions=data.vertices;uv=data.uv_layers.active;coords=[None]*len(positions)
    for p in data.polygons:
        for k in p.loop_indices:
            i=data.loops[k].vertex_index
            if coords[i] is None:coords[i]=tuple(uv.data[k].uv) if uv else (0,0)
    ink=data.color_attributes.active_color
    assert ink.domain=='POINT',obj.name
    for i,p in enumerate(positions):
        u,v=coords[i] or (0,0);point=p.co.copy()
        delta,c=fn(point,u,v);delta=Vector(delta)
        if data.shape_keys:
            for key in data.shape_keys.key_blocks:key.data[i].co+=delta
        else:p.co+=delta
        ink.data[i].color_srgb=c
    data.update()
def cloth(obj,fn):
    change(obj,lambda p,u,v:fn(p,u,np.clip((v-.05)/.90,0,1)))
def shirt(D,master):
    body=D['Bias-cut bodice'];name='scholar_bodice' if master else 'hero_bodice';base='a5a58f' if master else '969185'
    def cut(p,u,v):
        x,y,z=p;side=1 if x>0 else -1;a=TAU*u;front=max(0,sin(a));rear=max(0,-sin(a));ax=abs(x);norm=Vector((cos(a),sin(a),0))
        # Fabric blouses over the girdle. Fold paths bow around the rib cage,
        # starting under the free arm and terminating in the narrow waist.
        blouse=.024*exp(-((z-.165)/.052)**2)*(.7+.3*abs(sin(a)))
        cre=0;ink=0
        for j,(start,slope,width,h) in enumerate(((.112,.32,.031,.018),(.171,.43,.036,.014),(.272,.53,.028,.012))):
            line=start+slope*ax+(.023 if side>0 else -.010)*sin(10*ax)
            dist=z-line
            taper=ease((ax+.014)/.087)*ease((.46-z)/.18)
            if j==2:taper*=ease((ax-.067)/.095)
            crease=fold(dist,width)
            cre+=(.72*fold(dist-width*.59,width*1.62)-crease)*h*taper
            ink+=crease*taper*(.32 if j<2 else .19)
        if rear:cre*=.77;ink*=.75
        local_shadow=1-ink*(.45+.55*abs(sin(a)))
        sample=lum(name, .5+.49*cos(a)*(.91 if front else .76),1-v)
        val=(.76+.26*sample)*local_shadow+.025*cos(a)
        return norm*(blouse+cre)*ease((z-.075)/.055),hue(base,val)
    cloth(body,cut)
    for s in (-1,1):
        lap=D['Folded lapel '+str(s)]
        def lapel(p,u,v):
            # Pale silk edge versus dark inner crossover, visibly wider near clavicle.
            t=ease((p.z-.09)/.16)
            return ((u-.5)*.015*t, .005*t,0),hue(('747b66' if master else 'b5ac92') if s<0 else ('9fa18b' if master else '837d6d'),.86+.15*sin(pi*u)-.16*(u<.08 or u>.94))
        cloth(lap,lapel)
def sleeves(D,master):
    for s,l in ((-1,'L'),(1,'R')):
        upper=D['Gathered upper sleeve '+l];lower=D[('Hanging rectangular sleeve ' if master else 'Rolled sleeve extension ')+l]
        color='a9a995' if master else 'a29c8f';key='scholar_sleeve' if master else 'hero_sleeve'
        def upper_cut(p,u,v):
            a=TAU*u;rad=Vector((cos(a),sin(a),0));under=1-v
            # Creases radiate from the medial elbow; the upper third stays free
            # of encircling bands and follows the dropped shoulder line.
            comp=0;pool=0
            for j,(t,tilt,w,h) in enumerate(((.10,.15,.065,.020),(.30,-.17,.074,.019),(.52,.14,.061,.014))):
                line=t+tilt*cos(a+.39*s+j*.6)+.035*sin(2*a+j)
                taper=.50+.50*max(0,cos(a+.8*j))
                k=fold(v-line,w)
                comp+=h*(.66*fold(v-line-.055,w*1.4)-k)*taper
                pool+=k*taper*(.31 if j<2 else .21)
            large=fold(a%(TAU)-(.72+.82*under),.21)*v*(1-v)*3
            volume=comp+.014*sin(pi*under)**1.4*(1 if not master else .6)-.008*large
            sample=lum(key,.5+.47*cos(a+.24*s),under)
            tone=(.66+.39*sample)*(1-pool-.15*large)
            # End the upper piece on a sloping loose fold; it overlaps the forearm
            # extension so an elbow bend doesn't expose a circular cuff seam.
            dz=-.040*under**3*(.35+.65*max(0,-sin(a)))
            return rad*volume+Vector((0,0,dz)),hue(color,tone)
        cloth(upper,upper_cut)
        def lower_move(p,a,v,cap=False):
            ca,sa=cos(a),sin(a);free=(1-sa)*.5;t=ease((v-.045)/.87)
            if master:
                f=free**1.35*t
                # Scholar's long sleeve is caught at the hand. Its loose bag falls
                # toward the calf when the fan comes up, outside of the torso.
                dx=s*.096*f+ca*.018*f;dy=-.102*f;dz=-.205*f
                cr=fold(a-(4.05+.31*v),.23)*sin(pi*v)
                dx+=ca*.011*cr;dy+=sa*.013*cr
                k=lum('scholar_lower',.5+.49*cos(a-.3),v)
                tone=(.63+.41*k)*(1-.19*cr)
                if v>.949 and not cap:tone*=.65 if v>.985 else .91
            else:
                f=sin(pi*v);line=.44+.21*cos(a-.47*s)
                k=fold(v-line,.115);e=fold(v-line-.14,.175)
                disp=.014*f+.010*e-.015*k
                dx=ca*disp;dy=sa*disp;dz=-.035*t+.014*t*cos(a+.25*s)
                tone=(.62+.42*lum('hero_lower',.5+.48*cos(a),v))*(1-.30*k+.10*e)
                if v>.93:tone*=.71
            return (dx,dy,dz),hue(color,tone)
        cloth(lower,lambda p,u,v:lower_move(p,TAU*u,v))
        if master:
            cap=D['Sewn lower sleeve end '+l]
            cloth(cap,lambda p,u,v:lower_move(p,-.13-(pi-.26)*u,1,True))
def robe(D,master):
    for s,l in ((-1,'L'),(1,'R')):
        for back in (False,True):
            obj=D[('Back' if back else 'Front')+' riding gore '+l]
            def recut(p,u,v):
                if back:a=.08-(pi*.51+.012)*u
                else:a=pi*.5+.12-(pi*.5+.13)*u
                ca,sa=cos(a),sin(a);f=ease((v-.10)/.8)
                # One dominant front lap crosses diagonally, the reverse side
                # cuts away; rear corners are narrower and longer. Preserve the
                # fitted, physically tested upper waistband and pin row.
                ax=(.062 if back else (.048 if s>0 else .024))*v**1.35
                trail=(.077 if master else .115)*v**1.7 if back else 0
                if master:
                    dz=-v*(.12 if not back else .065)*(.62+.38*sin(pi*u))+.041*v*v*sin(2.8*u+s*.35)
                    if not back:dz-=v*(.095 if s<0 else .045)
                    body='b8b59d' if not back else 'a8a891'
                    key='scholar_back' if back else 'scholar_gore'
                else:
                    dz=-(.15+.09*u)*v if back else (-(.125+.115*u)*v if s>0 else (.025-.090*u)*v)
                    dz+=.070*(v**2)*sin(3.8*u+s*.67)
                    if back and s>0:dz+=.115*v*u
                    body=('aba291' if s>0 else '958d7e') if not back else '908a7d'
                    key='hero_back' if back else 'hero_gore'
                # Darts fan from the waist. A narrow ink valley lies beside a
                # much broader convex plane, like the long brushed marks in the reference.
                dep=0;shadow=0
                for j,(c,sl,w,h) in enumerate(((.18,.16,.064,.021),(.52,-.14,.075,.028),(.79,.08,.054,.018))):
                    d=u-c-sl*(v-.22)
                    k=fold(d,w);k2=fold(d-w*.90,w*1.9)
                    amp=(.18+.82*ease(v/.46))*(.7+.3*sin(pi*v))
                    dep+=h*(-k+.65*k2)*amp;shadow+=k*amp*(.27 if j==1 else .18)
                sample=lum(key,u if s>0 else 1-u,v)
                hem=1 if v<.989 else .77
                tone=(.71+.32*sample)*(1-shadow)*hem
                dx=s*(ca*(ax+dep)+(.055 if not back and s>0 else .015)*sin(pi*u)*f)
                dy=sa*dep-trail
                if not back:
                    dx+=-s*(.104 if s>0 else .006)*(1-u)**1.7*f
                    dy+=(.039 if s>0 else .009)*max(0,sa)*f
                return (dx,dy,dz*ease((v-.07)/.21)),hue(body,tone)
            cloth(obj,recut)
def pants(D,master):
    for s,l in ((-1,'L'),(1,'R')):
        ob=D['Gathered breeches '+l]
        def trouser(p,u,v):
            a=TAU*u;z=p.z
            t=ease((-z-.10)/.18)
            # Broad seat and gathered knee, fading back under the bound gaiter.
            swell=(.018 if master else .033)*sin(pi*max(0,min(1,(-z-.07)/.46)))**1.25
            shift=0;pool=0
            for c,tilt,w in ((-.31,.034,.035),(-.398,-.030,.024),(-.449,.021,.018)):
                d=z-c-tilt*cos(a+.3*s);k=fold(d,w)
                shift+=.010*(.7*fold(d-w*.8,w*1.8)-k)*t;pool+=.22*k*t
            return (cos(a)*(swell+shift),sin(a)*(swell+shift),0),hue('4d4a43' if not master else '53594d',(.77+.28*lum('hero_leg',.5+.49*cos(a),1-v))*(1-pool))
        cloth(ob,trouser)
def waist(D,master):
    def sash(p,u,v):
        a=TAU*u;z=p.z;d=0;pool=0
        for c,q in ((.01,.022),(.060,-.016)):
            turn=z-c-q*cos(a-.4)
            k=fold(turn,.013);d+=.006*(.65*fold(turn-.012,.019)-k);pool+=.16*k
        return (d*cos(a),d*sin(a),0),hue('575349' if master else '4c463e',(.70+.32*lum('hero_obi',.5+.45*cos(a),1-max(0,min(1,(z+.04)/.155))))*(1-pool))
    change(D['Deep wrapped sash'],sash)
    for j in (0,1):
        ob=D['Overlaid sash winding '+str(j)]
        change(ob,lambda p,u,v:((0,0,.006*sin(TAU*u+1.8*j)),hue('585443' if master else '51483c',.85+.13*cos(TAU*u))))
    if master:return
    parent=D['Pelvis']
    # A diagonal braided weapon belt carries the scabbard and meets the girdle at
    # an offset knot. Its continuous course and the hanging tassel replace small noise.
    def spine(t):
        a=.26+t*2.91
        return Vector((.182*cos(a),.134*sin(a),.121-.140*(t**.84)))
    for j in range(2):
        path=[]
        for k in range(65):
            t=k/64;p=spine(t);a=t*TAU*9+pi*j
            p.y+=.0044*cos(a);p.z+=.0044*sin(a);path.append((*p,.0068))
        art.tube('Sword belt braid '+str(j),parent,path,('746752','615743')[j],7)
    p=spine(.26);ring_center=p+Vector((0,.015,-.111))
    for j in range(2):
        off=.014*j
        art.tube('Cinnabar knot cord '+str(j),parent,[(*p,.006),(p.x+.009+off,p.y+.025,p.z-.033,.005),(p.x+.012+off,p.y+.027,p.z-.081,.004),(p.x+.006+off,p.y+.029,p.z-.123+.020*j,.003)],'864936',7)
    art.tube('Worn bronze belt ring',parent,[(ring_center.x+.020*cos(TAU*i/23),ring_center.y+.023,ring_center.z+.023*sin(TAU*i/23),.004) for i in range(24)],'ae9467',8)
    for j in range(7):
        x=ring_center.x+.038+.0025*(j-3)
        art.tube('Sword belt tassel '+str(j),parent,[(x,ring_center.y+.021,ring_center.z+.012,.0038),(x+.007,ring_center.y+.030,ring_center.z-.032,.0035),(x+.019+.002*(j-3),ring_center.y+.034,ring_center.z-.105+.008*cos(j),.0014)],'8b533e' if j%2 else '77503d',6)
def hat(D,master):
    if master:return
    for n in list(D.keys()):
        if n!='Woven rain hat' and not n.startswith('Woven hat binding'):continue
        ob=D[n]
        # The reference brim dips over one temple, exposing an ellipse on the other.
        for vert in ob.data.vertices:
            p=vert.co;r=(p.x*p.x+p.y*p.y)**.5
            p.z+=.115*p.x-.032*p.y+.004*cos(math.atan2(p.y,p.x)*3)*ease((r-.20)/.14)
        color=ob.data.color_attributes.active_color
        for item in color.data:
            r,g,b,_=item.color_srgb;item.color_srgb=(min(1,r*1.18),min(1,g*1.13),min(1,b*1.04),1)
def build(master):
    tag='fan_master' if master else 'traveler'
    bpy.ops.wm.open_mainfile(filepath=str(OUT.parent/'tailored/clean'/(tag+'.blend')))
    D=bpy.data.objects;art.scene=bpy.context.scene;art.mat=D['Carved face and jaw'].data.materials[0];art.is_master=master
    shirt(D,master);sleeves(D,master);robe(D,master);pants(D,master);waist(D,master);hat(D,master)
    continuous.fit_lapels(D);continuous.scarf(D,master)
    if master:
        for s,l in ((-1,'L'),(1,'R')):continuous.replace_scholar_sleeve(D,s,l,lum)
    else:continuous.hat(D)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/('creek_'+tag+'_study.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
for master in (False,True):build(master)
