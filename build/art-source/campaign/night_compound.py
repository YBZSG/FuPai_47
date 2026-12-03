"""灯下折锋：沿同一条等弧长路线搭建夜街、回廊、厅堂与案头。"""
import sys, json
from math import sin, cos, pi
from pathlib import Path
import bpy

P = Path(__file__).resolve().parent
sys.path.insert(0, str(P))
from night_geometry import NightGeometry
import night_geometry
import night_path as path
import build_sets as base

path.save_route()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
g = NightGeometry()
night_geometry.street = -7.75
spans = base.route(3)


def floor_at(s):
    for span in spans:
        if s <= span['bx']:
            u = max(0., (s-span['ax'])/(span['bx']-span['ax']))
            return -(span['ay']*(1-u)+span['by']*u)*.01
    return -7.5


def place_group(s, offset=0):
    """Transform the current local group and its lamps together."""
    x, y, angle = path.at(s, offset)
    for name, values in g.groups.items():
        if name.startswith(g.group+'__'):
            if g.group.startswith(('GalleryBay_', 'InteriorBay_')):
                # Shared route station mapping: neighbouring bays follow the
                # same cross section rather than overlap on inside turns or
                # fan apart on outside corners. Preserve the actor path.
                h0=floor_at(s)
                values[0][:] = [(*path.at(s+vx,vy)[:2],vz+floor_at(s+vx)-h0) for vx,vy,vz in values[0]]
            else:
                values[0][:] = [(x+vx*cos(angle)-vy*sin(angle), y+vx*sin(angle)+vy*cos(angle), vz) for vx,vy,vz in values[0]]
    for i in range(lamp_start, len(g.lamps)):
        lx, lz, ny, radius = g.lamps[i]
        ly = -ny
        g.lamps[i] = [x+lx*cos(angle)-ly*sin(angle), lz, -(y+lx*sin(angle)+ly*cos(angle)), radius]


def lamp(x,y,z):
    g.lantern(x,y,z)
    g.lamps.append([x,z+.25,-y,5.7])


def pillar(x,y,z,height):
    g.beam('DarkWood',(x,y,z+.18),(x,y,z+height),.14,'3d5154')
    g.box('Stone',(x,y,z+.10),(.46,.46,.20),'7b8983')
    g.box('Wood',(x,y,z+height-.14),(.55,.36,.16),'5c6b61')
    for side in (-1,1):
        g.beam('Wood',(x,y+side*.12,z+height-.43),(x,y+side*.62,z+height-.08),.065,'5c6b61')


def eave_seat(g, side, floor, height, half_width, rise):
    # Inner half of the capital keys into the first roof segment. The other
    # bay owns its own fascia. No beam moves into the fighting lane.
    x0=-2.1; h0=floor+height
    half=half_width+.55
    ya=side*half_width-.185
    yb=side*half_width+.185
    pitch=4.22/8
    def elevation(x,y):
        a=(x+2.11)/pitch
        t=abs(y)/half*8
        j=min(7,int(t));f=t-j
        def at_row(k,tip):
            r=k/8
            return rise*(1.-r)+.15*r**4+tip*r*r
        tip=.1024*(1-a)
        return h0+at_row(j,tip)*(1-f)+at_row(j+1,tip)*f
    g.box('Wood',(x0+.107,side*half_width,h0-.058),(.214,.400,.094),'716854')
    # Scribed saddle follows measured curved tile bed; points cross it by
    # only millimetres, rather than a square peg visible above the tiles.
    yrows=sorted({ya,yb,*[side*j*half/8 for j in range(1,8) if ya<side*j*half/8<yb]})
    for a,b in zip(yrows,yrows[1:]):
        corners=[(x0,a),(x0+.225,a),(x0+.225,b),(x0,b)]
        vs=[(x,y,h0-.018) for x,y in corners]+[(x,y,elevation(x,y)+.004) for x,y in corners]
        g.mesh('DarkWood',vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'566459')


