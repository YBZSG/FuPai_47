"""Sculpted mount, saddle and field armour. The existing seat, hoof and weapon pivots are the bind pose."""
from math import sin,cos,pi
import bpy
from mathutils import Vector

TAU=2*pi


def finish_mounted(horse,rider,part,shape):
    bpy.context.view_layer.update()
    def remove(root,names):
        for name in names: bpy.data.objects.remove(part(root,name),do_unlink=True)

    def loft(root,name,parent,stations,color,along='z',n=28):
        # Smooth the contours down the body as well as around each section.
        pts=[Vector(row[:3]) for row in stations]
        widths=[Vector(row[3:]) for row in stations]
        vs=[]; fs=[]
        for i in range(3*(len(pts)-1)+1):
            k=min(i//3,len(pts)-2); t=i/3-k
            prev=max(0,k-1); ahead=min(k+2,len(pts)-1)
            def section(rows):
                return rows[k].lerp(rows[k+1],t*t*(3-2*t)) + (rows[k+1]-rows[prev])*(.5*t*(1-t)**2) - (rows[ahead]-rows[k])*(.5*t*t*(1-t))
            mid=section(pts); w,d=section(widths)
            for j in range(n):
                a=TAU*j/n
                offset=Vector((w*cos(a),d*sin(a) if along=='z' else 0.,d*sin(a) if along=='y' else 0.))
                vs.append(tuple(mid+offset))
                if i:fs.append(((i-1)*n+j,(i-1)*n+(j+1)%n,i*n+(j+1)%n,i*n+j))
        fs.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
        return shape(root,name,parent,vs,fs,color)

    def trim(root,name,parent,points,radius,color,n=8):
        vs=[];fs=[];p=[Vector(x) for x in points]
        for i,centre in enumerate(p):
            tangent=(p[min(i+1,len(p)-1)]-p[max(i-1,0)]).normalized()
            axis=tangent.cross(Vector((0,1,0)) if abs(tangent.y)<.92 else Vector((1,0,0))).normalized()
            cross=tangent.cross(axis)
            for j in range(n):
                a=j*TAU/n
                vs.append(tuple(centre+radius*(axis*cos(a)+cross*sin(a))))
                if i:fs.append(((i-1)*n+j,(i-1)*n+(j+1)%n,i*n+(j+1)%n,i*n+j))
        fs.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
        return shape(root,name,parent,vs,fs,color)

    body=part(horse,'HorseBody');neck=part(horse,'HorseNeck');head=part(horse,'HorseHead');tail=part(horse,'HorseTail')
    remove(horse,('Barrel','Neck','Face','Crest','TailInk','Saddle','SaddleBlanket','Rein','Rein.001'))
    # A raised wither, round croup, tucked flank and deeper heart girth give four distinct arcs.
    barrel=loft(horse,'Barrel',body,[(0,-.84,.15,.055,.10),(0,-.73,.14,.242,.277),
        (0,-.53,.15,.332,.361),(0,-.32,.10,.319,.347),(0,-.14,.048,.296,.336),
        (0,.05,.049,.318,.369),(0,.26,.085,.331,.387),(0,.44,.151,.282,.384),
        (0,.54,.195,.222,.329),(0,.655,.183,.091,.210)],'765342','y',40)
    coat=barrel.data.color_attributes.active_color
    for loop in barrel.data.loops:
        v=barrel.data.vertices[loop.vertex_index].co
        flank=.5+.5*cos((v.y+.06)*4.1); upper=max(0.,min(1.,(v.z+.23)/.64))
        coat.data[loop.index].color_srgb=(.31+.17*upper+.044*flank,.227+.112*upper+.020*flank,.184+.076*upper,1.)
    loft(horse,'Neck',neck,[(0,-.065,-.175,.223,.262),(0,-.014,-.018,.226,.272),(0,.029,.142,.205,.251),
        (0,.096,.326,.162,.219),(0,.160,.488,.125,.191),(0,.235,.606,.103,.157),(0,.29,.659,.083,.109)],
        '735440')
    loft(horse,'Face',head,[(0,-.125,.127,.063,.097),(0,-.062,.129,.116,.146),(0,.035,.083,.143,.179),
        (0,.121,.038,.126,.148),(0,.228,-.012,.095,.118),(0,.313,-.058,.080,.086),
        (0,.371,-.082,.092,.077),(0,.418,-.088,.074,.055)],'70513f','y',32)
    for si,s in ((-1,'L'),(1,'R')):
        # The short cheekbone and the jaw meet the neck, leaving the throat cut visible in profile.
        loft(horse,'Cheek'+s,head,[(si*.095,-.031,.044,.039,.069),(si*.098,.046,.052,.051,.108),
             (si*.082,.106,.015,.043,.089),(si*.064,.166,-.014,.024,.036)],'745440','y',16)
        trim(horse,'Bridle'+s,head,[(si*.102,-.076,.237),(si*.134,-.063,.14),(si*.145,.023,.080),
             (si*.117,.146,.025),(si*.092,.27,-.075),(si*.084,.345,-.115)],.012,'423a31')
        ring=[(si*.088,.348+.038*cos(i*TAU/16),-.108+.039*sin(i*TAU/16)) for i in range(17)]
        trim(horse,'Bit'+s,head,ring,.006,'b89c6d')
    trim(horse,'Cavesson',head,[(.087*cos(i*pi/20),.327-.012*sin(i*pi/20),-.065+.090*sin(i*pi/20)) for i in range(21)],.011,'987753')
    def hair(root,name,parent,stations,axis,color):
        # One fluted mass with brushed ridges: the light and dark locks share the
        # same surface all the way to the point, including the tightly tied root.
        count=36
        ob=loft(root,name,parent,stations,color,axis,count)
        ink=ob.data.color_attributes.active_color
        rgb=[int(color[k:k+2],16)/255. for k in (0,2,4)]
        rings=len(ob.data.vertices)//count
        for ring in range(rings):
            vertices=ob.data.vertices[ring*count:(ring+1)*count]
            center=sum((v.co for v in vertices),Vector())/count
            t=ring/(rings-1)
            for j,v in enumerate(vertices):
                ridge=cos(TAU*j/count*5.+1.3*t)
                v.co=center+(v.co-center)*(1.+.102*ridge)
        for loop in ob.data.loops:
            ring,j=divmod(loop.vertex_index,count)
            light=1.+.18*cos(TAU*j/count*5.+1.3*ring/(rings-1))
            ink.data[loop.index].color_srgb=tuple(c*light for c in rgb)+(1.,)
        return ob

    hair(horse,'Mane',neck,[(-.014,-.200,-.04,.020,.057),(-.040,-.198,.08,.057,.121),
         (-.059,-.155,.20,.074,.132),(-.047,-.072,.35,.067,.130),(-.042,.029,.49,.057,.112),
         (-.025,.129,.62,.045,.091),(-.012,.215,.70,.021,.052)],'z','393a32')
    hair(horse,'Tail',tail,[(0,-.032,.085,.039,.053),(.012,-.120,.010,.066,.081),
         (.018,-.232,-.15,.095,.111),(.037,-.318,-.30,.102,.108),(.048,-.389,-.43,.082,.081),
         (.045,-.458,-.53,.043,.046),(.026,-.500,-.60,.010,.014)],'z','3e3c34')

    # Single continuous skinned legs span hip, knee, cannon, fetlock and pastern.
    from fit_fighting_clothes import Garment
    body_joints={'HorseBody':body}
    legs=Garment()
    for rear in (False,True):
        for si,s in ((-1,'L'),(1,'R')):
            key=('Back' if rear else 'Front')+s
            pivot=part(horse,key)
            shin=part(horse,key+'Shin'); hoof=part(horse,key+'Hoof')
            body_joints.update({key:pivot,key+'Shin':shin,key+'Hoof':hoof})
            remove(horse,('Muscle'+key,'Cannon'+key))
            origin=pivot.matrix_world.translation.copy()
            # Rear hocks point back while the foreleg knee sits slightly forward.
            rows=[(.16,.137,.178,-.012),(.02,.133,.158,.020),(-.16,.103,.123,.032 if rear else .012),
                  (-.32,.071,.081,-.024 if rear else .020),(-.45,.060,.074,-.072 if rear else .030),
                  (-.50,.051,.063,-.077 if rear else .021),(-.57,.043,.048,-.052 if rear else .004),
                  (-.72,.034,.039,-.018),(-.83,.037,.048,-.021),(-.875,.048,.053,-.021),(-.91,.035,.038,-.006),(-.951,.043,.047,.014)]
            def leg(u,t):
                k=min(int(t*(len(rows)-1)),len(rows)-2); f=t*(len(rows)-1)-k
                z,w,d,offset=[a+(b-a)*f for a,b in zip(rows[k],rows[k+1])]
                a=u*TAU
                h=max(0.,min(1.,(-z-.366)/.175));h=h*h*(3-2*h)
                toe=max(0.,min(1.,(-z-.86)/.09))
                body_weight=max(0.,min(1.,(z+.03)/.20))*.64
                weights={'HorseBody':body_weight,key:(1.-h)*(1.-body_weight),
                         key+'Shin':h*(1.-toe),key+'Hoof':toe}
                return tuple(origin+Vector((w*cos(a),offset+d*sin(a),z))),weights,.74+.23*t+.09*cos(a+.8)
            legs.cloth(33,18,leg,'775342' if rear else '785542')
    arm=bpy.data.objects.new('horse__TrouserRig',bpy.data.armatures.new('Mount motion'))
    bpy.context.collection.objects.link(arm);arm.parent=horse
    bpy.context.view_layer.objects.active=arm;arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for key,node in body_joints.items():
        bone=arm.data.edit_bones.new('Cloth'+key); bone.head=node.matrix_world.translation; bone.tail=bone.head+Vector((0,0,.10))
        if key!='HorseBody':bone.parent=arm.data.edit_bones['Cloth'+node.parent.name.split('__')[-1]]
    bpy.ops.object.mode_set(mode='OBJECT')
    skin=legs.finish('horse__Legs',arm,horse);skin.data.materials.append(barrel.data.materials[0])
    # A tree saddle rises at pommel and cantle. The seat marker stays at the old saddle height.
    loft(horse,'Saddle',body,[(0,-.39,.36,.10,.09),(0,-.31,.41,.235,.105),(0,-.22,.371,.241,.064),
        (0,-.08,.369,.213,.034),(0,.080,.375,.204,.032),(0,.185,.420,.182,.059),(0,.231,.470,.116,.084)],
        '614437','y')
    for si,s in ((-1,'L'),(1,'R')):
        trim(horse,'Girth'+s,body,[(si*.19,.04,.39),(si*.296,.035,.27),(si*.332,.04,.07),
             (si*.306,.047,-.13),(si*.215,.055,-.26),(si*.035,.060,-.303)],.029,'473e34')
        for k in range(3):
            trim(horse,'Border'+s+str(k),body,[(si*.343,-.45,.065+k*.026),(si*.344,-.32,.045+k*.026),
                 (si*.346,-.105,-.007+k*.026),(si*.341,.11,.019+k*.026),(si*.324,.24,.080+k*.026)],.006,'b18b59')

    head=part(rider,'Head'); torso=part(rider,'Torso')
    remove(rider,['Helmet','HelmPlume','Brigandine','ShoulderGuardL','ShoulderGuardR','CollarLeft','CollarRight','CrossedTunic'])
    loft(rider,'Helmet',head,[(0,.014,.173,.131,.148),(0,.014,.184,.137,.153),(0,.014,.199,.129,.140),
         (0,.013,.236,.119,.133),(0,.010,.276,.099,.112),(0,.004,.306,.062,.071),(0,.003,.321,.034,.036)],'535f5f')
    loft(rider,'CrownFinial',head,[(0,.003,.309,.044,.041),(0,.004,.336,.035,.035),(0,.003,.357,.016,.020)],'af9160')
    hair(rider,'Horsehair',head,[(0,.003,.344,.013,.014),(.011,-.011,.382,.028,.030),
         (.020,-.063,.417,.036,.041),(.016,-.131,.430,.037,.035),(.021,-.192,.416,.027,.025),
         (.032,-.247,.385,.006,.008)],'y','92493b')
    trim(rider,'HelmBrow',head,[(.132*cos(i*pi/28),.014+.149*sin(i*pi/28),.177+.006*sin(i*pi/28)) for i in range(29)],.005,'ac956d')
    # The top edge nests inside the bowl. Each row wraps from one temple
    # around the nape to the other, leaving an uninterrupted face opening.
    vs=[];fs=[];cols=25
    for w,d,z,opening in ((.123,.139,.194,.27),(.120,.140,.164,.24),(.116,.132,.143,.18),
                          (.118,.132,.138,.17),(.113,.124,.111,.10),(.115,.125,.106,.09),
                          (.108,.117,.078,.01),(.110,.118,.073,0.),(.099,.110,.051,-.08)):
        for j in range(cols):
            t=j/(cols-1)
            a=opening-(pi+2*opening)*t
            vs.append((w*cos(a),.014+d*sin(a),z-.014*sin(pi*t)))
            n=len(vs)-1
            if n>=cols and j:fs.append((n-cols-1,n-cols,n,n-1))
    guard=shape(rider,'HelmSkirt',head,vs,fs,'515c59')
    ink=guard.data.color_attributes.active_color
    for loop in guard.data.loops:
        row=loop.vertex_index//cols
        if row in (3,6):ink.data[loop.index].color_srgb=(.349,.382,.354,1.)
    for si,s in ((-1,'L'),(1,'R')):
        shin=part(rider,'Shin'+s)
        shaft=loft(rider,'RidingBoot'+s,shin,[(0,.002,-.401,.047,.054),(0,-.001,-.367,.054,.063),
             (0,-.006,-.301,.059,.066),(0,-.014,-.234,.065,.075),(0,-.021,-.158,.073,.082),
             (0,-.015,-.097,.076,.082),(0,-.007,-.070,.078,.082),(0,-.006,-.054,.076,.079),
             (0,-.006,-.047,.070,.071)],'69685d',n=22)
        ink=shaft.data.color_attributes.active_color
        for loop in shaft.data.loops:
            p=shaft.data.vertices[loop.vertex_index].co
            if -.079 < p.z < -.053:
                ink.data[loop.index].color_srgb=(.57,.49,.36,1.)
        guard=part(rider,'Shoulder'+s)
        loft(rider,'ShoulderGuard'+s,guard,[(si*.060,0,-.143,.048,.077),(si*.052,.002,-.123,.078,.097),
             (si*.034,0,-.055,.096,.108),(si*.020,0,.008,.086,.101),(si*.001,0,.041,.049,.062)],'57645f')
        for k in range(2):
            trim(rider,'ShoulderWelt'+s+str(k),guard,[(si*(.041+.085*sin(j*pi/16)),.101*cos(j*pi/16),-.072-.044*k+.014*sin(j*pi/16)) for j in range(17)],.0046,'9d8867')
    loft(rider,'Brigandine',torso,[(0,0,-.046,.180,.129),(0,.002,.018,.183,.131),(0,.002,.103,.192,.151),
         (0,.011,.197,.225,.164),(0,.010,.274,.231,.162),(0,.006,.33,.213,.142),(0,.004,.382,.119,.102),
         (0,.016,.414,.078,.076)],'52605d')
    loft(rider,'CoatCollar',torso,[(0,.010,.368,.117,.100),(0,.014,.395,.090,.085),
         (0,.016,.421,.080,.076),(0,.015,.436,.078,.074)],'463d38')
    # Each lamella has a turned lower edge. Leave the underarm and cross-body arm path clear.
    for row,(z,w,d) in enumerate(((.067,.198,.154),(.135,.217,.170),(.203,.234,.172),(.271,.236,.170))):
        vs=[];fs=[]
        for i in range(13):
            a=(i-6)*.14
            for dz,extra,half in ((.032,0.,.065),(-.016,.005,.067),(-.028,.010,.050)):
                for j in range(3):
                    t=a+(j-1)*half
                    vs.append(((w+extra)*sin(t),.013+(d+extra)*cos(t),z+dz-.008*abs(i)/6))
            q=len(vs)-9
            fs.extend([tuple(q+n for n in p) for p in ((0,1,4,3),(1,2,5,4),(3,4,7,6),(4,5,8,7))])
        shape(rider,'ChestLames'+str(row),torso,vs,fs,'737c70' if row%2 else '68746c')
    # Consolidate decorative pieces on a shared pivot. Each rein, hoof, cape and body joint retains its motion.
    for root in (rider,horse):
        for pivot in [p for p in root.children_recursive if p.type=='EMPTY']:
            pieces=[ob for ob in pivot.children if ob.type=='MESH' and ob.name.split('__')[-1] not in
                    ('Saddle','Barrel','Blade','ShoeL','ShoeR','BlackFace','HairBun','HandL','HandR','Helmet','HeadBand',
                     'WaistSash','CrossedTunic','ForearmL','ForearmR') and not ob.name.split('__')[-1].startswith(('Rein','Sleeve','Cuff','Trouser','Gaiter','AnkleWrap'))]
            if len(pieces)>1:
                bpy.ops.object.select_all(action='DESELECT')
                for ob in pieces:ob.select_set(True)
                bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join()
