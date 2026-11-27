"""Sculpt costume patterns in three dimensions and render untextured turnarounds."""
from pathlib import Path
import bpy,sys,math,numpy as np
from mathutils import Matrix
from math import sin,cos,pi,exp
from mathutils import Vector
SOURCE=Path(__file__).resolve().parent
import os,json
O=Path(os.environ.get('FU_CLOTH_OUTPUT',SOURCE));O.mkdir(exist_ok=True)
sys.path.insert(0,str(SOURCE.parent))
import creek_cast as art
sys.path.insert(0,str(SOURCE));import head as anatomy
tau=2*pi
def sat(x):return max(0,min(1,x))
def gaussian(x,w):return exp(-(x/w)**2)
def ridge(x,w):
    return gaussian(x,w)-.63*gaussian(x-w*.91,w*.57)
def uv_edit(ob,fn):
    m=ob.data;uv=m.uv_layers[0];seen=set()
    for i,loop in enumerate(m.loops):
        k=loop.vertex_index
        if k in seen:continue
        seen.add(k);u,v=uv.data[i].uv;p=m.vertices[k].co.copy()
        d=Vector(fn(p.copy(),u,sat((v-.05)/.90)))-p
        if m.shape_keys:
            for key in m.shape_keys.key_blocks:key.data[k].co+=d
        else:m.vertices[k].co+=d
    m.update()
def robe(D,master):
    for s,l in [(-1,'L'),(1,'R')]:
        for back in (False,True):
            ob=D[('Back' if back else 'Front')+' riding gore '+l];parent=D[('Coat' if back else 'Thigh')+l];orig=parent.matrix_world.translation.copy()
            def cut(p,u,t):
                # An overlapping underlap and biased selvage span the centre line.
                v=t**1.05
                if back:a=.20-(pi*.56+.12)*u
                else:a=pi/2+(.30 if s>0 else .13)-((pi/2)+(.44 if s>0 else .29))*u
                if master:
                    flare=(.115 if not back else .173)*v**1.27+.022*sin(pi*v)+(.102 if s<0 and back else .025)*v**2.4
                    length=1.075+.025*cos(2.8*u+.7*s)+(.053 if back else 0)
                    z=.998-v*length-.020*v**6*cos(2*pi*u+.8*s)
                    trail=((.30 if back else .012)*v**2+(.21 if s<0 and back else .012)*v**3)*((.07+.93*sin(u*pi*.5)) if back else 1)
                    lean=-(.055+(.119*sin(pi*u*.5) if back else 0))*v**1.85
                else:
                    flare=(.144 if back else .106)*v**1.17
                    if back:length=.60+.13*u+.06*s
                    elif s>0:length=.335+.315*u-.110*sin(pi*u)
                    else:length=.270+.246*u+.145*max(0,1-abs(u-.46)/.34)
                    z=1.005-v*length+.041*v*v*sin(5*u+.8*s)
                    trail=(.245 if back else .016)*v**2
                    lean=-.072*v*v
                disp=0
                for k,(mid,w,h,tilt) in enumerate(((.15,.108,.049,.17),(.48,.12,.066,-.13),(.79,.09,.038,.09))):
                    line=mid+tilt*(1-v)+.064*sin(2.9*v+.8*k+s)*v
                    disp+=(1.65 if master else 1.22)*h*ridge(u-line,w)*(.10+.90*v**.69)
                    # Draw the fold back over its valley, so grazing light exposes
                    # a narrow return plane alongside the broad hanging plane.
                    a+=s*.14*gaussian(u-line-w*.50,w*.59)*v**.66
                if master:
                    a+=.16*v**1.5*sin(6.4*pi*u+.85*v+s*.34)
                    draw=u-.21-.46*(1-v)**1.6
                    disp+=.086*ridge(draw,.103)*sin(pi*.86*v)
                    z+=.074*ridge(draw+.028,.13)*v
                    for seam,slant in ((.16,.19),(.37,-.17),(.61,-.23),(.84,.24)):
                        d=u-seam-slant*(1-v)**1.25
                        plane=max(0,1-abs(d)/.135)-.85*max(0,1-abs(d-.070)/.061)
                        disp+=.067*v**.65*plane
                        a+=.088*max(0,1-abs(d-.040)/.072)*v**.8
                    flare+=.037*v**2*(.2+.8*cos(3*pi*u+s*.6)**2)
                shear=.031*sin(2*pi*u+.35)*v+.024*sin(pi*v)*s
                x=s*(.163+flare+disp)*cos(a)+lean
                y=(.130+.65*flare+disp)*sin(a)-trail
                z+=shear
                if master:
                    # Below the supporting ground plane the remaining textile
                    # runs along it as a short asymmetric pooled hem.
                    floor=-.052+.004*(1+cos(4*pi*u+s))+.014*(1-v)
                    if z<floor:
                        excess=floor-z;z=floor+.006*sin(excess*38)**2
                        x+=s*excess*(.50+.24*cos(3*pi*u));y+=excess*(sin(a)*.58-(.9 if back else 0))
                return Vector((x,y,z))-orig
            name=ob.name;bpy.data.objects.remove(ob,do_unlink=True)
            panel=art.surface(name,parent,56,67,lambda u,v:(cut(None,u,v),art.col('ada893' if master else ('a49a87' if not back else '807a70'))),True,.004,((s>0) if back else (s>0)))
            bpy.context.view_layer.objects.active=panel
            for mod in list(panel.modifiers):bpy.ops.object.modifier_apply(modifier=mod.name)
            panel.shape_key_add(name='Basis');panel.shape_key_add(name='HemLag')
            if master and not back:
                # The robe has a separate open outer front. Its free bias edge
                # travels from the waist overlap to the outer ankle, exposing
                # the heavier vertical under-robe rather than a circular bell.
                def chart(u,t):
                    start=(.02 if s<0 else .14)+(.45 if s<0 else .54)*t**.71
                    return start+(1-start)*u
                def outer(u,t):
                    gu=chart(u,t);p=cut(None,gu,t);a=pi/2+.20-(pi/2+.32)*gu
                    lip=(1-u)**1.2*t**.76
                    pick=sin(pi*t)**.8
                    valley=u-.16-.36*(1-t)
                    ridgecut=max(0,1-abs(valley)/.21)-.78*max(0,1-abs(valley-.105)/.073)
                    offset=.013+.020*pick+.039*ridgecut*pick+.027*lip
                    p.x+=s*(cos(a)*offset+(.12 if s<0 else .064)*t*t*(.41+.59*u))
                    p.y+=sin(a)*offset+.021*sin(pi*u)*pick-.066*u*t**2
                    p.z+=.034*lip+.089*t*(1-t)*(u-.2)+(.097 if s<0 else .052)*t**3*u
                    return p,art.col('a6a28b')
                facing=art.surface('Open robe facing '+l,parent,40,52,outer,True,.0035,s>0)
                lay=facing.data.uv_layers.new(name='Physics coordinates');base=facing.data.uv_layers[0]
                for i,loop in enumerate(facing.data.loops):
                    u,v=base.data[i].uv;t=sat((v-.05)/.90);lay.data[i].uv=(chart(u,t),1-t)

