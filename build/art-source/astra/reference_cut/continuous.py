"""Continuous hanging sleeves, bias collar, woven hat and ribbon cut."""
import math,bpy,numpy as np
from mathutils import Vector
from math import sin,cos,pi,exp
import creek_cast as art
TAU=2*pi
def smooth(t):t=max(0,min(1,t));return t*t*(3-2*t)
def crease(d,w):return max(0,1-abs(d)/w)**1.35
def part_uv(obj,fn):
    data=obj.data
    layer=data.uv_layers.new(name='Physics coordinates')
    base=data.uv_layers[0]
    for k in range(len(data.loops)):
        u,v=base.data[k].uv;x,y=fn(u,v)
        layer.data[k].uv=(x,1-y)
def replace_scholar_sleeve(D,side,l,lum):
    core=D['Shoulder'+l]
    for name in ('Gathered upper sleeve '+l,'Hanging rectangular sleeve '+l,'Sewn lower sleeve end '+l):
        bpy.data.objects.remove(D[name],do_unlink=True)
    # Two rectangular textile lengths sewn along the under-arm seam. The drawn
    # top edge runs from shoulder crown to the wrist. Excess cloth is below it.
    def surface(a,t):
        ca,sa=cos(a),sin(a);rear=(1-sa)*.5
        shoulder=smooth(t/.19);end=smooth((t-.45)/.55)
        et=t*t
        # While the hand comes up the underarm corner is free to hang away from
        # the body. Successive sections deliberately change both width and direction.
        plen=.519
        x=side*(-.058*(1-shoulder)+.023*t+.074*rear*t**1.3)
        y=.006*t
        radius=(.065+.029*sin(pi*t)-.018*end)*(.43+.57*shoulder)
        front=.080+.017*sin(pi*t)-.015*end
        depth=.086+.26*t**.85+.050*sin(pi*t)
        wr=.010*sin(3*a-3*t)*sin(pi*t)
        shadow=0
        for ax,sl,w in ((.60,1.15,.25),(2.22,-1.1,.19),(3.78,.83,.18),(5.31,-.46,.20)):
            diff=math.atan2(sin(a-ax-sl*(t-.40)),cos(a-ax-sl*(t-.40)))
            f=crease(diff,w)*(.23+.77*sin(pi*t))
            wr+=.012*(.45*crease(diff-.18,w*1.6)-f);shadow+=.24*f
        x+=(radius+wr)*math.copysign(abs(ca)**.80,ca)
        y+=((front if sa>=0 else depth)+wr)*math.copysign(abs(sa)**.87,sa)
        z=.022-plen*t-.031*rear*(1-t)-.184*rear**1.4*(.35*sin(pi*t)+t**1.8)
        # Wrist opening is deliberately cut on a slight bias.
        z+=.017*side*ca*t+.007*cos(3*a+.6)*sin(pi*t)+.017*(1-t)**5-.032*max(0,side*ca)*(1-t)**4
        tint=.46+.67*lum('scholar_lower' if t>.50 else 'scholar_sleeve',.5+.46*ca,max(0,min(1,(t-.5)*2 if t>.5 else t*2)))
        if t>.982:tint*=.64
        elif t>.947:tint*=1.06
        return Vector((x,y,z)),art.col('bdb8a0',tint*(1-shadow))
    def cloth(u,v):return surface(TAU*u,v)
    body=art.surface('Hanging rectangular sleeve '+l,core,72,57,cloth,True,.0038,True)
    # The hem is closed from the rear toward the short wrist slit. Both sides
    # use exactly the same angular samples as the tube for watertight visual contact.
    def cap(u,v):
        a=-.14-(pi-.28)*u;p,c=surface(a,1)
        counterpart=surface(pi-a,1)[0]
        q=p.lerp(counterpart,v*.50)
        q.y+=.0025*sin(pi*v);q.z+=.003*v
        return q,tuple(z*.92 for z in c[:3])+(1,)
    end=art.surface('Sewn lower sleeve end '+l,core,36,8,cap,True,.0028)
    part_uv(body,lambda u,v:((1-sin(TAU*u))*.5,(v-.05)/.90))
    part_uv(end,lambda u,v:((1-sin(-.14-(pi-.28)*u))*.5,1))
    for ob in (body,end):
        bpy.context.view_layer.objects.active=ob
        for mod in list(ob.modifiers):bpy.ops.object.modifier_apply(modifier=mod.name)
        ob.shape_key_add(name='Basis');key=ob.shape_key_add(name='GravityFold');key.value=0
        for v,pt in zip(ob.data.vertices,key.data):
            drop=smooth((-v.co.y-.060)/.26)*smooth((-v.co.z-.18)/.39)
            pt.co.y+=.025*drop;pt.co.z+=.135*drop
    body['continuous_scholar_sleeve']=True
