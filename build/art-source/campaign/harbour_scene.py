"""永昌水门；日夜两关使用同一套桥拱、水道、停船与登船板。"""
import json
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from night_geometry import NightGeometry
from riverside import plant_clear_of_eaves,river_tree,market,mooring,quay_house,quay_lodge,eaves
from build_sets import PROJECT, route

spans = route(4)
out = PROJECT / 'assets/world/campaign'
water = -10.5
step = .10
bends = [(10,24,.62),(31,43,-.18),(45,59,.78),(64,77,.18),
         (80,93,-.49),(97,107,-.18),(109,117,.54)]

def distance(sec):
    for s in spans:
        if sec*1000 <= s['b']:
            u = (sec*1000-s['a'])/(s['b']-s['a'])
            return s['ax']+(s['bx']-s['ax'])*u
    return spans[-1]['bx']

def level(x):
    for s in spans:
        if x <= s['bx']:
            u = max(0., (x-s['ax'])/(s['bx']-s['ax']))
            return -(s['ay']+(s['by']-s['ay'])*u)*.01
    return -spans[-1]['by']*.01

turns = [(distance(a),distance(b),yaw) for a,b,yaw in bends]
def heading(s):
    previous = 0.
    for a,b,yaw in turns:
        if s < a: break
        if s <= b:
            u=(s-a)/(b-a)
            return previous+(yaw-previous)*u**3*(10+u*(6*u-15))
        previous=yaw
    return previous

samples = [[0.,0.,0.]]
for i in range(1,math.ceil((distance(120)+80)/step)+1):
    h=heading((i-.5)*step)
    samples.append([samples[-1][0]+step*math.cos(h),samples[-1][1]+step*math.sin(h),heading(i*step)])

def place(s,offset):
    f=max(0.,min(len(samples)-1.001,s/step))
    i=int(f)
    x,y,a=[samples[i][k]+(f-i)*(samples[i+1][k]-samples[i][k]) for k in range(3)]
    return x+min(0.,s)-offset*math.sin(a),y+offset*math.cos(a),a

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
g=NightGeometry()
g.groves=[]
anchors={}
def group(name,s):
    g.group=name
    anchors[name]=s

def roof_fire(x, y, ridge, width):
    # The painted coal bed lies 11% above the lower edge of the transparent sheet.
    height = width * 2 / 3
    base = ridge - height * .11
    g.mesh('Fire', [(x-width/2,y,base),(x+width/2,y,base),
                    (x+width/2,y,base+height),(x-width/2,y,base+height)],
           [(0,1,2,3)], 'ffffff')

def strip(kind,a,b,y0,y1,top,bottom,color):
    """A closed bank or deck, including the shadowed side down to the water."""
    n=max(1,math.ceil((b-a)/1.5))
    vs=[];fs=[]
    for i in range(n+1):
        x=a+(b-a)*i/n; z=top(x)
        vs += [(x,y0,z),(x,y1,z),(x,y1,bottom(x)),(x,y0,bottom(x))]
        if i:
            for k in range(4):
                j=(i-1)*4+k; q=(i-1)*4+(k+1)%4
                fs.append((j,j+4,q+4,q))
    fs.extend([(0,1,2,3),(4*n+3,4*n+2,4*n+1,4*n)])
    g.mesh(kind,vs,fs,color)

def arch(cx,y,depth,radius,rise,spring,top,n=24):
    # Wedge-shaped voussoirs run through the span. The spandrel bears on the ring.
    for i in range(n):
        inside=[]; outside=[]
        for j in (i,i+1):
            angle=math.pi*(1.-j/n)
            inner=(cx+radius*math.cos(angle),spring+rise*math.sin(angle))
            outer=(inner[0],inner[1]+.27+.08*math.sin(angle))
            inside.append(inner);outside.append(outer)
        for profile,color in ((inside+outside[::-1],['969a89','aaa994','9ea18c'][i%3]),
                               (outside+[(x,top(x)) for x,z in reversed(outside)],'828c81')):
            v=[(x,yy,z) for yy in (y-depth/2,y+depth/2) for x,z in profile]
            g.mesh('Stone',v,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],color)

def rampart_house(x,y,top,width,wall_depth,height):
    # The gatehouse opens at either end onto the wall walk. Keep the sill,
    # door steps and all corner posts within the width of the masonry below.
    d=wall_depth-.53; floor=top+.22
    g.box('Stone',(x,y,top+.10),(width+.22,wall_depth-.10,.20),'879387')
    g.box('Stone',(x,y,top+.202),(width+.28,wall_depth-.06,.045),'a0a394')
    g.box('Wood',(x,y,floor+.032),(width-.20,d-.18,.064),'786f58')
    lights=[x-width*.31,x,x+width*.31]
    pane=width*.182; sill=.77; head=height-.30
    for side in (-1,1):
        yy=y+side*d/2
        g.box('Wall',(x,yy,floor+sill*.5),(width,.19,sill),'c8c3ab')
        g.box('Wall',(x,yy,floor+(height+head)*.5),(width,.19,height-head),'c8c3ab')
        cursor=x-width/2
        for cx in lights:
            a,b=cx-pane/2,cx+pane/2
            g.box('Wall',((cursor+a)*.5,yy,floor+(sill+head)*.5),(a-cursor,.19,head-sill),'c8c3ab')
            g.box('DarkWood',(cx,yy-side*.052,floor+(sill+head)*.5),(pane,.06,head-sill),'34453e')
            for edge in (a,b):
                g.box('Wood',(edge,yy+side*.061,floor+(sill+head)*.5),(.074,.138,head-sill+.09),'675d46')
            for elevation in (sill,head):
                g.box('Wood',(cx,yy+side*.071,floor+elevation),(pane+.14,.148,.083),'776b51')
            for j in range(1,5):
                xx=a+pane*j/5
                g.box('Wood',(xx,yy+side*.009,floor+(sill+head)*.5),(.026,.079,head-sill),'8b7a58')
            for k in (.38,.73):
                g.box('Wood',(cx,yy+side*.034,floor+sill+(head-sill)*k),(pane,.068,.032),'74664f')
            cursor=b
        g.box('Wall',((cursor+x+width*.5)*.5,yy,floor+(sill+head)*.5),
              (x+width*.5-cursor,.19,head-sill),'c8c3ab')
        g.beam('DarkWood',(x-width*.51,yy,floor+height-.12),(x+width*.51,yy,floor+height-.12),
               .083,'514d3e')
    door_width=1.12; door_height=min(1.94,height-.14)
    for side in (-1,1):
        xx=x+side*width/2
        for j in (-1,1):
            yy=y+j*(d+door_width)/4
            g.box('Wall',(xx,yy,floor+height*.5),(.19,(d-door_width)*.5,height),'c8c3ab')
            post_y=y+j*(d*.5-.028)
            g.box('Stone',(xx,post_y,floor+.10),(.254,.254,.20),'93978a')
            g.box('Wood',(xx,post_y,floor+(height+.20)*.5),(.162,.162,height-.20),'63563f')
            g.box('Wood',(xx,y+j*door_width/2,floor+door_height*.5),(.20,.10,door_height),'6d6048')
        g.box('Wall',(xx,y,floor+(height+door_height)*.5),(.19,door_width,height-door_height),'c8c3ab')
        g.box('Wood',(xx,y,floor+door_height),(.21,door_width+.18,.12),'635a45')
        # Two low, bedded treads on the parapet walk. There is no flight on the river face.
        for k,(offset,length,h) in enumerate(((.40,.42,.10),(.17,.26,.18))):
            g.box('Stone',(xx+side*offset,y,top+h*.5),(length,door_width+.21,h),
                  ('8e988a','979e8e')[k])
        verts=[(xx+dd,y+yy,floor+height+rz) for dd in (-.09,.09)
               for yy,rz in ((-d/2,0),(d/2,0),(0,.98))]
        g.mesh('Wall',verts,[(2,1,0),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)],'c6c2a9')
    g.roof(x,y,floor+height,width+.76,d+.76,.98)


