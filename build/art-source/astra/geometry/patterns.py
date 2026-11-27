"""Cut, stitch and dress flat pattern blocks. Flat key defines the solver's unstressed edge lengths."""
from math import pi,sin,cos,sqrt,exp,atan,tanh
import numpy as np,bpy
from mathutils import Vector
import creek_cast as art

def dress(D):
    import anatomical
    support=anatomical.shoulder(D)
    scene=bpy.context.scene;temporary=[];jobs=[];armholes={};nu,nv=27,38
    def sample(t,vals):return float(np.interp(t,np.linspace(0,1,len(vals)),vals))
    def temp(n,p,faces,edges=[]):
        m=bpy.data.meshes.new(n);m.from_pydata(p,edges,faces);m.update();ob=bpy.data.objects.new(n,m);scene.collection.objects.link(ob);temporary.append(ob);return ob
    def block(kind,s,l,index):
        name={'pants':'Gathered breeches ','sleeve':'Gathered upper sleeve ','torso':'Bias-cut bodice'}[kind]+(l if kind!='torso' else '')
        old=D[name];parent=old.parent;deferred=old.name+'_replaced';old.name=deferred
        pieces=['front','back'] if kind!='torso' else ['inside','back','outside']
        p=[];flat=[];faces=[];stitches=[];uv=[];weights=[];ids={}
        def profile(t):
            if kind=='pants':
                # Cut a modest seat, a relatively straight knee, and a calf cuff.
                return (sample(t,[.088,.099,.105,.103,.097,.089,.070,.049]),sample(t,[.091,.103,.104,.099,.095,.086,.073,.049]),.031-.681*t)
            if kind=='sleeve':
                return (sample(t,[.056,.062,.062,.064,.070,.071,.062,.045]),sample(t,[.067,.073,.075,.077,.078,.081,.068,.045]),.012-.409*t)
            return (sample(t,[.145,.142,.147,.161,.172,.184,.199,.202,.195]),sample(t,[.090,.092,.101,.110,.116,.119,.117,.104,.080]),-.035+.474*t)
        for k,part in enumerate(pieces):
            start=len(p);ids[part]=start
            for j in range(nv):
                t=j/(nv-1);rx,ry,z=profile(t)
                for i in range(nu):
                    u=i/(nu-1)
                    if kind=='torso':
                        # The long bias selvage traverses the sternum into the sash.
                        # Back shoulders slope toward the armholes.
                        if part=='back':
                            a=pi+pi*u;x=rx*cos(a);y=ry*sin(a)-.069*abs(cos(a))**5*sin(pi*min(1,max(0,(t-.63)/.37)))
                            height=z+.021*t**5-.045*(abs(cos(a))**1.8)*t**5
                            cutx=(u-.5)*(pi*(rx+ry)*.5)*1.025;cutz=height
                        else:
                            side=-1 if part=='outside' else 1
                            inner=side*(-.64+.985*t**1.30)
                            aend=np.arccos(np.clip(inner,-.99,.99))
                            a=(pi if side<0 else 0)*(1-u)+aend*u
                            x=rx*cos(a);y=ry*sin(a)+(.009 if part=='outside' else .002)*sin(a)+.069*(1-u)**4*sin(pi*min(1,max(0,(t-.63)/.37)))
                            height=z+t**5*(.015*u-.056*(1-u))
                            span=abs((pi if side<0 else 0)-aend)*(.54*rx+.46*ry)
                            cutx=side*u*span*(1+.056*sin(pi*t));cutz=height+.014*t*(1-t)*u
                        # Front and back shoulder seams meet from the neck point
                        # to the acromion; they do not terminate at the collar.
                        sidefrac=min(1,abs(x)/rx)
                        if t>.67:y*=1-.91*t**7*sidefrac**2
                        if t>.70 and sidefrac>.45:
                            hit,pt,_,_=support.ray_cast((x,y,.63),(0,0,-1),distance=.42)
                            if hit:height+=min(.024,max(0,pt.z+.007-height))*min(1,(t-.70)/.16)
                        pin=max(.995 if t<.051 else 0,.92*max(0,1-(1-t)/.112),.06)
                        if part!='back' and u>.90:pin=max(pin,.60*(1-.55*sin(pi*t)))
                    else:
                        a=(pi*u if part=='front' else pi+pi*u);c,ss=cos(a),sin(a)
                        if kind=='pants':
                            x=s*.008*sin(pi*t)+rx*c;y=ry*ss-.010*sin(pi*t)
                            height=z+.014*t**5*cos(a+.70*s)-.015*(1-t)**6*max(0,c*s)
                            ease=1+.095*sin(pi*t)**.75+.11*exp(-((t-.66)/.14)**2)
                            cutx=(u-.5)*pi*(rx+ry)*.5*ease
                            cutz=height-.103*(.5+.5*tanh((t-.67)/.17))+.021*sin(pi*u+.48*k)*t*(1-t)
                        else:
                            # The shoulder seam crosses the clavicle. The lower
                            # armhole seam sits deeper on the underarm side.
                            transition=min(1,t/.39);transition*=transition*(3-2*transition)
                            cap=max(0,1-t/.33)**1.15
                            x=-s*.027*cap+s*.013*transition+c*rx*(.15+.85*transition)
                            y=ry*ss
                            height=z-.054*cap+s*c*.089*cap-.016*cos(a+.62*s)*t**4
                            ease=1+.09*sin(pi*t)+.15*exp(-((t-.67)/.18)**2)
                            cutx=(u-.5)*pi*(rx+ry)*.5*ease
                            cutz=height-.085*(.5+.5*tanh((t-.66)/.18))+.025*sin(pi*u+.39*k)*(1-t)**2
                        pin=max(.995*max(0,1-min(t,1-t)/(.074 if kind=='pants' else .085)),.015)
                    # Position panels around the live form without any sculpted folds.
                    p.append((x,y,height));flat.append((cutx+k*.61,0,cutz));weights.append(pin);uv.append((u,t))
                    if i and j:
                        h=len(p)-1;verts=(h-nu-1,h-nu,h,h-1)
                        faces.append(tuple(reversed(verts)) if kind!='torso' or part=='outside' else verts)
        def sew(a,edgea,b,edgeb,limit=1):
            for j in range(nv):
                if j/(nv-1)<=limit:stitches.append((ids[a]+j*nu+edgea,ids[b]+j*nu+edgeb))
        if kind=='torso':
            sew('inside',0,'back',nu-1,.72);sew('outside',0,'back',0,.72)
            for side,part in [(1,'inside'),(-1,'outside')]:
                backstart=ids['back']+(nv-1)*nu
                for i in range(nu-2):
                    top=ids[part]+(nv-1)*nu+i;x=p[top][0]
                    j=min(range(nu),key=lambda n:abs(p[backstart+n][0]-x))
                    stitches.append((top,backstart+j))
        else:
            sew('front',0,'back',nu-1);sew('front',nu-1,'back',0)
        # Keep garment workspaces isolated during dressing so they all use the
        # intended body form and cover the same number of simulated frames.
        offset=Vector((index*2.,0,1.30));arranged=[]
        for xyz,(u,t) in zip(p,uv):
            v=Vector(xyz)
            if kind!='torso':
                v.z-=(.119 if kind=='pants' else .082)*(.5+.5*tanh((t-.61)/.18))
                v.x*=1+.085*t*t;v.y*=1+.085*t*t
            arranged.append(v+offset)
        sim=temp('Cut and sew '+name,arranged,faces,stitches)
        sim.shape_key_add(name='Arranged at seams');rest=sim.shape_key_add(name='Flat cut pieces');rest.value=0
        for i,x in enumerate(flat):rest.data[i].co=Vector(x)+offset
        if kind!='torso':
            pulled=sim.shape_key_add(name='Draw up over the binding')
            for i,x in enumerate(p):pulled.data[i].co=Vector(x)+offset
            pulled.value=0;pulled.keyframe_insert('value',frame=1);pulled.value=1;pulled.keyframe_insert('value',frame=25)
        pinned=sim.vertex_groups.new(name='Bindings')
        for i,w in enumerate(weights):pinned.add([i],w,'REPLACE')
        core=[];cf=[]
        for j in range(29):
            t=j/28;rx,ry,z=profile(t)
            for i in range(40):
                a=2*pi*i/40
                if kind=='sleeve':
                    core.append((s*(-.027*max(0,1-t/.30)+.012*t)+rx*.79*cos(a),ry*.78*sin(a),z-.035*(1-t)**3))
                elif kind=='pants':core.append((s*.008*sin(pi*t)+rx*.88*cos(a),ry*.86*sin(a)-.010*sin(pi*t),z))
                else:core.append((rx*.92*cos(a),ry*.94*sin(a),z))
            if j:
                for i in range(40):
                    a=(j-1)*40+i;b=(j-1)*40+(i+1)%40;cf.append((a+40,b+40,b,a) if kind!='torso' else (a,b,b+40,a+40))
        form=temp('Dressing form '+name,[Vector(x)+offset for x in core],cf)
        form.modifiers.new('Form contact','COLLISION');form.collision.thickness_outer=.003
        mod=sim.modifiers.new('Sew flat pattern','CLOTH');st=mod.settings;st.quality=10;st.mass=.17;st.tension_stiffness=24;st.compression_stiffness=18;st.shear_stiffness=10;st.bending_stiffness=.11 if kind!='torso' else .22;st.use_sewing_springs=True;st.sewing_force_max=12;st.vertex_group_mass=pinned.name;st.pin_stiffness=1;st.rest_shape_key=rest
        cc=mod.collision_settings;cc.distance_min=.002;cc.use_self_collision=True;cc.self_distance_min=.0027;cc.collision_quality=3;mod.point_cache.frame_end=61
        jobs.append((name,kind,parent,old,p,flat,uv,faces,stitches,sim,offset))
    block('torso',1,'',0)
    for j,(s,l) in enumerate([(-1,'L'),(1,'R')]):
        block('sleeve',s,l,1+2*j);block('pants',s,l,2+2*j)
    scene.gravity=(0,0,-8.0)
    for frame in range(1,62):
        scene.frame_set(frame);deps=bpy.context.evaluated_depsgraph_get()
        for job in jobs:job[-2].evaluated_get(deps).data.vertices[0].co
    stats={}
    for name,kind,parent,old,q,flat,uv,faces,edges,sim,offset in jobs:
        actual=np.array([v.co-offset for v in sim.evaluated_get(deps).data.vertices]);base=np.asarray(q)
        stats[name]={'flat_panels':3 if kind=='torso' else 2,'sewing_edges':len(edges),'solver_frames':61,'median_drape_m':float(np.median(np.linalg.norm(actual-base,axis=1)))}
        # Preserve exact sewn contact when removing the simulation stitches and
        # applying physical fabric thickness.
        groups={}
        for i,j in edges:
            a=groups.get(i,{i});b=groups.get(j,{j});joined=a|b
            for index in joined:groups[index]=joined
        for group in {frozenset(g) for g in groups.values()}:
            idx=list(group);actual[idx]=actual[idx].mean(axis=0)
        if kind=='torso':
            # Extend both bodice panels over the deltoid and down the upper arm.
            # Their original outermost columns become the upper sleeve fabric,
            # moving the sleeve attachment below the acromion.
            grid=actual.reshape(3,nv,nu,3);first=int(np.floor(.72*(nv-1)))
            for side,part,bc in ((1,0,-1),(-1,2,0)):
                sleevejob=next(job for job in jobs if job[0]=='Gathered upper sleeve '+('R' if side==1 else 'L'))
                sleeve_sim,sleeve_offset=sleevejob[-2:]
                arm=sleevejob[2];to_body=D['Torso'].matrix_world.inverted()@arm.matrix_world
                rows=np.array([v.co-sleeve_offset for v in sleeve_sim.evaluated_get(deps).data.vertices]).reshape(2,nv,nu,3)
                for k,panel in enumerate((part,1)):
                    col=0 if k==0 else bc
                    for j in range(first,nv):
                        t=(j-first)/(nv-1-first)
                        a=np.arccos(np.clip((2*t-1)/side,-1,1))
                        u=a/pi if k==0 else 1-a/pi
                        at=u*(nu-1);i=min(int(at),nu-2);f=at-i
                        point=to_body@Vector((1-f)*rows[k,7,i]+f*rows[k,7,i+1])
                        org=grid[panel,j,col].copy();move=np.array(point)-org
                        for off in range(10):
                            column=off if col==0 else nu-1-off
                            w=(1-off/10)**1.35
                            grid[panel,j,column]+=move*w
                            grid[panel,j,column,2]+=.036*sin(pi*w)*t**2
            # Pull the simulated shoulder seam onto the clavicle and deltoid.
            # The pinned sewing springs otherwise leave an upturned outer lip.
            for ix,(x,y,z) in enumerate(actual):
                w=np.clip((z-.322)/.072,0,1)*np.clip((abs(x)-.071)/.07,0,1)
                if w:
                    crest=.452-.32*(abs(x)-.071)-1.24*(abs(x)-.071)**2
                    actual[ix,2]=z-w*max(0,z-crest)
            # Keep the true two-sided boundary of each armhole in torso space.
            # The sewn crown of the separate sleeve shares these very points,
            # so there is no overlaid saddle or projecting shoulder cap.
            grid=actual.reshape(3,nv,nu,3)
            first=int(np.floor(.72*(nv-1)))
            for side,front,backcol in ((1,0,-1),(-1,2,0)):
                frontedge=grid[front,first:,0].copy();backedge=grid[1,first:,backcol].copy()
                for index in (0,-1):
                    mid=(frontedge[index]+backedge[index])*.5
                    frontedge[index]=mid;backedge[index]=mid
                fronttan=frontedge-grid[front,first:,1]
                backtan=backedge-grid[1,first:,-2 if side==1 else 1]
                armholes[side]=((frontedge,fronttan),(backedge,backtan))
        if kind=='sleeve':
            source=actual.reshape(2,nv,nu,3).copy();arr=actual.reshape(2,nv,nu,3)
            for jj in range(nv):
                tj=7+(nv-8)*jj/(nv-1);j0=min(int(tj),nv-2);f=tj-j0
                arr[:,jj]=(1-f)*source[:,j0]+f*source[:,j0+1]
            side=1 if name.endswith('R') else -1;torso=D['Torso'];arm=D['Shoulder'+name[-1]]
            to_arm=arm.matrix_world.inverted() @ torso.matrix_world
            for k,start in enumerate((0,nu*nv)):
                edge,tangent=armholes[side][k]
                for i in range(nu):
                    a=pi*i/(nu-1)+pi*k;h=(1+side*cos(a))*.5;t=h*(len(edge)-1)
                    j0=min(int(t),len(edge)-2);f=t-j0;point=(1-f)*edge[j0]+f*edge[j0+1]
                    target=to_arm @ Vector(point);target=np.array(target)
                    cross=to_arm.to_3x3() @ Vector((1-f)*tangent[j0]+f*tangent[j0+1])
                    follow=actual[start+9*nu+i].copy()
                    travel=np.linalg.norm(follow-target)
                    along=np.array(cross.normalized())*travel if cross.length>.0002 else follow-target
                    for j in range(9):
                        g=j/9
                        rounded=target*(1-g)+follow*g+(along-(follow-target))*g*(1-g)**3
                        rounded[0]+=side*.012*sin(pi*g)*h
                        actual[start+j*nu+i]=rounded
        m=bpy.data.meshes.new(name);m.from_pydata(actual.tolist(),[],faces);m.update();ob=bpy.data.objects.new(name,m);scene.collection.objects.link(ob);ob.parent=parent;m.materials.append(art.mat)
        for f in m.polygons:f.use_smooth=True
        c=m.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT');m.color_attributes.active_color=c
        for v in c.data:v.color_srgb=art.col('534d41' if kind=='pants' else 'a49b86')
        lay=m.uv_layers.new(name='Weft')
        for i,l in enumerate(m.loops):
            x,y=uv[l.vertex_index];lay.data[i].uv=(x,.05+.9*y)
        if kind=='sleeve':
            coords=m.uv_layers.new(name='Physics coordinates')
            for i,l in enumerate(m.loops):
                idx=l.vertex_index;u,t=uv[idx];part=idx//(nu*nv);coords.data[i].uv=(.5*(part+u),1-t)
            bpy.data.objects.remove(D['Rolled sleeve extension '+name[-1]],do_unlink=True)
        # Flat construction remains individually editable in each clothing mesh.
        ob.shape_key_add(name='Basis');key=ob.shape_key_add(name='Flat cutting layout');key.value=0
        for i,x in enumerate(flat):key.data[i].co=Vector(x)
        solid=ob.modifiers.new('Sewn cloth edge','SOLIDIFY');solid.thickness=.0021;solid.offset=0
        bpy.data.objects.remove(old,do_unlink=True)
    for ob in reversed(temporary):bpy.data.objects.remove(ob,do_unlink=True)
    body=D['Bias-cut bodice'];bpy.context.view_layer.update()
    def profile_robe(z):
        t=min(1,max(0,(z+.035)/.474))
        return sample(t,[.145,.142,.147,.161,.172,.184,.199,.202,.195]),sample(t,[.090,.092,.101,.110,.116,.119,.117,.104,.080]),z
    for sign in (-1,1):
        name='Folded lapel '+str(sign);old=D[name];parent=old.parent;bpy.data.objects.remove(old,do_unlink=True)
        def collar(u,v):
            z=.093+.366*v if sign<0 else .283+.177*v
            x=(.108-.180*v if sign<0 else -.005+.082*v)+(u-.5)*(.043 if sign<0 else .034)
            hit,pt,_,_=body.ray_cast((x,.38,z),(0,-1,0))
            rx,ry,_=profile_robe(z)
            expected=ry*sqrt(max(.025,1-(x/rx)**2))
            y=max(min(pt.y,expected+.012),expected-.004) if hit else expected
            return (x,y+(.0065 if sign<0 else .003)+.002*sin(pi*u),z),art.col('b0a58e')
        art.surface(name,parent,11,50,collar,True,.002)
    def lining(u,v):
        a=.18+(pi-.36)*u
        z=.173+.305*v
        w=.084+.078*(1-v);d=.057+.029*(1-v)
        return (w*cos(a),d*sin(a)-.007,z),art.col('756d5c')
    art.surface('Inner cloth at neckline',D['Torso'],39,23,lining,True,.0016)
    for n in ['Folded silk collar','Crossed scarf fold 0','Crossed scarf fold 1']:
        bpy.data.objects.remove(D[n],do_unlink=True)
    def silk(u,v):
        a=2*pi*u;ca,sa=cos(a),sin(a);front=max(0,sa)
        phase=v-.36-.25*cos(a+.46)
        d=.008*max(0,1-abs(phase)/.18)-.005*max(0,1-abs(phase-.15)/.09)
        r=.073+.021*(1-v)+d
        z=.448+.054*v+.012*ca-.044*front**1.55*(1-v)**.83+.007*sin(2*a+.64*v)
        return ((r+.006)*ca,(r+.004)*sa,z),art.col('a54532')
    art.surface('Folded silk collar',D['Torso'],80,27,silk,True,.0022)
    art.scene.collection.objects.unlink(support)
    scene.frame_set(1);return stats
