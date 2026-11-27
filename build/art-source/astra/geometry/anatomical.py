"""Fit and pose the articulated HM08 fingers; fit shoulder support from the same body."""
from pathlib import Path
import json,os,bpy,numpy as np
from math import atan2,acos,cos,sin,sqrt,exp
from mathutils import Vector,Matrix
import creek_cast as art
ROOT=Path(__file__).resolve().parent
data=None
def load():
    global data
    if data is not None:return data
    pts=[];skin=[];group=''
    for row in (ROOT/'base-head-source.obj').read_text().splitlines():
        if row.startswith('v '):pts.append([float(x) for x in row.split()[1:4]])
        elif row.startswith('g '):group=row[2:]
        elif group=='body' and row.startswith('f '):skin.append([int(s.split('/')[0])-1 for s in row.split()[1:]])
    v=np.array(pts);rig=json.loads((ROOT/'default.mhskel').read_text());weights=json.loads((ROOT/'default_weights.mhw').read_text())['weights']
    j={n:np.mean(v[idx],axis=0) for n,idx in rig['joints'].items()};data=v,skin,rig,weights,j;return data
def obj(name,points,faces,parent,shade):
    m=bpy.data.meshes.new(name);m.from_pydata(points,[],faces);m.update()
    o=bpy.data.objects.new(name,m);art.scene.collection.objects.link(o);o.parent=parent;m.materials.append(art.mat)
    for f in m.polygons:f.use_smooth=True
    cl=m.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT');m.color_attributes.active_color=cl
    for c in cl.data:c.color_srgb=art.col(shade)
    return o