def bodice(D):
    body=D['Bias-cut bodice']
    parent=body.parent;name=body.name;bpy.data.objects.remove(body,do_unlink=True)
    def torso(u,v):
        a=tau*u;ca,sa=cos(a),sin(a)
        # Slender rib cage, long descending shoulder seam, slight contrapposto.
        # Sections refer to waist, ribs, axilla, shoulder root and neck.
        rows=[(-.044,.137,.082),(.037,.132,.085),(.111,.142,.100),(.177,.159,.109),(.261,.178,.117),(.337,.198,.119),(.373,.193,.106),(.414,.137,.084),(.468,.078,.064)]
        z,w,h=art.interp(rows,v);x=w*ca-.014*v+.013*v*v
        d=0
        for center,slant,amp,width in ((-.095,.58,.014,.037),(.010,-.69,.018,.039),(.096,.41,.010,.032)):
            delta=x-center-slant*(z-.18)
            d+=1.44*amp*(max(0,1-abs(delta)/width)-.54*max(0,1-abs(delta-.025)/(.73*width)))*sin(pi*v)*abs(sa)
        # Torso fabric carries over the anterior axillary fold into the sleeve.
        join=.018*exp(-((z-.285)/.099)**2)*abs(ca)**3
        blouse=.019*exp(-((z-.147-.12*x)/.036)**2)
        return ((w+d+join+blouse)*ca-.009*v,(h+d+blouse)*sa,z+.013*ca*v),art.col('a39d8b')
    body=art.surface(name,parent,87,61,torso,True,.002)
    bpy.context.view_layer.update()
    for side in [-1,1]:
        ob=D['Folded lapel '+str(side)]
        name=ob.name;parent=ob.parent;bpy.data.objects.remove(ob,do_unlink=True)
        def lap(u,v):
            # The left front crosses under the main collar at the sternum.
            # It terminates there, with no free end protruding below the crossing.
            z=.082+.381*v if side<0 else .306+.157*v
            x=(.115-.197*v if side<0 else -.002+.083*v)+(u-.5)*(.043+.009*v if side<0 else .038)
            hit,q,_,_=body.ray_cast((x,.4,z),(0,-1,0))
            if not hit:
                a=pi*.5+(u-.5)*.22
                at=(.077*cos(a),.064*sin(a),z)
                return at,art.col('a99e89')
            return ((x,q.y+(.0064 if side<0 else .0027)+.0028*sin(pi*u),z),art.col('ab9f8b'))
        art.surface(name,parent,13,66,lap,True,.0028)

