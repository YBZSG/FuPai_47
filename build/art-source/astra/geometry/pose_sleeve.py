"""Release the excess hanging sleeve around the fixed shoulder and moving wrist."""
import bpy,numpy as np
from math import pi,sin,cos
from mathutils import Vector
from mathutils.kdtree import KDTree
def get_data(obj):
    m=obj.data;uv=np.zeros((len(m.vertices),2));coords=[]
    verts=m.shape_keys.key_blocks[0].data if m.shape_keys else m.vertices
    for v in verts:coords.append(obj.matrix_world @ v.co)
    for n,l in enumerate(m.loops):
        x,y=m.uv_layers[0].data[n].uv;uv[l.vertex_index]=(x,min(1,max(0,(y-.05)/.90)))
    return uv,np.array(coords)
def solve(D,rest):
    rows,cols=25,30;scene=bpy.context.scene;things=[];reports={}
    def geo(n,p,f,edges=[]):
        m=bpy.data.meshes.new(n);m.from_pydata(p,edges,f);m.update();obj=bpy.data.objects.new(n,m);scene.collection.objects.link(obj);things.append(obj);return obj
    def capsule(a,b,r):
        direction=(b-a).normalized();n=direction.cross(Vector((1,0,0))).normalized();t=direction.cross(n);p=[];f=[]
        for j in range(9):
            v=j/8;center=a.lerp(b,v);radius=r*(.86+.14*sin(pi*v))
            for i in range(16):p.append(center+radius*(n*cos(i*pi/8)+t*sin(i*pi/8)))
            if j:
                for i in range(16):k=(j-1)*16+i;l=(j-1)*16+(i+1)%16;f.append((k,l,l+16,k+16))
        ob=geo('Supporting arm',p,f);ob.modifiers.new('Fabric contact','COLLISION');ob.collision.thickness_outer=.004
    for name in ('Torso','Pelvis'):
        c=D[name].matrix_world.translation
        capsule(c+Vector((0,0,-.020)),c+Vector((0,0,.29 if name=='Torso' else -.45)),.132 if name=='Torso' else .13)
    jobs=[]
    for side in 'LR':
        body=D['Hanging rectangular sleeve '+side];cap=D['Sewn lower sleeve end '+side]
        uv,p=get_data(body);tree=KDTree(len(uv))
        for i,(u,v) in enumerate(uv):tree.insert((u,v,0),i)
        tree.balance();q=[];old=[]
        for j in range(rows):
            for i in range(cols):
                nn=tree.find_n((i/cols,j/(rows-1),0),4);ids=[k for _,k,_ in nn];w=[1/max(d*d,1e-12) for _,_,d in nn]
                q.append(np.average(p[ids],weights=w,axis=0));old.append(np.average(rest[side][ids],weights=w,axis=0))
        q=np.array(q).reshape(rows,cols,3);old=np.array(old).reshape(rows,cols,3);faces=[(j*cols+i,j*cols+(i+1)%cols,(j+1)*cols+(i+1)%cols,(j+1)*cols+i) for j in range(rows-1) for i in range(cols)]
        # The bag end is sewn together, except the upper wrist opening.
        edges=[]
        for i in range(cols):
            a=2*pi*i/cols
            if sin(a)>-.26:continue
            k=round(((pi-a)%(2*pi))/(2*pi)*cols)%cols
            if i<k:edges.append(((rows-1)*cols+i,(rows-1)*cols+k))
        sim=geo('Loose sleeve '+side,old.reshape(-1,3).tolist(),faces,edges);sim.shape_key_add(name='Cut sleeve');key=sim.shape_key_add(name='Bring wrist to resting position')
        for i,v in enumerate(q.reshape(-1,3)):key.data[i].co=v
        key.value=0;key.keyframe_insert('value',frame=1);key.value=1;key.keyframe_insert('value',frame=20)
        pins=sim.vertex_groups.new(name='Shoulder and cuff stitching')
        sh,el,wr=(D[n+side].matrix_world.translation for n in ('Shoulder','Elbow','Wrist'))
        capsule(sh,el,.051);capsule(el,wr,.038)
        for j in range(rows):
            t=j/(rows-1)
            for i in range(cols):
                rear=(1-sin(2*pi*i/cols))*.5
                shoulder=max(0,1-t/.18);supported=max(0,1-rear/.42)
                grip=supported*(.45+.55*t)
                w=max(.045,shoulder,grip)
                pins.add([j*cols+i],w,'REPLACE')
        mod=sim.modifiers.new('Gravity and sewn cuff','CLOTH');st=mod.settings;st.quality=9;st.mass=.19;st.tension_stiffness=23;st.compression_stiffness=16;st.shear_stiffness=8;st.bending_stiffness=.23;st.vertex_group_mass=pins.name;st.pin_stiffness=1;st.use_sewing_springs=True;st.sewing_force_max=5
        col=mod.collision_settings;col.distance_min=.0025;col.use_self_collision=True;col.self_distance_min=.003;col.collision_quality=3;mod.point_cache.frame_end=42
        jobs.append((side,body,cap,uv,q,sim))
    for frame in range(1,43):
        scene.frame_set(frame);deps=bpy.context.evaluated_depsgraph_get()
        for job in jobs:job[-1].evaluated_get(deps).data.vertices[0].co
    for side,body,cap,uv,q,sim in jobs:
        actual=np.array([v.co[:] for v in sim.evaluated_get(deps).data.vertices]).reshape(q.shape);d=actual-q
        reports[side]={'median_displacement_m':float(np.median(np.linalg.norm(d,axis=2))),'solver_frames':42}
        for ob in (body,cap):
            gu,orig=get_data(ob)
            if ob==cap:
                a=-.14-(pi-.28)*gu[:,0];u=(a%(2*pi))/(2*pi);t=np.ones(len(a))
            else:u=gu[:,0];t=gu[:,1]
            x=u*cols;j=t*(rows-1);i0=x.astype(int)%cols;i1=(i0+1)%cols;j0=np.minimum(j.astype(int),rows-2);j1=j0+1;b=(x-np.floor(x))[:,None];c=(j-j0)[:,None]
            dx=((d[j0,i0]*(1-b)+d[j0,i1]*b)*(1-c)+(d[j1,i0]*(1-b)+d[j1,i1]*b)*c)*.69
            inv=ob.matrix_world.inverted().to_3x3()
            for i,v in enumerate(dx):
                dd=inv @ Vector(v)
                for k in ob.data.shape_keys.key_blocks:k.data[i].co+=dd
            ob.data.update()
    for ob in reversed(things):bpy.data.objects.remove(ob,do_unlink=True)
    scene.frame_set(1);return reports
