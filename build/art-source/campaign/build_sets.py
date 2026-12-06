"""Six continuous ink worlds. Geometry is placed from the chart's route contract.
Watergate day/night deliberately share the same mesh and landmark coordinates.
"""
from pathlib import Path
from math import sin,cos,pi,sqrt
from collections import defaultdict
import json,random
import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
PROJECT=HERE.parents[2]
ROUTES=json.loads((PROJECT/'data/story/routes.json').read_text(encoding='utf-8-sig'))
CHARTS=['valley','bridge','stockade','lantern','watergate']
PALETTE={'Stone':'92978a','Cliff':'788379','Earth':'9d9f89','Wood':'685e4e','DarkWood':'444d44','Wall':'d2c9ad','Roof':'5d716c','Foliage':'526e5e','Distant':'a4b3a0','Lantern':'c9a36b','Water':'a3b9ae','Rope':'b1a080','Sack':'b4a17c','Fire':'c47c4c'}

class Geometry:
    def __init__(self): self.groups=defaultdict(lambda:[[],[],[]]); self.group=''
    def mesh(self,kind,vs,fs,color=None):
        v,f,c=self.groups[self.group+'__'+kind]; offset=len(v)
        v.extend(vs);f.extend([tuple(i+offset for i in face) for face in fs]); c.extend([color or PALETTE[kind]]*len(fs))
    def box(self,kind,center,size,color=None):
        x,y,z=center; a,b,c=(s/2 for s in size)
        vs=[(x+sx*a,y+sy*b,z+sz*c) for sz in (-1,1) for sy in (-1,1) for sx in (-1,1)]
        self.mesh(kind,vs,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],color)
    def beam(self,kind,a,b,r=.06,color=None):
        av=Vector(a); bv=Vector(b); d=(bv-av).normalized()
        t=Vector((0,0,1)) if abs(d.z)<.9 else Vector((1,0,0))
        u=d.cross(t).normalized()*r; w=d.cross(u).normalized()*r
        vs=[tuple(p+u*i+w*j) for p in (av,bv) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        self.mesh(kind,vs,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],color)
    def rock(self,center,size,seed,kind='Cliff'):
        rng=random.Random(seed); x,y,z=center; a,b,c=size
        vs=[]; fs=[]; n=15
        phase=rng.uniform(0.,2*pi)
        rings=[(-.08,.86),(.20,1.),(.46,.82),(.67,.72),(.83,.40),(.90,.09)]
        for k,(h,radius) in enumerate(rings):
            for j in range(n):
                angle=2*pi*j/n
                r=radius*(1.+.15*cos(3*angle+phase)+.07*sin(5*angle-phase))
                tilt=.16*cos(angle-phase)+.065*sin(2*angle+phase)
                vs.append((x+a*(r*cos(angle)+.22*h),y+b*(r*sin(angle)-.12*h),z+c*(h+radius*tilt)))
                if k:
                    q=k*n+j;p=k*n+(j+1)%n;fs.append((q-n,p-n,p,q))
        fs.append(tuple(range(n*(len(rings)-1),n*len(rings))))
        self.mesh(kind,vs,fs)
    def ellipsoid(self,kind,center,size):
        x,y,z=center;sx,sy,sz=size;vs=[];fs=[];n=12
        for k in range(9):
            a=pi*k/8
            for j in range(n):
                b=j*2*pi/n;vs.append((x+sx*sin(a)*cos(b),y+sy*sin(a)*sin(b),z-sz*cos(a)))
                if k: fs.append(((k-1)*n+j,(k-1)*n+(j+1)%n,k*n+(j+1)%n,k*n+j))
        self.mesh(kind,vs,fs)
    def roof(self,x,y,z,w,d,h=1.0):
        vs=[];fs=[]
        for i in range(3):
            for j in range(13):
                t=(j-6)/6
                # Concave slope with upturned eave; the ridge remains anchored.
                rise=h*(1-abs(t))+.16*abs(t)**5
                vs.append((x+(i-1)*w/2,y+t*d/2,z+rise+.07*(i-1)**2))
                if i and j: fs.append(((i-1)*13+j-1,(i-1)*13+j,i*13+j,i*13+j-1))
        self.mesh('Roof',vs,fs)
        self.beam('DarkWood',(x-w/2,y,z+h+.025),(x+w/2,y,z+h+.025),.075)
        for side in (-1,1):
            self.beam('DarkWood',(x-w/2,y+side*d/2,z+.16),(x+w/2,y+side*d/2,z+.16),.055)
        for q in range(int(w/.28)+1):
            xx=x-w/2+q*w/max(1,int(w/.28))
            for side in (-1,1):
                for j in range(4):
                    a=j/4;b=(j+1)/4
                    self.beam('Roof',(xx,y+side*a*d/2,z+h*(1-a)+.16*a**5+.015),(xx,y+side*b*d/2,z+h*(1-b)+.16*b**5+.015),.012,'7d8d7d')
    def house(self,x,y,floor,w=4.2,d=3.2,h=2.6,open_front=False):
        self.box('Stone',(x,y,floor-.18),(w+.3,d+.3,.36))
        if not open_front:
            self.box('Wall',(x,y+.10,floor+h/2),(w,d-.2,h))
        else:
            self.box('Wall',(x,y+d/2-.13,floor+h/2),(w,.22,h))
        for xx in (x-w/2,x,x+w/2):
            self.beam('DarkWood',(xx,y-d/2-.08,floor),(xx,y-d/2-.08,floor+h),.07)
            self.beam('DarkWood',(xx,y+d/2,floor),(xx,y+d/2,floor+h),.07)
        for zz in (floor+.14,floor+h-.16):
            self.beam('Wood',(x-w/2,y-d/2-.10,zz),(x+w/2,y-d/2-.10,zz),.07)
        if not open_front:
            self.box('DarkWood',(x,y-d/2-.12,floor+.94),(.86,.08,1.88))
            for side in (-1,1):
                cx=x+side*w*.32
                self.box('DarkWood',(cx,y-d/2-.12,floor+1.35),(.85,.07,.88))
                for j in range(5):
                    self.beam('Wood',(cx-.35+j*.175,y-d/2-.17,floor+.95),(cx-.35+j*.175,y-d/2-.17,floor+1.75),.018,'9b997f')
                for j in range(3): self.beam('Wood',(cx-.40,y-d/2-.18,floor+1.08+j*.25),(cx+.40,y-d/2-.18,floor+1.08+j*.25),.015,'9b997f')
        self.roof(x,y,floor+h,w+.75,d+.90,.80 if w<5 else 1.12)
    def tree(self,x,y,z,seed,pine=False):
        rng=random.Random(seed);h=4.3+rng.random()*2.8
        lean=.3+rng.random()*.45
        self.beam('DarkWood',(x,y,z),(x+lean,y+.12,z+h*.80),.12)
        for i in range(6):
            a=i*2.4;level=h*(.45+i*.075);r=1.35*(1-i*.08)
            tip=(x+lean+r*cos(a),y+r*sin(a),z+level+.3)
            self.beam('Wood',(x+lean*level/h,y+.10,z+level-.35),tip,.045)
            self.foliage(tip,2.5-i*.14,.90,a*.15)
    def foliage(self,center,w,h,angle=0):
        x,y,z=center
        for turn in (angle,angle+1.25):
            u=Vector((cos(turn),sin(turn),.12))*w/2
            v=Vector((0,.12,1))*h/2
            c=Vector((x,y,z))
            self.mesh('Foliage',[tuple(c-u-v),tuple(c+u-v),tuple(c+u+v),tuple(c-u+v)],[(0,1,2,3)])
    def mountain(self,center,size,seed):
        x,y,z=center;sx,sy,sz=size;vs=[];fs=[];nx=44;ny=16
        for j in range(ny+1):
            d=(j/ny-.5)*2
            for i in range(nx+1):
                u=(i/nx-.5)*2
                envelope=max(0.,1-u*u)**.8*max(0.,1-d*d)**.65
                ridge=.60+.24*cos(u*6+seed)+.14*sin(u*13+seed*.4)+.07*cos(d*9+u*3)
                vs.append((x+u*sx,y+d*sy,z+sz*envelope*ridge))
                if i and j:
                    p=j*(nx+1)+i;fs.append((p-nx-2,p-nx-1,p,p-1))
        self.mesh('Distant',vs,fs)
    def lantern(self,x,y,z):
        self.beam('DarkWood',(x,y,z+.48),(x,y,z+1.05),.012)
        self.ellipsoid('Lantern',(x,y,z+.25),(.18,.17,.27))
        for h in (0.,.5): self.box('DarkWood',(x,y,z+h),(.27,.26,.045))
        self.beam('Rope',(x,y,z-.02),(x,y,z-.21),.015)
    def boat(self,x,y,z):
        vs=[];fs=[]
        for h,wide in [(0,.60),(.40,.95)]:
            for a,b in [(-2.1,0),(-1.45,-wide),(1.45,-wide),(2.1,0),(1.45,wide),(-1.45,wide)]:vs.append((x+a,y+b,z+h))
        fs=[(0,5,4,3,2,1)]+[(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
        self.mesh('Wood',vs,fs)
        for q in (-1.,0.,1.):self.beam('DarkWood',(x+q,y-.83,z+.36),(x+q,y+.83,z+.36),.07)
        self.roof(x-.1,y,z+.85,2.,1.7,.40)
        for sx in (-.9,.9):
            for sy in (-.7,.7):self.beam('Wood',(x+sx,y+sy,z+.3),(x+sx,y+sy,z+1.),.028)
        self.beam('Wood',(x+1.,y-.6,z+.65),(x+2.6,y-1.7,z-.15),.035)

def route(chapter):
    path=PROJECT/'data/charts'/f'{CHARTS[chapter]}.json'
    chart=json.loads(path.read_text(encoding='utf-8-sig'))
    plan=chart.get('route',ROUTES[chapter]);duration=chart['phrases'][-1]['end_ms']; speeds=chart['speed_segments']
    def x_at(t):
        out=0
        for i,s in enumerate(speeds):
            end=min(t,speeds[i+1]['start_ms']) if i+1<len(speeds) else t
            if end>s['start_ms']:out+=(end-s['start_ms'])/1000*s['move_speed']
            if t<=end:break
        return out*.01
    spans=[];y=750.
    for index,entry in enumerate(plan):
        start,kind,rise=entry[:3]
        if start>=duration:break
        end=min(duration,plan[index+1][0]) if index+1<len(plan) else duration
        if chapter>=4 and kind=='roof':kind='quay'
        t=start;n=0
        while t<end:
            stride=1000 if kind=='stone' else [2000,2500,1500,3000][n%4] if kind in ('pine','roof','scaffold') else 2000
            stop=min(end,t+stride);u=(stop-start)/(end-start)
            dest=y+rise*u+(0 if chapter==3 else sin(pi*u)*sin(n*1.37+index)*44)
            origin=spans[-1]['by'] if spans else y
            spans.append(dict(a=t,b=stop,ax=x_at(t),bx=x_at(stop),ay=origin,by=dest,kind=kind,water=(max(y,y+rise)+180)*-.01))
            t=stop;n+=1
        y+=rise
    return spans

def build(chapter):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    g=Geometry();spans=route(chapter);rng=random.Random(481+chapter)
    for i,s in enumerate(spans):
        a=s['ax'];b=s['bx'];za=-s['ay']*.01;zb=-s['by']*.01;kind=s['kind'];x=(a+b)/2;z=(za+zb)/2
        g.group=f'Route_{i:03d}_{kind}'
        raised=kind in ('scaffold','roof','pine','stone')
        if kind in ('roof','scaffold'):
            for xx,zz in [(a,za)]+([(b,zb)] if i==len(spans)-1 else []):
                if kind=='roof':
                    # Roof peak is the exact route landing, not a surface under a floating foot.
                    g.house(xx,1.7,zz-3.5,3.35,5.0,2.65)
                    g.box('Roof',(xx,0,zz-.05),(3.4,.55,.10))
                else:
                    g.box('Wood',(xx,.4,zz-.12),(3.45,3.8,.24))
                    for sx in (-1.5,1.5):
                        for sy in (-1.2,2.):g.beam('DarkWood',(xx+sx,sy,zz-4),(xx+sx,sy,zz),.10)
                    g.beam('Wood',(xx-1.5,2.,zz-3.8),(xx+1.5,2.,zz-.1),.07)
                    g.beam('Wood',(xx+1.5,2.,zz-3.8),(xx-1.5,2.,zz-.1),.07)
                    g.beam('Wood',(xx-1.65,2.,zz+.65),(xx+1.65,2.,zz+.65),.05)
                    for sx in (-1.6,1.6):g.beam('Wood',(xx+sx,2.,zz),(xx+sx,2.,zz+.8),.065)
                    for k in range(11):g.beam('DarkWood',(xx-1.6+k*.30,-1.35,zz+.008),(xx-1.6+k*.30,2.2,zz+.008),.009)
        elif kind in ('pine','stone'):
            for xx,zz in [(a,za)]+([(b,zb)] if i==len(spans)-1 else []):
                if kind=='stone':g.rock((xx,0,zz-.85),(.72,.65,.85),i)
                else:
                    g.tree(xx-.5,1.25,zz-5.0,i,True)
                    g.beam('DarkWood',(xx-.5,1.25,zz-.3),(xx+.9,-.30,zz-.05),.14)
                    g.foliage((xx,1.,zz-.10),3.4,1.0)
        else:
            # Swept route has exactly the authored height at both ends.
            half=2.1 if chapter>=3 else 1.5
            thickness=.34 if kind=='bridge' else 2.6
            vs=[(a,-half,za),(b,-half,zb),(b,half,zb),(a,half,za),
                (a,-half,za-thickness),(b,-half,zb-thickness),(b,half,zb-thickness),(a,half,za-thickness)]
            g.mesh('Wood' if kind=='bridge' and chapter==1 else 'Stone' if chapter>=3 or kind=='bridge' else 'Earth',vs,[(0,1,2,3),(4,7,6,5),(0,4,5,1),(3,2,6,7)])
            if kind=='bridge':
                for t in (0,.5,1):
                    xx=a+(b-a)*t;zz=za+(zb-za)*t
                    for sy in (-half,half):
                        g.beam('Stone' if chapter>=4 else 'DarkWood',(xx,sy,s['water']-.6),(xx,sy,zz+.8 if sy>0 else zz+.18),.14 if chapter>=4 else .085)
                g.beam('Stone' if chapter>=4 else 'Wood',(a,half,za+.65),(b,half,zb+.65),.06)
                for k in range(int((b-a)/.32)):
                    t=k*.32/(b-a);xx=a+(b-a)*t;zz=za+(zb-za)*t
                    g.beam('Wood' if chapter==1 else 'Stone',(xx,-half,zz+.003),(xx,half,zz+.003),.008,'797b6c')
            else:
                for k in range(7):
                    xx=a+(b-a)*rng.random();t=(xx-a)/(b-a);zz=za+(zb-za)*t
                    if chapter<3:g.rock((xx,1.7,zz-.3),(.7,.55,.5),i*7+k,'Cliff')
                    else:g.box('Stone',(xx,-.5+rng.random()*2,zz+.01),(.45,.32,.02),'a2a28d')
        # Land and foreground attachments support all tall assets below the route.
        floor=min(za,zb)-(3.9 if raised else .15)
        if kind!='bridge' and not (chapter==0 and kind=='stone'):
            g.rock((x,4.,floor-2),(max(2,(b-a)*.8),3.0,2.2),i+500,'Cliff' if chapter<3 else 'Stone')
        if chapter==1:
            if kind!='bridge' and i%2==0:g.house(x,5.0,floor,4.+i%3,3.6,2.3+.3*(i%2))
            if i%4==0 and kind!='bridge':
                for k in range(4):g.ellipsoid('Sack',(a+.5+k*.42,1.,za+.23),(.31,.24,.27))
                g.beam('Wood',(a-.3,1.4,za+.20),(a+2.5,1.4,za+.20),.035)
            if i%9==4:g.tree(x,5.4,floor,400+i)
            if kind=='bridge':
                bank=s['water']+.55
                g.rock((x,13.,bank-1.4),((b-a)*.9,4.5,1.45),i+810,'Earth')
                if i%2==0:g.house(x,13.,bank,5.4,4.0,2.5+.35*(i%3))
                if i%4==1:g.tree(x,11.,bank,i+710)
                if i%5==0:
                    g.box('Wood',(x,7.5,bank-.10),(3.,5.,.20))
                    for sx in (-1.3,1.3):g.beam('DarkWood',(x+sx,5.,bank-1.5),(x+sx,5.,bank+.2),.065)
                    for k in range(4):g.ellipsoid('Sack',(x-1.+k*.54,8.,bank+.26),(.34,.25,.28))
        elif chapter==2:
            if i%3==0:
                g.house(x,4.8,floor,4.5,3.3,2.2,True)
                for k in range(11):
                    xx=x-3.0+k*.57;h=1.7+.18*sin(k*2.)
                    g.beam('Wood',(xx,3.0,floor),(xx,3.0,floor+h),.09)
                g.beam('DarkWood',(x-3,2.9,floor+1.1),(x+3,2.9,floor+1.1),.07)
            if i%4==2:g.tree(x,6.5,floor,i,True)
            if i%6==0:g.rock((x,9.,floor),(3,4,5+i%3),i)
        elif chapter==3:
            if kind=='gallery':
                g.house(x,2.2,z-.05,b-a+.15,5.,3.,True)
                g.lantern(x,1.,z+2.3)
                if i%3==0:
                    g.box('Wood',(x,3.2,z+.82),(1.65,.85,.12))
                    for sx in (-.68,.68):g.beam('DarkWood',(x+sx,3.2,z),(x+sx,3.2,z+.8),.035)
                    g.box('Wall',(x,3.2,z+.90),(.75,.45,.025),'d7cdb4')
            elif i%2==0:g.house(x,6.0,floor,4.5,4.0,3.1+i%3*.55)
            if i%2==0:g.lantern(x,3.1,floor+2.2)
        elif chapter>=4:
            if kind!='bridge' and i%2==0:g.house(x,6.2,floor,4.8,3.5,2.65)
            if i%12==0:g.boat(x+2.,-4.6,floor-1.55)
        else:
            if i%3==0:g.tree(x,6.,floor,i,True)
            if i%5==0:g.rock((x,8.,floor),(3,4,5),i)
        # A wide river remains present below the bridge, including the approach.
        if chapter in (1,4) or (chapter==0 and kind=='stone'):
            water=s['water'] if kind=='bridge' else floor-1.55
            g.box('Water',(x,-3.,water-.035),(b-a+.10,26.,.07))
            if kind=='bridge' and i%3==0:g.boat(x,4.5,water+.05)
        # Distant forms belong to the same world; depth haze, not a pasted sky.
        g.group=f'Distance_{i//4:03d}'
        if i%4==0:
            if chapter in (0,1,2):
                g.mountain((x,29.,floor-3),(25.,10.,9.+4*sin(i*.9)**2),i+40)
                g.mountain((x+10.,58.,floor-2),(32.,13.,15.+5*sin(i*.6)**2),i+90)
            else:
                g.house(x,22.,floor-1,8,6,4.5)
                g.house(x+6.,38.,floor-1,7,5,5.5)
    if chapter>=4:
        # A connected watergate with piers and an arch; no wall across the opening.
        for index in (8,24,48):
            s=spans[min(index,len(spans)-1)];x=s['ax'];z=-s['ay']*.01-1.6
            g.group=f'Watergate_{index}'
            for side in (-1,1):
                g.box('Stone',(x+side*4.1,11.,z+3.0),(5.0,1.6,6.0))
                for k in range(6):g.box('Stone',(x+side*4.1-2.2+k*.85,11.,z+6.35),(.5,1.65,.7))
            for k in range(16):
                a=k*pi/16;b=(k+1)*pi/16
                vs=[]
                for yy in (10.2,11.8):
                    for r,an in [(1.65,a),(2.15,a),(2.15,b),(1.65,b)]:vs.append((x+cos(an)*r,yy,z+2.45+sin(an)*r))
                g.mesh('Stone',vs,[(0,1,2,3),(4,7,6,5),(0,4,5,1),(3,2,6,7)])
            g.box('Stone',(x,11.,z+5.35),(3.3,1.6,1.3))
            g.house(x,11.,z+6.,5.0,3.,2.,True)
            g.boat(x,6.8,z+.10)
    material=bpy.data.materials.new('Ink vertex pigment');material.use_nodes=True
    shader=next(n for n in material.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    attr=material.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
    material.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color']);shader.inputs['Roughness'].default_value=1
    for name,(vs,fs,colors) in g.groups.items():
        data=bpy.data.meshes.new(name);data.from_pydata(vs,[],fs);data.update()
        ob=bpy.data.objects.new(name,data);bpy.context.scene.collection.objects.link(ob);data.materials.append(material)
        ink=data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');data.color_attributes.active_color=ink
        uv=data.uv_layers.new(name='BrushLeaf') if name.endswith('__Foliage') else None
        for poly,color in zip(data.polygons,colors):
            rgb=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
            for li in poly.loop_indices:
                ink.data[li].color_srgb=rgb
                if uv:uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][data.loops[li].vertex_index%4]
    bpy.context.scene.name=['竹溪','桥头','山寨','夜城','水门'][chapter]
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/f'{chapter+1:02d}_{bpy.context.scene.name}.blend'),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world/campaign'/f'set_{chapter}.glb'),export_vertex_color='ACTIVE',
        export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
    (HERE/f'route_{chapter}.json').write_text(json.dumps(spans,ensure_ascii=False,indent=2),encoding='utf-8')
    print('SET_COMPLETE',chapter,len(g.groups),sum(len(v[0]) for v in g.groups.values()))

if __name__=='__main__':
    # First chapter is rebuilt after the shared cast and bridge are inspected.
    for chapter in (1,2,3,4):build(chapter)