def work_pier(g,x,y,top,mode):
    """A short service berth, distinct from playable ferry and wash stairs."""
    wx=3.35;dy=3.55
    for side in (-1,1):
        xx=x+side*1.29
        g.box('DarkWood',(xx,y,top-.19),(.23,dy+.10,.22),'645c49')
        for yy in (y-1.40,y+1.24):
            g.box('Stone',(xx,yy,water-.37),(.57,.57,.55),'7f897b')
            g.beam('DarkWood',(xx,yy,water-.19),(xx,yy,top-.11),.109,'635a47')
        g.beam('Wood',(xx,y-1.40,water+.32),(xx,y+1.24,top-.19),.071,'75684d')
    for j in range(11):
        yy=y+(j-5)*.32
        g.box('Wood',(x,yy,top-.037),(wx-.025*(j%3),.307,.074),
                ('8a7658','917e5e','92795a','897455')[(j+mode*2)%4])
        for sz in (-1,1):
            g.box('DarkWood',(x+sz*1.29,yy,top+.004),(.052,.051,.010),'514e40')
    # A landing break is kept free on the upstream face. Cargo objects vary
    # by station instead of repeating a silhouette at each river bend.
    g.beam('DarkWood',(x+1.30,y-1.18,top-.12),(x+1.30,y-1.18,top+.72),.086,'594e3f')
    for k in range(3):
        g.box('Rope',(x+1.30,y-1.18,top+.31+k*.045),(.245,.245,.036),'a09164')
    if mode%2==0:
        for dx,yy,h in ((.91,-.56,.42),(.74,.19,.35),(.20,.36,.25)):
            g.box('Wood',(x+dx,y+yy,top+h*.5),(.54,.46,h),'8c7355')
            for a in (-.17,.17):
                g.box('DarkWood',(x+dx+a,y+yy,top+h+.005),(.038,.49,.033),'675743')
    else:
        g.box('Wood',(x+.54,y+.33,top+.11),(1.33,.53,.22),'887559')
        for i in range(3):
            g.beam('Rope',(x-.36,y+.02+i*.10,top+.05),(x+.38,y+.01+i*.10,top+.05),.031,'aa9567')

def cargo_derrick(x, y, z):
    # Cantilever over the water. The feet sit above the two pier stringers;
    # the hauling line runs from the hand drum over both sheaves to the sling.
    mast = (x-.95,y+.65)
    top = (mast[0],mast[1],z+4.15)
    tip = (x+.24,y-2.00,z+3.76)
    for dx,dy in ((-.28,-.68),(.35,.55)):
        g.box('Wood',(mast[0]+dx,mast[1]+dy,z+.085),(.44,.52,.17),'786449')
        g.beam('DarkWood',(mast[0]+dx,mast[1]+dy,z+.12),top,.12,'61553e')
    g.beam('Wood',(mast[0]-.31,mast[1]-.59,z+.36),tip,.095,'967c52')
    g.beam('Wood',(mast[0]+.36,mast[1]+.50,z+.36),tip,.095,'816748')
    g.beam('DarkWood',top,tip,.068,'69573e')
    axle=(mast[0]+.03,mast[1],z+.77)
    for dx in (-.37,.37):
        g.box('DarkWood',(axle[0]+dx,axle[1],z+.41),(.14,.25,.78),'66513b')
    g.beam('Wood',(axle[0]-.58,axle[1],axle[2]),(axle[0]+.57,axle[1],axle[2]),.15,'967b52')
    wheel_x=axle[0]+.54
    def rim(angle):
        return (wheel_x,axle[1]+.50*math.cos(angle),axle[2]+.50*math.sin(angle))

    for k in range(10):
        a,b=(math.tau*j/10 for j in (k,k+1))
        g.beam('DarkWood',rim(a),rim(b),.045,'69543c')
        if k%2==0:g.beam('Wood',(wheel_x,axle[1],axle[2]),rim(a),.034,'95784e')
    for dx in (-.09,.09):
        g.beam('DarkWood',(tip[0]+dx,tip[1]+.10,tip[2]+.10),
               (tip[0]+dx,tip[1]-.13,tip[2]-.20),.056,'604f3a')
    g.beam('Rope',(axle[0],axle[1]-.13,axle[2]),top,.025,'aa9569')
    g.beam('Rope',(top[0],top[1],top[2]+.08),(tip[0],tip[1]-.06,tip[2]+.07),.026,'aa9569')
    g.beam('Rope',(tip[0],tip[1]-.15,tip[2]+.04),(tip[0],tip[1]-.15,z+1.74),.028,'b09b6a')
    # Stow the empty lifting sling at its cleat rather than leaving a load aloft.
    hitch=(x+.68,y-1.53,z+.55)
    g.beam('Rope',(tip[0],tip[1]-.15,z+1.74),hitch,.030,'ac9462')
    g.beam('Wood',(hitch[0],hitch[1],z-.06),(hitch[0],hitch[1],z+.64),.066,'735d42')