def detail(D,master):
    for s,l in [(-1,'L'),(1,'R')]:
        pant=D['Gathered breeches '+l]
        def pantleg(p,u,v):
            a=tau*u;t=1-v
            # The trouser extends over the knee and pools against the uppermost
            # shin binding. Extra cloth at calf height makes the turned cuff.
            z=.042-.725*t
            r=.087+.029*sin(pi*t)**.73+.013*gaussian(t-.59,.16)-.036*gaussian(t-.98,.13)
            d=0
            for j,(level,slant,h) in enumerate(((.39,.13,.018),(.61,-.164,.031),(.77,.162,.028),(.90,-.130,.019))):
                axis=level+slant*cos(a+.65*j)+.026*sin(2*a+j)
                d+=h*ridge(t-axis,.050)*(.42+.58*abs(sin(a+j*.8)))
            r+=d-.013*gaussian(t-.84,.12)
            a+=.12*sin(4*a+11*t)*gaussian(t-.76,.24)
            return Vector((s*.015*sin(pi*t)+r*cos(a),-.012*sin(pi*t)+r*.93*sin(a),z+.020*cos(3*a+.7)*gaussian(t-.83,.13)))
        if not master:
            # Recut the pant with enough vertical courses to resolve the sharp
            # turned knee folds independently of the old ring locations.
            parent=pant.parent;name=pant.name
            bpy.data.objects.remove(pant,do_unlink=True)
            art.surface(name,parent,70,67,lambda u,v:(pantleg(None,u,v),art.col('504c44')),True,.002)
            gaiter=D['Wrapped gaiter '+l]
            parent=gaiter.parent;name=gaiter.name;bpy.data.objects.remove(gaiter,do_unlink=True)
            def spiral(u,v):
                a=tau*u;ca,sa=cos(a),sin(a);z=-.458+.453*v
                r=.040+.015*sin(pi*v)**.96+.006*v
                # A narrow strip is wound under tension: each crossing is
                # oblique around the shin, not a horizontal boot collar.
                phase=(v*6.4-u+.26*cos(a+.33)+.12*sin(2*a+4*v))%1
                d=.0046*ridge(phase-.37,.11)*sin(pi*v)**.67
                return ((r+d)*ca,(r*1.16+d)*sa-.010*sin(pi*v),z),art.col('49453e')
            art.surface(name,parent,48,74,spiral,False,.0017)
        if not master:
            sleeve=D['Gathered upper sleeve '+l]
            def arm(p,u,v):
                a=tau*u;ca,sa=cos(a),sin(a);t=1-v
                # Shoulder seam starts at the neck and follows the clavicle. The
                # biased lower panels have wider dart returns where the elbow bends.
                rows=[(.069,.431,.018,.055),(.117,.414,.029,.072),(.162,.390,.038,.084),(.185,.354,.043,.078),(.194,.309,.044,.072),(.207,.259,.047,.069),(.232,.214,.062,.079),(.231,.164,.073,.082),(.223,.116,.064,.069)]
                x,z,r,h=art.interp(rows,t)
                # Upper inner edge feeds into the blouse, including the armpit.
                inner=(1-s*ca)/2
                x-=.040*inner*sin(pi*t)**.70
                d=0;dz=0
                for j,(angle,mid,tilt,amp,width) in enumerate(((1.24,.56,.25,.021,.135),(1.80,.79,-.27,.033,.105),(4.45,.67,-.27,.022,.132),(2.95,.87,.32,.027,.12),(5.95,.81,-.27,.026,.10))):
                    if s<0:angle=pi-angle
                    da=math.atan2(sin(a-angle),cos(a-angle));cross=t-mid-tilt*da
                    peak=max(0,1-abs(cross)/width);returnplane=max(0,1-abs(cross-.082)/(.64*width))
                    patch=max(0,1-abs(da)/1.07)
                    d+=amp*(peak-.68*returnplane)*patch
                    dz+=amp*.42*peak*patch
                # Longer tension plane running from the seam to the first elbow fold.
                near=math.atan2(sin(a-(1.09+.71*t if s>0 else 2.05-.71*t)),cos(a-(1.09+.71*t if s>0 else 2.05-.71*t)))
                d+=.021*ridge(near,.25)*sin(pi*t)
                # Fold the spare linen back on itself around the elbow. The
                # shoulder remains taut while the turning edges originate at
                # different sides of the gathered lower opening.
                for az,level,slope,amp in ((1.15,.75,.27,.026),(2.86,.85,-.23,.024),(4.71,.69,.35,.020)):
                    if s<0:az=pi-az
                    da=math.atan2(sin(a-az),cos(a-az));dist=t-level-slope*da
                    sector=max(0,1-abs(da)/.92)
                    peak=max(0,1-abs(dist)/.087)*sector
                    d+=amp*peak
                    dz-=.026*peak
                    if dist>0:dz+=.025*max(0,1-abs(dist-.073)/.056)*sector
                return (s*(x-.204)+(r+d)*ca,(h+d)*sa,z-.382+dz+.018*(1-t)*ca*s-.039*t**4*(.38+.62*cos(a+s*.4)))
            name=sleeve.name;parent=sleeve.parent;bpy.data.objects.remove(sleeve,do_unlink=True)
            art.surface(name,parent,68,62,lambda u,v:(arm(None,u,v),art.col('a29b89')),True,.0025)
            ext=D['Rolled sleeve extension '+l];name=ext.name;parent=ext.parent;bpy.data.objects.remove(ext,do_unlink=True)
            def cuff(u,v):
                a=tau*u;ca,sa=cos(a),sin(a)
                # At the wrist the folded mouth sits against the wrap rather than
                # hanging as a stiff, flared tube around the arm.
                z=.033-.137*v+.012*ca*(1-v)-.011*cos(2*a+.72*s)*v
                r=.059+.009*sin(pi*v)-.017*v+.005*cos(3*a-v)*sin(pi*v)
                for angle,mid,tilt in ((1.32,.48,.40),(4.25,.64,-.40)):
                    da=math.atan2(sin(a-angle),cos(a-angle));q=v-mid-tilt*da
                    r+=.019*max(0,1-abs(da)/1.07)*(max(0,1-abs(q)/.19)-.65*max(0,1-abs(q-.14)/.12))
                return (r*ca,r*sa,z),art.col('99907f')
            art.surface(name,parent,63,32,cuff,True,.003)
        else:
            sleeve=D['Hanging rectangular sleeve '+l]
            def broad(p,u,v):
                a=tau*u;ca,sa=cos(a),sin(a);rear=(1-sa)*.5
                # Smooth line out from the clavicle, narrow at the top, then a
                # long hanging rectangle whose folds radiate from the wrist slit.
                shoulder=sat(v/.27);neckpull=(1-shoulder)**1.45
                p.x-=s*.076*neckpull
                p.z+=.044*neckpull
                panel=sin(pi*v)**.82
                d=0
                for axis,slant,depth,width in ((.19,.52,.034,.13),(.59,-.44,.048,.135),(.83,.38,.043,.114)):
                    signed=v-axis-slant*cos(a+.38*s)
                    plane=max(0,1-abs(signed)/width)-.74*max(0,1-abs(signed-.101)/(.55*width))
                    d+=depth*plane*panel*(.18+.82*rear)
                # Stitched return at the hanging bag has broad folded corners.
                d+=.027*sin(3*a+1.15*v)*panel*(.31+.69*rear)
                p.x+=s*.045*rear*v*v+d*ca
                p.y+=.125*rear*v*v+d*sa
                p.z-=(.44+.045*cos(2*a+s*.57))*rear*v**1.55
                p.z+=.042*ridge(v-.66+.38*cos(a+.32),.13)*rear*panel
                return p
            uv_edit(sleeve,broad)
            cap=D['Sewn lower sleeve end '+l]
            def broadcap(p,u,v):
                a=-.14-(pi-.28)*u;rear=(1-sin(a))/2
                return p+Vector((s*.045*rear,.125*rear,-(.44+.045*cos(2*a+s*.57))*rear))
            uv_edit(cap,broadcap)
    for name in ['Deep wrapped sash','Overlaid sash winding 0','Overlaid sash winding 1']:
        bpy.data.objects.remove(D[name],do_unlink=True)
    def sash(u,v):
        a=tau*u;ca,sa=cos(a),sin(a);q=v-.49
        z=-.048+.166*v+.021*ca+.006*cos(2*a-2*v)
        d=.012*(2*q)**2+.003*cos(a-5*v)
        # Alternating oblique tension paths are incised into one wrapped volume.
        for center,tilt in ((.28,.31),(.63,-.22),(.84,.19)):
            gap=v-center-tilt*cos(a+.51)
            d+=.007*ridge(gap,.097)
        return ((.149+d)*ca,(.104+d)*sa,z),art.col('50463c')
    art.surface('Deep wrapped sash',D['Torso'],78,37,sash,False,.003)
    for j,(a0,a1,top,bottom) in enumerate(((-.28,3.33,.105,-.043),(-.36,3.46,-.023,.071),(-.15,2.98,.138,.047))):
        def band(u,v):
            a=a0+(a1-a0)*u;ca,sa=cos(a),sin(a);z=top+(bottom-top)*u+.016*sin(pi*u+.8*j)+(.021+.015*sin(pi*u))*v
            d=.003*j+.003*sin(pi*v)+.003*cos(2*a)
            return ((.158+d)*ca,(.112+d)*sa,z),art.col('53493e' if j!=1 else '483f37')
        art.surface('Crosswise waist cloth '+str(j),D['Torso'],62,10,band,False,.002)
