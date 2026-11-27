from math import cos,sin,pi,exp
from pathlib import Path
import bpy, numpy as np
from mathutils import Vector
import creek_cast as art
TAU=2*pi

def obi(D,master):
    parent=D['Torso']
    for name in ('Broad folded sash','Outer belt wrap','Cinch cord','Belt tie 0','Belt tie 1'):
        bpy.data.objects.remove(D[name],do_unlink=True)
    def envelope(a,t):
        ca,sa=cos(a),sin(a);crease=.005*cos(7*t+1.8*ca)*sin(pi*t)
        w=.168+.007*(2*t-1)**2+crease;d=.117+.007*(2*t-1)**2+crease
        return Vector((w*ca,d*sa,-.041+.156*t+.018*cos(a+.35)+.006*sin(2*a-3*t)))
    def sash(u,v):
        a=TAU*u;p=envelope(a,v);h='4e564d' if master else '424b49'
        return p,art.col(h,.85+.13*sin(pi*v)+.06*cos(7*v+2*cos(a)))
    art.surface('Deep wrapped sash',parent,60,18,sash,False,.003)
    for j in (0,1):
        def band(u,v):
            a=TAU*u;t=.17+.41*j+.12*cos(a+.8*j)+.17*v
            p=envelope(a,t)+Vector((cos(a),sin(a),.10))*(.0055+.0025*sin(pi*v))
            return p,art.col('545e53' if master else '4a514b',.84+.18*sin(pi*v))
        art.surface('Overlaid sash winding '+str(j),parent,60,8,band,False,.0025)
    path=[]
    for i in range(82):
        a=TAU*i/81;p=envelope(a,.24+.13*cos(a)) + Vector((cos(a),sin(a),0))*.012
        path.append((*p,.0047))
    art.tube('Braided girdle',parent,path,'897657',8)
    for i in range(2):
        def knot(t):
            a=t*TAU
            return (-.112+(.016+.008*i)*cos(a),.104+.014*sin(a),.016+.010*cos(a-.8*i))
        art.tube('Girdle knot '+str(i),parent,[(*knot(k/12),.0055) for k in range(13)],'877056',8)
        art.tube('Girdle end '+str(i),parent,[(-.113+i*.013,.109,.019,.0055),(-.128+i*.023,.125,-.027,.004),(-.133+i*.027,.137,-.080,.0035),(-.122+i*.024,.143,-.130+.031*i,.002)],'876e54',7)
    if master:
        path=[]
        for i in range(24):
            a=TAU*i/23;path.append((-.119+.016*cos(a),.144,-.139+.018*sin(a),.0036))
        art.tube('Stone ring',parent,path,'a1a894',8)

def scabbard(D):
    mount=D['ScabbardMount'];grip=D['SheathedGrip']
    bpy.data.objects.remove(D['Scabbard'],do_unlink=True)
    def scabb(u,t):
        a=u*TAU
        # The lower end sweeps away from the hip, following the dao's curved spine.
        w=.033+.005*t-.010*(1-t)**7;d=.014+.006*t
        return ((.012*(1-t)**2+w*cos(a)),-.100*(1-t)**2+d*sin(a),-.879+.879*t),art.col('3c4641',.85+.15*cos(a))
    art.surface('Scabbard',mount,20,33,scabb,False,.002)
    for j,(t,w,hue) in enumerate(((.03,.048,'a08b60'),(.165,.014,'6a6655'),(.73,.032,'766e55'),(.86,.036,'766e55'),(.967,.032,'a28a5e'))):
        def band(u,v):
            pos,_=scabb(u,t+w*v);x,y,z=pos;a=TAU*u
            return (x+.003*cos(a),y+.003*sin(a),z),art.col(hue,.9+.08*cos(a))
        art.surface('Scabbard furniture '+str(j),mount,20,6,band,False,.002)
    art.tube('Scabbard hanger',mount,[(0,.018,-.124,.006),(-.021,.029,-.105,.007),(-.032,.031,-.055,.007),(-.009,.016,-.008,.006)],'78664d',8)
    for v in grip.data.vertices:v.co.x*=.69;v.co.y*=.63