def ferry_office_gable(x,y,street,w,h):
    # Back-lit loft screen and oar rack on the gable facing the last approach.
    face=x-w*.5
    center=street+.36+h-.23
    g.box('Lantern',(face-.020,y,center),(.037,1.12,.73),'c6a06d')
    for yy in (y-.61,y+.61):
        g.box('Wood',(face-.070,yy,center),(.11,.105,.91),'765d47')
    for zz in (center-.407,center+.407):
        g.box('Wood',(face-.088,y,zz),(.14,1.31,.094),'786047')
    for k in range(-2,3):
        g.box('DarkWood',(face-.059,y+k*.178,center),(.065,.038,.72),'554c3e')
    for zz in (center-.17,center+.17):
        g.box('DarkWood',(face-.069,y,zz),(.059,1.10,.036),'594e40')
    for yy in (y-.91,y+.76):
        g.box('DarkWood',(face-.19,yy,street+1.40),(.40,.11,.11),'69553e')
        g.beam('Wood',(face-.02,yy,street+1.10),(face-.35,yy,street+1.40),.043,'92714a')
    for k in range(2):
        xx=face-.20-k*.135
        cy=y+.26-k*.16
        zz=street+1.49+k*.095
        g.beam('Wood',(xx,cy-1.32,zz),(xx,cy+.78,zz+.07),.046,'927753')
        # Flattened sculling blade with a raised central spine.
        blade=[(xx,cy+.64,zz+.10),(xx,cy+1.15,zz+.23),(xx,cy+1.48,zz+.13),
               (xx,cy+1.43,zz-.04),(xx,cy+1.06,zz-.08),(xx,cy+.64,zz+.032)]
        blade.extend([(xx-.035,cy+1.03,zz+.090),(xx+.025,cy+1.03,zz+.090)])
        g.mesh('Wood',blade,[(i,(i+1)%6,6) for i in range(6)]
               + [((i+1)%6,i,7) for i in range(6)],'9b7d55')


def returning_ferry(x,y):
    # Sheer rises into both stems; the floor follows the taper of the bilge.
    sections=[(-2.39,.035,.59),(-1.89,.59,.46),(-1.43,.90,.39),
              (-.30,.97,.37),(.81,.94,.38),(1.48,.88,.43),(2.07,.48,.51),(2.38,.04,.58)]
    def side_at(p,w,h,u,side):
        return (x+p,y+side*w*(.56+.44*u),water-.23+(h+.23)*u)

    for side in (-1,1):
        face=(0,1,2,3) if side<0 else (3,2,1,0)
        for (a,wa,ha),(b,wb,hb) in zip(sections,sections[1:]):
            for j,color in enumerate(('695942','79664c','8b7657')):
                u,v=j/3,(j+1)/3
                g.mesh('Wood',[side_at(a,wa,ha,u,side),side_at(b,wb,hb,u,side),
                               side_at(b,wb,hb,v,side),side_at(a,wa,ha,v,side)],[face],color)
            g.beam('DarkWood',side_at(a,wa,ha,1,side),side_at(b,wb,hb,1,side),.040,'544d3d')
            g.beam('Wood',side_at(a,wa,ha,.70,side),side_at(b,wb,hb,.70,side),.017,'987d58')
    for section,direction in ((sections[0],-1),(sections[-1],1)):
        tip,width,height=section
        cap=[side_at(tip,width,height,u,side) for u,side in ((0,-1),(0,1),(1,1),(1,-1))]
        g.mesh('DarkWood',cap,[(0,1,2,3) if direction>0 else (3,2,1,0)],'6a5c45')
        g.beam('DarkWood',cap[2],cap[3],.040,'544d3d')
    # Closed floor beneath slats. The existing raised stern has its own boarding collision.
    for (a,wa,_),(b,wb,_) in zip(sections,sections[1:]):
        g.mesh('DarkWood',[(x+a,y-wa*.76,water+.025),(x+b,y-wb*.76,water+.025),
                           (x+b,y+wb*.76,water+.025),(x+a,y+wa*.76,water+.025)],[(0,1,2,3)],'5a5141')
        count=max(1,round((b-a)/.21))
        for j in range(count):
            u=(j+.032)/count; v=(j+.968)/count
            p=a+(b-a)*u; q=a+(b-a)*v
            wp=(wa+(wb-wa)*u)*.81; wq=(wa+(wb-wa)*v)*.81
            g.mesh('Wood',[(x+p,y-wp,water+.078),(x+q,y-wq,water+.078),
                           (x+q,y+wq,water+.078),(x+p,y+wp,water+.078)],[(0,1,2,3)],
                   ('9b8462','a48b68','99805d')[j%3])
    # Seven overlapping reed mats have split-bamboo hoops outside and a bound edge.
    left,right=-1.18,.93
    def canopy(xx,angle,lift=0.):
        return (x+xx,y+(.79+lift)*math.cos(angle),water+.30+(.92+lift)*math.sin(angle))
    palette=('a39170','a08f6f','a49270','a2906f')
    for j in range(7):
        a=left+(right-left)*j/7; b=left+(right-left)*(j+1)/7
        for k in range(16):
            lo,hi=k*math.pi/16,(k+1)*math.pi/16
            g.mesh('Sack',[canopy(a,lo),canopy(a,hi),canopy(b,hi),canopy(b,lo)],[(0,1,2,3)],
                   palette[j%len(palette)])
    # Fine lashings run along each side of the separately woven reed panels.
    for angle in (.24*math.pi,.76*math.pi):
        for j in range(7):
            a=left+(right-left)*j/7
            b=left+(right-left)*(j+1)/7
            g.mesh('Sack',[canopy(a,angle-.008,.008),canopy(a,angle+.008,.008),
                           canopy(b,angle+.008,.008),canopy(b,angle-.008,.008)],
                   [(0,1,2,3)],'908067')
    for j in range(5):
        xx=left+(right-left)*j/4
        n=18; vs=[]
        for k in range(n+1):
            angle=k*math.pi/n
            for dx,dr in ((-.025,-.009),(.025,-.009),(.025,.018),(-.025,.018)):
                vs.append(canopy(xx+dx,angle,dr))
        fs=[(4*k+i,4*k+(i+1)%4,4*k+4+(i+1)%4,4*k+4+i) for k in range(n) for i in range(4)]
        fs.extend([(3,2,1,0),tuple(range(4*n,4*n+4))])
        g.mesh('Wicker',vs,fs,'756447')
    for sign in (-1,1):
        g.beam('Wood',(x+left-.04,y+sign*.79,water+.29),(x+right+.04,y+sign*.79,water+.29),.037,'7a6447')
    # Painter and belaying pin on the foredeck, clear of the stern landing.
    post=(x-1.59,y-.06)
    g.beam('DarkWood',(*post,water+.05),(*post,water+.32),.062,'5b513e')
    def cord(i):
        angle=math.tau*i/13
        radius=.128+.0046*i
        return (post[0]+radius*math.cos(angle),post[1]+radius*.75*math.sin(angle),water+.102)

    for j in range(26):
        g.beam('Rope',cord(j),cord(j+1),.018,'b5a481')
    # A sculling oar tapers from a round loom to a broad blade at the waterline.
    heel=(x+1.28,y-.53,water+.48)
    tip=(x+3.07,y-1.92,water+.025)
    normal=Vector((.613,.790,0))
    vs=[]
    for t,width,thickness in ((0,.032,.031),(.63,.037,.031),(.82,.132,.024),(1,.107,.015)):
        center=Vector(heel).lerp(Vector(tip),t)
        for ww,hh in ((-width,0),(0,thickness),(width,0),(0,-thickness)):
            vs.append(tuple(center+normal*ww+Vector((0,0,hh))))
    faces=[(4*k+i,4*k+(i+1)%4,4*k+4+(i+1)%4,4*k+4+i) for i in range(4) for k in range(3)]
    faces.extend([(3,2,1,0),(12,13,14,15)])
    g.mesh('Wood',vs,[tuple(reversed(face)) for face in faces],'887356')