def hands(D,master):
    v,skin,rig,weights,j=load()
    for l,s,native in [('L',-1,'R'),('R',1,'L')]:
        wrist=D['Wrist'+l]
        for o in list(wrist.children):
            if o.name.startswith(('Palm ','Digit ','Opposing thumb ')):bpy.data.objects.remove(o,do_unlink=True)
        def joint(n,k='head'):return j[rig['bones'][n+'.'+native][k]]
        origin=joint('wrist');mcp=np.array([joint('finger'+str(k)+'-1') for k in range(2,6)])
        distal=Vector(mcp.mean(0)-origin).normalized();wide=Vector(mcp[0]-mcp[-1]);wide=(wide-distal*distal.dot(wide)).normalized();normal=wide.cross(distal).normalized()
        mat=np.array([normal,wide,distal]);mat[0]*=-s;mat[2]*=-1
        def local(p):return Vector(mat @ (p-origin))*.103
        base=np.array([local(p) for p in v]);use=np.zeros(len(v));track={}
        for n,w in weights.items():
            if n.endswith('.'+native) and n.startswith(('finger','meta','wrist')):
                for i,k in w:use[i]+=k;track.setdefault(i,[]).append((n,k))
        weapon_hand=l=='R' and not master
        if weapon_hand:
            elbow=local(joint('lowerarm01'))
            fore=elbow.normalized()
            radial=base-np.outer(base@np.array(fore),np.array(fore))
            extension=(base@np.array(fore)>-.020)&(base@np.array(fore)<.202)&(np.linalg.norm(radial,axis=1)<.065)
            for i in np.flatnonzero(extension):
                q=Vector(base[i]);weight=np.clip(q.dot(fore)/.043,0,1)
                base[i]=q.lerp(fore.rotation_difference(Vector((0,0,1)))@q,weight)
        else:extension=np.zeros(len(v),dtype=bool)
        faces=[f for f in skin if all(extension[i] or use[i]>.03 or (np.linalg.norm(v[i]-origin)<.58 and -.023<base[i,2]<.034) for i in f)]
        ids=sorted({i for f in faces for i in f});remap={i:k for k,i in enumerate(ids)}
        closed=(l=='R' and not master) or (l=='L' and master)
        transforms={};tips={}
        grip_bias=-.51 if weapon_hand else 0.
        G=Matrix.Rotation(grip_bias,3,'X')
        handle_z=-.088 if not master and l=='R' else -.105
        for finger in range(1,6):
            pre=Matrix.Identity(4)
            for seg in range(1,4):
                name=f'finger{finger}-{seg}';full=name+'.'+native
                p=local(joint(name));tip=local(joint(name,'tail'));start=pre @ p;orient=pre.to_3x3() @ (tip-p)
                if closed:
                    if finger==1:
                        direction=((s*.38,.34,-.86),(s*.36,-.24,-.90),(-s*.31,-.74,-.60))[seg-1]
                        newdir=Vector(direction).normalized()
                    else:
                        core=Vector((s*.022,0,handle_z))
                        gripstart=core+G.transposed()@(start-core)
                        center=Vector((s*.022,gripstart.y,handle_z))
                        d=gripstart-center;angle=atan2(d.z,s*d.x)
                        endradius=(.0255,.024,.0198)[seg-1];radius=sqrt(d.x*d.x+d.z*d.z)
                        length=(tip-p).length;dy=.0017*(finger-3)*(.7 if seg==1 else .35)
                        cosgap=(radius**2+endradius**2-length**2+dy**2)/(2*radius*endradius)
                        turn=acos(max(-.995,min(.995,cosgap)))
                        goal=center+Vector((s*endradius*cos(angle+turn),dy,endradius*sin(angle+turn)))
                        newdir=(core+G@(goal-core)-start).normalized()
                    olddir=(tip-p).normalized();oldn=Vector((-s,0,0));oldn=(oldn-olddir*olddir.dot(oldn)).normalized()
                    midpoint=start+newdir*(tip-p).length*.5
                    core=Vector((s*.022,0,handle_z))
                    axis=core+(G@Vector((0,1,0)))*(midpoint-core).dot(G@Vector((0,1,0)))
                    newn=(midpoint-axis).normalized()
                    newn=(newn-newdir*newdir.dot(newn)).normalized() if abs(newn.dot(newdir))<.98 else pre.to_3x3()@oldn
                    rb=Matrix((olddir,oldn,olddir.cross(oldn))).transposed();tb=Matrix((newdir,newn,newdir.cross(newn))).transposed()
                    orient=tb@rb.transposed()
                    if finger==1:
                        # Transport the thumb's native nail frame through the CMC
                        # opposition, leaving the pad and metacarpal free of axial twist.
                        # Native metacarpal roll stays continuous with the wrist.
                        previous=pre.to_3x3()
                        orient=(previous@olddir).rotation_difference(newdir).to_matrix()@previous
                        if seg==1:orient=previous.to_quaternion().slerp(orient.to_quaternion(),.56).to_matrix()
                    rot=orient.to_4x4();pre=Matrix.Translation(start)@rot@Matrix.Translation(-p)
                transforms[full]=pre
                if closed and seg==3:tips[full]=(p.copy(),tip.copy(),oldn.copy())
        out=[]
        for i in ids:
            p=Vector(base[i]);posed=Vector((0,0,0));total=0
            for n,w in track.get(i,[]):
                surface=p.copy()
                if n in tips:
                    a,b,outward=tips[n];axis=(b-a).normalized();lateral=axis.cross(outward)
                    along=(p-a).dot(axis)/(b-a).length
                    width=.0064 if n.startswith('finger5') else .0079
                    across=(p-a).dot(lateral)/width
                    depth=(p-a).dot(outward)
                    if .18<along<1.24 and abs(across)<1 and depth>.0006:
                        dome=(.0058 if n.startswith('finger5') else .0067)*sqrt(max(0,1-across**2))*sqrt(max(0,1-((along-.69)/.56)**2))
                        surface+=outward*max(0,dome-depth)
                posed+=(transforms[n]@surface if n in transforms else surface)*w;total+=w
            if total<1:posed+=p*(1-total)
            if not master and l=='R':
                # The hilt crosses the palm on a bias; the carpus remains with
                # the forearm instead of twisting the whole wrist through 90°.
                palmar=max(0,min(1,(p.x+.004)/.012))
                thenar=exp(-((p.y-.019)/.016)**2-((p.z+.043)/.031)**2)
                hypothenar=exp(-((p.y+.022)/.014)**2-((p.z+.050)/.038)**2)
                metacarpal=exp(-((p.z+.079)/.013)**2-(p.y/.037)**4)
                posed.x+=palmar*(.011*thenar+.008*hypothenar+.004*metacarpal)
                # Rotate about the carpal joint. A hinge about the middle of
                # the hilt displaced the base of the thumb relative to the wrist.
                carpus=Vector((0,0,-.009))
                handbend=max(0,min(1,(.018-p.z)/.050));handbend=handbend*handbend*(3-2*handbend)
                posed=carpus+Matrix.Rotation(-.475*handbend,3,'X') @ (posed-carpus)
            out.append(posed)
        reverse=np.linalg.det(mat)<0
        ob=obj('Anatomical hand '+l,out,[tuple(remap[i] for i in (reversed(f) if reverse else f)) for f in faces],wrist,'625949' if master else '645a4e')
        if weapon_hand:
            neutral_mesh=ob.data.copy()
            neutral_mesh.name='Neutral HM08 forearm and hand'
            for index,old in enumerate(ids):neutral_mesh.vertices[index].co=base[old]
            neutral_mesh.use_fake_user=True
        mod=ob.modifiers.new('Knuckle surface','SUBSURF');mod.levels=1;bpy.context.view_layer.objects.active=ob;bpy.ops.object.modifier_apply(modifier=mod.name)
        if not master and l=='R':
            grip=D['SwordGrip'];grip.location.x=.022;hold=Vector((0,0,-.009))+Matrix.Rotation(-.475,3,'X')@((Vector((.022,0,handle_z))+G@Vector((0,-.034,0)))-Vector((0,0,-.009)));grip.location=hold;grip.rotation_euler.x=-.475+grip_bias
        if master and l=='L':D['PaperFan'].location.z=-.103
        bracer=D.get('Wrapped bracer '+l)
        if weapon_hand:
            def section(points,z):
                hits=[]
                for face in faces:
                    for a,b in zip(face,face[1:]+face[:1]):
                        va,vb=points[remap[a]],points[remap[b]]
                        if (va[2]<=z<vb[2]) or (vb[2]<=z<va[2]):
                            hits.append(np.array(va)+(np.array(vb)-va)*((z-va[2])/(vb[2]-va[2])))
                pts=np.array(hits)
                return pts[:,:2].min(0),pts[:,:2].max(0)
            neutral=base[ids];posed=np.array(out)
            report={}
            for label,pts in [('source_neutral',neutral),('grip',posed)]:
                report[label]={}
                for h in (.080,.040,.015,0,-.022,-.042):
                    lo,hi=section(pts,h);report[label][str(h)]=((hi-lo)*1000).round(2).tolist()
            Path(os.environ['FU_CLOTH_OUTPUT'],'wrist-sections-mm.json').write_text(json.dumps(report,indent=2))
            # The fabric cuff follows actual forearm sections and folds back on
            # itself at the wrist to make an enclosed hem and fitted lining.
            bpy.data.objects.remove(bracer,do_unlink=True)
            n=42;verts=[];polys=[]
            heights=np.linspace(.018,.161,30)
            for h,allow in [(h,.0022) for h in heights]+[(h,.0005) for h in heights[::-1]]:
                lo,hi=section(posed,h);mid=(lo+hi)/2;r=(hi-lo)/2
                for i in range(n):
                    a=i*2*np.pi/n
                    ripple=.0018*(.5+.5*cos(2*np.pi*h/.035+.7*sin(a)))**4 if allow>.001 else 0
                    verts.append((mid[0]+(r[0]+allow+ripple)*cos(a),mid[1]+(r[1]+allow+ripple)*sin(a),h))
            for row in range(len(verts)//n):
                nr=(row+1)%(len(verts)//n)
                for i in range(n):
                    j=(i+1)%n;polys.append((row*n+i,row*n+j,nr*n+j,nr*n+i))
            obj('Wrapped bracer R',verts,polys,wrist,'4e5754')
        elif bracer:
            M=wrist.matrix_world.inverted() @ bracer.matrix_world;inv=M.inverted()
            for vert in bracer.data.vertices:
                q=M @ vert.co;w=max(0,min(1,(.054-q.z)/.051))
                q.x*=1-.39*w;q.y*=1-.29*w;vert.co=inv @ q
            bracer.data.update()
def shoulder(D):
    v,skin,rig,weights,j=load()
    faces=[f for f in skin if all(3.60<v[i,1]<6.09 and abs(v[i,0])<2.67 for i in f)];ids=sorted({i for f in faces for i in f});mp={v:k for k,v in enumerate(ids)}
    pts=[]
    for i in ids:
        x,y,z=v[i];s=1 if x>=0 else -1
        p=Vector((x*.113,(z-.14)*.098,(y-5.246)*.102+.385))
        org=Vector((s*.19,0,.385));d=Vector((s*.164,-.001,-.179));target=Vector((s*.015,0,-.253))
        w=max(0,min(1,(abs(x)-1.49)/.70));w=w*w*(3-2*w)
        p=p.lerp(org+d.rotation_difference(target)@(p-org),w);pts.append(p)
    support=obj('HM08 shoulder fitting form',pts,[tuple(mp[i] for i in reversed(f)) for f in faces],D['Torso'],'706d66')
    support.hide_render=True;support.use_fake_user=True
    bpy.context.view_layer.update()
    return support