def render(D,tag):
    scene=bpy.context.scene;cam=bpy.data.cameras.new('Clay camera');ob=bpy.data.objects.new('Clay camera',cam);scene.collection.objects.link(ob);scene.camera=ob;cam.type='ORTHO';cam.ortho_scale=2.28
    scene.render.engine='BLENDER_WORKBENCH';sh=scene.display.shading;sh.light='STUDIO';sh.color_type='SINGLE';sh.single_color=(.73,.73,.73);sh.show_shadows=True;sh.show_cavity=False;sh.show_specular_highlight=False;sh.background_type='WORLD';scene.world=bpy.data.worlds.new('Neutral');scene.world.color=(.30,.30,.30);scene.view_settings.view_transform='Standard';scene.render.resolution_x=480;scene.render.resolution_y=580;scene.render.resolution_percentage=100
    D['Pelvis'].location.x+=.021;D['Pelvis'].rotation_euler.y=.022;D['Pelvis'].rotation_euler.z=-.070
    D['Torso'].rotation_euler.y=-.075;D['Torso'].rotation_euler.z=.19
    D['Head'].rotation_euler.z=-.16
    for l,s in [('L',-1),('R',1)]:
        D['Shoulder'+l].rotation_euler.y=-s*.13;D['Elbow'+l].rotation_euler.x=(1.27 if l=='L' else .61) if tag=='fan_master' else (.30 if l=='L' else .47)
        D['Thigh'+l].rotation_euler.y=-s*(.043 if tag=='fan_master' else (.18 if l=='L' else .105))
        if tag=='traveler':D['Thigh'+l].rotation_euler.x=.074 if l=='L' else -.035;D['Shin'+l].rotation_euler.x=.09 if l=='L' else .015
    bpy.context.view_layer.update()
    if tag=='traveler':
        for side in ('L','R'):
            ankle=D['Ankle'+side];mat=ankle.matrix_world.copy()
            # Correct the foot to the support plane after the asymmetric body
            # pose. The knee and the covering trouser retain their bent stance.
            mat.translation.z=.001
            standing=Matrix.Translation(mat.translation) @ Matrix.Rotation(.16 if side=='L' else -.18,4,'Z')
            ankle.matrix_world=standing
    if tag=='fan_master':
        import pose_sleeve
        sleeve_rests={}
        for side,sgn in [('L',-1),('R',1)]:
            shoulder=D['Shoulder'+side];elbow=D['Elbow'+side];wrist=D['Wrist'+side]
            # Articulated left hand supports the fan, opposite hand rests at
            # the small of the back. Targets are expressed relative to Torso.
            torso=D['Torso'];ep=Vector((-.248,.055,.136) if side=='L' else (.227,-.119,.176));wp=Vector((-.030,.173,.151) if side=='L' else (.083,-.157,.105))
            sleeve=D['Hanging rectangular sleeve '+side]
            matrix=torso.matrix_world.copy();matrix.translation=shoulder.matrix_world.translation
            sleeve_rests[side]=np.array([matrix @ v.co for v in sleeve.data.shape_keys.key_blocks[0].data])
            shoulder.rotation_mode='QUATERNION'
            local=torso.matrix_world.inverted() @ shoulder.matrix_world.translation
            shoulder.rotation_quaternion=elbow.location.rotation_difference(ep-local)
            bpy.context.view_layer.update()
            elbow.rotation_mode='QUATERNION';target=shoulder.matrix_world.inverted() @ (torso.matrix_world @ wp)
            elbow.rotation_quaternion=wrist.location.rotation_difference(target-elbow.location)
            bpy.context.view_layer.update()
            # Preview the sleeve's moving wrist seam. Rest shape and runtime pins
            # stay in the saved asset, exclusively the staged portrait is posed.
            wrist_pos=shoulder.matrix_world.inverted() @ wrist.matrix_world.translation
            rest=Vector((sgn*.021,.005,-.519))
            for name in ('Hanging rectangular sleeve '+side,'Sewn lower sleeve end '+side):
                obb=D[name]
                def staged(p,u,v):
                    if name.startswith('Sewn'):
                        a=-.14-(pi-.28)*u;t=1
                    else:a=tau*u;t=v
                    rear=(1-sin(a))/2
                    # A posed seam follows the two arm segments; excess material
                    # hangs in world gravity below that seam instead of pivoting
                    # as a rigid fin behind the shoulders.
                    sh=shoulder.matrix_world.translation;el=elbow.matrix_world.translation;wr=wrist.matrix_world.translation
                    guide=sh.lerp(el,t/.54) if t<.54 else el.lerp(wr,(t-.54)/.46)
                    restc=Vector((sgn*.021*t,.005*t,-.519*t))
                    fabric=p-restc
                    fabric.y*=1-.49*rear*t
                    if side=='R':fabric.x*=1-.68*rear*t;fabric.y*=1-.38*rear*t
                    goal=guide+fabric+Vector((-sgn*(.086 if side=='R' else .050)*rear*t,0,-.145*rear*t))
                    return shoulder.matrix_world.inverted() @ goal
                uv_edit(obb,staged)
        (O/'posed-sleeves.json').write_text(json.dumps(pose_sleeve.solve(D,sleeve_rests),indent=2))
        bpy.context.view_layer.update();fan=D['PaperFan']
        # The open fan has its crease axis along local Y. Lay its face toward the camera.
        fan.data.shape_keys.key_blocks['Closed'].value=0
        hand=D['WristL'];loc=hand.matrix_world.translation.copy()
        basis=D['Torso'].matrix_world.to_3x3() @ Matrix(((0,-.57,.822),(1,0,0),(0,.822,.57)))
        mat=basis.to_4x4();mat.translation=loc;hand.matrix_world=mat
    else:
        torso=D['Torso']
        for side in ('L','R'):
            shoulder=D['Shoulder'+side];el=D['Elbow'+side];wr=D['Wrist'+side]
            origin=torso.matrix_world.inverted() @ shoulder.matrix_world.translation
            end=Vector((-.194,.029,.025)) if side=='L' else origin+Vector((.056,.060,-.511))
            direction=(end-origin).normalized();distance=min((end-origin).length,el.location.length+wr.location.length-.00015)
            pole=Vector((-.273,-.151,.152)) if side=='L' else origin+Vector((.028,.012,-.27))
            cross=pole-origin-direction*direction.dot(pole-origin);cross.normalize()
            length=(el.location.length**2-wr.location.length**2+distance**2)/(2*distance)
            joint=origin+direction*length+cross*(max(0,el.location.length**2-length**2)**.5)
            shoulder.rotation_mode='QUATERNION';shoulder.rotation_quaternion=el.location.rotation_difference(joint-origin)
            bpy.context.view_layer.update()
            finish=shoulder.matrix_world.inverted() @ (torso.matrix_world @ end)
            el.rotation_mode='QUATERNION';el.rotation_quaternion=wr.location.rotation_difference(finish-el.location)
            bpy.context.view_layer.update()
            if side=='R':
                sword=Vector((.56,.15,-.81)).normalized()
                fore=(end-joint).normalized();world_perp=(fore-sword*fore.dot(sword)).normalized()
                local_sword=Matrix.Rotation(-.985,3,'X') @ Vector((0,1,0))
                distal=Vector((0,0,-1));local_perp=(distal-local_sword*distal.dot(local_sword)).normalized()
                wa=Matrix((sword.cross(world_perp),sword,world_perp)).transposed();la=Matrix((local_sword.cross(local_perp),local_sword,local_perp)).transposed()
                basis=wa @ la.transposed()
                # The wrist points along the actual forearm. Orient the sword by
                # forearm roll while retaining a small natural wrist deviation.
                align=(basis @ distal).rotation_difference(fore)
                basis=Matrix.Identity(3).to_quaternion().slerp(align,.94).to_matrix() @ basis
            else:basis=Vector((.19,.036,-.981)).to_track_quat('-Z','Y').to_matrix()
            hand=torso.matrix_world.to_3x3() @ basis;mat=hand.to_4x4();mat.translation=wr.matrix_world.translation;wr.matrix_world=mat
        # Fit the continuous sleeve to both animated joints for the portrait,
        # with the armhole stitched to the torso and cuff on the forearm.
        for side in 'LR':
            sleeve=D['Gathered upper sleeve '+side];sh=D['Shoulder'+side];el=D['Elbow'+side]
            fixed=torso.matrix_world.copy();fixed.translation=sh.matrix_world.translation.copy()
            m=sleeve.data;layer=m.uv_layers[0];visited=set();key=m.shape_keys.key_blocks[0]
            for i,lp in enumerate(m.loops):
                k=lp.vertex_index
                if k in visited:continue
                visited.add(k);t=sat((layer.data[i].uv.y-.05)/.9);p=key.data[k].co.copy()
                pose=(fixed @ p).lerp(sh.matrix_world @ p,sat(t/.32))
                fore=el.matrix_world @ (p-el.location)
                pose=pose.lerp(fore,sat((t-.57)/.43))
                key.data[k].co=sh.matrix_world.inverted() @ pose
            m.update()
        D['SheathedGrip'].hide_render=True
    bpy.context.view_layer.update()
    torso=D['Torso'];C=Matrix(((1,0,0),(0,0,1),(0,-1,0)));pose={}
    for joint in ['ShoulderL','ElbowL','WristL','ShoulderR','ElbowR','WristR']:
        local=torso.matrix_world.inverted() @ D[joint].matrix_world
        basis=C @ local.to_3x3() @ C.transposed()
        pose[joint]={'position':list(C @ local.translation),'basis_columns':[list(basis.col[i]) for i in range(3)]}
    (O/(tag+'-portrait-pose.json')).write_text(json.dumps(pose,indent=2))
    scene.render.engine='CYCLES';scene.cycles.samples=6;scene.cycles.use_denoising=True
    clay=bpy.data.materials.new('Neutral clay');clay.diffuse_color=(.56,.55,.53,1);clay.use_nodes=True
    next(n for n in clay.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Roughness'].default_value=.82
    next(n for n in clay.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Base Color'].default_value=(.36,.36,.36,1)
    scene.view_layers[0].material_override=clay
    scene.world.use_nodes=True;bg=next(n for n in scene.world.node_tree.nodes if n.type=='BACKGROUND');bg.inputs['Color'].default_value=(.32,.32,.32,1);bg.inputs['Strength'].default_value=.31
    for lamp,where,watts,size in [('Key',(-3.4,3.0,4.2),425,2.3),('Fill',(2,2,2.8),78,2.7),('Rim',(.6,-3.2,3.7),330,2.4)]:
        light=bpy.data.lights.new(lamp,'AREA');light.energy=watts;light.shape='DISK';light.size=size;lo=bpy.data.objects.new(lamp,light);scene.collection.objects.link(lo);lo.location=where;lo.rotation_euler=(Vector((0,0,1))-lo.location).to_track_quat('-Z','Y').to_euler()
    scene.view_settings.view_transform='AgX'
    for name,angle in [('front',0),('reference',-.31),('threequarter',pi*.25),('side',pi*.5),('back',pi)]:
        target=Vector((0,0,.94));ob.location=target+Vector((-sin(angle)*5,cos(angle)*5,.44));ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler();scene.render.filepath=str(O/(tag+'_'+name+'.png'));bpy.ops.render.render(write_still=True)
    target=Vector((0,0,1.32));ob.location=target+Vector((-.95,4.8,.41));ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler();cam.ortho_scale=.95;scene.render.filepath=str(O/(tag+'_shoulders.png'));bpy.ops.render.render(write_still=True)
    if tag=='traveler':
        wr=D['WristR'];target=wr.matrix_world @ Vector((.005,0,-.080));cam.ortho_scale=.228
        before={m:m.hide_render for m in D if m.type=='MESH'}
        keep={'Anatomical hand R','Dao','Braided sword handle','Grip lacing','Dao guard','Dao pommel','Wrapped bracer R'}
        for m in before:m.hide_render=m.name not in keep
        for name,delta in [('front',(2.5,.63,-.5)),('palmar',(1.8,-1.6,-.12)),('side',(.55,-2.2,.85)),('dorsal',(-2.8,.61,.11))]:
            ob.location=target+wr.matrix_world.to_3x3() @ Vector(delta);ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler();scene.render.filepath=str(O/('grip_'+name+'.png'));bpy.ops.render.render(write_still=True)
        hand=D['Anatomical hand R'];previous=hand.data;hand.data=bpy.data.meshes['Neutral HM08 forearm and hand']
        neutral_sub=hand.modifiers.new('Neutral hand continuity','SUBSURF');neutral_sub.levels=1
        for m in before:m.hide_render=m.name not in {'Anatomical hand R','Wrapped bracer R'}
        ob.location=target+wr.matrix_world.to_3x3() @ Vector((1.8,-1.6,-.12));ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler()
        cam.ortho_scale=.275;scene.render.filepath=str(O/'grip_neutral_palmar.png');bpy.ops.render.render(write_still=True)
        hand.modifiers.remove(neutral_sub);hand.data=previous
        for m,state in before.items():m.hide_render=state
    if tag=='traveler':
        mount=D['ScabbardMount'];display=[m for m in mount.children if m.type=='MESH' and m.name!='SheathedGrip'];prev={m:m.hide_render for m in D if m.type=='MESH'}
        for m in prev:m.hide_render=m not in display
        for label,axis,len0,focus in [('broad',(0,3,.50),1.04,-.43),('edge',(3,0,.44),1.04,-.43),('mouth',(.55,1,1.35),.285,-.058)]:
            target=mount.matrix_world @ Vector((-.03,0,focus));vec=mount.matrix_world.to_3x3() @ Vector(axis);ob.location=target+vec;ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler();cam.ortho_scale=len0;scene.render.filepath=str(O/('sheath_'+label+'.png'));bpy.ops.render.render(write_still=True)
        for m,state in prev.items():m.hide_render=state
    for obb in D:
        if obb.type=='MESH' and (obb.parent!=D['Head'] or obb.name.startswith(('Woven','Hat cord','Handspun','Weathered','Split bamboo','Frayed','Binding','Rim'))):obb.hide_render=True
    headcenter=D['Head'].matrix_world @ Vector((0,-.010,.115));cam.ortho_scale=.335
    for phase in ('hair','base'):
        if phase=='base':
            for obb in D['Head'].children:
                if obb.name.startswith(('HighKnot','Hairpin','Swept hairline','Combed scalp hair','Bound temple','Gathered hair strand','Coiled bun strand')):obb.hide_render=True
        for view,angle in [('front',0),('side',pi/2),('threequarter',pi/4)]:
            ob.location=headcenter+Vector((-sin(angle)*4,cos(angle)*4,.065));ob.rotation_euler=(headcenter-ob.location).to_track_quat('-Z','Y').to_euler();scene.render.filepath=str(O/(tag+'_head_'+phase+'_'+view+'.png'));bpy.ops.render.render(write_still=True)

for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE.parent/'reference_cut'/(tag+'.blend')))
    D=bpy.data.objects;art.is_master=tag=='fan_master';art.scene=bpy.context.scene;art.mat=D['Carved face and jaw'].data.materials[0]
    anatomy.build(D,tag=='fan_master');import anatomical;anatomical.hands(D,tag=='fan_master');D['Head'].location.z-=.056 if tag=='fan_master' else .029;robe(D,tag=='fan_master');bodice(D);detail(D,tag=='fan_master')
    if tag=='fan_master':
        fan=D['PaperFan']
        for key in fan.data.shape_keys.key_blocks:
            for vertex in key.data:vertex.co*=.57
        belt=D['Torso']
        for j in range(2):
            path=[]
            for k in range(26):
                t=k/25;x=-.076+.024*j+.012*t+.008*sin(2.6*t+j)
                path.append((x,.133+.026*t,-.018-.235*t,.0038-.0008*t))
            art.tube('Pendant silk cord '+str(j),belt,path,'615748',7)
        art.tube('Jade ring on silk',belt,[(-.056+.022*cos(tau*k/37),.160,-.261+.025*sin(tau*k/37),.0050) for k in range(38)],'888d75',8)
        for j in range(5):
            x=-.056+.003*(j-2)
            art.tube('Scholar pendant tassel '+str(j),belt,[(x,.157,-.282,.0028),(x+.006,.164,-.321,.0025),(x+.009+.002*(j-2),.165,-.396+.009*cos(j),.0010)],'81765e',6)
        bpy.data.objects.remove(D['Folded silk collar'],do_unlink=True)
        def neckband(u,v):
            a=tau*u;front=max(0,sin(a));r=.053+.014*(1-v)
            return ((r+.006)*cos(a),-.004+r*sin(a),.462-.058*front**2+.027*v),art.col('aca58d')
        art.surface('Low crossed neckband',D['Torso'],57,9,neckband,True,.002)
        for side in ('L','R'):
            root=D['Ribbon'+side]
            for name in ('ScarfFold'+side,'ScarfFly'+side):
                part=D[name];M=root.matrix_world.inverted() @ part.matrix_world
                inv=M.inverted()
                for pt in part.data.vertices:
                    q=M @ pt.co;q.x*=.66;q.z=.4*q.z+.16*q.y;pt.co=inv @ q
                part.data.update()
    if tag=='traveler':
        import prop
        (O/'sheath-section.json').write_text(json.dumps(prop.build(D),indent=2))
        for side,l in ((-1,'L'),(1,'R')):
            root=D['Ribbon'+l];length=.79 if side<0 else .61
            for name in ('ScarfFold'+l,'ScarfFly'+l):
                ob=D[name];M=root.matrix_world.inverted() @ ob.matrix_world;inv=M.inverted()
                uv=ob.data.uv_layers[1];seen=set()
                for i,loop in enumerate(ob.data.loops):
                    k=loop.vertex_index
                    if k in seen:continue
                    seen.add(k);t=1-uv.data[i].uv.y
                    q=M @ ob.data.vertices[k].co;q.x-=length*.79*t**1.23+.068*side*t
                    q.y*=.66;q.z+=.105*t*sin(5.6*t+.67*side)+.057*t
                    ob.data.vertices[k].co=inv @ q
                ob.data.update()
        for ob in D:
            if ob.type=='MESH' and ob.parent==D['Head'] and any(w in ob.name.lower() for w in ('woven','bamboo','brim','straw','thatch','fray','raffia','sedge')):
                for pt in ob.data.vertices:pt.co.z=.145+.64*(pt.co.z-.155)-.199*pt.co.x
                ob.data.update()
    # Cloth colour is constant per cut piece. No painted creases or AO.
    for ob in D:
        if ob.type!='MESH':continue
        attr=ob.data.color_attributes.active_color
        if attr is None:continue
        colors=[a.color_srgb[:] for a in attr.data];n=len(colors)
        if not n:continue
        c=tuple(sum(x[i] for x in colors)/n for i in range(3))+(1,)
        for k in attr.data:k.color_srgb=c
    if 'FU_CLOTH_OUTPUT' in os.environ:
        import relax
        if tag=='traveler':
            import patterns
            stats=patterns.dress(D)
        else:stats=relax.fitted(D,tag)
        if tag=='fan_master':
            import drape
            stats['Sewn long robe']=drape.sew(D)
        (O/(tag+'-relaxation.json')).write_text(json.dumps(stats,indent=2))
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(O/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(O/('creek_'+tag+'_form.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
    render(D,tag)
