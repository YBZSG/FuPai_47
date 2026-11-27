"""Sew four long robe panels together and dress them over a hip form above a floor."""
import bpy,numpy as np
from math import sin,cos,pi
from mathutils import Vector
from mathutils.kdtree import KDTree
def sew(D):
    scene=bpy.context.scene;cols,rows=18,29;names=['Front riding gore R','Back riding gore R','Back riding gore L','Front riding gore L'];samples=[];original=[];uvs=[];faces=[];seams=[];rests=[]
    def object_mesh(name,pts,fs,edges=[]):
        me=bpy.data.meshes.new(name);me.from_pydata(pts,edges,fs);me.update();ob=bpy.data.objects.new(name,me);scene.collection.objects.link(ob);return ob
    for h,name in enumerate(names):
        ob=D[name];mesh=ob.data;uv=np.zeros((len(mesh.vertices),2))
        for i,l in enumerate(mesh.loops):
            x,y=mesh.uv_layers[0].data[i].uv;uv[l.vertex_index]=(x,min(1,max(0,(y-.05)/.90)))
        vp=np.array([list(ob.matrix_world @ v.co) for v in mesh.vertices])
        tree=KDTree(len(uv))
        for i,(u,t) in enumerate(uv):tree.insert((u,t,0),i)
        tree.balance();q=[]
        for j in range(rows):
            for i in range(cols):
                u=i/(cols-1);t=j/(rows-1);nearest=tree.find_n((u,t,0),4);ws=[1/max(d*d,1e-12) for _,_,d in nearest];q.append(np.average(vp[[ii for _,ii,_ in nearest]],weights=ws,axis=0))
        q=np.array(q).reshape(rows,cols,3);samples.append(q);rest=q.copy()
        # Cut allowance supplies spare transverse length; the pinned waist
        # gathers as it returns to its dressed circumference.
        for j in range(rows):
            t=j/(rows-1);rest[j,:,:2]*=(1+.085*(1-.60*t));rest[j,:,2]-=.035*t**1.4
        rests.append(rest);original.append(vp);uvs.append(uv)
        offset=h*rows*cols
        for j in range(rows-1):
            for i in range(cols-1):
                k=offset+j*cols+i;faces.append((k,k+1,k+1+cols,k+cols))
    for a,acol,b,bcol in ((0,cols-1,1,0),(1,cols-1,2,cols-1),(2,0,3,cols-1),(3,0,0,0)):
        for j in range(rows):
            # Back kick pleat opens below the calf while the wearer strides.
            if a==1 and j>rows*.65:continue
            seams.append((a*rows*cols+j*cols+acol,b*rows*cols+j*cols+bcol))
    q=np.array(samples);rest=np.array(rests);sim=object_mesh('Sewn robe pattern',rest.reshape(-1,3).tolist(),faces,seams)
    sim.shape_key_add(name='Cut width');g=sim.shape_key_add(name='Dressed waist')
    for i,p in enumerate(q.reshape(-1,3)):g.data[i].co=p
    g.value=0;g.keyframe_insert('value',frame=1);g.value=1;g.keyframe_insert('value',frame=14)
    group=sim.vertex_groups.new(name='Waist and hip ease')
    for h in range(4):
        for j in range(rows):
            t=j/(rows-1);w=max(.035,1-t/.20)
            group.add([h*rows*cols+j*cols+i for i in range(cols)],w,'REPLACE')
    floor=object_mesh('Hem floor',[(-2,-2,-.057),(2,-2,-.057),(2,2,-.057),(-2,2,-.057)],[(0,1,2,3)])
    floor.modifiers.new('Ground','COLLISION');floor.collision.thickness_outer=.002
    core=[];cfaces=[]
    for j in range(8):
        z=-.035+j*.158;r=.118+.029*sin(pi*j/7)
        for i in range(32):a=i*pi/16;core.append((r*cos(a),.87*r*sin(a),z))
        if j:
            for i in range(32):k=(j-1)*32+i;l=(j-1)*32+(i+1)%32;cfaces.append((k,l,l+32,k+32))
    form=object_mesh('Hip and legs form',core,cfaces);form.modifiers.new('Supporting form','COLLISION');form.collision.thickness_outer=.004
    mod=sim.modifiers.new('Stitch and drape','CLOTH');st=mod.settings;st.quality=9;st.mass=.19;st.tension_stiffness=26;st.compression_stiffness=18;st.shear_stiffness=9;st.bending_stiffness=.27;st.use_sewing_springs=True;st.sewing_force_max=7;st.vertex_group_mass=group.name;st.pin_stiffness=1
    cl=mod.collision_settings;cl.use_self_collision=True;cl.distance_min=.0028;cl.self_distance_min=.003;cl.collision_quality=3;mod.point_cache.frame_end=43
    for f in range(1,44):
        scene.frame_set(f);deps=bpy.context.evaluated_depsgraph_get();sim.evaluated_get(deps).data.vertices[0].co
    actual=np.array([v.co[:] for v in sim.evaluated_get(deps).data.vertices]).reshape(q.shape);delta=actual-q
    def displacement(h,uv):
        t=np.clip(uv[:,1],0,1)*(rows-1);u=np.clip(uv[:,0],0,1)*(cols-1);j0=np.minimum(t.astype(int),rows-2);i0=np.minimum(u.astype(int),cols-2);v=(t-j0)[:,None];w=(u-i0)[:,None];d=delta[h]
        return .47*((d[j0,i0]*(1-w)+d[j0,i0+1]*w)*(1-v)+(d[j0+1,i0]*(1-w)+d[j0+1,i0+1]*w)*v)
    for h,name in enumerate(names):
        ob=D[name];dx=displacement(h,uvs[h]);M=ob.matrix_world.inverted().to_3x3()
        for i,off in enumerate(dx):
            dd=M @ Vector(off)
            for shape in ob.data.shape_keys.key_blocks:shape.data[i].co+=dd
        ob.data.update()
        if name.startswith('Front'):
            facing=D['Open robe facing '+name[-1]];m=facing.data;uv=np.zeros((len(m.vertices),2))
            for n,l in enumerate(m.loops):
                x,y=m.uv_layers[1].data[n].uv;uv[l.vertex_index]=(x,1-y)
            dx=displacement(h,uv)
            for i,p in enumerate(m.vertices):p.co+=M @ Vector(dx[i])
            m.update()
    # Register the sewn under-robe edges in world coordinates before binding.
    # Use each edge's true midpoint so the thickness of both selvages survives.
    stored=[]
    for h,name in enumerate(names):
        ob=D[name];uv=uvs[h];pts=np.array([ob.matrix_world @ k.co for k in ob.data.shape_keys.key_blocks[0].data]);stored.append(pts)
    for a,ua,b,ub,limit in ((0,1,1,0,1),(1,1,2,1,.66),(2,0,3,1,1),(3,0,0,0,1)):
        param=np.linspace(0,1,101)
        def edge(h,u):
            mask=np.isclose(uvs[h][:,0],u);v=uvs[h][mask,1];xyz=stored[h][mask];order=np.argsort(v);v=v[order];xyz=xyz[order];q,ids,cnt=np.unique(np.round(v,6),return_index=True,return_counts=True)
            xyz=np.add.reduceat(xyz,ids,axis=0)/cnt[:,None]
            return np.array([np.interp(param,q,xyz[:,i]) for i in range(3)]).T
        ea,eb=edge(a,ua),edge(b,ub);seam_delta=(eb-ea)*.5
        for h,u,sgn in ((a,ua,1),(b,ub,-1)):
            ob=D[names[h]];uv=uvs[h];t=uv[:,1];inv=ob.matrix_world.inverted().to_3x3()
            width=np.abs(uv[:,0]-u);w=np.clip(1-width/.14,0,1)**1.65
            if limit<1:w*=np.clip((limit+.055-t)/.055,0,1)
            disp=np.array([np.interp(t,param,seam_delta[:,k]) for k in range(3)]).T*(sgn*w[:,None])
            for i,x in enumerate(disp):
                if w[i]:
                    off=inv @ Vector(x)
                    for key in ob.data.shape_keys.key_blocks:key.data[i].co+=off
            ob.data.update()
    for ob in (sim,form,floor):bpy.data.objects.remove(ob,do_unlink=True)
    scene.frame_set(1)
    return {'cycles':43,'sewing_edges':len(seams),'median_displacement_m':float(.47*np.median(np.linalg.norm(delta,axis=3))),'max_displacement_m':float(.47*np.linalg.norm(delta,axis=3).max())}