def bridge_prism(kind,outline,y,depth,color,bevel=0.):
    # A section drawn in the x/z plane. The two end faces look out over the water.
    n=len(outline)
    if bevel:
        mx=sum(x for x,z in outline)/n; mz=sum(z for x,z in outline)/n
        hx=max(abs(x-mx) for x,z in outline); hz=max(abs(z-mz) for x,z in outline)
        inset=[(x+(mx-x)*min(.30,bevel/hx),z+(mz-z)*min(.30,bevel/hz)) for x,z in outline]
        rings=[(-depth/2,inset),(bevel-depth/2,outline),(depth/2-bevel,outline),(depth/2,inset)]
    else:
        rings=[(-depth/2,outline),(depth/2,outline)]
    vs=[(x,y+dy,z) for dy,section in rings for x,z in section]
    fs=[tuple(range(n)),tuple(reversed(range(len(vs)-n,len(vs))))]
    for j in range(len(rings)-1):
        for i in range(n):
            a=j*n+i; b=j*n+(i+1)%n
            fs.append((a,a+n,b+n,b))
    g.mesh(kind,vs,fs,color)


def bridge_post(x,y,height):
    # Continuous shaft, stepped neck and a short four-faced finial.
    z=level(x)
    outline=[(-.72,-1),(.72,-1),(1,-.72),(1,.72),(.72,1),(-.72,1),(-1,.72),(-1,-.72)]
    rings=[(.035,.152),(.098,.155),(.13,.121),(height-.15,.112),
           (height-.116,.145),(height-.065,.15),(height-.048,.133),(height+.040,.071),(height+.061,.039)]
    vs=[(x+u*r,y+v*r,z+h) for h,r in rings for u,v in outline]
    fs=[tuple(reversed(range(8))),tuple(range(len(vs)-8,len(vs)))]
    for j in range(len(rings)-1):
        for k in range(8):
            a=j*8+k; b=j*8+(k+1)%8
            fs.append((a,b,b+8,a+8))
    g.mesh('BridgeStone',vs,fs,'a4a99a')


def cutwater(x,spring,width):
    # The cutwater is bonded into the pier at both faces, with a sloping hood.
    for side in (-1,1):
        nose=side*3.58
        heel=side*2.03
        corners=[(x-width,heel),(x+width,heel),(x+width,side*2.40),
                 (x+.14,nose),(x-.14,nose),(x-width,side*2.40)]
        if side<0: corners.reverse()
        for layer,(low,high,inset,color) in enumerate(((water-.66,water+.02,.02,'737c76'),
              (water+.02,spring+.44,0.,'828d83'),(spring+.44,spring+.61,-.045,'98a092'))):
            vs=[]
            for top in (False,True):
                for xx,yy in corners:
                    taper=abs((yy-heel)/(nose-heel))
                    zz=(high if top else low)
                    if layer==2 and top:zz+=.32*(1-taper)
                    vs.append((x+(xx-x)*(1.-inset),heel+(yy-heel)*(1.-inset),zz))
            n=len(corners)
            faces=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]
            faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
            g.mesh('BridgeStone',vs,faces,color)


