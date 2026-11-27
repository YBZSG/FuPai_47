"""Cut and assemble the creek duel cast. Blender 4.5+ background script."""
import bpy
import numpy as np
from math import sin, cos, pi, exp, atan2
from mathutils import Vector
from pathlib import Path

OUT = Path(__file__).resolve().parent
PROJECT = OUT.parents[2]
TAU = 2*pi

def col(h, value=1):
    return tuple(max(0,min(1,int(h[i:i+2],16)/255*value)) for i in (0,2,4))+(1,)

PAINT={f.stem:np.load(f) for f in OUT.glob('*.npy')}
def textile(name):
    hero=not is_master
    group='hero' if hero else 'master'
    if name.startswith('Bias sleeve'):return group+'_sleeve',.84,False
    if name.startswith('Vented riding coat'):return group+'_skirt',.86,True
    if name.startswith(('Overlapping front','Quilted undercoat','Folded shoulder stole')):return group+'_torso',.67,False
    if name.startswith('Gathered breeches'):return 'hero_pants',.81,False
    if name in ('Broad folded sash','Outer belt wrap'):return 'hero_belt',.78,False
    if name=='Folded silk collar':return 'hero_scarf' if hero else 'master_collar',.80,False
    return None
def surface(name,parent,nu,nv,fn,dye=False,thickness=0,reverse=False):
    verts=[]; colors=[]; faces=[]
    wash=textile(name)
    for j in range(nv+1):
        for i in range(nu+1):
            u,v=i/nu,j/nv
            pos,c=fn(u,v)
            if wash:
                key,strength,descending=wash;img=PAINT[key]
                # Mirror around side seams for a watertight value at the back.
                across=.5-.5*cos(TAU*u+.22*sin(pi*v))
                row=v if descending else 1-v
                k=float(img[round(row*(img.shape[0]-1)),round(across*(img.shape[1]-1))])
                c=tuple(min(1,ch*(1-strength+strength*k)) for ch in c[:3])+(1,)
            verts.append(pos); colors.append(c)
            if i and j:
                k=len(verts)-1
                f=(k-nu-2,k-nu-1,k,k-1)
                faces.append(tuple(reversed(f)) if reverse else f)
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces); data.update()
    ob=bpy.data.objects.new(name,data); scene.collection.objects.link(ob)
    ob.parent=parent; data.materials.append(mat)
    attr=data.color_attributes.new(name="Ink",type='BYTE_COLOR',domain='POINT')
    data.color_attributes.active_color=attr
    for i,c in enumerate(colors): attr.data[i].color_srgb=c
    uv=data.uv_layers.new(name='Weft')
    for p in data.polygons:
        p.use_smooth=True
        for li in p.loop_indices:
            k=data.loops[li].vertex_index
            uv.data[li].uv=(k%(nu+1)/nu,(.05+.90*(k//(nu+1))/nv) if dye else 0)
    if thickness:
        m=ob.modifiers.new('Folded edge','SOLIDIFY');m.thickness=thickness;m.offset=-1
    return ob

def interp(rows,v):
    t=max(0,min(len(rows)-1,v*(len(rows)-1)))
    k=min(int(t),len(rows)-2); t-=k
    # Cubic Hermite preserves curved silhouette between the cut sections.
    a,b=rows[k:k+2]; p=rows[max(0,k-1)]; q=rows[min(len(rows)-1,k+2)]
    return [(2*t**3-3*t*t+1)*x+(t**3-2*t*t+t)*(y-w)*.5+(-2*t**3+3*t*t)*y+(t**3-t*t)*(z-x)*.5 for w,x,y,z in zip(p,a,b,q)]

def bell(d,w): return exp(-((atan2(sin(d),cos(d))/w)**2))
def seam(x): return exp(-x*x)
def ring(name,parent,rows,h,creases=0,warp=None,band=None,dye=False,n=48):
    def fn(u,v):
        a=TAU*u
        z,x,y,rx,ry=interp(rows,v)
        cr=0
        for idx,(angle,slant,width) in enumerate(((.7,.8,.20),(2.25,-.98,.16),(3.9,1.1,.19),(5.5,-.75,.16),(4.75,-.6,.15))):
            d=a-angle-slant*(v-.45)-.12*sin(v*5+idx)
            cr+=(-bell(d,width)+.62*bell(d-.24,width*1.3))*sin(pi*(.08+.87*v))
        X=x+(rx+creases*cr)*cos(a);Y=y+(ry+creases*cr)*sin(a);Z=z
        if warp: X,Y,Z=warp(a,v,X,Y,Z)
        shade=.975+.025*cos(a-.7)+cr*(.085 if creases else 0)
        return (X,Y,Z),col(band(a,v) if band else h,shade)
    return surface(name,parent,n,max(10,len(rows)*4),fn,dye,.002 if dye else 0)

def tube(name,parent,path,h,n=10):
    def fn(u,v):
        x,y,z,r=interp(path,v)
        tangent=Vector(interp(path,min(1,v+.002))[:3])-Vector(interp(path,max(0,v-.002))[:3])
        tangent.normalize(); axis=Vector((1,0,0)) if abs(tangent.x)<.85 else Vector((0,1,0))
        b=tangent.cross(axis).normalized(); c=tangent.cross(b)
        p=Vector((x,y,z))+r*(b*cos(TAU*u)+c*sin(TAU*u))
        return p,col(h,.94+.06*cos(TAU*u))
    return surface(name,parent,n,max(9,len(path)*4),fn)

def build(master):
    global scene,mat,is_master
    is_master=master
    src='溪上隐士_修长衣装' if master else '踏溪侠客_修长衣装'
    bpy.ops.wm.open_mainfile(filepath=str(OUT.parent/(src+'.blend')))
    scene=bpy.context.scene; ob=bpy.data.objects; mat=ob['InkFace'].data.materials[0]
    # Retain gameplay nodes, the morphing fan, blade, scabbard and scarf tails.
    keep=('PaperFan','Dao','Scabbard','SheathedGrip','ScarfFly','ScarfFold')
    for item in list(scene.objects):
        if item.type=='MESH' and not item.name.startswith(keep): ob.remove(item,do_unlink=True)
    body=ob['Torso'];head=ob['Head'];head.scale=(1,1,1);head.location=(0,.008,.497)
    ash='bec2b2' if master else '858e90'; light='d2d1bc' if master else 'a3a8a5'; shadow='536356' if master else '435058'
    dark='313d39' if master else '303941'; red='a54432'; gold='a88a56'
    rows=[(-.039,0,-.002,.149,.092),(.025,0,0,.150,.093),(.12,0,-.006,.157,.107),(.24,0,-.007,.184,.121),(.33,0,.003,.212,.135),(.393,0,0,.230,.129),(.425,0,0,.170,.106),(.464,0,.006,.080,.072)]
    ring('Quilted undercoat',body,rows,ash,.012,dye=True)
    # Actual overlapping front pieces wrap around the sides and back. Their diagonal
    # edges are the visible collar. The tab overlaps the dark right lapel at the belt.
    for side in (1,-1):
        def overlap(u,v):
            z,x,y,rx,ry=interp(rows,v)
            edge=(1.03-1.83*v if side<0 else -.79+1.52*v)
            start=pi/2-edge
            a=start+(-side)*u*(pi*.99)
            r=.006+(.006 if side<0 else .001)
            strain=.009*sin(3*pi*v+1.8*u)*exp(-((u-.14)/.14)**2)*sin(pi*v)
            trim=u<(.115 if side<0 else .075)
            return ((rx+r+strain)*cos(a),y+(ry+r+strain)*sin(a),z+.003),col((dark if master else ('bbc0b6' if side<0 else shadow)) if trim else ash,.88+.12*cos(u*pi*.65)+.17*strain/.01)
        surface('Overlapping front '+str(side),body,64,46,overlap,True,.004,side>0)
    belt=[(-.055,0,0,.166,.115),(-.035,0,.001,.17,.117),(.007,0,0,.164,.112),(.036,0,0,.161,.108),(.054,0,0,.163,.11)]
    ring('Broad folded sash',body,belt,dark,.001,lambda a,v,x,y,z:(x,y,z+.012*sin(a+.7)),lambda a,v:shadow if .21<v<.29 or .75<v<.81 else dark)
    # Offset wraps and a cross-body cord give the sash a clear winding direction.
    ring('Outer belt wrap',body,[(-.025,0,.001,.170,.119),(-.010,0,.002,.172,.122),(.011,0,.002,.169,.118)],dark,warp=lambda a,v,x,y,z:(x,y,z+.012*cos(a+.6)+.004*cos(2*a)))
    path=[]
    for j in range(62):
        a=j*TAU/61
        path.append((.172*cos(a),.122*sin(a),-.018+.020*cos(a-.6),.005))
    tube('Cinch cord',body,path,'7c7256' if master else '79634f',8)
    for i in range(2):
        tube('Belt tie '+str(i),body,[(-.10,.108,.024,.011),(-.117,.111,-.01,.013),(-.129+i*.024,.13,-.07,.011),(-.12+i*.037,.136,-.156+i*.031,.004)],gold if master else '766557')
    # Facial profile. Forehead, zygoma, nasal bridge, brow and jaw are shaped
    # together on a single surface. Forehead fades into the separate hairline.
    skin='404747' if master else '373b3d'
    face=[(-.035,0,.003,.051,.053),(.006,0,.01,.066,.061),(.032,0,.024,.056,.070),(.057,0,.016,.072,.079),(.097,0,.002,.085,.089),(.137,0,0,.088,.091),(.170,0,-.003,.085,.09),(.195,0,-.006,.074,.078),(.215,0,-.011,.046,.052),(.222,0,-.015,.003,.004)]
    def sculpt(a,v,x,y,z):
        front=max(0,sin(a))**4
        y+=front*(.035*seam(x/.018)*seam((z-.102)/.023)+.018*seam(x/.013)*seam((z-.126)/.035)-.008*seam((abs(x)-.038)/.021)*seam((z-.132)/.011)+.011*seam((abs(x)-.044)/.024)*seam((z-.113)/.015)+.009*seam(x/.032)*seam((z-.075)/.009)+.005*seam(x/.026)*seam((z-.065)/.006))
        return x,y,z
    ring('Carved face and jaw',head,face,skin,warp=sculpt,n=96)
    for s in (-1,1):
        for label,base,r,h in [('Brow',.143,.0045,'252e2f' if master else '212a2d'),('Eye',.132,.0022,'929383' if master else '8a8976')]:
            tube(label+str(s),head,[(s*.016,.090,base-.002,r*.28),(s*.031,.087,base,r),(s*.049,.076,base+.004,r*.8),(s*.061,.065,base+.006,r*.12)],h)
    tube('Lip line',head,[(-.023,.093,.073,.0005),(0,.104,.071,.0017),(.022,.094,.074,.0005)],'2b3130' if master else '22292a')
    def haircut(a,v,x,y,z):
        return x,y,z-(1-v)**2*(.077*(1-sin(a))*.5+.048*max(0,1-abs(sin(a)))+.007*cos(7*a))
    ring('Swept hairline',head,[(.166,0,-.009,.087,.091),(.164,0,-.011,.090,.096),(.196,0,-.013,.077,.080),(.22,0,-.022,.047,.049),(.231,0,-.029,.003,.004)],'343c37' if master else '22282c',.001,haircut)
    if master:
        for s,l in ((-1,'L'),(1,'R')):
            ribbon=ob['Ribbon'+l]
            ribbon.location=(s*.012,-.061,.244)
            ribbon.scale=(.46,.49,.41)
            tube('Silver temple '+l,head,[(s*.056,.057,.192,.002),(s*.077,.039,.164,.0035),(s*.085,.019,.131,.002),(s*.080,.008,.094,.0007)],'84877b')
            tube('Mustache '+l,head,[(s*.002,.103,.084,.001),(s*.010,.100,.083,.0025),(s*.022,.094,.079,.0025),(s*.032,.085,.074,.001)],'6b7267')
        ring('Pointed beard',head,[(-.018,0,.084,.001,.002),(.005,0,.081,.012,.007),(.030,0,.080,.026,.008),(.051,0,.086,.026,.007),(.058,0,.088,.012,.005)],'59625a',.001)
        ring('HighKnot',head,[(.201,0,-.041,.026,.026),(.222,0,-.046,.043,.043),(.249,0,-.051,.052,.048),(.273,0,-.05,.041,.038),(.284,0,-.045,.013,.018),(.284,0,-.045,.001,.002)],'40463d',.004,band=lambda a,v:gold if .20<v<.30 else '40463d')
        tube('Hairpin',head,[(-.088,-.047,.218,.003),(.024,-.043,.241,.004),(.078,-.042,.257,.006),(.088,-.043,.262,.001)],gold)
    else:
        def hat(u,v):
            a=TAU*u; r=.012+.358*v; w=v*v*(.006*cos(3*a+.3)+.007*sin(5*a)-.014*cos(a))
            z=.310-.153*v**.82+w+(1-v)*.003*sin(18*a)-.047*v*sin(a)+.025*v*cos(a)
            ridge=.0014*cos(66*a+1.6*v)*v+.0012*sin(102*v)
            hue='484a40' if v<.983 else '716c55'
            return (r*cos(a)-.021*(1-v),r*.93*sin(a)-.019,z+ridge),col(hue,.92+.13*cos(54*a+.7*v)+.13*cos(135*v+1.4*sin(54*a)))
        surface('Woven rain hat',head,192,54,hat,False,.005,True)
        for j in range(10):
            radius=.080+.030*j
            path=[]
            for k in range(85):
                a=TAU*k/84;v=(radius-.012)/.355; _,c=hat(k/84,v)
                (x,y,z),_=hat(k/84,v)
                path.append((x,y,z+.0008,.0013 if j%3 else .0020))
            tube('Woven hat binding '+str(j),head,path,'575647' if j%3 else '67634f',6)
        for s in (-1,1):
            tube('Hat cord '+str(s),head,[(s*.115,.004,.185,.0025),(s*.092,.031,.123,.0022),(s*.068,.055,.059,.0022),(s*.025,.069,.006,.0026)],'675f50')
    # Tapered locks grow from the swept hairline and follow the temples.
    for sign in (-1,1):
        for j in range(3):
            def strand(u,v):
                w=(.016-.001*j)*(1-v**1.4)
                px=sign*(.067+.008*j+.011*sin(v*pi)-.025*v*v+w*(u-.5))
                py=.040-.024*j+.024*sin(pi*v)-.016*v
                pz=.181-.012*j-(.126-.013*j)*v+.015*cos(pi*u)*(1-v)
                return (px,py+.004*sin(pi*u),pz),col('313633' if master else '252b2d',.87+.22*sin(pi*u))
            surface('Temple lock '+str(sign)+' '+str(j),head,6,19,strand,False,.0018)
    collar='566456' if master else red
    ring('Folded silk collar',body,[(.419,0,0,.114,.086),(.435,0,.008,.122,.098),(.455,0,.008,.111,.099),(.478,0,.010,.104,.089),(.505,0,.013,.083,.077),(.521,0,.010,.074,.067)],collar,.003,lambda a,v,x,y,z:(x,y,z+.012*sin(a+.6)+.005*sin(2*a+v)),lambda a,v:('626d5e' if master else 'ba513c') if .53<v<.73 else collar)
    if not master:
        # Two overlapping folds pulled over the knot at the nape; the crossed
        # ridges and pointed dips keep the silk collar from reading as a neck tube.
        for j in range(2):
            def silk(u,v):
                a=TAU*u
                r=.107+.012*sin(pi*v)+.007*(1-v)+.004*cos(a*3+j)
                bottom=.430+.018*j+.016*cos(a+.9*j)-.013*max(0,sin(a))**2
                z=bottom+.041*v+.009*sin(a*2+v+j)
                return (r*cos(a),(.93*r)*sin(a)+.008,z),col(('943d30','af4736')[j],.78+.23*sin(pi*v)+.045*cos(3*a+2*v))
            surface('Crossed scarf fold '+str(j),body,96,15,silk,False,.003)
    for s,l in ((-1,'L'),(1,'R')):
        leg=ob['Thigh'+l]; shin=ob['Shin'+l]; foot=ob['Ankle'+l]; upper=ob['Shoulder'+l]; elbow=ob['Elbow'+l]; wrist=ob['Wrist'+l]
        upper.location.x=s*.204
        ring('Gathered breeches '+l,leg,[(-.50,0,.006,.059,.058),(-.455,s*.004,.006,.066,.068),(-.397,s*.01,-.007,.078,.080),(-.33,s*.018,-.017,.094,.09),(-.23,s*.014,-.016,.103,.101),(-.11,0,-.006,.098,.106),(.035,0,0,.09,.095)],'404846',.011,dye=True)
        ring('Leather gaiter '+l,shin,[(-.465,0,0,.040,.047),(-.39,0,-.003,.046,.055),(-.29,s*.002,-.014,.05,.060),(-.19,s*.005,-.018,.063,.072),(-.09,s*.004,-.012,.068,.072),(.009,0,0,.06,.067)],dark,.002)
        for j in range(4):
            z=-.345+j*.072; rx=.05+j*.005;ry=.059+j*.005
            ring('Cross wrap '+l+str(j),shin,[(z,0,-.01,rx,ry),(z+.014,0,-.01,rx+.001,ry+.001)],shadow,warp=lambda a,v,x,y,z:(x,y,z+.024*sin(a+.35)))
        ring('Soft boot '+l,foot,[(-.054,0,.043,.056,.115),(-.05,0,.052,.060,.127),(-.034,0,.052,.061,.13),(-.018,0,.048,.060,.122),(.003,0,.032,.053,.098),(.030,0,.008,.046,.062),(.059,0,0,.044,.05)],dark,band=lambda a,v:'615f53' if v<.17 else dark)
        # Cut armhole crown rising into the shoulder. Bell sleeves pull from shoulder
        # to elbow; rear underarm fabric hangs lower than the outer elbow.
        def tailored_sleeve(u,v):
            # Each half is cut from a folded flat panel. The crowned shoulder
            # feeds long diagonal creases into the unsupported lower back corner.
            a=TAU*u
            rim=(1-v)**.72
            # Continuous arm profile avoids horizontal bulges at shoulder and biceps.
            cap=sin(min(1,(1-v)/.205)*pi*.5)**.83
            rx=(.074+.012*rim+(.013 if master else 0)*rim)*cap+.003
            ry=(.088+.023*rim+(.045 if master else 0)*rim)*cap+.004
            corner=(.5-.5*sin(a))**1.75
            grooves=0
            for axis,drift in ((.38,.72),(2.04,-.70),(3.72,1.04),(5.05,.54)):
                d=a-axis-drift*(v-.3)
                grooves+=(-bell(d,.13)+.43*bell(d-.13,.18))*sin(pi*(.12+.82*v))
            pull=0
            for height,width,slant in ((.15,.032,.075),(.31,.040,-.093)):
                h=v-height-slant*cos(a-.28*s)-.033*sin(2*a+.2)
                pull+=.007*seam(h/width)-.004*seam((h+.04)/width)
            X=-s*.041*v**5+s*.014*rim+(rx+.011*grooves+pull)*cos(a)
            Y=-.003+(.003+ry+.013*grooves+pull)*sin(a)-(.101 if master else .025)*rim*corner
            Z=.060-.313*rim-(.30 if master else .083)*corner*rim**1.28+.019*s*cos(a)*rim
            hue=dark if v<.025 else (shadow if v<.042 else (light if master or s<0 else ash))
            return (X,Y,Z),col(hue,.974+.11*grooves+.017*cos(2*a)+3.8*pull)
        surface('Bias sleeve '+l,upper,88,44,tailored_sleeve,True,.004)
        ring('Vambrace '+l,elbow,[(-.243,0,0,.031,.038),(-.21,0,0,.035,.041),(-.141,0,-.002,.040,.046),(-.08,0,-.003,.049,.053),(.012,0,0,.056,.059)],dark,.004)
        for j in range(3):
            z=-.206+j*.046;r=.036+j*.004
            ring('Vambrace binding '+l+str(j),elbow,[(z,0,0,r,r+.007),(z+.011,0,0,r+.001,r+.008)],shadow if j!=1 else '786e58',warp=lambda a,v,x,y,z:(x,y,z+.013*sin(a+.5)))
        # Finger joints protrude individually around the grip axis (blade points +Y).
        hand='665f53' if master else '404447'
        ring('Palm '+l,wrist,[(-.093,0,0,.019,.032),(-.080,0,0,.029,.041),(-.053,0,.002,.030,.045),(-.02,0,0,.027,.038),(.008,0,0,.022,.028)],hand)
        closed=(l=='L' if master else l=='R')
        for i in range(4):
            y=.033-i*.019; length=(.061,.067,.062,.051)[i]
            tip=-.063-length
            path=[(s*.014,y,-.062,.0105),(s*.019,y,-.083,.010),(s*.012,y+.002,tip+.020,.009),(-s*.009,y+.004,tip+.027,.008),(-s*.020,y+.003,tip+.043,.003)] if closed else [(s*.014,y,-.068,.0105),(s*.011,y,-.085,.010),(s*.003,y-.002,tip+.012,.008),(-s*.007,y-.007,tip,.0035)]
            tube('Digit '+l+str(i),wrist,path,hand)
        tube('Opposing thumb '+l,wrist,[(-s*.007,.03,-.023,.014),(-s*.016,.047,-.047,.014),(-s*.019,.047,-.065,.012),(-s*.023,.026,-.077,.008),(-s*.021,.018,-.08,.003)],hand)
        flap=ob['Coat'+l];flap.location=(s*.077,-.005,.050)
        def skirt(u,v):
            # Diagonal front overlap and separated rear vents. The three deep box
            # pleats open progressively below the anchored waistband.
            a=(pi/2+.22-.49*v)-(pi+.45-.07*v)*u
            xang=s*cos(a);yang=sin(a)
            pleat=sum((-.017*bell(a-p+.13*v,.12)+.010*bell(a-p-.07+.13*v,.14)) for p in (.91,.19,-.56,-1.28))
            length=(.73 if master else .355)+(.21 if master else .26)*(.5-.5*yang)+(.055 if master else .10)*sin(2*a+.8*s)+(.065 if s<0 else 0)+(.04 if master else .11)*u*u
            offset=pleat*(.35+.65*v)+.011*sin(3*a+2*v)*v
            hip=sin(pi*min(1,v*1.22))**.57; rx=.162+(.106 if master else .083)*v+.044*hip; ry=.111+.073*v+.025*hip
            X=(rx+offset+.004*s)*xang-s*.077+s*.031*v*v
            Y=(ry+offset+.004*s)*yang-.054*v*v+.005; Z=.023-v*length+(.013 if master else .031)*v**3*sin(4*a+.3*s)
            accent=dark if v>.979 or u<.015 else (shadow if v>.951 else (light if master else ash))
            return (X,Y,Z),col(accent,.95+4.1*offset+.035*cos(2*a))
        surface('Vented riding coat '+l,flap,70,45,skirt,True,.004,s<0)
    if not master:
        # Asymmetric shoulder cape, cut on bias. It bridges scapula to one shoulder
        # and falls below it at the back, giving a strong silhouette in chase view.
        def cape(u,v):
            # A narrow folded stole crosses the shoulder and opens into a broad
            # back panel. Its two ends taper on the diagonal, leaving the V-neck free.
            cross=u*2-1
            paths=[(-.103,.124,.259,.012),(-.129,.139,.330,.040),(-.150,.114,.395,.047),(-.147,.057,.449,.053),(-.140,-.020,.452,.058),(-.132,-.087,.420,.062),(-.103,-.136,.347,.071),(-.070,-.151,.251,.069),(-.033,-.144,.164,.044),(-.010,-.136,.119,.007)]
            x,y,z,w=interp(paths,v)
            folded=(.0045*cos(2.6*pi*u+1.9*v)+.0022*cos(4.7*pi*u-.4))*sin(pi*v)
            y+=folded*(1 if v<.36 else -1)
            z+=.006*cos(pi*cross/2)+.045*cross*max(0,v-.5)
            return (x+cross*w,y,z),col('535f65' if u<.052 or u>.948 else '687479',.96+folded*8+.035*cos(pi*cross))
        surface('Folded shoulder stole',body,24,76,cape,True,.004)
    if master:
        fan=ob['PaperFan'];data=fan.data; verts=[]; folded=[]; faces=[]; colors=[]
        def leaf(points,h):
            i=len(verts)
            for radius,angle,depth in points:
                verts.append((depth,radius*cos(angle),radius*sin(angle)))
                folded.append((depth*.48,radius*cos(angle*.066),radius*sin(angle*.066)))
            faces.append(tuple(range(i,len(verts))));colors.append(h)
        for j in range(20):
            a=-1.1+j*.11;b=a+.11; ridge=.009*(-1)**j
            leaf([(.118,a,ridge),(.512,a,ridge),(.512,b,-ridge),(.118,b,-ridge)],'e0d4b3' if j%2 else 'bcb69e')
            if j%2==0:
                for depth in (-.013,.013):
                    leaf([(.024,a-.026,depth),(.506,a-.006,ridge+depth),(.506,a+.007,ridge+depth),(.024,a+.026,depth)],'76674c')
            for low,high,h in [(.474,.484,'6c7466'),(.496,.507,'5b6558')]:
                leaf([(low,a,ridge+.002),(high,a,ridge+.002),(high,b,-ridge+.002),(low,b,-ridge+.002)],h)
            y=.28+.035*sin(5*a)+.024*cos(12*a);w=.28+.035*sin(5*b)+.024*cos(12*b)
            leaf([(y,a,ridge+.003),(y+.027,a,ridge+.003),(w+.025,b,-ridge+.003),(w,b,-ridge+.003)],'6e796a')
        leaf([(.002,-.40,.017),(.13,-.047,.017),(.13,.047,.017),(.002,.40,.017)],'756449')
        replacement=bpy.data.meshes.new('Painted folding fan')
        replacement.from_pydata(verts,[],faces);replacement.update();fan.data=replacement
        replacement.materials.append(mat);ink=replacement.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
        replacement.color_attributes.active_color=ink
        for f,h in zip(replacement.polygons,colors):
            for k in f.loop_indices:ink.data[k].color_srgb=col(h)
        fan.shape_key_add(name='Basis');key=fan.shape_key_add(name='Closed')
        for p,v in zip(key.data,folded):p.co=v
        key.value=.4
    else:
        grip=ob['SwordGrip'];blade=ob['Dao']
        # Four planes define spine, polished bevel and edge. All furniture is
        # parented to the blade so runtime visibility also conceals the hilt.
        verts=[]; faces=[]; hues=[]
        for y,z,w in [(.10,0,.049),(.23,.005,.052),(.44,.021,.058),(.67,.047,.061),(.80,.079,.058),(.89,.116,.043),(.946,.161,.002)]:
            verts.extend([(-.005,y,z+w*.45),(.005,y,z+w*.45),(.008,y,z-w*.12),(0,y,z-w*.53),(-.008,y,z-w*.12)])
        for j in range(6):
            for k,h in enumerate(('647574','829093','c9d1c4','e0dfce','6d8186')):
                i=j*5;faces.append((i+k,i+(k+1)%5,i+5+(k+1)%5,i+5+k));hues.append(h)
        data=bpy.data.meshes.new('Hand forged edge');data.from_pydata(verts,[],faces);data.update();blade.data=data
        data.materials.append(mat);ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');data.color_attributes.active_color=ink
        for f,h in zip(data.polygons,hues):
            for k in f.loop_indices:ink.data[k].color_srgb=col(h)
        tube('Braided sword handle',blade,[(0,-.146,-.003,.014),(0,-.13,-.002,.019),(0,-.082,0,.015),(0,.038,0,.016),(0,.091,0,.017)],'49493e',16)
        tube('Dao guard',blade,[(0,.113,-.054,.004),(0,.096,-.041,.010),(0,.095,0,.020),(0,.103,.039,.010),(0,.120,.053,.004)],gold,14)
        path=[]
        for j in range(43):
            t=j/42;a=TAU*t*5.5;path.append((.016*cos(a),-.116+.197*t,.016*sin(a),.0027))
        tube('Grip lacing',blade,path,'8f7856',7)
    # Render stage is added AFTER the editable source and runtime GLB are saved.
    tag='fan_master' if master else 'traveler'
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world'/('creek_'+tag+'_astra.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
    return tag

if __name__=='__main__':
    for master in (False,True):
        build(master)
