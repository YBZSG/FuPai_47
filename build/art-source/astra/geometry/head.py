"""Fit the CC0 MakeHuman HM08 head, neck, eyes and an independently dressed scalp."""
from pathlib import Path
from math import pi,sin,cos,exp
import bpy,bmesh
from mathutils import Vector
import creek_cast as art
TAU=2*pi
def build(D,master):
    head=D['Head']
    for ob in list(head.children):
        if ob.name.startswith(('Carved face','Auricle','Brow','Eye','Hairpin','HighKnot','Lip line','Mustache','Pointed beard','Silver temple','Swept hairline','Temple lock')):
            bpy.data.objects.remove(ob,do_unlink=True)
    vertices=[];groups={};group=''
    for row in (Path(__file__).parent/'base-head-source.obj').read_text().splitlines():
        if row.startswith('v '):vertices.append(tuple(map(float,row.split()[1:4])))
        elif row.startswith('g '):group=row[2:]
        elif row.startswith('f ') and group in ('body','helper-l-eye','helper-r-eye'):
            face=[int(v.split('/')[0])-1 for v in row.split()[1:]]
            if min(vertices[i][1] for i in face)>5.50 and max(abs(vertices[i][0]) for i in face)<1.4:groups.setdefault(group,[]).append(face)
    def part(name,group,shade):
        faces=groups[group];idx=sorted({i for f in faces for i in f});remap={i:j for j,i in enumerate(idx)}
        coords=[(vertices[i][0]*.097,(vertices[i][2]-.70)*.100,(vertices[i][1]-6.16)*.098+.004) for i in idx]
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(coords,[],[tuple(remap[i] for i in reversed(f)) for f in faces]);mesh.update()
        ob=bpy.data.objects.new(name,mesh);art.scene.collection.objects.link(ob);ob.parent=head;mesh.materials.append(art.mat)
        for f in mesh.polygons:f.use_smooth=True
        col=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT');mesh.color_attributes.active_color=col
        for k in col.data:k.color_srgb=art.col(shade)
        ss=ob.modifiers.new('Anatomical surface','SUBSURF');ss.levels=1;bpy.context.view_layer.objects.active=ob;bpy.ops.object.modifier_apply(modifier=ss.name)
        return ob
    cranium=part('Carved face and jaw','body','282b28')
    for group in ('helper-l-eye','helper-r-eye'):part(group,group,'333630')
    bpy.context.view_layer.update()
    def scalp(a,t):
        sa=sin(a);z0=.117+.035*sa+.021*max(sa,0)**2+.007*cos(2*a+.35)+.006*sin(3*a+.65)+.004*sin(5*a)+.009*max(sa,0)**2+.0017*cos(22*a)
        z=z0+(.230-z0)*t;rad=Vector((cos(a),sin(a),0));center=Vector((0,-.010,z));found,p,n,_=cranium.ray_cast(center+rad*.22,-rad,distance=.41)
        if not found:return Vector((.002*cos(a),-.010+.002*sin(a),.236))
        excess=.0023+.0035*sin(pi*t)+.0017*sin(pi*t)*cos(12*a+2.7*t)
        return p+rad*excess+Vector((0,-.0018*t,.004*t))
    import groom
    groom.generate(cranium,head,master)
    if master:
        art.ring('HighKnot',head,[(.219,0,-.036,.014,.014),(.228,0,-.040,.023,.022),(.244,-.002,-.045,.033,.029),(.259,-.003,-.048,.031,.027),(.269,-.002,-.046,.016,.016),(.273,0,-.044,.002,.002)],'292b27',.001,n=49)
        for i in range(3):
            path=[]
            for j in range(44):
                t=j/43;a=t*TAU;p=Vector((.029*cos(a)-.002,-.045+.026*sin(a),.239+.005*i+.011*cos(a+i*.61)))
                path.append((*p,.0022+.0012*sin(pi*t)))
            art.tube('Coiled bun strand '+str(i),head,path,'35362e',7)
        art.tube('Hairpin',head,[(-.068,-.044,.232,.0018),(.019,-.048,.249,.0026),(.075,-.052,.261,.003),(.079,-.053,.262,.0006)],'827056',7)
        for strand,(side,angle,length) in enumerate(((-1,2.70,.073),(-1,2.91,.106),(1,.28,.103),(1,.42,.080))):
            def lock(u,v):
                a=angle+side*.23*v+.035*sin(pi*v);p=scalp(a,.38*(1-v))
                p.x+=side*(.010*v+.009*sin(pi*v));p.y+=.011*sin(pi*v);p.z-=length*v**1.55
                width=.00055+.0030*(1-v)**.7
                p+=Vector((-sin(a),cos(a),.14))*width*(2*u-1)
                return p,art.col('35342e')
            art.surface('Bound temple lock '+str(strand),head,4,24,lock,False,.0008)
        for s in (-1,1):
            path=[]
            for i in range(17):
                t=i/16;a=pi*.32 if s>0 else pi*.68;p=scalp(a,.48*(1-t));p.z-=.034*t**1.75;p.x+=s*.008*t*(1-t);path.append((*p,.00045+.0020*(1-t)))
            art.tube('Bound temple wisp '+str(s),head,path,'32342e',7)