# Joined foundations and an exact continuous walking surface, including the low eave ramp.
for segment in range(-10, int(path.distance(120)+18), 10):
    g.group=f'Walk_{segment+10:03d}'
    vs=[]; fs=[]
    for i in range(26):
        s=segment+i*.4
        width=6.5 if s<path.distance(16) else 2.65 if s<path.distance(26) else 4.3
        if path.distance(78)<s<path.distance(96) or s>path.distance(112): width=7.2
        z=floor_at(s)
        for offset in (-width,width):
            x,y,_=path.at(s,offset);vs.append((x,y,z))
        if i and not path.distance(18)<s-.2<path.distance(24):
            fs.append((i*2-2,i*2,i*2+1,i*2-1))
    if fs:g.mesh('Floor',vs,fs,'858b78' if segment<path.distance(26) else '77847a')
    # Foundation sides extend to real ground. They remain visible under the open colonnade.
    lower=[(x,y,-8.10) for x,y,z in vs]
    wall_faces=[];count=len(vs)
    for i in range(1,26):
        if path.distance(18)<segment+(i-.5)*.4<path.distance(24):continue
        for side in (0,1):
            a=(i-1)*2+side;b=i*2+side
            wall_faces.append((a,b,b+count,a+count))
    if wall_faces:g.mesh('Stone',vs+lower,wall_faces,'596e70')

# Quiet city mass and ground at the base of the entire compound.
g.group='CompoundGround'
g.box('Earth',(38,-26,-15.94),(210,220,16.0),'61777b')
for row in range(2):
    for i in range(8):
        s=6+i*7.4
        g.group=f'StreetHouse_{row}_{i}'
        lamp_start=len(g.lamps)
        g.residence(0,0,-2.0+(i%3)*.40,5.5+(i%2)*.8,5.2,i+row*13)
        place_group(s,11.8 if row==0 else -13.8)

# Low roof crossing: the top ridge is exactly the chart's landing height.
roof_spans=[span for span in spans if span['kind']=='roof']
roof_landings=[span['ax'] for span in roof_spans]+[roof_spans[-1]['bx']]
for i,s in enumerate(roof_landings):
    g.group=f'LandingHouse_{i:02d}'
    lamp_start=len(g.lamps)
    center=2.425 if i==0 else -2.425 if i==len(roof_landings)-1 else 0.
    g.residence(center,0,floor_at(s),4.2,5.6,i+2)
    place_group(s)

# A lamp-maker's bench and a mounting bench occupy different stretches of the gallery.
def workbench(y, z):
    for x in (-1.28, 1.28):
        for dy in (-.37, .37):
            g.box('DarkWood', (x, y+dy, z+.45), (.13, .13, .90), '4e4337')
        g.box('Wood', (x, y, z+.30), (.11, .80, .11), '806a4b')
    for side in (-1, 1):
        g.box('DarkWood', (0, y+side*.40, z+.81), (2.78, .09, .17), '71533d')
    g.box('Wood', (0, y, z+.96), (2.98, .99, .14), 'a08157')


def lamp_form(x, y, z, radius, height, panels):
    rings = []
    for scale, level in ((.62, 0.), (1., .17), (1., .77), (.62, 1.)):
        rings.append([(x+radius*scale*cos(k*pi/3), y+radius*scale*sin(k*pi/3),
                       z+height*level) for k in range(6)])
    for j, ring in enumerate(rings):
        for k, a in enumerate(ring):
            other = (k+1)%6
            g.beam('Wood', a, ring[other], .023, '8e6845')
            if j == 3: continue
            g.beam('Wood', a, rings[j+1][k], .026, 'b59665')
            if k in panels:
                g.mesh('Paper', [a,ring[other],rings[j+1][other],rings[j+1][k]],
                       [(0,1,2,3)], 'd0a77b' if k%2 else 'c39567')


def lantern_bench(y, z):
    workbench(y,z)
    lamp_form(-.84, y, z+1.03, .40, .95, (0,1,2,3,4,5))
    lamp_form(.14, y-.03, z+1.03, .33, .69, (0,1))
    # Split cane for the open frames, held together by two transverse ties.
    for k in range(5):
        xx=.83+k*.074
        g.beam('Wood',(xx,y-.37,z+1.06),(xx+.10,y+.36,z+1.06),.021,'b99d6f')
    for dy in (-.20,.20):
        g.box('DarkWood',(1.03,y+dy,z+1.084),(.37,.044,.035),'857259')
    # A square shoe and mortised post carry this drying arm; a short cord meets each frame.
    rx=.99
    g.box('Wood',(rx,y+.37,z+1.10),(.44,.34,.14),'846547')
    g.box('DarkWood',(rx,y+.37,z+1.89),(.09,.10,1.55),'705b46')
    g.beam('Wood',(rx+.10,y+.37,z+2.64),(rx-1.35,y+.37,z+2.64),.052,'986f49')
    g.beam('Wood',(rx,y+.37,z+2.27),(rx-.41,y+.37,z+2.63),.032,'8a7054')
    g.beam('DarkWood',(-.26,y+.37,z+2.64),(-.26,y+.37,z+2.55),.018,'645542')
    lamp_form(-.26,y+.37,z+2.10,.21,.45,())