def scarf(D,master):
    for side,l in ((-1,'L'),(1,'R')):
        root=D['Ribbon'+l];tip=D['RibbonEnd'+l]
        for name in ('ScarfFold'+l,'ScarfFly'+l):bpy.data.objects.remove(D[name],do_unlink=True)
        length=(.79 if side<0 else .61) if not master else (.55 if side<0 else .39)
        def center(t):
            return Vector((side*(.018+.074*t+.086*t*t),-length*t,.061*sin(7*t+.4*side)*t+.036*sin(pi*t)-.103*t*t))
        split=.52;tip.location=center(split)
        for part,start,finish,parent,origin in [('ScarfFold',0,split,root,Vector()),('ScarfFly',split,1,tip,center(split))]:
            def mesh(u,v):
                t=start+(finish-start)*v;b=2*u-1
                width=(.012 if master else .050)*(1-.42*t)*(.94+.12*sin(7*t+side))
                # The notched tip is a cut edge of the same cloth; it has no
                # detached flakes. Absolute authored proxy coordinates survive it.
                end=smooth((t-.87)/.13);notch=.047*end*exp(-((u-.53)/.18)**2)
                width*=1-.40*end
                tw=.24+.81*sin(5.7*t+.8*side)+.34*t
                p=center(t)-origin
                p.x+=b*width*cos(tw);p.z+=b*width*sin(tw)+.008*sin(pi*u)*cos(6*t)
                p.y+=notch+b*.011*sin(4*t)+.011*sin(pi*u)*sin(6*t)
                h=('8d917c' if master else ('ae4b34' if side<0 else '983e2f'))
                pigment=.78+.22*sin(pi*u)+.11*cos(5*t+3*u)-.15*crease(u-.33-.16*sin(7*t),.12)
                return p,art.col(h,pigment)
            ob=art.surface(part+l,parent,11,26,mesh,False,.0016)
            # Noncloth UV0.y remains the shader's masking convention. Write the
            # longitudinal coordinate from mesh row order before applying thickness.
            data=ob.data;uv=data.uv_layers.new(name='Physics coordinates')
            for k,loop in enumerate(data.loops):
                idx=loop.vertex_index;uv.data[k].uv=(idx%12/11,1-(start+(finish-start)*(idx//12)/26))
def hat(D):
    head=D['Head']
    def loc(a,v):
        r=.012+.358*v
        x=r*cos(a)-.021*(1-v);y=.93*r*sin(a)-.019
        w=v*v*(.006*cos(3*a+.3)+.007*sin(5*a)-.014*cos(a))
        z=.310-.153*v**.82+w+(1-v)*.003*sin(18*a)-.047*v*sin(a)+.025*v*cos(a)
        z+=.115*x-.032*y+.004*cos(math.atan2(y,x)*3)*smooth((r-.20)/.14)
        return Vector((x,y,z))
    # Spines and binding rings cross at the cone, not on a flat disk.
    for k in range(40):
        a=(k+.18*sin(k*5.1))*TAU/40
        path=[]
        for j in range(12):
            v=.10+.89*j/11
            p=loc(a+.028*(1-v)*sin(k*.73),v);p.z+=.0022
            path.append((*p,(.00135 if k%4 else .00185)*(.81+.19*v)))
        art.tube('Woven bamboo rib '+str(k),head,path,'665f4c' if k%4 else '847556',5)
    for k in range(18):
        a=k*TAU/18+.04*sin(k*4)
        p=loc(a,.99);q=loc(a-.019,1)
        tip=q+Vector((.017*cos(a),.017*sin(a),-.009-.009*abs(cos(3*a))))
        art.tube('Bound straw end '+str(k),head,[(*p,.0017),(*q,.0019),(*tip,.00045)],'766749',5)
def fit_lapels(D):
    # Move the lapped strips onto the recut blouse. Raycasting the actual shirt
    # front eliminates the lower lapel clipping through its new bloused volume.
    body=D['Bias-cut bodice'];body.data.update();bpy.context.view_layer.update()
    for side in (-1,1):
        obj=D['Folded lapel '+str(side)]
        for v in obj.data.vertices:
            x,y,z=v.co;ok,hit,normal,_=body.ray_cast((x,.40,z),(0,-1,0),distance=.6)
            if ok:
                v.co.y=hit.y+(.010 if side<0 else .005)
