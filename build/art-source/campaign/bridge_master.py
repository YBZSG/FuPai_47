"""Bridge art pass: structural joinery, layered eaves, terraces and river craft.
This remains a work in progress until the game-camera review passes.
"""
import sys
from pathlib import Path
from math import sin,cos,pi
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_sets as sets
import bmesh
from mathutils import Vector

class DetailedGeometry(sets.Geometry):
    def box(self,kind,center,size,color=None):
        if kind not in ('Stone','Wall','Wood') or min(size)<.15:
            return super().box(kind,center,size,color)
        bm=bmesh.new()
        bmesh.ops.create_cube(bm,size=1.)
        for vertex in bm.verts:
            vertex.co=Vector(tuple(center[k]+vertex.co[k]*size[k] for k in range(3)))
        bmesh.ops.bevel(bm,geom=list(bm.edges),offset=min(.035,min(size)*.08),segments=2,affect='EDGES')
        bm.verts.ensure_lookup_table();bm.verts.index_update()
        self.mesh(kind,[tuple(v.co) for v in bm.verts],[tuple(v.index for v in f.verts) for f in bm.faces],color)
        bm.free()
    def beam(self,kind,a,b,r=.06,color=None):
        av=Vector(a);bv=Vector(b)
        if (bv-av).length_squared < 1e-12: return
        d=(bv-av).normalized()
        t=Vector((0,0,1)) if abs(d.z)<.9 else Vector((1,0,0))
        u=d.cross(t).normalized()*r;v=d.cross(u).normalized()*r
        profile=[(-.72,-1),(.72,-1),(1,-.72),(1,.72),(.72,1),(-.72,1),(-1,.72),(-1,-.72)]
        vs=[tuple(p+u*i+v*j) for p in (av,bv) for i,j in profile]
        fs=[tuple(reversed(range(8))),tuple(range(8,16))]+[(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)]
        self.mesh(kind,vs,fs,color)
    def roof(self,x,y,z,w,d,h=1.):
        # Convex tile courses carry the silhouette and light; texture supplies ink patina.
        vs=[];fs=[]
        for i in range(3):
            for j in range(17):
                t=(j-8)/8
                vs.append((x+(i-1)*w/2,y+t*d/2,z+h*(1-abs(t))+.16*abs(t)**5+.07*(i-1)**2))
                if i and j:fs.append(((i-1)*17+j-1,i*17+j-1,i*17+j,(i-1)*17+j))
        self.mesh('Roof',vs,fs,'465d59')
        self.beam('DarkWood',(x-w/2,y,z+h+.025),(x+w/2,y,z+h+.025),.085)
        count=max(3,int(w/.25))
        for side in (-1,1):
            for k in range(count+1):
                xx=x-w/2+w*k/count
                vs=[];fs=[]
                for row in range(13):
                    t=1.02*row/12
                    zz=z+h*(1-min(1,t))+.16*min(1,t)**5+.07*((xx-x)/(w*.5))**2
                    for j in range(7):
                        a=j*pi/6
                        vs.append((xx+.076*cos(a),y+side*t*d/2,zz+.064*sin(a)))
                        if row and j:
                            face=((row-1)*7+j-1,(row-1)*7+j,row*7+j,row*7+j-1)
                            fs.append(tuple(reversed(face)) if side>0 else face)
                self.mesh('Roof',vs,fs,['5b7068','60756c','566b63'][(k+int(abs(x)))%3])
            self.beam('DarkWood',(x-w/2,y+side*d/2,z+.16),(x+w/2,y+side*d/2,z+.16),.055)
            # Visible under-eave rafter ends and continuous fascia.
            for k in range(int(w/.35)+1):
                xx=x-w/2+k*.35
                self.beam('Wood',(xx,y+side*(d/2-.42),z-.03),(xx,y+side*(d/2+.03),z+.07),.027,'817056')
        # Curled ridge tips are joined segments, with no unattached ornaments.
        for side in (-1,1):
            last=(x+side*w/2,y,z+h+.05)
            for i in range(5):
                p=(x+side*(w/2+.06*i),y,z+h+.05+.025*i*i)
                self.beam('DarkWood',last,p,.035)
                last=p
    def house(self,x,y,floor,w=4.2,d=3.2,h=2.6,open_front=False):
        # A room enclosed by thick walls. The grain store has a cargo doorway,
        # not missing side walls or a roof floating above an empty stage.
        self.box('Stone',(x,y,floor-.18),(w+.30,d+.30,.36),'7d8b80')
        self.box('Wood',(x,y,floor+.035),(w-.24,d-.24,.07),'756b53')
        door_w=min(2.5,w*.34) if open_front else 1.06
        door_h=min(2.45 if open_front else 2.08,h-.34)
        window_w=min(1.06,w*.18)
        window_lo=.92;window_hi=min(1.95,h-.40)
        for side in (-1,1):
            yy=y+side*d/2
            holes=[(-door_w/2,door_w/2,.07,door_h,'door')] if side<0 else []
            for sign in (-1,1):
                cx=sign*w*.32
                holes.append((cx-window_w/2,cx+window_w/2,window_lo,window_hi,'window'))
            cursor=-w/2
            for left,right,low,high,opening in sorted(holes):
                self.box('Wall',(x+(cursor+left)/2,yy,floor+h/2),(left-cursor,.26,h))
                if low>0:self.box('Wall',(x+(left+right)/2,yy,floor+low/2),(right-left,.26,low))
                self.box('Wall',(x+(left+right)/2,yy,floor+(high+h)/2),(right-left,.26,h-high))
                for xx in (x+left,x+right):self.beam('DarkWood',(xx,yy+side*.15,floor+low),(xx,yy+side*.15,floor+high),.042)
                for zz in (low,high):self.beam('Wood',(x+left,yy+side*.15,floor+zz),(x+right,yy+side*.15,floor+zz),.044,'79694e')
                if opening=='window':
                    self.box('DarkWood',(x+(left+right)/2,yy-side*.09,floor+(low+high)/2),(right-left,.035,high-low),'263c38')
                    self.box('Stone',(x+(left+right)/2,yy+side*.15,floor+low-.06),(right-left+.16,.42,.12),'8a9685')
                    for k in range(1,6):
                        xx=x+left+(right-left)*k/6
                        self.beam('Wood',(xx,yy-side*.025,floor+low),(xx,yy-side*.025,floor+high),.017,'9b9378')
                    for k in range(1,4):
                        zz=floor+low+(high-low)*k/4
                        self.beam('Wood',(x+left,yy-side*.025,zz),(x+right,yy-side*.025,zz),.017,'9b9378')
                elif not open_front:
                    for sign in (-1,1):
                        self.box('Wood',(x+sign*door_w*.25,yy+.035,floor+door_h*.5),(door_w*.48,.085,door_h-.10),'62563f')
                        for zz in (.34,1.38,door_h-.18):self.beam('DarkWood',(x+sign*door_w*.25-door_w*.20,yy-.025,floor+zz),(x+sign*door_w*.25+door_w*.20,yy-.025,floor+zz),.024)
                        self.ellipsoid('DarkWood',(x+sign*.105,yy-.065,floor+.97),(.025,.027,.035))
                else:
                    # The folded leaves remain attached to their jambs.
                    for sign in (-1,1):
                        self.box('Wood',(x+sign*(door_w*.5+.14),yy+.18,floor+door_h*.5),(.25,.48,door_h-.10),'62563f')
                cursor=right
            self.box('Wall',(x+(cursor+w/2)/2,yy,floor+h/2),(w/2-cursor,.26,h))
            self.beam('DarkWood',(x-w/2,yy,floor+h-.12),(x+w/2,yy,floor+h-.12),.095)
        # The side walls have actual recessed ventilation windows, not open bays.
        for side in (-1,1):
            xx=x+side*w/2
            for sign in (-1,1):self.box('Wall',(xx,y+sign*(d*.25+.29),floor+h/2),(.26,d*.5-.58,h))
            self.box('Wall',(xx,y,floor+.51),(.26,1.16,1.02))
            self.box('Wall',(xx,y,floor+(1.86+h)/2),(.26,1.16,h-1.86))
            self.box('DarkWood',(xx-side*.085,y,floor+1.44),(.035,1.15,.83),'263c38')
            for k in range(6):
                yy=y-.49+k*.196
                self.beam('Wood',(xx-side*.015,yy,floor+1.04),(xx-side*.015,yy,floor+1.84),.019,'8d8972')
            for zz in (1.02,1.44,1.86):self.beam('Wood',(xx+side*.14,y-.59,floor+zz),(xx+side*.14,y+.59,floor+zz),.034)
            self.beam('DarkWood',(xx,y-d/2,floor+h-.12),(xx,y+d/2,floor+h-.12),.09)
            for sy in (-1,1):
                self.beam('DarkWood',(xx,y+sy*d/2,floor),(xx,y+sy*d/2,floor+h),.085)
                self.box('Stone',(xx,y+sy*d/2,floor+.12),(.30,.30,.24),'88917e')
        if open_front:
            self.box('Wall',(x,y+d*.20,floor+h*.44),(w-.24,.20,h*.88),'929d89')
            for xx in (x-w*.27,x+w*.27):
                for zz in (.45,1.12):self.box('Wood',(xx,y,floor+zz),(w*.26,1.15,.10),'75674a')
                for sy in (-.50,.50):
                    for sx in (-w*.11,w*.11):self.beam('DarkWood',(xx+sx,y+sy,floor),(xx+sx,y+sy,floor+1.5),.045)
                for row in range(2):
                    for col in range(3):self.ellipsoid('Sack',(xx+(col-1)*.38,y-.1,floor+.67+row*.62),(.22,.28,.19))
        for k in range(3):self.box('Stone',(x,y-d/2-.23-k*.22,floor-.065-k*.11),(door_w+.36,.44,.17),'8f9786')
        pitch=.80 if w<5 else 1.12
        self.roof(x,y,floor+h,w+.75,d+.90,pitch)
        # Gables close the volume below the pitched roof.
        for side in (-1,1):
            xx=x+side*w/2
            vs=[(xx+thickness,y+sy*d/2,floor+h) for thickness in (-.13,.13) for sy in (-1,1)]
            vs.extend([(xx-.13,y,floor+h+pitch),(xx+.13,y,floor+h+pitch)])
            self.mesh('Wall',vs,[(4,1,0),(5,2,3),(1,3,2,0),(4,5,3,1),(0,2,5,4)],'c6c2a9')
            self.beam('DarkWood',(xx,y-d/2,floor+h),(xx,y,floor+h+pitch),.045)
            self.beam('DarkWood',(xx,y,floor+h+pitch),(xx,y+d/2,floor+h),.045)
        for xx in (x-w*.48,x,x+w*.48):
            # Two offset bracket layers break the blunt roof-wall intersection.
            for k in range(2):
                zz=floor+h-.24+k*.105
                self.beam('Wood',(xx-.22-k*.05,y-d/2-.10,zz),(xx+.22+k*.05,y-d/2-.10,zz),.036,'7f6f51')
                self.beam('Wood',(xx,y-d/2+.10,zz+.04),(xx,y-d/2-.28-k*.06,zz+.04),.033,'8c795a')
        for side in (-1,1):
            # Mortar joints remain broad and sparse, concentrated at the plinth.
            for row in range(3):
                for k in range(int(w/.65)):
                    xx=x-w/2+.35+k*.65+(.22 if row%2 else 0.)
                    if side==-1 and row==2 and abs(xx-x)<door_w/2+.30:continue
                    self.box('Stone',(xx,y+side*d/2,floor-.24+row*.19),(.60,.24,.16),['858b7b','9b9d85','a5a58b'][(k+row)%3])
        if int(x)%3==0:
            self.lantern(x+w*.26,y-d/2-.3,floor+h-1.0)
        if int(x)%4==0 and not open_front:
            self.roof(x-w*.1,y-d/2-.62,floor+1.83,w*.65,1.45,.25)
            for side in (-1,1):self.beam('Wood',(x-w*.1+side*w*.28,y-d/2-1.18,floor),(x-w*.1+side*w*.28,y-d/2-1.18,floor+1.9),.042)
    def boat(self,x,y,z):
        vs=[];fs=[]
        for h,wide in [(0,.53),(.22,.83),(.43,.95)]:
            for a,b in [(-2.35,0),(-1.65,-wide),(1.45,-wide),(2.35,0),(1.45,wide),(-1.65,wide)]:vs.append((x+a,y+b,z+h))
        fs=[tuple(reversed(range(6)))]+[(j*6+i,j*6+(i+1)%6,(j+1)*6+(i+1)%6,(j+1)*6+i) for j in range(2) for i in range(6)]
        self.mesh('Wood',vs,fs,'74604a')
        for i in range(6):self.beam('DarkWood',vs[12+i],vs[12+(i+1)%6],.035)
        for k in range(10):self.beam('Wood',(x-1.5+k*.30,y-.75,z+.22),(x-1.5+k*.30,y+.75,z+.22),.055,'8c7a59')
        # Barrel awning, with visible bamboo ribs and open ends.
        vs=[];fs=[]
        for j in range(9):
            xx=x-1.15+j*.26
            for k in range(13):
                a=k*pi/12;vs.append((xx,y+.78*cos(a),z+.42+.90*sin(a)))
                if j and k:fs.append(((j-1)*13+k-1,(j-1)*13+k,j*13+k,j*13+k-1))
            if j%2==0:
                for k in range(12):self.beam('Rope',vs[j*13+k],vs[j*13+k+1],.014,'a48f65')
        self.mesh('Sack',vs,fs,'a08d66')
        self.beam('Wood',(x+1.2,y-.5,z+.63),(x+3.0,y-2.0,z-.18),.03)
        self.ellipsoid('Sack',(x+1.38,y+.1,z+.55),(.30,.27,.23))

sets.Geometry=DetailedGeometry
if __name__=='__main__':sets.build(1)
