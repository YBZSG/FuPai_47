"""Game prop with a visible mouth, enclosed rounded body, ferrules and belt suspension."""
from math import pi,cos,sin,copysign
import numpy as np,bpy
from mathutils import Vector
import creek_cast as art
def build(D):
    mount=D['ScabbardMount'];old=D['Scabbard'];original=[v.co.copy() for v in old.data.vertices]
    rings={}
    for p in original:rings.setdefault(round(p.z,3),[]).append(p)
    middle=sorted(rings,key=lambda z:abs(z+.44))[0];pts=np.array(rings[middle]);oldsize=(pts.max(0)-pts.min(0)).tolist()
    for ob in list(mount.children):
        if ob.name.startswith(('Scabbard','Mouth ferrule','Chape','Suspension','Lacquer')):bpy.data.objects.remove(ob,do_unlink=True)
    mount.rotation_euler.z+=.31
    ts=[0,.12,.40,.67,.83,.94,1]
    def section(t,angle,inside=False,extra=0):
        width=np.interp(t,ts,[.037,.039,.041,.044,.043,.033,.016]);depth=np.interp(t,ts,[.0215,.0215,.021,.020,.019,.017,.014])
        if inside:width-=.005;depth-=.005
        a=cos(angle);b=sin(angle);x=(width+extra)*copysign(abs(a)**.72,a);y=(depth+extra)*copysign(abs(b)**.72,b)
        curve=np.interp(t,ts,[0,-.005,-.021,-.049,-.080,-.117,-.154])
        return Vector((x+curve,y-.009*t*t,-.863*t))
    def surface(name,lo,hi,extra,color,inside=False):
        return art.surface(name,mount,32,30,lambda u,v:(section(lo+(hi-lo)*v,2*pi*u,inside,extra),art.col(color)),False,0,inside)
    surface('Scabbard',0,1,0,'3e4238');surface('Scabbard interior',0,.32,0,'252921',True)
    def ring(name,t,extra,material):
        return art.surface(name,mount,36,5,lambda u,v:(section(t,2*pi*u,True)*(1-v)+section(t,2*pi*u,False,extra)*v,art.col(material)),False)
    ring('Mouth ferrule lip',0,.0037,'9a8b6d');surface('Mouth ferrule',0,.030,.0037,'8c7b60')
    for j,(lo,hi) in enumerate(((.103,.132),(.267,.293),(.873,.887))):surface('Scabbard binding '+str(j),lo,hi,.0019,'665d48')
    surface('Chape shell',.944,1,.0025,'968364')
    def end(u,v):
        a=2*pi*u;p=section(1,a,False,.0025);c=section(1,a,False,0);center=Vector((-.154,-.009,-.869));return center.lerp(p,v),art.col('897960')
    art.surface('Chape closed toe',mount,34,4,end)
    # Two separate slings visually attach the body bands to the hip belt.
    for k,t in enumerate((.116,.279)):
        q=section(t,-pi/2);top=Vector((-.010,.017,.026-.028*k))
        path=[q,q+Vector((-.035,.009,.024)),top+Vector((-.042,-.017,-.023)),top,top+Vector((.004,.007,-.023))]
        def strap(u,v):
            f=v*(len(path)-1);i=min(int(f),len(path)-2);point=path[i].lerp(path[i+1],f-i);point.y+=(u-.5)*.015
            return point,art.col('71624f')
        art.surface('Suspension sling '+str(k),mount,5,19,strap,False,.0024)
    guard=D['Dao guard'];parent=guard.parent;bpy.data.objects.remove(guard,do_unlink=True)
    def guard_disk(u,v):
        a=2*pi*u;t=2*v-1;rad=max(.0003,(1-t*t)**.47);z=.051*rad*sin(a)
        return (.027*rad*cos(a),.100+.007*t+.006*(abs(z)/.051)**1.7,z),art.col('8f805d')
    art.surface('Dao guard',parent,46,14,guard_disk)
    def pommel(u,v):
        a=2*pi*u;t=2*v-1;r=max(.0001,(1-t*t)**.48)
        return (.019*r*cos(a),-.146+.009*t,-.003+.018*r*sin(a)),art.col('8f805d')
    art.surface('Dao pommel',parent,32,12,pommel)
    return {'old_middle_extents_model_m':oldsize,'new_middle_width_m':.082,'new_middle_depth_m':.042,'source':'Blender local scabbard section'}