def streamers(D,master):
    for side,l in ((-1,'L'),(1,'R')):
        root=D['Ribbon'+l];tip=D['RibbonEnd'+l]
        for part in ('ScarfFold','ScarfFly'):
            bpy.data.objects.remove(D[part+l],do_unlink=True)
        length=(.58 if side<0 else .44) if not master else (.54 if side<0 else .42)
        if master:root.scale=(1,1,1)
        else:root.scale=(1,1,1);root.location=(side*.059,-.079,.465)
        def center(t):
            return Vector((side*(.018+.062*t+.070*t*t),-length*t,.047*sin(6.2*t+.45*side)*t+.020*sin(pi*t)-.10*t*t))
        split=.52;tip.location=center(split)
        for k,(start,end,par,orig) in enumerate(((0,split,root,Vector()),(split,1,tip,center(split)))):
            def ribbon(u,v):
                t=start+(end-start)*v;cross=2*u-1
                w=(.019 if master else .035)*(1-.62*t)*min(1,(1-t)*9+.045)
                w*=1+.17*sin(9*t+.7*side)
                twist=.4+.92*sin(5*t+.75*side)+.58*t
                p=center(t)-orig
                p.x+=cross*w*cos(twist);p.z+=cross*w*sin(twist)
                p.y+=.011*sin(pi*u)*sin(6*t)+cross*.013*sin(4*t)
                p.z+=.009*sin(pi*u)*cos(4*t)
                return p,art.col(('526256' if master else ('a44936' if side<0 else '833b30')),.84+.18*sin(pi*u)+.075*cos(5*t+3*u))
            art.surface(('ScarfFold' if k==0 else 'ScarfFly')+l,par,7,20,ribbon,False,.0014)

def fan(D):
    obj=D['PaperFan'];vertices=[];closed=[];faces=[];colors=[]
    paint=np.load(Path(__file__).parent/'fan-paint.npy')
    def point(r,a,depth,c):
        vertices.append((depth,r*cos(a),r*sin(a)))
        closed.append((depth*.42,r*cos(.07*a),r*sin(.07*a)))
        colors.append(c)
    # Continuous pleated leaf, painted on its single two-sided sheet. Vertices
    # on every crease are shared, so the mountain of coincident fan stripes disappears.
    count=100;rows=15
    for j in range(rows+1):
        v=j/rows
        for i in range(count+1):
            u=i/count;a=-1.10+2.20*u
            phase=i%10;fold=abs(phase-5)/5
            depth=(.003+.009*v)*(2*fold-1)
            r=.175+.332*v
            tone=float(paint[round(v*89),round(u*159)])
            h='a69c7d' if j in (0,15) else 'e0d4b3'
            c=art.col(h,.40+.73*tone)
            point(r,a,depth,c)
            if i and j:
                k=j*(count+1)+i;faces.append((k-count-2,k-count-1,k,k-1))
    for i in range(0,21,2):
        a=-1.10+i*.11
        # The ribs end at the inner paper arc, leaving the painted face clear.
        k=len(vertices)
        for r,d in ((.017,.0028),(.174,.0034),(.177,.0034)):
            for sign in (-1,1):point(r,a+sign*d/r,.010,art.col('807158'))
        faces.extend(((k,k+1,k+3,k+2),(k+2,k+3,k+5,k+4)))
    for i,a in enumerate((-1.10,1.10)):
        k=len(vertices)
        for r,d in ((.012,.005),(.11,.0045),(.45,.0045),(.512,.003)):
            for sign in (-1,1):point(r,a+sign*d/r,.015,art.col('72634d'))
        for j in range(3):faces.append((k+2*j,k+2*j+1,k+2*j+3,k+2*j+2))
    data=bpy.data.meshes.new('Continuous painted paper leaf');data.from_pydata(vertices,[],faces);data.update();obj.data=data;data.materials.append(art.mat)
    ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT');data.color_attributes.active_color=ink
    for i,c in enumerate(colors):ink.data[i].color_srgb=c
    obj.shape_key_add(name='Basis');key=obj.shape_key_add(name='Closed')
    for p,v in zip(key.data,closed):p.co=v
    key.value=.4
