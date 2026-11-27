"""夜城：连续街地、屋脊落点、院墙、楼阁。坐标沿用谱面路线。"""
import sys, json, random
from pathlib import Path
from math import sin, cos, pi
import bpy

P = Path(__file__).resolve().parent
sys.path.insert(0, str(P))
from bridge_master import DetailedGeometry
import build_sets as base

street = -11.6


class NightGeometry(DetailedGeometry):
    def __init__(self):
        super().__init__()
        self.lamps=[]

    def roof(self, x, y, z, w, d, h=.8):
        # A flat, tangible ridge at z+h. Tile ends, not a uniform wire grid.
        vs, fs = [], []
        for i in range(9):
            xx = x + (i/8-.5)*w
            tip = max(0., abs(i/8-.5)*2-.84)**2*4
            for j in range(17):
                t = (j-8)/8
                vs.append((xx, y+t*d/2, z+h*(1-abs(t))+.15*abs(t)**4+tip*t*t))
                if i and j:
                    q = i*17+j
                    fs.append((q-1, q, q-17, q-18))
        self.mesh('Roof', vs, fs, '405558')
        self.box('Roof', (x,y,z+h-.035), (w,.18,.07), '53676a')
        detailed=self.group.startswith(('LandingHouse','NearRoof','CourtyardHall'))
        if detailed:
            cols=max(5,int(w/.24)); rows=max(3,int(d/2/.42))
            for side in (-1,1):
                for col in range(cols):
                    xx=x-w/2+(col+.5)*w/cols
                    for row in range(rows):
                        v=[];f=[]
                        for k in (0,1):
                            t=.025+(row+k*1.08)*.975/rows
                            for a in range(6):
                                an=a*pi/5
                                v.append((xx+.11*cos(an),y+side*t*d/2,z+h*(1-min(t,1))+.15*min(t,1)**4+.045*sin(an)+.012))
                                if k and a:f.append((a-1,a,a+6,a+5))
                        self.mesh('Roof',v,[tuple(reversed(face)) for face in f] if side>0 else f,'40545b')
        for side in (-1,1):
            self.beam('DarkWood',(x-w/2,y+side*d/2,z+.10),(x+w/2,y+side*d/2,z+.10),.075,'293d42')
            count = int(w/.24)
            for k in range(count+1):
                xx=x-w/2+w*k/count
                v=[]; f=[]
                for row in (0,1):
                    for a in range(7):
                        angle=a*pi/6
                        v.append((xx+.093*cos(angle),y+side*(d/2-.22+.29*row),z+.17+.07*sin(angle)))
                        if row and a:f.append((a-1,a,a+7,a+6))
                self.mesh('Roof',v,[tuple(reversed(face)) for face in f] if side>0 else f,'52676b')
                if k%2==0:
                    self.beam('Wood',(xx,y+side*(d/2-.55),z-.12),(xx,y+side*d/2,z+.04),.034,'5c5b51')
            if not detailed:
                for k in range(3):
                    xx=x-w/2+w*(k+.35)/3
                    self.beam('Roof',(xx,y+side*d*.15,z+h*.70+.015),(xx,y+side*d*.43,z+h*.14+.10),.009,'4b6267')

    def window(self,x,y,z,w=.95,h=1.05,lit=False):
        if lit and not self.group.startswith('FarTown'):self.lamps.append([x,z,-y,2.8])
        self.box('Lantern' if lit else 'DarkWood',(x,y,z),(w,.055,h),'b99a68' if lit else '273b43')
        for sx in (-1,1):
            self.beam('DarkWood',(x+sx*w/2,y-.04,z-h/2),(x+sx*w/2,y-.04,z+h/2),.043,'354447')
        for zz in (-h/2,h/2):self.beam('Wood',(x-w/2,y-.045,z+zz),(x+w/2,y-.045,z+zz),.038,'626657')
        for k in range(1,5):
            self.beam('DarkWood',(x-w/2+w*k/5,y-.06,z-h/2),(x-w/2+w*k/5,y-.06,z+h/2),.012,'3b4845')
        for zz in (-.18,.18):self.beam('DarkWood',(x-w/2,y-.065,z+zz),(x+w/2,y-.065,z+zz),.018,'3b4845')

    def moon_window(self,y,z,width=4.18,height=4.7):
        # A real opening through the wall, so courtyard depth survives camera turns.
        radius=1.28; center=z+2.3
        outer=[];inner=[]
        for i in range(48):
            a=i*2*pi/48;dx=cos(a);dz=sin(a)
            extent=min(width*.5/max(abs(dx),1e-8),(height-2.3 if dz>0 else 2.3)/max(abs(dz),1e-8))
            outer.append((dx*extent,y,center+dz*extent))
            inner.append((radius*dx,y,center+radius*dz))
        self.mesh('Wall',outer+inner,[(i,(i+1)%48,(i+1)%48+48,i+48) for i in range(48)],'a2ac9b')
        for i in range(48):
            a=inner[i];b=inner[(i+1)%48]
            self.beam('Stone',(a[0],y-.03,a[2]),(b[0],y-.03,b[2]),.075,'6e817b')
            self.mesh('Wall',[a,b,(b[0],y+.25,b[2]),(a[0],y+.25,a[2])],[(0,1,2,3)],'84948b')
        self.box('Stone',(0,y-.1,z+.16),(width,.42,.32),'667b75')

    def residence(self,x,y,peak,w,d,index):
        floor=street+.12
        height=peak-floor-.8
        self.box('Stone',(x,y,street-.19),(w+.22,d+.26,.62),'667473')
        self.box('Wall',(x,y,floor+height/2),(w,d,height),'999e8e' if index%3 else 'a6a896')
        mid=floor+height*.52
        for sx in (-1,1):
            for sy in (-1,1):self.beam('DarkWood',(x+sx*w/2,y+sy*d/2,floor),(x+sx*w/2,y+sy*d/2,peak-.8),.075,'33464a')
        for zz in (floor+.12,mid,peak-.89):
            self.beam('Wood',(x-w/2,y-d/2-.07,zz),(x+w/2,y-d/2-.07,zz),.06,'526157')
        for xx in (x-w*.27,x+w*.27):
            self.beam('DarkWood',(xx,y-d/2-.07,mid),(xx,y-d/2-.07,peak-.87),.035,'52615a')
        self.box('DarkWood',(x,y-d/2-.03,floor+.94),(.93,.07,1.88),'2d4044')
        for k in range(6):self.beam('Wood',(x-.42+k*.168,y-d/2-.08,floor+.05),(x-.42+k*.168,y-d/2-.08,floor+1.83),.018,'5c6253')
        for sx in (-1,1):
            self.window(x+sx*w*.29,y-d/2-.05,mid+.95,.74,1.15,(index+int(sx))%3==0)
            self.window(x+sx*w*.29,y-d/2-.05,floor+1.25,.68,.82,False)
        # Closed gable, eave brackets and a broad ridge that takes the feet.
        for sx in (-1,1):
            self.mesh('Wall',[(x+sx*w/2,y-d/2,peak-.8),(x+sx*w/2,y+d/2,peak-.8),(x+sx*w/2,y,peak)],[(0,1,2)],'8f998d')
        for xx in (x-w*.42,x,x+w*.42):
            self.beam('Wood',(xx-.19,y-d/2-.07,peak-1.02),(xx+.19,y-d/2-.07,peak-1.02),.045,'6a6c5a')
            self.beam('Wood',(xx,y-d/2+.06,peak-.94),(xx,y-d/2-.30,peak-.94),.045,'6a6c5a')
        self.roof(x,y,peak-.8,w+.65,d+.65,.8)
        if index%3==1:
            self.roof(x,y-d/2-.65,mid-.28,w*.88,1.35,.28)
            for sx in (-1,1):self.beam('Wood',(x+sx*w*.39,y-d/2-1.1,floor),(x+sx*w*.39,y-d/2-1.1,mid-.20),.055,'46564f')
        if index%3==2:
            balcony=y-d/2-.60
            self.box('Wood',(x,balcony,mid-.03),(w,1.12,.14),'5a6b63')
            for k in range(10):
                xx=x-w*.47+w*.94*k/9
                self.beam('DarkWood',(xx,balcony-.52,mid),(xx,balcony-.52,mid+.73),.022,'3f5559')
            for zz in (mid+.30,mid+.73):self.beam('Wood',(x-w*.48,balcony-.52,zz),(x+w*.48,balcony-.52,zz),.032,'65756b')
        for k in range(3):self.box('Stone',(x,y-d/2-.20-k*.25,floor-.05-k*.09),(1.25,.34,.16),'7e8980')
        if index%2:
            self.lantern(x-w*.25,y-d/2-.30,mid-.95)