def mounting_bench(y,z):
    workbench(y,z)
    for x in (-1.21,1.21):
        g.box('DarkWood',(x,y+.37,z+1.91),(.105,.105,1.76),'675342')
    g.beam('Wood',(-1.43,y+.37,z+2.78),(1.43,y+.37,z+2.78),.060,'8c7351')
    for x,w,drop in ((-.61,.83,.02),(.48,.61,.16)):
        front=y+.29
        top=z+2.60-drop
        foot=top-1.12
        for end in (-1,1):
            g.beam('DarkWood',(x,front,z+2.77),(x+end*w*.42,front,top),.016,'7a654b')
        g.box('Paper',(x,front,(top+foot)*.5),(w,.032,top-foot),'a1916e')
        g.box('Paper',(x,front-.023,(top+foot)*.5),(w*.78,.014,.88),'c6b799')
        # Two quiet ink studies: tapered reeds and a small, faded seal.
        if x < 0.:
            for k, lean in enumerate((-.66,.23,.68)):
                bx=x-.10*w
                bz=foot+.27
                length=.50 if k==1 else .32
                tip=bx+lean*w*.44
                g.mesh('Paper',[(bx-.015,front-.036,bz),(bx+.015,front-.036,bz),
                                (tip,front-.036,bz+length)],[(0,1,2)],'626b60')
                for t in (.42,.72):
                    sx=bx+(tip-bx)*t
                    zz=bz+t*length
                    g.mesh('Paper',[(sx,front-.037,zz),(sx+.055,front-.037,zz+.02),
                                    (sx+.12,front-.037,zz+.095)],[(0,1,2)],'718073')
        else:
            # The second hanging is a river landscape, with the lighter ridge behind.
            for h,silhouette,color,offset in ((.17,(.18,.45,.32,.66,.48,.22),'8a9181',.035),
                    (.12,(.26,.19,.41,.30,.53,.38),'667568',.037)):
                points=[(x+w*(i/5-.5)*.74,front-offset,foot+h+v*.64)
                        for i,v in enumerate(silhouette)]
                points.extend([(points[-1][0],front-offset,foot+h),
                               (points[0][0],front-offset,foot+h)])
                g.mesh('Paper',points,[tuple(reversed(range(len(points))))],color)
        g.box('Paper',(x+w*.24,front-.038,foot+.21),(.06,.015,.07),'a4755e')
        for zz in (top,foot):
            g.beam('Wood',(x-w*.6,front,zz),(x+w*.6,front,zz),.038,'665442')
    for k in range(3):
        xx=-1.08+k*.18
        g.beam('Paper',(xx,y-.34,z+1.10),(xx+.08,y+.25,z+1.10),.072,'cab799')
    g.box('Paper',(.45,y-.06,z+1.04),(1.05,.48,.02),'c7b69b')
    g.box('DarkWood',(1.13,y-.05,z+1.09),(.26,.23,.10),'504f49')



