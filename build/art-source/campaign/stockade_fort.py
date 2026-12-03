"""Wooden mountain fort: grounded terraces, enclosed cabins and joined trestles."""
from pathlib import Path
from math import sin,cos,pi,ceil,exp
import sys,random
import bpy
from mathutils import Vector

P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from bridge_master import DetailedGeometry
import build_sets as base
import stockade_path as path
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
route=base.route(2)

def span_at(x):
    return next((s for s in route if x<s['bx']),route[-1])

def height(x):
    s=span_at(x);u=max(0.,min(1.,(x-s['ax'])/(s['bx']-s['ax'])))
    return -(s['ay']+(s['by']-s['ay'])*u)*.01

def earth(x,y):
    # Lower valleys under the jumping platforms. A continuous slope supports trees and cabins.
    lift=2.8 if span_at(x)['kind']=='scaffold' else .28
    edge=max(0.,abs(y)-2.8)
    shoulder=(1.5+1.1*sin(x*.027))*(1.-exp(-edge*.16)) if y>0 else -edge*.15
    rockiness=(.55*sin(x*.18+y*.26)+.35*cos(x*.33-y*.21))*min(1.,max(0.,edge-2.)*.20)
    return height(x)-lift+shoulder+rockiness

class Fort(DetailedGeometry):
    def floor(self,a,b,near,far,color):
        vs=[];fs=[];n=max(1,ceil((b-a)/.35))
        for i in range(n+1):
            x=a+(b-a)*i/n
            for y in (near,far):vs.append((x,y,height(x)))
            if i:fs.append((2*i-2,2*i,2*i+1,2*i-1))
        self.mesh('Floor',vs,fs,color)

    def trunk(self,points,radii):
        vs=[];fs=[];n=10
        for k,p in enumerate(points):
            direction=(Vector(points[min(k+1,len(points)-1)])-Vector(points[max(0,k-1)])).normalized()
            u=direction.cross(Vector((0,1,0))).normalized();v=direction.cross(u)
            for j in range(n):
                a=j*2*pi/n
                vs.append(tuple(Vector(p)+(u*cos(a)+v*sin(a))*radii[k]))
                if k:fs.append(((k-1)*n+j,(k-1)*n+(j+1)%n,k*n+(j+1)%n,k*n+j))
        self.mesh('DarkWood',vs,fs,'46564a')

    def pine(self,x,y,z,seed):
        rng=random.Random(seed);h=5.5+rng.random()*3.5;lean=rng.uniform(-1.1,1.1)
        self.trunk([(x,y,z),(x+.1,y-.12,z+h*.3),(x+lean*.5,y+.1,z+h*.62),(x+lean,y,z+h*.9)],[.27,.20,.12,.025])
        for i in range(7):
            a=i*2.4+.3;t=.37+i*.077;r=2.1-i*.17
            start=Vector((x+lean*t,y,z+h*t));end=start+Vector((r*cos(a),r*.7*sin(a),.38))
            self.trunk([tuple(start),tuple(start.lerp(end,.58)-Vector((0,0,.18))),tuple(end)],[.085,.046,.009])
            self.foliage(tuple(end),3.3-i*.16,1.35,a*.3)
        for k in range(3):
            a=k*2.1;self.trunk([(x,y,z+.17),(x+.6*cos(a),y+.6*sin(a),z+.02),(x+cos(a),y+sin(a),z-.09)],[.10,.06,.005])

    def deck_skin(self,a,b,near,far):
        """Thin split planks over the locked floor: visual only, no alternate collision."""
        rng=random.Random(int(a*4217)^int(b*8311))
        n=max(4,ceil((b-a)/.35))
        seam=.009
        inset=.023
        for k in range(n):
            x0=a+(b-a)*k/n+(0. if k==0 else seam)
            x1=a+(b-a)*(k+1)/n-(0. if k+1==n else seam)
            ys=(near+inset,far-inset)
            # Split planks span the full width; minuscule split-end setbacks let
            # the row read without visibly widening the traversal surface.
            bevel=min(.014,(x1-x0)*.15)
            vertices=[(x0,ys[0],height(x0)+.002),(x1,ys[0],height(x1)+.002),
                (x1,ys[1],height(x1)+.002),(x0,ys[1],height(x0)+.002),
                (x0+bevel,ys[0]+bevel,height(x0+bevel)+.009),(x1-bevel,ys[0]+bevel,height(x1-bevel)+.009),
                (x1-bevel,ys[1]-bevel,height(x1-bevel)+.009),(x0+bevel,ys[1]-bevel,height(x0+bevel)+.009)]
            tans=('927a56','8b7452','9a8260','8f7656','937d5e','9b835e','8e7754')
            self.mesh('Wood',vertices,[(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],rng.choice(tans))
            # Two inset dark hardwood pegs, not bright isolated bolt heads.
            for y in (near+.29,far-.29):
                x=(x0+x1)*.5
                r=.017+rng.random()*.005
                vs=[(x+r*cos(i*pi/4),y+r*sin(i*pi/4),height(x+r*cos(i*pi/4))+.010) for i in range(8)]
                self.mesh('DarkWood',vs,[tuple(range(8))],'5f533f')

    def deck(self,a,b,near=-2.5,far=3.1):
        self.floor(a,b,near,far,'8f7856')
        self.deck_skin(a,b,near,far)
        # Broad planks; seams are shallow, without thick black stripes.
        for k in range(ceil((b-a)/.36)):
            xx=a+k*.36;z=height(xx)
            self.beam('Wood',(xx,near,z-.12),(xx,far,z-.12),.10,['796a50','8c795a','82745c'][k%3])
        for yy in (near+.20,far-.20):
            self.beam('DarkWood',(a,yy,height(a)-.28),(b,yy,height(b)-.28),.14)
        for xx in (a+.24,b-.24):
            z=height(xx)
            for yy in (near+.32,far-.32):
                base_z=earth(xx,yy)-.12
                self.box('Stone',(xx,yy,base_z+.12),(.62,.58,.38),'7c8270')
                self.beam('DarkWood',(xx,yy,base_z),(xx,yy,z-.18),.16)
            self.beam('Wood',(xx,near+.32,earth(xx,near+.32)+.23),(xx,far-.32,z-.32),.08)
            self.beam('Wood',(xx,far-.32,earth(xx,far-.32)+.23),(xx,near+.32,z-.32),.08)
        # Fascia, bolts and bindings reinforce the board edges without changing
        # the continuous planted surface on which the authored route depends.
        for side,yy in ((-1,near),(1,far)):
            self.beam('DarkWood',(a,yy+side*.028,height(a)-.12),(b,yy+side*.028,height(b)-.12),.064,'5e5140')
            for k in range(max(1,ceil((b-a)/.72))):
                xx=min(b-.10,a+.24+k*.72); zz=height(xx)-.062
                self.box('DarkWood',(xx,yy+side*.100,zz),(.087,.036,.063),'454938')
        for xx in (a+.2,b-.2):
            self.beam('Wood',(xx,far,height(xx)),(xx,far,height(xx)+.92),.075)
            for k in range(3):
                zz=height(xx)+.42+k*.033
                self.box('Rope',(xx,far,zz),(.18,.18,.025),'998561')
        for h in (.45,.86):self.beam('Wood',(a+.2,far,height(a)+h),(b-.2,far,height(b)+h),.05)

    def roof(self,x,y,z,w,d,h=.9):
        # Thick split-shingle courses; closed roof with anchored ridge and rafter ends.
        for side in (-1,1):
            vs=[(x+sx*w*.5,y+side*t*d*.5,z+h*(1-t)+.09*t*t) for sx in (-1,1) for t in (0,1)]
            self.mesh('Wood',vs,[(0,2,3,1) if side>0 else (1,3,2,0)],'6b6751')
            for row in range(7):
                t0=row/7;t1=min(1.03,(row+1.18)/7)
                for k in range(ceil(w/.43)):
                    a=x-w/2+k*.43;b=min(x+w/2,a+.415)
                    zz=z+.035+(7-row)*.012
                    corners=[(a,y+side*t0*d/2,zz+h*(1-t0)+.09*t0*t0),(b,y+side*t0*d/2,zz+h*(1-t0)+.09*t0*t0),(b,y+side*t1*d/2,zz+h*(1-t1)+.09*t1*t1),(a,y+side*t1*d/2,zz+h*(1-t1)+.09*t1*t1)]
                    self.mesh('Wood',corners,[(0,1,2,3) if side>0 else (3,2,1,0)],['6f6c54','77735a','666852'][(k+row)%3])
            self.beam('DarkWood',(x-w*.5,y+side*d*.5,z+.07),(x+w*.5,y+side*d*.5,z+.07),.09)
            for k in range(ceil(w/.72)):
                xx=x-w*.5+k*.72
                self.beam('Wood',(xx,y,z+h-.12),(xx,y+side*(d*.5+.10),z-.02),.06)
        self.beam('DarkWood',(x-w*.5-.1,y,z+h+.10),(x+w*.5+.1,y,z+h+.10),.12)

    def hut(self,x,y,z,w,d,h,granary=False):
        self.box('Stone',(x,y,z-.32),(w+.5,d+.5,.64),'7f8876')
        self.box('Wood',(x,y,z+.03),(w,d,.14),'8b7d5c')
        for side in (-1,1):
            yy=y+side*d*.5
            for k in range(ceil(w/.32)):
                xx=x-w*.5+(k+.5)*w/ceil(w/.32)
                doorway=side<0 and abs(xx-x)<.65
                low=2.05 if doorway else 0.
                self.box('Wood',(xx,yy,z+(low+h)/2),(w/ceil(w/.32)-.012,.19,h-low),['8f8060','978665','8b7c5d'][k%3])
            if side<0:
                self.box('DarkWood',(x,yy+.14,z+1.0),(1.30,.10,2.0),'303e36')
                for sign in (-1,1):self.box('Wood',(x+sign*.72,yy+.03,z+1.0),(.26,.28,2.0),'685f49')
                self.beam('DarkWood',(x-.76,yy-.08,z+2.08),(x+.76,yy-.08,z+2.08),.08)
            for xx in (x-w*.5,x+w*.5):
                self.beam('DarkWood',(xx,yy,z-.02),(xx,yy,z+h+.06),.12)
            for zz in (.32,h-.2):self.beam('Wood',(x-w*.5,yy-.12,z+zz),(x+w*.5,yy-.12,z+zz),.07,'655e48')
        for side in (-1,1):
            xx=x+side*w*.5
            for k in range(ceil(d/.33)):
                yy=y-d*.5+(k+.5)*d/ceil(d/.33)
                low=1.1 if abs(yy-y)<.58 else h
                self.box('Wood',(xx,yy,z+low/2),(.19,d/ceil(d/.33)-.014,low),'8b7d5d')
                if low<h:
                    self.box('Wood',(xx,yy,z+(1.85+h)/2),(.19,d/ceil(d/.33)-.014,h-1.85),'8b7d5d')
                    self.box('DarkWood',(xx-side*.06,yy,z+1.47),(.08,d/ceil(d/.33),.74),'37453a')
            for j in range(6):self.beam('Wood',(xx+side*.11,y-.53+j*.21,z+1.10),(xx+side*.11,y-.53+j*.21,z+1.85),.022,'b0a17d')
            vertices=[(xx,y-d/2,z+h),(xx,y+d/2,z+h),(xx,y,z+h+.9)]
            self.mesh('Wood',vertices,[(0,1,2) if side>0 else (2,1,0)],'85795b')
            self.beam('DarkWood',vertices[0],vertices[2],.065);self.beam('DarkWood',vertices[2],vertices[1],.065)
        self.roof(x,y,z+h,w+.85,d+.90,.9)
        for k in range(3):self.box('Stone',(x,y-d*.5-.22-k*.27,z-.08-k*.14),(1.7,.48,.20),'909681')
        if granary:
            self.sacks(x-w*.40,y-d*.5-1.0,z-.1,6)
            # Raised shutters shade the vents while air passes through stored timber and grain.
            for sign in (-1,1):
                xx=x+sign*w*.5
                self.box('Wood',(xx+sign*.15,y,z+1.07),(.37,1.35,.09),'ab956d')
                for dy in (-.64,.64):
                    self.box('DarkWood',(xx+sign*.11,y+dy,z+1.48),(.14,.095,.86),'695e49')
                    self.beam('Wood',(xx+sign*.12,y+dy*.76,z+1.38),
                              (xx+sign*.57,y+dy*.76,z+1.75),.035,'a7956f')
                for j in range(6):
                    y0=y-.68+j*.227; y1=y0+.215
                    vs=[(xx+sign*a,b,z+h0) for a,h0 in ((.11,1.96),(.65,1.72)) for b in (y0,y1)]
                    self.mesh('Wood',vs,[(0,2,3,1) if sign==1 else (1,3,2,0)],('8f7e5e','9d8963','948263')[j%3])
                self.beam('DarkWood',(xx+sign*.65,y-.69,z+1.71),(xx+sign*.65,y+.69,z+1.71),.046,'76674e')
                self.beam('Wood',(xx+sign*.13,y-d*.47,z+h-.03),(xx+sign*.13,y+d*.47,z+h-.03),.077,'a28c68')
                for k in range(3):
                    half=.40-k*.105
                    self.box('DarkWood',(xx+sign*.105,y,z+h+.18+k*.104),(.038,half*2,.050),'555d4b')
            # One of the paired doors stands ajar, with its ledges and diagonal brace facing the approach.
            yy=y-d*.5-.15
            for k in range(4):
                x0=x-.59+.137*k; x1=x0+.127
                y0=yy-.060*k; y1=y0-.055
                vs=[(x0,y0,z+.12),(x1,y1,z+.12),(x1,y1,z+1.99),(x0,y0,z+1.99)]
                self.mesh('Wood',vs,[(0,1,2,3)],('8a7858','9a8663','93805b','a18d66')[k])
            for zz in (.39,1.67):
                self.beam('DarkWood',(x-.59,yy-.04,z+zz),(x-.055,yy-.27,z+zz),.045,'665a44')
            self.beam('Wood',(x-.56,yy-.055,z+.42),(x-.08,yy-.27,z+1.65),.038,'b09a70')


    def rock(self,center,size,seed,kind='Cliff'):
        x,y,z=center
        w,d,h=size
        rng=random.Random(seed)
        # Tilted beds break into overlapping blocks; each has a weathered cap and undercut seams.
        blocks=[(.02,.04,.81,.83,1.),(-.54,-.18,.42,.64,.64),(.54,-.14,.44,.58,.49)] if w>2. and not self.group.startswith('Pine_') else [(0.,0.,1.,1.,1.)]
        for ox,oy,rx,ry,rh in blocks:
            cx,cy=x+w*ox,y+d*oy
            base_z=z if ox==.02 or len(blocks)==1 else earth(cx,cy)-.23*h
            phase=rng.uniform(-pi,pi)
            n=22 if w>2. and rh==1. and not self.group.startswith('Pine_') else 14
            profiles=[(-.09,.85),(.08,.97),(.22,1.),(.31,.93),(.35,.93),(.38,.965),
                      (.51,.90),(.59,.82),(.62,.806),(.65,.83),(.79,.679),(.89,.48),(.95,.28)]
            if n==14:profiles=[profiles[j] for j in (0,1,3,5,7,9,10,12)]
            vs=[];fs=[]
            for row,(level,radius) in enumerate(profiles):
                for j in range(n):
                    a=j*2*pi/n
                    ridge=1.+.12*cos(3*a+phase)+.063*sin(5*a-phase)+.035*cos(7*a+.53*phase)
                    cut=1.-.19*max(0.,cos(2*a-.7*level+phase))**18
                    radial=radius*ridge*cut
                    dx=radial*cos(a);dy=radial*sin(a)
                    zz=level+.19*dx-.08*dy+.047*sin(3*a+phase)*radius+.04*cos(5*a-phase)*radius
                    vs.append((cx+w*rx*(dx+.12*level),cy+d*ry*(dy-.12*level),base_z+h*rh*zz))
                    if row:
                        k=row*n+j; kn=row*n+(j+1)%n
                        fs.append((k-n,kn-n,kn,k))
            pole=len(vs);vs.append((cx+.14*w*rx,cy-.15*d*ry,base_z+h*rh*.982))
            for j in range(n):
                k=(len(profiles)-1)*n+j;kn=(len(profiles)-1)*n+(j+1)%n
                fs.append((k,kn,pole))
            self.mesh('Outcrop',vs,fs,'777969')

    def sacks(self,x,y,z,count):
        # Heavy woven sacks sit on a flattened base and fold toward a cinched neck.
        palette=('8b8067','827b66','938974','857c64','8e826c','857f70')
        for k in range(count):
            cx=x+(k%3)*.62;cy=y+(k//3)*.53
            angle=(k*.79+x*.17)%(2*pi); phase=.9*k+.35
            def place(lx,ly,lz):
                lx=lx*(.94+.09*cos(phase)) + lz*lz*(.42*cos(phase)-.08)
                ly=ly*(1.+.08*sin(phase)) + lz*lz*.25*sin(phase+.73)
                return (cx+lx*cos(angle)-ly*sin(angle),cy+lx*sin(angle)+ly*cos(angle),z+lz*(.94+.105*sin(phase)))
            rows=[(.008,.24,.168),(.035,.34,.215),(.15,.362,.246),(.31,.343,.223),
                  (.43,.293,.192),(.505,.210,.143),(.557,.122,.091),(.577,.074,.060),
                  (.628,.071,.056),(.690,.122,.082),(.735,.137,.095)]
            vs=[];fs=[];n=24
            for row,(zz,wx,wy) in enumerate(rows):
                shoulder=max(0.,1.-abs(zz-.535)/.21)
                for j in range(n):
                    a=2*pi*j/n
                    ca,sa=cos(a),sin(a)
                    pleat=1.+shoulder*(.135*cos(6*a+phase+.75*zz)+.073*sin(3*a-phase))
                    bend=(zz/.68)**2
                    lx=(1. if ca>=0. else -1.)*abs(ca)**.83*wx*pleat+.095*bend
                    ly=(1. if sa>=0. else -1.)*abs(sa)**.80*wy*pleat+.054*bend
                    lip=.020*sin(4*a+phase) if row==len(rows)-1 else 0.
                    vs.append(place(lx,ly,zz+lip))
                    if row:
                        i=row*n+j;v=row*n+(j+1)%n
                        fs.append((i-n,v-n,v,i))
            # Fold the rim into the gathered mouth so its cloth edge has thickness.
            for j in range(n):
                a=2*pi*j/n
                vs.append(place(.101+.080*cos(a),.059+.054*sin(a),.654))
                q=(len(rows)-1)*n+j;v=(len(rows)-1)*n+(j+1)%n
                fs.append((q,v,v+n,q+n))
            fs.append(tuple(len(rows)*n+j for j in range(n)))
            self.mesh('Sack',vs,fs,palette[k%len(palette)])
            for h in (.592,.613):
                vs=[];fs=[]
                for j in range(14):
                    a=j*pi/7
                    for m in range(4):
                        b=m*pi*.5
                        vs.append(place(.071+(.083+.012*cos(b))*cos(a),.040+(.072+.012*cos(b))*sin(a),h+.012*sin(b)))
                        m1=(m+1)%4;j1=(j+1)%14
                        fs.append((j*4+m,j1*4+m,j1*4+m1,j*4+m1))
                self.mesh('Rope',vs,fs,'615d4f')
            for sign in (-1,1):
                a=place(.073,-.023,.592);b=place(.073+sign*.034,-.058,.558)
                self.beam('Rope',a,b,.012,'766950')
                self.beam('Rope',b,place(.073+sign*.061,-.11,.48),.009,'92836a')

    def yard_pad(self,x,y,w,d):
        corners=[(-w/2+.52,-d/2),(w/2-.46,-d/2),(w/2,-d/2+.48),(w/2,d/2-.41),
                 (w/2-.58,d/2),(-w/2+.40,d/2),(-w/2,d/2-.44),(-w/2,-d/2+.38)]
        rim=[(x+dx,y+dy) for dx,dy in corners]
        z=max(earth(xx,yy) for xx,yy in rim)+.12
        self.mesh('Earth',[(xx,yy,z) for xx,yy in rim]+[(xx,yy,earth(xx,yy)-.64) for xx,yy in rim],
                  [tuple(range(8))]+[(i,8+i,8+(i+1)%8,(i+1)%8) for i in range(8)],'9a9171')
        # Split fieldstones overlap in low, irregular courses on the visible retaining faces.
        rng=random.Random(round(x*19))
        palette=('807d69','969078','8c8872','a19a81','888771')
        for ia,ib in ((7,0),(0,1),(1,2),(2,3),(6,7)):
            ax,ay=rim[ia]; bx,by=rim[ib]
            dx,dy=bx-ax,by-ay
            run=(dx*dx+dy*dy)**.5
            ux,uy=dx/run,dy/run
            nx,ny=uy,-ux
            course=z
            bottom=min(earth(ax,ay),earth(bx,by),earth((ax+bx)*.5,(ay+by)*.5))-.46
            while course>bottom:
                h=rng.uniform(.26,.37)
                pos=0.
                while pos<run-.025:
                    tail=min(run,pos+rng.uniform(.53,1.06))
                    if run-tail<.26:tail=run
                    u,v=pos,tail
                    bevel=min(.085,(v-u)*.18)
                    outline=[(u+.007,course-h+.08),(u+bevel,course-h+.007),
                             (v-bevel,course-h+.016),(v-.008,course-h+.083),
                             (v-.018,course-.071),(v-bevel,course-.012),
                             (u+bevel,course-.009),(u+.014,course-.063)]
                    depth=rng.uniform(.085,.165)
                    vs=[]
                    for off in (depth,-.115):
                        for along,zz in outline:
                            vs.append((ax+ux*along+nx*off,ay+uy*along+ny*off,zz))
                    self.mesh('Stone',vs,[tuple(range(8))]+[(j,8+j,8+(j+1)%8,(j+1)%8) for j in range(8)],rng.choice(palette))
                    pos=tail
                course-=h
        # Stepping slabs link the central working aisle to the ground in front of the retaining bank.
        front=y-d*.5
        toe=earth(x,front-1.12)
        steps=max(1,ceil((z-toe)/.22))
        for j in range(steps):
            off=(steps-j-.5)*.32
            top=z-(steps-j)*((z-toe)/(steps+1))
            yy=front-off
            base_z=min(earth(x,yy)-.25,top-.16)
            self.box('Stone',(x,yy,(top+base_z)*.5),(1.13+.08*sin(j*2.7),.36,top-base_z),'938e74')
        return z

    def log(self,a,b,r):
        av,bv=Vector(a),Vector(b)
        axis=(bv-av).normalized()
        side=axis.cross(Vector((0,0,1))).normalized()
        up=axis.cross(side)
        ring=[side*cos(i*2*pi/10)+up*sin(i*2*pi/10) for i in range(10)]
        ends=[[tuple(p+v*r*scale) for v in ring] for p,scale in ((av,1.),(bv,.94))]
        self.mesh('DarkWood',ends[0]+ends[1],[(i,(i+1)%10,(i+1)%10+10,i+10) for i in range(10)],'71604b')
        for end,p,size in ((0,av,1.),(1,bv,.94)):
            inner=[tuple(p+v*(r*size*.68)+side*(r*.05)) for v in ring]
            faces=[(i,(i+1)%10,(i+1)%10+10,i+10) for i in range(10)]
            if end==0: faces=[tuple(reversed(face)) for face in faces]
            self.mesh('Wood',ends[end]+inner,faces,'b5a078')
            self.mesh('Wood',inner,[tuple(range(10)) if end else tuple(reversed(range(10)))],'997d57')

    def timber_stack(self,x,y,z,count):
        for dx in (-1.55,1.50):
            self.box('DarkWood',(x+dx,y,z+.11),(.29,2.45,.22),'665b47')
        r=.27
        for row in range(3):
            for j in range(count-row):
                yy=y+(j-(count-row-1)*.5)*r*2
                zz=z+.22+r+row*r*1.73
                self.log((x-2.14+.15*sin(j*1.8+row),yy,zz),(x+2.22+.22*cos(j+row*1.4),yy,zz),r)
        for dx in (-1.46,1.43):
            for sign in (-1,1):
                yy=y+sign*(count*.27+.04)
                self.beam('Wood',(x+dx,yy,z+.08),(x+dx,yy+sign*.10,z+.96),.063,'776849')

    def canvas_bay(self,x,y,z):
        ridge=z+3.36
        for dx in (-2.35,2.35):
            for dy,top in ((-1.23,z+2.50),(1.13,z+2.93)):
                self.beam('DarkWood',(x+dx,y+dy,z-.03),(x+dx,y+dy,top+.09),.075,'66604d')
                self.beam('Wood',(x+dx,y+dy,top-.62),(x+dx*.75,y+dy,top-.03),.046,'827556')
            self.beam('Wood',(x+dx,y-1.23,z+2.49),(x+dx,y+.27,ridge),.060)
            self.beam('Wood',(x+dx,y+.27,ridge),(x+dx,y+1.13,z+2.92),.060)
        self.beam('DarkWood',(x-2.50,y+.27,ridge),(x+2.50,y+.27,ridge),.064,'736851')
        # The two woven sheets have a ridge, soft bellies and a short hem.
        for s,(v0,v1,z0,z1) in enumerate(((-1.38,.27,z+2.51,ridge+.065),(.27,1.29,ridge+.065,z+2.94))):
            vs=[];fs=[]
            for col in range(9):
                u=col/8
                for row in range(4):
                    v=row/3
                    sag=sin(pi*u)*(.20*sin(pi*v)+(.11*(1-v) if s==0 else .09*v))
                    vs.append((x-2.48+4.96*u,y+v0+(v1-v0)*v,z0+(z1-z0)*v-sag))
                if col:
                    for row in range(3):
                        i=col*4+row
                        fs.append((i-4,i,i+1,i-3))
            self.mesh('DyedCloth',vs,fs,'71867b' if s==0 else '899685')
            if s==0:
                for col in range(8):
                    a,b=vs[4*col],vs[4*(col+1)]
                    self.mesh('DyedCloth',[a,b,(b[0],b[1],b[2]-.10),(a[0],a[1],a[2]-.10)],[(0,1,2,3)],'626f61')
        for dx in (-1.42,1.42):
            for sign in (-1,1):
                self.beam('DarkWood',(x+dx,y+sign*.52,z),(x+dx,y-sign*.29,z+.96),.083,'725f48')
        self.box('Wood',(x,y,z+.90),(3.65,.85,.15),'a18760')
        self.log((x-1.7,y,z+1.17),(x+1.83,y+.04,z+1.17),.20)
        for k in range(5):
            for j in range(3):
                length=2.65+.11*cos(k+j*1.7)
                self.box('Wood',(x-.25,y+1.84+j*.28,z+.07+.15*k),(length,.26,.12),
                         ('a58c66','968361','aa9671')[(k+j)%3])
            if k in (1,3):
                for dx in (-.88,.82):
                    self.box('DarkWood',(x+dx,y+2.12,z+.15*k+.15),(.09,.89,.05),'685c47')

    def windlass(self,x,y,z):
        # A standing wheel turns the winding shaft between two braced bents.
        for dy in (-.64,.64):
            yy=y+dy
            self.box('Wood',(x,yy,z+.10),(1.85,.28,.20),'8a7755')
            for sign in (-1,1):
                self.beam('DarkWood',(x+sign*.75,yy,z+.16),(x,yy,z+1.60),.115,'675c47')
            self.beam('Wood',(x-.45,yy,z+.75),(x+.45,yy,z+.75),.068,'817050')
        hub=z+1.46
        self.beam('DarkWood',(x,y-1.08,hub),(x,y+.85,hub),.135,'6b5842')
        self.beam('Wood',(x,y-.49,hub),(x,y+.49,hub),.27,'8c7957')
        for i in range(6):
            yy=y-.37+.121*i
            self.beam('Rope',(x,yy-.042,hub),(x,yy+.042,hub),.285,'9d8c66')
        front=y-.91
        n=12
        rim=[(x+1.13*cos(2*pi*i/n),front,hub+1.13*sin(2*pi*i/n)) for i in range(n)]
        for i in range(n):
            self.beam('Wood',rim[i],rim[(i+1)%n],.077,'9b8059')
            if i%2==0:
                self.beam('DarkWood',(x,front,hub),rim[i],.053,'665b46')
        self.beam('Wood',(rim[1][0],front+.04,rim[1][2]),(rim[1][0],front-.29,rim[1][2]),.065,'8c7350')

    def loading_yard(self,x,y,covered):
        z=self.yard_pad(x,y,11.6,5.65)
        if covered:
            self.canvas_bay(x+2.37,y+.05,z)
            self.timber_stack(x-2.82,y+.43,z,3)
        else:
            self.windlass(x-3.82,y+.04,z)
            # Inclined skid with one timber on it; the winding line ends at its sling.
            top=z+1.13
            for dy in (-1.35,1.35):
                self.beam('Wood',(x-1.52,y+dy,top),(x+1.62,y+dy,z+.10),.105,'8d7958')
                self.beam('DarkWood',(x-1.52,y+dy,z),(x-1.52,y+dy,top),.12,'655a48')
            self.log((x-.73,y-1.65,z+1.14),(x-.73,y+1.64,z+1.14),.20)
            self.beam('Rope',(x-3.82,y+.26,z+1.73),(x-.74,y,z+1.34),.036,'a89065')
            self.timber_stack(x+3.20,y+.71,z,3)

    def fence(self,a,b,y):
        for j in range(ceil((b-a)/.40)):
            xx=a+j*.40;z=earth(xx,y);h=1.8+.17*sin(j*1.7)
            self.beam('Wood',(xx,y,z-.12),(xx,y,z+h-.23),.13,'756b50')
            self.mesh('Wood',[(xx-.13,y-.13,z+h-.25),(xx+.13,y-.13,z+h-.25),(xx+.13,y+.13,z+h-.25),(xx-.13,y+.13,z+h-.25),(xx+.035,y,z+h)],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'8d7c59')
        for level in (.5,1.3):self.beam('DarkWood',(a,y-.16,earth(a,y)+level),(b,y-.16,earth(b,y)+level),.075)

g=Fort()
footprints=[]  # center, roof half spans, and exclusion margin for prop placement
# Grounded path and trestle landing surfaces exactly follow the gameplay height.
for i,s in enumerate(route):
    a,b=s['ax'],s['bx'];g.group=f'Route_{i:02d}'
    if i==len(route)-1:b+=6.
    if s['kind']!='scaffold':
        if s['kind']=='timber':
            g.floor(a,b,-2.5,3.1,'8f7856')
            g.deck_skin(a,b,-2.5,3.1)
            for xx in range(ceil(a/.42),ceil(b/.42)):
                x=xx*.42;g.beam('Wood',(x,-2.5,height(x)-.12),(x,3.1,height(x)-.12),.10,'807458')
        else:g.floor(a,b,-2.8,3.2,'a6a88d')
        for side in (-1,1):
            y=-2.8 if side<0 else 3.2
            g.mesh('Cliff',[(a,y,height(a)),(b,y,height(b)),(b,y,earth(b,y)-.2),(a,y,earth(a,y)-.2)],[(0,1,2,3)],'7f8a75')
    else:
        previous=route[max(0,i-1)]
        left=a-max(1.5,(a-previous['ax'])*.13)
        right=a+max(2.,(b-a)*.13)
        g.deck(left,right)
        if i+1==len(route) or route[i+1]['kind']!='scaffold':
            g.deck(b-(b-a)*.13-.2,b+2.1)

# Terrain is connected under every pier and beyond both shoulders.
for i,a in enumerate(range(-24,int(path.distance(120))+29,8)):
    g.group=f'Hillside_{i:03d}';vs=[];fs=[]
    ys=[-45,-25,-13,-6,-2.8,0,3.2,7,13,22,38,62]
    for row in range(9):
        x=a+row
        for y in ys:vs.append((x,y,earth(x,y)))
        if row:
            for j in range(len(ys)-1):
                p=row*len(ys)+j;fs.append((p-len(ys),p,p+1,p-len(ys)+1))
    g.mesh('Earth',vs,fs,'8d9880')

# Each phrase has a different arrangement: gate, trestles, stores, cabins, courtyard, exit.
for i,t in enumerate((3,12,22,36,42,51,57,68,74,82,88,94,104,115)):
    x=path.distance(t);y=[8.2,11.,7.,12.,8.8,7.8,11.,8.6,12.,9.,11.5,8.5,12.,8.][i]
    g.group=f'Cabin_{i:02d}'
    w=[5.4,4.2,3.6,6.2,4.4,5.8,4.1][i%7];d=4.+(i%3)*.55;z=earth(x,y)+.20
    footprints.append((x,y,w*.5+.44,d*.5+.47))
    # Toes follow the actual slope instead of the height of the building
    # centre. Strong silhouette with a rough masonry retaining course.
    for dx in (-1,1):
        for dy in (-1,1):
            xx=x+dx*(w*.5-.26); yy=y+dy*(d*.5-.27)
            bottom=min(earth(xx,yy)-.18,z-.36)
            top=z-.14
            g.box('Stone',(xx,yy,(bottom+top)*.5),(.86,.86,top-bottom),'767b6b')
    g.box('Earth',(x,y,z-.75),(w+1.66,d+1.62,1.4),'8a9178')
    g.hut(x,y,z,w,d,2.8+(i%3)*.18,i in (2,3,5,8,10))
    if i in (1,4,7,9,12):g.fence(x-w*.7,x+w*.7,y-d/2-1.1)

for i,t in enumerate((8.,31.,79.,113.)):
    x=path.distance(t);z=height(x);g.group=f'Gate_{i}'
    for yy in (-9.5,4.4):
        g.box('Stone',(x,yy,earth(x,yy)+.18),(.8,.8,.65),'7c8672')
        g.beam('DarkWood',(x,yy,earth(x,yy)),(x,yy,z+4.8),.25)
        g.beam('Wood',(x-1.25,yy,earth(x-1.25,yy)),(x,yy,z+2.2),.13)
    g.beam('DarkWood',(x,-9.5,z+4.5),(x,4.4,z+4.5),.24)
    # Crossbar, roof posts and triangulated braces keep the roof fastened
    # even where the road drops below the eastern gate foot.
    for yy in (-9.5,-6.1,-2.55,1.0,4.4):
        t=abs(yy+2.55)/7.55
        top=z+4.8+1.05*(1-t)+.09*t*t
        g.beam('DarkWood',(x,yy,z+4.44),(x,yy,top+.012),.10,'524b3b')
        g.beam('Wood',(x-.82,yy,top-.078),(x+.82,yy,top-.078),.054,'766246')
    g.roof(x,-2.55,z+4.8,2.4,15.1,1.05)
    for yy in (5.0,12.0):g.fence(x-2.6,x+2.6,yy)

for i,t in enumerate((17.,28.,38.,50.,61.,98.,109.)):
    x=path.distance(t);g.group=f'Watchpost_{i}';y=6.2;z=earth(x,y)+3.1
    footprints.append((x,y,2.0,1.95))
    g.box('Wood',(x,y,z),(3.4,3.2,.24),'8d7c58')
    for offset in (-1.45,1.45):
        zz0=earth(x+offset,y-1.35)-.14
        zz1=earth(x+offset,y+1.35)-.14
        g.box('Stone',(x+offset,y-1.35,zz0+.15),(.57,.62,.30),'777b6a')
        g.box('Stone',(x+offset,y+1.35,zz1+.15),(.57,.62,.30),'777b6a')
        for yy in (-1.35,1.35):
            g.beam('Wood',(x+offset,y+yy,z+1.58),(x+offset,y+yy*.62,z+2.22),.059,'75664e')
        g.beam('DarkWood',(x+offset,y-1.44,z+2.14),(x+offset,y+1.44,z+2.14),.082)
        g.beam('Wood',(x+offset,y,z+2.13),(x+offset,y,z+2.94),.069,'756448')
    for xx in (-1.45,1.45):
        for yy in (-1.35,1.35):
            bottom=earth(x+xx,y+yy)
            g.beam('DarkWood',(x+xx,y+yy,bottom),(x+xx,y+yy,z+2.2),.13)
    for yy in (-1.35,1.35):
        g.beam('Wood',(x-1.45,y+yy,earth(x-1.45,y+yy)),(x+1.45,y+yy,z),.09)
        if yy>0:
            for h in (.45,.9):g.beam('Wood',(x-1.45,y+yy,z+h),(x+1.45,y+yy,z+h),.06)
    g.roof(x,y,z+2.2,4.0,3.9,.75)
    # An open approach climbs to a rail opening instead of terminating at
    # a wall. The two timber strings descend to a separate stone footing.
    plan=((-.49,3.64,'open'),(.58,3.66,'screen'),(-.51,3.64,'open'),
          (.58,3.67,'shutter'),(-.47,3.63,'screen'),(.55,3.66,'shutter'),
          (-.51,3.65,'open'))
    rung_centre,front,style=plan[i]
    start=earth(x+rung_centre,front);foot=start-.13
    width=.89
    post_positions=(rung_centre-width/2,rung_centre+width/2)
    g.group=f'WatchAccess_{i}'
    g.box('Stone',(x+rung_centre,front+.10,foot+.015),(width+.35,.48,.71),'858a77')
    base_z=foot+.323
    for xx in post_positions:
        g.beam('DarkWood',(x+xx,front+.08,base_z),(x+xx,4.83,z+.36),.068,'5c5340')
        g.beam('Wood',(x+xx,4.61,z-.09),(x+xx,4.84,z-.09),.082,'7f7154')
    steps=max(8,ceil((z+.10-base_z)/.235))
    for k in range(1,steps+1):
        t=k/(steps+1); yy=front+.08+(4.83-front-.08)*t
        zz=base_z+(z+.36-base_z)*t
        g.box('Wood',(x+rung_centre,yy,zz),(width+.06,.16,.066),('95835e','827253','887b5e')[k%3])
    # Front railing has a real gap on the top of the stair; one angled rail
    # continues along the edge. The original rear bracing remains visible.
    for lo,hi in ((-1.45,post_positions[0]-.035),(post_positions[1]+.035,1.45)):
        for hz in (.43,.86):g.beam('Wood',(x+lo,4.63,z+hz),(x+hi,4.63,z+hz),.056,'7d7254')
    g.beam('Wood',(x+post_positions[1],front+.19,base_z+.55),(x+post_positions[1],4.64,z+.86),.056,'827456')
    g.group=f'WatchShelter_{i}'
    if style=='screen':
        # Open slats shelter the bench without closing the silhouette.
        for sx in (-1,1):
            xx=x+sx*1.39
            g.beam('Wood',(xx,5.09,z+1.07),(xx,7.48,z+1.07),.061)
            g.beam('Wood',(xx,5.09,z+1.97),(xx,7.48,z+1.97),.061)
            for k in range(9):
                yy=5.21+.269*k
                g.box('Wood',(xx,yy,z+1.50),(.10,.058,.91),'8f8163' if k%3 else '9d8c69')
        g.box('Wood',(x,7.26,z+.43),(1.97,.34,.14),'9b8761')
        for dx in (-.81,.81):
            g.box('DarkWood',(x+dx,7.26,z+.24),(.14,.32,.34),'685b44')
    elif style=='shutter':
        # The late towers have rear windbreaks and a hinged half shutter.
        for k in range(12):
            xx=x-1.29+k*.235
            g.box('Wood',(xx,7.48,z+1.04),(.220,.103,1.81),('726953','878062','817257')[k%3])
        for h in (.45,1.55):
            g.beam('DarkWood',(x-1.36,7.39,z+h),(x+1.36,7.39,z+h),.052,'5b5544')
        for k in range(7):
            yy=5.73+k*.25
            g.box('Wood',(x+1.39,yy,z+.61),(.102,.230,.94),('96815f','857455')[k%2])
        for yy in (5.71,7.23):
            g.beam('Wood',(x+1.38,yy,z+.12),(x+1.38,yy,z+1.18),.057,'665841')
    else:
        # Open stations frame the valley; use the signal shelf, not an extra
        # bulky wall, to give the lookout a readable function.
        g.box('Wood',(x-.91,7.19,z+.68),(.86,.41,.103),'9f8c66')
        for xx in (x-1.20,x-.65):
            g.beam('Wood',(xx,7.42,z+.31),(xx,7.06,z+.63),.058,'72644b')
        g.box('DarkWood',(x-.91,7.19,z+.83),(.48,.25,.205),'5f573f')
        g.box('Wood',(x-.91,7.19,z+.96),(.51,.27,.060),'a09067')

# The repair crews unload at the trestles and dress spare timbers beside the upper road.
for name,t,y,covered in (('CableLanding',25.00,9.8,False),('SawyersBench',85.55,10.0,True)):
    x=path.distance(t)
    g.group=name
    g.loading_yard(x,y,covered)
    footprints.append((x,y,5.8,2.83))

for i,t in enumerate(range(0,122,3)):
    x=path.distance(t)+1.5;y=7.5+(i%4)*2.1;g.group=f'Pine_{i:02d}'
    # Preserve staggered depth, but never plant a primary pine through an eave.
    for _ in range(6):
        if not any(abs(x-a)<w+2.15 and abs(y-b)<d+1.65 for a,b,w,d in footprints): break
        y+=1.85
    if not any(abs(x-a)<w+2.15 and abs(y-b)<d+1.65 for a,b,w,d in footprints):
        g.pine(x,y,earth(x,y),310+i)
    if i%3==0:
        g.rock((x-4,y+4,earth(x-4,y+4)-.3),(3.3,3.0,2.4),600+i)
    if i%3==1:
        g.group=f'NearRock_{i:02d}';g.rock((x,-5.4,earth(x,-5.4)-.25),(2.8,2.0,1.6),700+i)
        # Broken scree and low juniper grow into the foot of the same outcrop.
        for j,(dx,dy,r,h) in enumerate(((-1.4,.9,.74,.58),(1.3,.25,.95,.62),(2.2,-.3,.52,.34))):
            xx=x+dx;yy=-5.4+dy;zz=earth(xx,yy)
            g.rock((xx,yy,zz-.12),(r,r*.62,h),1300+3*i+j)
        for dx,dy in ((1.1,.9),(1.7,.6),(-1.5,.7)):
            xx=x+dx;yy=-5.4+dy;zz=earth(xx,yy)
            g.trunk([(xx,yy,zz-.12),(xx+.18,yy+.04,zz+.30),(xx+.48,yy+.02,zz+.46)],[.045,.022,.004])
            g.foliage((xx+.35,yy,zz+.37),1.30,.61,dx)
    if i%2==0:
        # Keep both rock and rooted shrub stamp together and clear of the
        # steps to the selected lookouts (61 s, 109 s).
        dx=4.9 if i in (20,36) else 0.
        g.group=f'ShoulderRock_{i:02d}';g.rock((x+3.+dx,4.7,earth(x+3.+dx,4.7)-.3),(2.3,1.7,1.65),900+i)
        for k in range(3):
            xx=x+2+dx+k*.7;yy=5.8;zz=earth(xx,yy)
            g.trunk([(xx,yy,zz),(xx+.15,yy,zz+.35),(xx+.4,yy+.1,zz+.7)],[.06,.035,.005])
            g.foliage((xx+.3,yy+.1,zz+.6),1.4,.8,k*.7)

for i,t in enumerate((6.,20.,43.,66.,85.,117.)):
    # At the upper work yard the sacks stand clear of the fractured rock at the foot of its steps.
    x=path.distance(t)- (1.56 if i==4 else 0.);y=3.43 if i==4 else 3.4
    g.group=f'TrackedGrain_{i}';g.sacks(x,y,earth(x,y),3+i%3)

# Groups of pines over the first shoulder separate the stockade from the
# distant ridges. Their feet follow the same hillside as the near cabins.
for i,t in enumerate((6.,17.,28.,40.,53.,65.,71.,85.,101.,115.)):
    x=path.distance(t);g.group=f'HighGrove_{i:02d}'
    for j,(dx,yy) in enumerate(((-3.6,23.),(0.,26.),(3.1,24.4),(5.5,29.))):
        g.pine(x+dx,yy,earth(x+dx,yy)-.20,1700+i*4+j)

for i,x in enumerate(range(-45,int(path.distance(120))+80,46)):
    g.group=f'Ridge_{i:02d}'
    g.mountain((x,65.,height(x)-8),(48,28,22+(i%3)*6),110+i)
    g.mountain((x+14,110.,height(x)-9),(60,34,34),230+i)

path.save_route()
# Distant silhouettes continue around the outside of the switchbacks.
for i,s in enumerate(range(-25,int(path.distance(120))+55,54)):
    x,y,_=path.at(s,-78.)
    g.group=f'OuterRidge_{i:02d}'
    g.mountain((x,y,height(s)-11),(50,33,29+(i%3)*6),1400+i)
for i,s in enumerate((-70.,path.distance(120)+65.)):
    for k,offset in enumerate((-65.,0.,65.)):
        x,y,_=path.at(s,offset);g.group=f'ValleyEnd_{i}_{k}'
        g.mountain((x,y,height(s)-12),(52,42,38),1500+i*10+k)
source={name:list(vs) for name,(vs,_,_) in g.groups.items()}
centers={}
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0];bounds=centers.setdefault(prefix,[float('inf'),-float('inf')])
    bounds[0]=min(bounds[0],min(v[0] for v in vs));bounds[1]=max(bounds[1],max(v[0] for v in vs))
for name,(vs,_,_) in g.groups.items():
    prefix=name.split('__')[0];anchor=sum(centers[prefix])*.5
    if prefix.startswith(('WatchAccess_','WatchShelter_')):
        anchor=path.distance((17.,28.,38.,50.,61.,98.,109.)[int(prefix.rsplit('_',1)[1])])
    px,py,angle=path.at(anchor)
    if prefix.startswith(('OuterRidge_','ValleyEnd_')):continue
    for i,(x,y,z) in enumerate(vs):
        if prefix.startswith(('Route_','Hillside_')):xx,yy,_=path.at(x,y)
        else:xx=px+(x-anchor)*cos(angle)-y*sin(angle);yy=py+(x-anchor)*sin(angle)+y*cos(angle)
        vs[i]=(xx,yy,z)

mat=bpy.data.materials.new('木寨 · 木褐岩灰墨绿');mat.use_nodes=True
bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink';mat.node_tree.links.new(attr.outputs['Color'],bs.inputs['Base Color']);bs.inputs['Roughness'].default_value=1.
for name,(vs,fs,colors) in g.groups.items():
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Surface');kind=name.split('__')[1]
    natural_rock=kind=='Outcrop'
    if natural_rock:mesh.set_sharp_from_angle(angle=.62)
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=natural_rock or kind in ('Distant','Sack')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        face=tuple(poly.vertices);normal=(Vector(source[name][face[1]])-Vector(source[name][face[0]])).cross(Vector(source[name][face[2]])-Vector(source[name][face[0]]))
        axis=max(range(3),key=lambda k:abs(normal[k]))
        for li in poly.loop_indices:
            vertex=mesh.loops[li].vertex_index;p=source[name][vertex]
            if natural_rock:
                # Continuous tilted bedding crosses the blocks; muted lichen catches their upper faces.
                x,y,z=p
                bedding=sin(z*22.+x*1.62+y*.94+.61*sin(x*2.56)+.64*cos(y*1.74))
                pore=.5+.5*sin(x*7.3+y*6.7+z*4.6)*cos(y*4.9-x*3.2+z*7.1)
                seam=max(0.,bedding)**4
                fleck=max(0.,pore-.30)*max(0.,poly.normal.z)*.17
                rgb=(.48,.49,.44)
                ink.data[li].color_srgb=tuple(v*(.98-.22*seam+.09*pore)+fleck*c for v,c in zip(rgb,(.81,.86,.63)))+(1.,)
            else:ink.data[li].color_srgb=rgba
            if kind=='Sack':
                ring=(vertex%288)//24;j=vertex%24
                seam=any(v%24==23 for v in face) and any(v%24==0 for v in face)
                levels=(.008,.035,.15,.31,.43,.505,.557,.577,.628,.690,.735,.654)
                uv.data[li].uv=(1. if seam and j==0 else j/24.,levels[ring]/.735)
            elif kind=='Foliage':uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][vertex%4]
            else:uv.data[li].uv=((p[0] if axis!=0 else p[1])*.32,(p[2] if axis!=2 else p[1])*.28)
from ink_surface_blender import assign
for ob in bpy.data.objects:
    if ob.type=='MESH': assign(ob,ob.name.split('__')[-1].split('.')[0])
bpy.context.scene.name='木栅听风 · 山门栈台粮寨'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'山寨_完整木寨.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/stockade_fort.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('STOCKADE_FORT',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',flush=True)