def harbour_crossing(label,start,finish,span_weights):
    # Spans follow the waterway, independently of chart subdivisions. Broader
    # middle openings share piers, then narrower side openings meet the quay.
    def deck(x):
        return level(x)-.215
    boundaries=[start]
    span_scale=(finish-start)/sum(span_weights)
    for weight in span_weights:
        boundaries.append(boundaries[-1]+span_scale*weight)
    ashlar='BridgeMasonry'; carved='BridgeStone'
    for i,(lo,hi) in enumerate(zip(boundaries,boundaries[1:])):
        group(f'HarbourBridge_{label}_{i:02d}',None)
        seat_l=1.27 if i==0 else .82
        seat_r=1.27 if i==len(span_weights)-1 else .82
        left=lo+seat_l; right=hi-seat_r; x=(left+right)*.5
        half=(right-left)*.5
        crown=level(x)-.66
        spring=max(water+.12,crown-half*.93)
        rise=crown-spring
        radius=(half*half+rise*rise)/(2*rise)
        angle=math.atan2(half,radius-rise)
        center=crown-radius
        thick=.32 if half>5. else .27
        count=2*round(radius*angle/.54)+1
        def polar(r,t):
            return (x+r*math.sin(t),center+r*math.cos(t))
        outer_l=polar(radius+thick,-angle)
        outer_r=polar(radius+thick,angle)
        # Abutments/waterline backings stop at the springs, so the vault is open through its full depth.
        for section in ([(lo,water-.65),(left,water-.65),(left,spring),outer_l,
                         (outer_l[0],deck(outer_l[0])),(lo,deck(lo))],
                        [(right,water-.65),(hi,water-.65),(hi,deck(hi)),
                         (outer_r[0],deck(outer_r[0])),outer_r,(right,spring)]):
            bridge_prism(ashlar,section,0.,4.38,'828d85')
        # Connect the spandrel as one shell, without internal walls at each wedge.
        extrados=[polar(radius+thick,angle*(2*k/count-1)) for k in range(count+1)]
        vs=[(xx,yy,zz) for xx,foot in extrados for yy,zz in
            ((-2.19,foot),(2.19,foot),(2.19,deck(xx)),(-2.19,deck(xx)))]
        fs=[(3,2,1,0),tuple(range(4*count,4*count+4))]
        for k in range(count):
            for j in range(4):
                a=k*4+j; b=k*4+(j+1)%4
                fs.append((a,b,b+4,a+4))
        g.mesh(ashlar,vs,fs,'8a938a')
        for k in range(count):
            a=angle*(2*k/count-1); b=angle*(2*(k+1)/count-1)
            # Adjacent wedges bear against each other through the full barrel.
            # Chamfer only their visible arrises to open the joints at each face.
            ring=[polar(radius,a),polar(radius,b),polar(radius+thick,b),polar(radius+thick,a)]
            color=('9ca497','a1a899','969f91','a5aa9a','9ba394')[(k*7+i)%5]
            bridge_prism(carved,ring,0.,4.52+(.046 if k==count//2 else 0.),color,.023)
        if i:cutwater(lo,spring,min(.66,seat_l-.10))
    group(f'HarbourBridge_{label}_Parapet',None)
    for side in (-1,1):
        yy=side*2.24
        # Short coping slabs overhang the spandrel. Keep the hatch to the returning ferry open.
        zones=[(start,finish)]
        if side<0 and start<gate_x<finish:
            zones=[(start,gate_x-.97),(gate_x+.97,finish)]
        for a,b in zones:
            n=max(1,round((b-a)/1.43))
            for k in range(n):
                p=a+(b-a)*k/n+.006; q=a+(b-a)*(k+1)/n-.006
                base=[(p,level(p)-.235),(q,level(q)-.235),(q,level(q)+.066),(p,level(p)+.066)]
                bridge_prism(carved,base,yy,.42,('a2a899','a9ad9c','9ca495')[k%3],.024)
            n=max(1,round((b-a)/3.02)); first=a+.16; last=b-.16
            posts=[first+(last-first)*k/n for k in range(n+1)]
            height=.48 if side<0 else .86
            for xx in posts:
                bridge_post(xx,yy,height)
            for p,q in zip(posts,posts[1:]):
                for h,deep,w in ([(height-.17,.087,.145)] if side<0 else
                                   [(height-.18,.125,.17),(.342,.079,.126)]):
                    beam=[(p,level(p)+h-deep*.5),(q,level(q)+h-deep*.5),
                          (q,level(q)+h+deep*.5),(p,level(p)+h+deep*.5)]
                    bridge_prism(carved,beam,yy,w,'939d90',.017)

# Four crossings, each seated on a solid quay at its two ends. Chart floor segments remain independent.
crossings=[('UpperCanal',8,17,(.85,1.12,1.43,1.27,.98,.86)),
           ('Granary',24,33,(.90,1.22,1.60,1.35,1.18,.9)),
           ('MarketReach',38,44,(.64,1.16,1.32,1.00,.70)),
           ('FerryApproach',56,60,(.93,1.36,1.02))]
rng=random.Random(9126)
landing=distance(118.15)
gate_x=landing+1.18
for index,s in enumerate(spans):
    a,b=s['ax'],s['bx'];x=(a+b)/2
    group(f'Quay_{index:02d}',None)
    bridge=s['kind']=='bridge'
    strip('Floor',a,b,-2.3,2.3,level,lambda t:level(t)-.22,'afb0a3')
    if not any(first<=index<end for _,first,end,_ in crossings):
        strip('Stone',a,b,-2.3,4.8,lambda t:level(t)-.22,lambda t:water-.7,'859285')
    if index%2==0:
        group(f'OppositeBank_{index:02d}',None)
        end=spans[min(index+1,len(spans)-1)]['bx']
        strip('Earth',a,end,17.,39.,lambda t:water+1.35,lambda t:water-.85,'8c9a89')
        # A continuous orchard bench rises behind the two rows of plaster houses.
        strip('Earth',a,end,38.9,56.,lambda t:water+1.43+.23*math.sin(t*.063),lambda t:water-.85,'89957e')
        group(f'WaterVillage_{index:02d}',x)
        width=rng.uniform(4.2,7.2); depth=rng.uniform(3.6,5.0)
        hx=x+rng.uniform(-1.4,1.4);hy=22+rng.uniform(0,4);height=rng.uniform(2.8,4.6)
        quay_house(g,hx,hy,water+1.38,width,depth,height)
        face=hy-depth/2-.08
        for side in (-1,1):
            g.window(hx+side*width*.29,face,water+3.,.86,1.06,(index//2+side)%3==0)
        if index%6==2:
            # Awning lowered below the main eaves and seated on its own
            # paired joists. Keep the painted lantern and roof geometry distinct.
            eaves(g,hx,face-1.05,water+3.48,width*.91,1.72,.28)
            for f in (-.40,-.12,.12,.40):
                xx=hx+width*f
                g.beam('Wood',(xx,face+.04,water+3.46),(xx,face-1.80,water+3.45),.067,'756b56')
            for side in (-1,1):
                g.beam('DarkWood',(hx+side*width*.39,face-1.36,water+1.35),
                       (hx+side*width*.39,face-1.36,water+3.48),.075)
            g.lantern(hx+width*.27,face-1.28,water+2.60)
        # The stone waterline and the little flights of washing steps join
        # the houses to the river. Both visits use these same footings.
        # The banks between houses form a working waterfront rather than isolated facades.
        bank_top=water+1.36
        group(f'Quayside_{index:02d}',x)
        clear_x=x+(end-x)*.47
        adjoining=min(6.,max(3.6,(end-x)*.41))
        if index%4==0:
            market(g,clear_x,20.1,bank_top,adjoining,'a1815f' if index%8 else '687f79')
            mooring(g,clear_x+adjoining*.62,18.1,bank_top)
        else:
            quay_house(g,clear_x,23.6,bank_top,adjoining,3.8,2.60)
            # Detached canopy: lay out a service alley between awning and
            # gable. The old canopy began inside the tile overhang.
            market(g,clear_x,20.48,bank_top,adjoining*.83,'b29164')
            g.box('Stone',(clear_x,19.57,bank_top-.075),(adjoining*.83+.24,2.12,.15),'94998a')
            for q in range(4):
                xx=clear_x+(q-1.5)*adjoining*.16
                g.box('Wood',(xx,20.91,bank_top+.14),(.42,.39,.28),'816e53')
        river_tree(g,x-4.6,43.3+.9*math.sin(index),bank_top,index+2081,'hackberry',1.34)
        river_tree(g,clear_x+adjoining*.52,27.7,bank_top,index+903,'willow',.99)
        # Successive roofs rise toward the foot of the hills. Trees break their ridge lines.
        quay_house(g,x-2.,35.7,bank_top,5.6+.44*(index%3),4.4,3.8)
        if index%4==2: quay_house(g,clear_x-1.3,32.0,bank_top,5.,4.9,3.15)
        for sx in (-1,1):
            g.box('Wall',(clear_x+sx*adjoining*.41,28.3,bank_top+.64),(adjoining*.80,.28,1.28),'adae97')
            eaves(g,clear_x+sx*adjoining*.41,28.3,bank_top+1.28,adjoining*.84,.64,.14)
        group(f'WashSteps_{index:02d}',x)
        # Dressed jamb stones, a waist-height mooring post, a worn waterline.
        # Keep central stairs and boat access unoccupied in both revisits.
        for side in (-1,1):
            xx=x+side*(1.65+.07*(index%3))
            for course in range(4):
                top=water+.10+course*.27
                g.box('Stone',(xx,16.50+course*.165,top),(.44,.54,.28),
                      ('768976','829485','939885','898e7b')[course])
        for side in (-1,1):
            xx=x+side*2.24
            g.box('Stone',(xx,17.73,bank_top-.02),(.52,.52,.26),'838f7f')
            g.beam('DarkWood',(xx,17.73,bank_top+.07),(xx,17.73,bank_top+.73),.08,'56574a')
            for lift in (.34,.39,.44):
                g.box('Rope',(xx,17.73,bank_top+lift),(.19,.19,.032),'8a7d59')
        for k in range(5):
            g.box('Stone',(x,16.98-k*.34,water+1.19-k*.23),(2.6+.16*k,.44,.35),'92958b')
        for side in (-1,1):
            g.beam('DarkWood',(x+side*1.7,16.3,water-.4),(x+side*1.7,16.3,water+.97),.09)
        for k in range(3):
            xx=x+2.5+k*1.08
            g.rock((xx,16.94-.20*k,water+.22),(1.1,.72,.63),770+index+k)
        if index%6==2:
            g.boat(x-2.5,13.2,water-.12)
        if index%8==0:
            group(f'WorkingPier_{index:02d}',x)
            work_pier(g,x+5.46,16.45,water+1.18,index//8)
            if index in (8,24,32,48):
                cargo_derrick(x+5.46,16.45,water+1.18)
        group(f'WaterVillage_{index:02d}',x)
        if index%6==0: quay_house(g,x+5.,32.,water+1.38,5.2,4.2,3.)
        if index%4==0: river_tree(g,x-4.,19.3,water+1.35,index+601,'willow',1.13)
    if not bridge and index%4==1:
        group(f'BoatBuilders_{index:02d}',x)
        g.boat(x,7.3,water-.12)
        if index%8==1:
            g.box('Wood',(x,4.6,water+.36),(4.4,1.2,.24),'826e51')
            for sx in (-1.85,1.85):
                for sy in (-.47,.47):g.beam('Wood',(x+sx,4.6+sy,water-1.),(x+sx,4.6+sy,water+.48),.07)
    if index%6==1:
        group(f'RiverFolds_{index:02d}',x)
        g.mountain((x,72.,water-1.),(32.,13.,10.+3*rng.random()),index+13)
        g.mountain((x+11.,108.,water-2.),(46.,18.,16.+6*rng.random()),index+99)

for name,first,last,weights in crossings:
    harbour_crossing(name,spans[first]['ax'],spans[last-1]['bx'],weights)

# The last span has a real far abutment, a road into the fort and a skyline
# ahead of the pursuing camera. These are visible before the final bar.
end=spans[-1]['bx'];z=level(end)
group('FortApproach',None)
strip('Floor',end,end+55,-2.3,2.3,level,lambda t:z-.23,'adae9e')
strip('Stone',end,end+55,-8.,16.,lambda t:z-.24,lambda t:water-.9,'8f9889')
strip('Stone',end-3.75,end,2.3,16.,lambda t:z-.24,lambda t:water-.9,'8f9889')
strip('Earth',end+4,end+58,16.,45.,lambda t:z-.2,lambda t:water-.9,'98a18e')
gateside=end+15
group('FortParade',gateside)
top=z+5.8
arch(gateside,0.,3.6,3.35,3.75,z+.04,lambda t:top)
for side in (-1,1):
    g.box('Stone',(gateside+side*8.3,0,z+2.9),(9.9,3.6,5.8),'858d80')
    for k in range(10):
        g.box('Stone',(gateside+side*(3.64+k*.98),-1.5,top+.30),(.50,.58,.60),'9ba18e')
rampart_house(gateside,0.,top,7.8,3.6,2.4)
# A raised street branches off the bridge. The first building is the ferry
# office, with a real entrance under a timber porch; the fort wall crosses the
# street at end+15 and keeps its own clear strip.
shore_houses=[(.9,8.8,6.25,4.45,2.72,True),(8.4,13.8,4.15,4.1,4.05,False),
              (22.4,12.55,5.55,4.3,3.20,False),(32.2,7.8,6.60,4.65,2.85,True)]
group('ShoreLane',end)
g.box('Stone',(end+16.1,6.0,z-.17),(38.6,8.2,.22),'8b9281')
for start,stop in ((end-3.4,gateside-2.7),(gateside+2.7,end+35.4)):
    g.box('Floor',((start+stop)*.5,4.09,z-.075),(stop-start,3.9,.11),'afb09d')
for i,(offset,yy,w,d,h,porch) in enumerate(shore_houses):
    xx=end+offset
    group(f'FortShore_{i}',end)
    quay_lodge(g,xx,yy,z-.06,w,d,h,porch)
    if i==0:
        ferry_office_gable(xx,yy,z-.06,w,h)
    if i!=1:river_tree(g,xx+1.4,22.2+i%3,z,i+71,'hackberry',.91)
    group(f'NightFire_shore_{i}',end)
    roof_fire(xx-w*.19,yy,z-.06+.36+h+.32*d+.10,2.75+.23*i)
group('FortHorizon',end+32)
g.mountain((end+54,16.,water-.65),(29.,32.,12.),1901)
g.mountain((end+66,48.,water-.65),(37.,31.,18.),1902)

# A lower landing under the final bridge is the boat seen on both visits.
group('ReturningFerry',landing)
returning_ferry(landing,-5.40)
rim=level(gate_x)
g.box('Floor',(gate_x,-2.79,rim-.085),(1.70,1.22,.17),'87775b')
g.box('Floor',(landing+1.40,-4.10,water+.55),(1.48,1.16,.22),'82775d')
for xx in (gate_x-.65,gate_x+.65):
    g.beam('Wood',(xx,-2.08,rim-1.06),(xx,-3.29,rim-.16),.09,'6a624e')
    g.beam('Wood',(xx,-4.03,water-.65),(xx,-4.03,water+.45),.10,'625c48')
# Feet meet the planked stern, clear of the arched canopy and of the gunwale.
g.box('Floor',(landing+1.52,-5.36,water+.156),(1.05,1.22,.10),'8b795b')

# Three views of the fortress follow the river; the last landing serves both endings.
for n,sec in enumerate((24.,52.,114.)):
    x=distance(sec)+3.; y=13.5; spring=water+.6; top=water+6.
    group(f'FortGate_{n}',x)
    arch(x,y,3.3,2.65,3.05,spring,lambda t:top)
    for side in (-1,1):
        g.box('Stone',(x+side*6.,y,(top+water-.8)/2),(6.7,3.3,top-water+.8),'899285')
        for k in range(7):
            g.box('Stone',(x+side*(3.+k*.94),y-1.34,top+.32),(.51,.56,.68),'9ca18d')
    rampart_house(x,y,top,5.85,3.3,2.05)
    g.boat(x-2.,y-4.2,water-.12)
    # Board just above the hull's floor. No steps end in mid-air over the river.
    g.box('Wood',(x-4.5,y-4.25,water+.21),(2.9,1.1,.28),'847456')
    for k in range(9):
        g.box('Stone',(x-5.3,y-2.9+k*.37,water+.23+k*.15),(2.1,.41,.27),'a5a78e')
    g.beam('Wood',(x-4.2,y-4.1,water+.37),(x-2.92,y-4.1,water+.30),.16,'a08d67')
    # Distant fire belongs to the night visit. Warm sparks sit on the roof ridge.
    for k in range(3):
        xx=x+8.+k*3.5; yy=24.+k%2*3
        group(f'BeaconRoof_{n}_{k}',x)
        g.house(xx,yy,water+1.35,3.7,3.1,2.55)
        group(f'NightFire_{n}_{k}',x)
        roof_fire(xx,yy,water+1.35+2.55+.80,2.85+.29*((n+k)%3))

group('RiverSurface',None)
g.mesh('Water',[(-500.,-480.,water),(890.,-480.,water),(890.,560.,water),(-500.,560.,water)],[(0,1,2,3)],'97aca1')
mat=bpy.data.materials.new('水门 · 石青淡赭');mat.use_nodes=True
shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
mat.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color']);shader.inputs['Roughness'].default_value=1.
embers=bpy.data.materials.new('屋脊 · 暗火与烟');embers.use_nodes=True
fire_paint=embers.node_tree.nodes.new('ShaderNodeTexImage')
source_embers=PROJECT/'assets/art/campaign/harbour_embers.png'
fire_paint.image=bpy.data.images.load(str(source_embers))
fire_paint.image.pack()
fire_paint.image.filepath='//harbour_embers.png'
fire_surface=next(n for n in embers.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
embers.node_tree.links.new(fire_paint.outputs['Color'],fire_surface.inputs['Base Color'])
embers.node_tree.links.new(fire_paint.outputs['Alpha'],fire_surface.inputs['Alpha'])
for name,(vs,fs,colors) in g.groups.items():
    group_name,kind=name.split('__')
    a=anchors[group_name]
    if group_name=='RiverSurface':
        world=vs
    elif a is None:
        world=[(*place(x,y)[:2],z) for x,y,z in vs]
    else:
        px,py,angle=place(a,0.)
        if group_name=='FortParade':angle+=math.pi*.5
        c=math.cos(angle);s=math.sin(angle)
        world=[(px+(x-a)*c-y*s,py+(x-a)*s+y*c,z) for x,y,z in vs]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(world,[],fs);mesh.update()
    obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj);mesh.materials.append(embers if kind=='Fire' else mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Brush')
    for face,color in zip(mesh.polygons,colors):
        rgba=tuple(int(color[i:i+2],16)/255. for i in (0,2,4))+(1.,)
        face.use_smooth=kind in ('Distant','Bark','TreeInk')
        bridge_stone=kind in ('BridgeMasonry','BridgeStone')
        projected_uv=bridge_stone or (group_name=='ReturningFerry' and kind!='Floor')
        if projected_uv:
            normal=face.normal
            if bridge_stone:
                # Masonry courses follow distance along the curved crossing; ends follow its depth.
                yaw=heading(vs[face.vertices[0]][0])
                normal=(normal.x*math.cos(yaw)+normal.y*math.sin(yaw),
                        normal.y*math.cos(yaw)-normal.x*math.sin(yaw),normal.z)
            axis=max(range(3),key=lambda i:abs(normal[i]))
            u_axis,v_axis=((1,2),(0,2),(0,1))[axis]
        for li in face.loop_indices:
            ink.data[li].color_srgb=rgba
            vi=mesh.loops[li].vertex_index;xx,yy,zz=vs[vi]
            if kind=='Fire': uv.data[li].uv=((0,0),(1,0),(1,1),(0,1))[vi%4]
            elif kind in ('Foliage','WillowSpray','BroadSpray','PineSpray'): uv.data[li].uv=((0,1),(1,1),(1,0),(0,0))[vi%4]
            elif projected_uv:
                position=vs[vi] if bridge_stone else world[vi]
                uv.data[li].uv=(position[u_axis]*.31,position[v_axis]*.28)
            else: uv.data[li].uv=(xx*.31,(yy if abs(face.normal.z)>.55 else zz)*.28)
    if mesh.validate(): raise ValueError('Invalid mesh '+name)

plant_clear_of_eaves(g,water)

def node(name,xyz):
    obj=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(obj);obj.location=xyz
for n,sec in enumerate((24.,52.,114.)):
    s=distance(sec)+3.;x,y,a=place(s,0.)
    for label,xx,yy,zz in [('Bank',-5.3,13.45,water+1.58),('Pier',-4.55,9.4,water+.38),('Bow',-3.50,9.3,water+.31)]:
        node(f'{label}{n}',(x+xx*math.cos(a)-yy*math.sin(a),y+xx*math.sin(a)+yy*math.cos(a),zz))
px,py,a=place(landing,0.)
for label,xx,yy,zz in [('UpperStep',1.18,-3.12,rim),('LowerStep',1.40,-4.10,water+.66),
                        ('FerryDeck',1.33,-5.05,water+.206),('BoatHand',1.70,-5.80,water+.206)]:
    node(label,(px+xx*math.cos(a)-yy*math.sin(a),py+xx*math.sin(a)+yy*math.cos(a),zz))
from ink_surface_blender import assign

# One packed linear texture drives mineral variation, grit and micro-height in the editable source.
limestone=bpy.data.images.load(str(PROJECT/'assets/art/campaign/limestone_detail.png'))
limestone.colorspace_settings.name='Non-Color'
limestone.pack()
limestone.filepath='//limestone_detail.png'
bridge_mat=bpy.data.materials.new('水门 · 石灰岩与青石灰缝')
bridge_mat.use_nodes=True
nodes=bridge_mat.node_tree.nodes
links=bridge_mat.node_tree.links
bs=nodes.get('Principled BSDF')
bs.inputs['Specular IOR Level'].default_value=.18
stone_paint=nodes.new('ShaderNodeVertexColor')
stone_paint.layer_name='Ink'; stone_paint.location=(-630,190)
grain=nodes.new('ShaderNodeTexImage')
grain.image=limestone;grain.label='R 矿物 · G 细砂 · B 微高度';grain.location=(-750,-85)
channels=nodes.new('ShaderNodeSeparateColor');channels.location=(-455,-70)
links.new(grain.outputs['Color'],channels.inputs[0])
tone=nodes.new('ShaderNodeMixRGB');tone.blend_type='MULTIPLY'
tone.inputs[0].default_value=.24;tone.location=(-150,190)
links.new(stone_paint.outputs['Color'],tone.inputs[1])
links.new(channels.outputs['Red'],tone.inputs[2])
links.new(tone.outputs[0],bs.inputs['Base Color'])
rough=nodes.new('ShaderNodeMath');rough.operation='MULTIPLY_ADD';rough.location=(-146,-75)
rough.inputs[1].default_value=.18;rough.inputs[2].default_value=.76
links.new(channels.outputs['Green'],rough.inputs[0])
links.new(rough.outputs[0],bs.inputs['Roughness'])
bump=nodes.new('ShaderNodeBump');bump.location=(-140,-275)
bump.inputs['Strength'].default_value=.20;bump.inputs['Distance'].default_value=.018
links.new(channels.outputs['Blue'],bump.inputs['Height'])
links.new(bump.outputs['Normal'],bs.inputs['Normal'])
for ob in bpy.data.objects:
    if ob.type=='MESH' and not ob.name.endswith('__Fire'):
        group_name,kind=ob.name.split('__')
        if kind in ('BridgeMasonry','BridgeStone') or (group_name.startswith('Quay_') and kind=='Floor'):
            ob.data.materials.clear();ob.data.materials.append(bridge_mat)
        else:
            assign(ob,kind.split('.')[0])
bpy.context.scene.name='永昌水门 · 石拱与渡船'
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'永昌水门_石桥与返舟.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/'harbour.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
(out/'harbour_path.json').write_text(json.dumps({'step':step,'samples':[[round(v,6) for v in row] for row in samples]},separators=(',',':')),encoding='utf-8')
print('HARBOUR',len(g.groups),'meshes',len(samples),'route samples',flush=True)