# Column bays. Wide hall sections use a higher coffered roof and a back wall;
# open galleries keep courtyard trees and water visible between the columns.
start=path.distance(26)
count=int((path.distance(120)+12-start)/4.2)
for i in range(count):
    s=start+(i+.5)*4.2
    hall=path.distance(78)<s<path.distance(96) or s>path.distance(112)
    courtyard=path.distance(43)<s<path.distance(62) or path.distance(97)<s<path.distance(110)
    w=7.0 if hall else 4.0
    h=5.5 if hall else 3.8
    z=floor_at(s)
    g.group=f'InteriorBay_{i:03d}' if hall else f'GalleryBay_{i:03d}'
    lamp_start=len(g.lamps)
    if not courtyard:
        for side in (-1,1):
            pillar(-2.1,side*w,z,h)
            eave_seat(g,side,z,h,w,1.05 if hall else .70)
            g.beam('Wood',(-2.1,side*w,z+h-.16),(2.1,side*w,z+h-.16),.13,'586961')
            g.beam('Wood',(-2.1,side*w,z+h-.55),(2.1,side*w,z+h-.55),.075,'52625c')
        g.beam('DarkWood',(-2.1,-w,z+h-.1),(-2.1,w,z+h-.1),.16,'485a59')
        # Behind the clear fighting lane, the roof springs visibly from the
        # timber frame. Stagger lattice shadow and timber without raising cues.
        for xx in (-1.47,0.,1.47):
            for side in (-1,1):
                g.beam('DarkWood',(xx,side*w,z+h-.18),(xx,side*(w-.41),z+h+.095),.074,'52605a')
                g.beam('Wood',(xx,side*(w+.12),z+h+.09),(xx,0,z+h+(.99 if hall else .64)),.052,'6a6a55')
        g.roof(0,0,z+h,4.22,w*2+1.1,1.05 if hall else .70)
    else:
        for side in (-1,1):
            g.box('Stone',(-2.1,side*w,z+.43),(.20,.26,.86),'657b7d')
            g.box('Stone',(0,side*w,z+.72),(4.2,.19,.12),'82908b')
    if hall:
        # Open and closed bays alternate in unequal groups, framing the courtyard.
        design=i%7
        if design in (0,4):
            g.moon_window(w,z)
        elif design==3:
            for side in (-1,1):
                g.box('Wall',(side*1.82,w,z+2.35),(.54,.25,4.7),'a2ac9b')
                g.beam('DarkWood',(side*1.54,w-.08,z+.15),(side*1.54,w-.08,z+4.05),.065,'435a5b')
            g.box('Wall',(0,w,z+4.4),(3.1,.25,.60),'a2ac9b')
            g.beam('Wood',(-1.56,w-.08,z+4.05),(1.56,w-.08,z+4.05),.09,'657061')
            for zz in (.35,.72):g.beam('Wood',(-1.56,w-.08,z+zz),(1.56,w-.08,z+zz),.04,'566c63')
        else:
            g.box('Wall',(0,w,z+2.35),(4.18,.25,4.7),'a2ac9b')
            if design in (1,5):
                g.window(-.32 if design==1 else .32,w-.16,z+2.25,1.45 if design==1 else 2.15,1.85,True)
            else:
                for xx in (-1.2,0,1.2):
                    g.box('Wood',(xx,w-.16,z+.55),(.95,.10,.85),'5c685c')
                    for k in (-.28,.28):g.beam('DarkWood',(xx+k,w-.23,z+.22),(xx+k,w-.23,z+.86),.015,'354a4d')
        for yy in (-w*.65,0,w*.65):
            g.beam('Wood',(-2.1,yy,z+h+.12),(2.1,yy,z+h+.12),.10,'5a6a60')
    elif not courtyard and i%4!=2:
        for zz in (.45,.85):g.beam('Wood',(-2.1,w,z+zz),(2.1,w,z+zz),.038,'566c63')
        for xx in (-1.5,-.5,.5,1.5):g.beam('DarkWood',(xx,w,z+.20),(xx,w,z+.85),.022,'41585c')
    if i%3==1 and not courtyard:
        lamp(0,w-.55,z+2.65 if not hall else z+3.65)
        g.beam('DarkWood',(0,w-.55,z+3.68 if not hall else z+4.68),(0,w,z+h-.2),.025,'3a4f53')
    if i in (5, 9):
        lantern_bench(2.93,z)
    elif i in (36, 39):
        mounting_bench(2.93,z)
    # Long planks vary within a narrow value range, without bright grid outlines.
    if hall:
        for k in range(10):
            yy=-w+(k+.5)*2*w/10
            g.box('Floor',(0,yy,z-.021),(4.18,2*w/10-.025,.05),['778270','7f8773','73816e'][(i+k)%3])
    place_group(s)

