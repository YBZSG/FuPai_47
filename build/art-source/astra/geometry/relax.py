"""Relax excess cut length between sewn garment openings, then transfer the
evaluated result to the editable dense surface via the actual pattern UV."""
import bpy,math,numpy as np
from math import sin,pi,cos
from mathutils import Vector
from mathutils.kdtree import KDTree
def fitted(D,tag):
    suffixes=('Gathered upper sleeve L','Gathered upper sleeve R','Gathered breeches L','Gathered breeches R','Bias-cut bodice') if tag=='traveler' else ('Bias-cut bodice',)
    scene=bpy.context.scene;things=[];entries=[]
    nu,nv=32,32;fcount=34
    for name in suffixes:
        ob=D[name];m=ob.data;layer=m.uv_layers[0];uv=np.zeros((len(m.vertices),2));seen=set()
        for n,loop in enumerate(m.loops):
            i=loop.vertex_index
            if i in seen:continue
            seen.add(i);u,v=layer.data[n].uv;uv[i]=[u,min(1,max(0,(v-.05)/.90))]
        tree=KDTree(len(uv))
        for i,(u,v) in enumerate(uv):tree.insert((u,v,0),i)
        tree.balance()
        coords=np.array([v.co[:] for v in m.vertices]);q=[]
        for j in range(nv+1):
            for i in range(nu):
                near=tree.find_n((i/nu,j/nv,0),4);ww=np.array([1/max(p[2]**2,1e-11) for p in near]);q.append(np.average(coords[[p[1] for p in near]],weights=ww,axis=0))
        q=np.array(q).reshape(nv+1,nu,3);rests=q.copy();mid=q.mean(1)
        leg='breeches' in name;torso='bodice' in name
        clothlength=.115 if leg else (.055 if torso else .044)
        for j in range(nv+1):
            t=j/nv
            # Keep the shoulder/waist upper end at its dressed location, start
            # the lower hem below its final binding and gather it upward.
            rests[j,:,2]-=clothlength*(1-t)
            rests[j,:,:2]+=(q[j,:,:2]-mid[j,:2])*(.055 if leg else .045)*sin(pi*t)
        faces=[(j*nu+i,j*nu+(i+1)%nu,(j+1)*nu+(i+1)%nu,(j+1)*nu+i) for j in range(nv) for i in range(nu)]
        def geo(label,arr):
            data=bpy.data.meshes.new(label);data.from_pydata(arr.reshape(-1,3).tolist(),[],faces);data.update()
            sim=bpy.data.objects.new(label,data);scene.collection.objects.link(sim);sim.matrix_world=ob.matrix_world.copy()
            things.append(sim);return sim
        sim=geo('Cut cloth '+name,rests)
        sim.shape_key_add(name='Laid out');gather=sim.shape_key_add(name='Gathered at the binding')
        for k,v in enumerate(q.reshape(-1,3)):gather.data[k].co=v
        gather.value=0;gather.keyframe_insert('value',frame=1);gather.value=1;gather.keyframe_insert('value',frame=16)
        pins=sim.vertex_groups.new(name='Stitched openings')
        for j in range(nv+1):
            t=j/nv;w=max(0,1-min(t,1-t)/(.12 if torso else .075))
            for i in range(nu):
                u=i/nu
                support=max(w,.10 if torso else .035)
                if torso:support=max(support,.82*max(0,1-abs(.5+.5*cos(2*pi*u)-(.72-.47*t))/.125))
                pins.add([j*nu+i],support,'REPLACE')
        core=q.copy()
        for j in range(nv+1):
            core[j,:,:2]=mid[j,:2]+(q[j,:,:2]-mid[j,:2])*(.81 if torso else .76)
        collider=geo('Clothed body '+name,core);collider.modifiers.new('Body contact','COLLISION');collider.collision.thickness_outer=.003
        mod=sim.modifiers.new('Dress the cut piece','CLOTH');st=mod.settings;st.quality=8;st.mass=.16;st.tension_stiffness=20;st.compression_stiffness=16;st.shear_stiffness=9;st.bending_stiffness=.18 if not torso else .34;st.vertex_group_mass=pins.name;st.pin_stiffness=1
        mod.collision_settings.distance_min=.0028;mod.collision_settings.use_self_collision=True;mod.collision_settings.self_distance_min=.003;mod.collision_settings.collision_quality=3
        mod.point_cache.frame_end=fcount;entries.append((name,ob,q,uv,sim))
    scene.gravity=(0,0,-6)
    for f in range(1,fcount+1):
        scene.frame_set(f);deps=bpy.context.evaluated_depsgraph_get()
        for item in entries:item[-1].evaluated_get(deps).data.vertices[0].co
    metrics={}
    for name,ob,q,uv,sim in entries:
        e=sim.evaluated_get(deps);dis=np.array([v.co[:] for v in e.data.vertices]).reshape(q.shape)-q
        # Dense authored panels retain the seam positions while receiving the
        # relaxed midsurface. Cloth sections have different cut allowances.
        for _ in range(3):
            lateral=(np.roll(dis,1,axis=1)+np.roll(dis,-1,axis=1))*.5
            dis[1:-1]=.34*dis[1:-1]+.33*lateral[1:-1]+.165*(dis[:-2]+dis[2:])
        if 'sleeve' in name:
            dis*=np.linspace(1,.24,nv+1)[:,None,None]
        blend=.71 if 'breeches' in name else (.56 if 'bodice' in name else .70)
        t=uv[:,1]*nv;u=uv[:,0]*nu;j0=np.minimum(t.astype(int),nv-1);i0=u.astype(int)%nu;j1=j0+1;i1=(i0+1)%nu;v=(t-j0)[:,None];u=(u-np.floor(u))[:,None]
        dx=((dis[j0,i0]*(1-u)+dis[j0,i1]*u)*(1-v)+(dis[j1,i0]*(1-u)+dis[j1,i1]*u)*v)*blend
        mag=np.linalg.norm(dx,axis=1);metrics[name]={'max_m':float(mag.max()),'median_m':float(np.median(mag))}
        for k,v in enumerate(ob.data.vertices):v.co+=Vector(dx[k])
        ob.data.update()
    for thing in things:bpy.data.objects.remove(thing,do_unlink=True)
    scene.frame_set(1);return metrics