# Four quiet courtyards: the main rail remains fixed, but each view has a
# distinct far-bank use and an actual water bowl, apron and pavilion foundation.
for index,t in enumerate((48,56,101,107)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'MoonCourt_{index}'
    lamp_start=len(g.lamps)
    px=-3.5 if index%2==0 else 3.5
    # From the fight lane outward: slim coping, dark water, dry stone
    # promenade and occupied architecture. No new collidable Floor meshes.
    pond_shapes=((-8.75,8.73,4.74,11.19,.41),
                 (-8.53,7.28,4.80,10.84,.83),
                 (-8.76,8.45,4.78,11.01,1.28),
                 (-7.43,8.68,4.83,10.64,.53))
    lx,hx,ly,hy,cut=pond_shapes[index]
    pond=[(lx+cut,ly),(hx-cut,ly),(hx,ly+cut),(hx,hy-cut),
          (hx-cut,hy),(lx+cut,hy),(lx,hy-cut),(lx,ly+cut)]
    # The late court turns arc inward past their ponds. Chamfer the
    # inside corner against the actual curve; the play-collision wall stays.
    if index==2:pond=[(-2.96,4.89),(7.65,4.89),(8.45,5.60),(8.45,10.49),
                            (7.93,11.01),(-6.40,11.01),(-5.79,8.58),(-4.80,6.79)]
    if index==3:pond=[(-6.91,4.83),(3.19,4.83),(4.30,5.83),(5.54,7.34),
                            (6.40,10.09),(5.87,10.64),(-6.89,10.64),(-7.43,9.98)]
    midx=(lx+hx)*.5;midy=(ly+hy)*.5
    # A single bowl under the clipped outline, walls down into a plinth;
    # the exterior face continues to the compound grade, not to open air.
    def contour(pad,h):
        return [(midx+(x-midx)*(1+pad/(hx-lx)*2),midy+(y-midy)*(1+pad/(hy-ly)*2),h) for x,y in pond]
    zwater=z-.25
    g.mesh('Water',contour(.015,zwater),[tuple(range(8))],'728d91')
    banks=[(-.03,z-.58),(-.015,z-.114),(.24,z-.098),(.30,z-.18),(.34,z-.63)]
    allpts=[p for pad,h in banks for p in contour(pad,h)]
    for tier in range(len(banks)-1):
        for k in range(8):
            i=tier*8+k;q=tier*8+(k+1)%8
            g.mesh('Stone',allpts,[(i,q,q+8,i+8)],
                   ('697d7e','788a85','829089','657a79')[(k+(1 if tier==1 else 0))%4])
    g.mesh('Stone',contour(.34,z-.57),[tuple(range(8))],'627476')
    # Granite slab cap forms the dry return walkway and supports the far rooms.
    g.box('Stone',(0,15.36,z-.312),(20.0,8.37,.50),'687f7e')
    g.box('Earth',(0,17.2,z-.475),(20.82,10.09,.34),'667d77')
    for row in range(4):
        for col in range(13):
            x=(col-6)*1.46+.18*(row%2);y=11.77+row*.74
            if x>9.38 or x<-9.38:continue
            g.box('Stone',(x,y,z-.069),(1.39,.68,.075),
                  ('81928a','788982','798c85','88958c')[(col+row*3+index)%4])
    for side in (-1,1):
        xx=side*8.1
        g.box('Stone',(xx,20,z-.09),(5.3,.54,.23),'6c8482')
        g.box('Wall',(xx,20,z+.83),(5.0,.32,1.72),'9daa9b')
        g.roof(xx,20,z+1.65,5.2,.71,.20)
    # The light and its pin remain at the exact old coordinates. In all
    # four variants each post sits on the continuous stone plinth under it.
    g.box('Stone',(px,17,z-.086),(6.60,4.61,.612),'778984')
    g.box('Wood',(px,17,z+.214),(6.39,4.37,.07),'696c57')
    for i in range(4):
        stair_x=px+(-.52 if index%2 else .41)
        yy=13.70+i*.303;zz=z-.072+i*.083
        g.box('Stone',(stair_x,yy,zz-.08),(2.45,.34,.16),'8a9388' if i%2 else '81938a')
    for xx in (px-2.8,px+2.8):
        for yy in (15.3,18.7):pillar(xx,yy,z+.22,3.45)
        g.beam('Wood',(xx,15.26,z+3.49),(xx,18.73,z+3.49),.105,'536960')
    for yy in (15.3,18.7):
        g.beam('Wood',(px-2.81,yy,z+3.52),(px+2.81,yy,z+3.52),.114,'5a6d60')
    # Rear bench, half-screen, tied bamboo trellis or full window; the near
    # side stays open for a clear view of the silhouette and warm lamp.
    if index==0:
        g.box('Wood',(px,18.36,z+.76),(4.13,.50,.14),'7c7058')
        for xx in (px-1.69,px+1.69):
            g.box('DarkWood',(xx,18.36,z+.49),(.26,.38,.44),'465c57')
        g.box('Wood',(px-.91,18.09,z+.88),(.93,.27,.121),'5f6354')
    elif index==1:
        for k in range(10):
            xx=px-2.11+k*.47
            g.box('Wood',(xx,18.49,z+.87),(.435,.105,1.28),
                  ('556860','687668','5c6b60')[k%3])
        for zz in (.36,1.48):
            g.beam('Wood',(px-2.28,18.46,z+zz),(px+2.22,18.46,z+zz),.055,'637568')
    elif index==2:
        for xx in (px-2.25,px+2.25):
            g.beam('DarkWood',(xx,18.39,z+.22),(xx,18.39,z+3.08),.061)
        for k in range(7):
            zz=z+.45+k*.38
            g.beam('Wood',(px-2.27,18.4,zz),(px+2.27,18.4,zz),.031,'637267')
        for k in range(9):
            xx=px-2.06+k*.515
            g.beam('Wood',(xx,18.4,z+.46),(xx,18.4,z+2.74),.025,'728175')
    else:
        count_before={name:len(vs) for name,(vs,_,_) in g.groups.items() if name.startswith(g.group+'__')}
        g.moon_window(18.65,z+.22,width=4.18,height=3.74)
        for name,(vs,_,_) in g.groups.items():
            if not name.startswith(g.group+'__'):continue
            for i in range(count_before.get(name,0),len(vs)):
                xx,yy,zz=vs[i]
                vs[i]=(xx+px,yy,zz)
    g.roof(px,17,z+3.67,7.1,5.6,1.25)
    # The cap is two layers: the visible tile, plus a recessed roof bed.
    # Purlins stop in the lower bed instead of puncturing the upper skin.
    for side in (-1,1):
        v=[]
        for sx in (-1,1):
            for k in range(9):
                t=k/8
                v.append((px+sx*3.49,17+side*t*2.8,z+3.62+1.25*(1-t)+.15*t**4))
        f=[(k,k+1,k+10,k+9) for k in range(8)]
        g.mesh('Wood',v,f if side>0 else [face[::-1] for face in f],'445850')
    for xx in (px-2.32,px,px+2.32):
        for side in (-1,1):
            yy=17+side*1.7;top=z+3.67+1.25*(1-1.7/2.8)+.15*(1.7/2.8)**4
            g.beam('DarkWood',(xx,yy,z+3.50),(xx,yy,top-.035),.066,'455951')
            g.beam('Wood',(xx,yy,z+3.72),(xx,17,z+4.72),.043,'586e5f')
    g.beam('Wood',(px-2.8,18.7,z+2.8),(px+2.8,18.7,z+2.8),.10,'566c63')
    lamp(px,17,z+2.45)
    # Sparse stones and secondary planting are deliberately placed beside the
    # pond, leaving the water and two main patio corners open.
    g.tree(-px+1.8,15.58,z-.09,508+index,True)
    g.rock((-px,13.9,z-.14),(1.26,.85,.70),605+index,'Stone')
    for xx,yy in ((-7.8,14.7),(7.8,16.4)):
        g.tree(xx,yy,z-.09,630+index*9+int(xx),True)
    place_group(s)

# Each room has a deliberate focal object. Screens have real feet, frames and UVs.
for index,t in enumerate((85.5,116.4)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'PaintedScreen_{index}'
    lamp_start=len(g.lamps)
    width=5.2;bottom=z+.36;top=bottom+2.35;y=5.45
    g.mesh('Mural',[(-width/2,y,bottom),(width/2,y,bottom),(width/2,y,top),(-width/2,y,top)],[(0,1,2,3)],'ffffff')
    for k in range(5):
        x=-width/2+k*width/4
        g.beam('DarkWood',(x,y,z+.1),(x,y,top+.08),.055,'3c5052')
        if k%2==0:g.box('Wood',(x,y,z+.13),(.23,.85,.25),'5b6658')
    for zz in (bottom-.04,top+.05):g.beam('Wood',(-width/2-.08,y,zz),(width/2+.08,y,zz),.065,'5d6c60')
    for x in (-width/2-.6,width/2+.6):
        lamp(x,y-.4,z+2.25)
        g.beam('DarkWood',(x,y-.4,z),(x,y-.4,z+3.3),.05,'435957')
    place_group(s)

# Gateways are built across the route: the player actually crosses their openings.
for i,t in enumerate((15.8,26.2,63.8,78.0,111.7)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'ThresholdGate_{i}'
    indoor=i!=0
    lamp_start=len(g.lamps)
    for side in (-1,1):
        pillar(0,side*4.3,z,3.62 if indoor else 4.0)
        # A low masonry sill carries three open lattice bays. Keep the garden
        # visible as the lens rounds the gateway instead of showing a blank slab.
        g.box('Stone',(0,side*7.5,z+.32),(.43,6.2,.64),'758789')
        g.box('Wood',(0,side*7.5,z+.69),(.39,6.2,.10),'626356')
        g.box('Wood',(0,side*7.5,z+3.28),(.36,6.2,.17),'4f5b57')
        for bay in range(3):
            y=side*(5.40+2.03*bay)
            for edge in (-.91,.91):
                g.beam('DarkWood',(0,y+edge,z+.72),(0,y+edge,z+3.21),.075,'455957')
            for h in (.92,2.77):
                g.beam('Wood',(0,y-.91,z+h),(0,y+.91,z+h),.045,'637068')
            for offset in (-.53,0,.53):
                g.beam('Wood',(0,y+offset,z+.92),(0,y+offset,z+2.77),.021,'637068')
            for off in (-.52,0,.52):
                g.beam('Wood',(0,y+off-.23,z+2.77),(0,y+off,z+3.15),.022,'637068')
                g.beam('Wood',(0,y+off,z+3.15),(0,y+off+.23,z+2.77),.022,'637068')
        # Two open leaves with recessed kick panels, stiles and a silk window.
        y=side*4.4
        g.box('Wood',(.96,y,z+.48),(1.75,.10,.85),'59625c')
        for xx in (.10,1.82):
            g.beam('DarkWood',(xx,y,z+.04),(xx,y,z+2.83),.066,'43544d')
        for h in (.10,.89,2.48,2.80):
            g.beam('DarkWood',(.10,y,z+h),(1.82,y,z+h),.055,'4c5e55')
        for xx in (.42,.77,1.12,1.47):
            g.beam('Wood',(xx,y,z+.89),(xx,y,z+2.80),.024,'707264')
        for xx in (.28,.64,1.,1.36):
            g.beam('Wood',(xx,y,z+1.42),(xx+.32,y,z+1.79),.023,'707264')
        lamp(-.25,side*4.85,z+2.0)
    g.beam('Wood',(0,-4.3,z+3.5),(0,4.3,z+3.5),.18,'667264')
    if indoor:
        # Inside a continuous gallery the doorway is a wooden transom, not a
        # second free-standing tiled gate crossing the gallery's own eaves.
        for yy in (-3.80,-2.70,-1.60,1.60,2.70,3.80):
            for sy in (-1,1):
                g.beam('Wood',(0,yy+sy*.33,z+3.40),(0,yy,z+3.62),.032,'706d59')
        g.beam('Wood',(0,-4.3,z+3.64),(0,4.3,z+3.64),.067,'686e61')
    else:
        # The exterior freestanding gate has its own king posts and pitched cover.
        for yy in (-4.3,-2.15,0.,2.15,4.3):
            f=abs(yy)/7.75
            top=z+3.9+.85*(1.-f)+.15*f**4
            g.beam('DarkWood',(0,yy,z+3.55),(0,yy,top+.004),.085,'48534f')
            g.beam('Wood',(-.95,yy,top-.074),(.95,yy,top-.074),.061,'62645a')
        g.roof(0,0,z+3.9,2.5,15.5,.85)
    # Thin inset sill, flush with the sole contact surface.
    g.box('Floor',(0,0,z-.025),(.32,8.5,.05),'a5a78e')
    place_group(s)

# Connected gardens: planted rocks, low walls and trees, not floating foliage cards.
for i,t in enumerate((28,32,38,43,49,55,61,68,73,81,88,93,98,104,109,115,119)):
    s=path.distance(t)
    for side in (-1,1):
        g.group=f'Garden_{i}_{side}'
        lamp_start=len(g.lamps)
        g.box('Earth',(0,0,-8.5),(11.0,9.0,1.2),'708478')
        g.rock((-.8,.5,-7.9),(1.8,1.3,1.3),35+i,'Stone')
        g.tree(.9,.7,-7.9,57+i*5+side,True)
        if side>0:
            g.tree(-2.7,2.8,-7.9,97+i*7,True)
            g.tree(3.2,3.5,-7.9,137+i*3,True)
            g.box('Stone',(0,3.6,-7.65),(11.2,.30,.50),'718682')
        for k in range(3):g.rock((-2.8+k*1.7,-2.2,-7.95),(.65,.50,.35),110+k+i,'Stone')
        # Those four generic rock clusters used to cross the reflecting
        # pool. Keep the plants on the far street beyond the custom courtyards.
        if side>0 and i in (12,13):
            # Abutting planted beds must not overlap at the exact same height.
            lift=-.022 if i==12 else .026
            for name,(vs,_,_) in g.groups.items():
                if name.startswith(g.group+'__'):
                    vs[:]=[(a,b,c+lift) for a,b,c in vs]
        place_group(s,25.0+(i%3)*.8 if side>0 and i in (4,5,12,14) else side*(10.4+(i%3)*.8))

# The last desk carries an untitled, partly unrolled chart, matching the unsettled date.
s=path.distance(118);z=floor_at(s)
g.group='FinalDesk'
lamp_start=len(g.lamps)
g.box('Wood',(0,2.4,z+.87),(3.5,1.35,.14),'6e6c54')
for xx in (-1.45,1.45):
    for yy in (1.9,2.9):g.beam('DarkWood',(xx,yy,z),(xx,yy,z+.82),.07,'3d5051')
g.box('Paper',(0,2.25,z+.95),(2.55,.90,.015),'dbd3ac')
for xx in (-1.3,1.3):g.beam('Paper',(xx,1.75,z+1.0),(xx,2.76,z+1.0),.075,'d4c79f')
for k in range(18):
    x=-1.08+k*.12
    g.beam('DarkWood',(x,2.2+.10*sin(k*.8),z+.96),(x+.12,2.2+.1*sin((k+1)*.8),z+.96),.008,'718578')
lamp(1.6,3.3,z+2.4)
g.beam('DarkWood',(1.6,3.3,z),(1.6,3.3,z+3.45),.045,'40565b')
place_group(s)

# Outer silhouettes encircle the changing viewpoint, while one pagoda stays a landmark.
for i in range(24):
    angle=i*2*pi/24
    x=35+128*cos(angle);y=-23+130*sin(angle)
    g.group=f'FarHill_{i:02d}'
    g.mountain((x,y,-15),(30,25,19+(i%4)*4),i+50)
for i in range(16):
    angle=i*2*pi/16
    x=32+98*cos(angle);y=-20+101*sin(angle)
    g.group=f'FarTown_{i:02d}'
    lamp_start=len(g.lamps)
    g.residence(x,y,-4.8+(i%3),7,7,i+30)
g.group='MoonTower'
for i in range(4):
    z=-8.0+i*2.7;w=8.5-i*1.2
    g.box('Wall',(36,17,z+1.0),(w,w*.8,2.0),'7c918f')
    g.roof(36,17,z+2.0,w+1.3,w*.8+1.2,.8)
    for xx in (-.22,.22):g.window(36+xx*w,17-w*.4-.04,z+1,.70,1.1,i==2)

mat=bpy.data.materials.new('夜城墨色');mat.use_nodes=True
shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
mat.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value=1
for name,(vs,fs,colors) in g.groups.items():
    if name.startswith('FarTown'):name=name.split('__')[0]+'_'+name.split('__')[1]+'__Distant'
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=None if name.endswith('__Floor') else mesh.uv_layers.new(name='InkUV')
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=name.startswith('FarHill')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            if uv is None: continue
            vertex=mesh.loops[li].vertex_index
            if name.endswith(('__Foliage','__Mural')):
                corners=[(0,0),(1,0),(1,1),(0,1)] if name.endswith('__Mural') else [(0,1),(1,1),(1,0),(0,0)]
                uv.data[li].uv=corners[vertex%4]
            else:
                x,y,z=vs[vertex]
                axis=max(range(3),key=lambda j:abs(poly.normal[j]))
                uv.data[li].uv=((y if axis==0 else x)*.35,(y if axis==2 else z)*.32)
from ink_surface_blender import assign
for ob in bpy.data.objects:
    if ob.type=='MESH': assign(ob,ob.name.split('__')[-1].split('.')[0])
bpy.context.scene.name='灯下折锋 · 街廊厅堂'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'夜城_街廊厅堂.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/night_feature.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
(base.PROJECT/'assets/world/campaign/night_lamps.json').write_text(json.dumps(g.lamps),encoding='utf-8')
print('NIGHT_COMPOUND',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',len(g.lamps),'lamps')
