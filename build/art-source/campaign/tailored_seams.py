"""Fitted hat, sewn armholes and single-layer riding panels. Blender +Z up, +Y front."""
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TAU=math.tau
def smooth(a,b,x):
    t=min(1,max(0,(x-a)/(b-a)))
    return t*t*(3.-2*t)

def surface(name, parent, points, faces, colors):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    ink = mesh.color_attributes.new(name="Ink", type="BYTE_COLOR", domain="POINT")
    mesh.color_attributes.active_color = ink
    for attr, color in zip(ink.data, colors):
        attr.color_srgb = (*color, 1.)
    for face in mesh.polygons:
        face.use_smooth = True
    return ob


def sew_jacket(D,skin,mesh):
    # The torso and sleeves keep separate editable objects, sharing the exact
    # rim coordinates AND bone weights. The rim follows the shoulder in both.
    bpy.ops.object.select_all(action='DESELECT')
    skin.select_set(True);bpy.context.view_layer.objects.active=skin
    bpy.ops.object.mode_set(mode='EDIT')
    for name,child in [('Torso','Head')]+[(a+s,b+s) for s in 'LR' for a,b in [('Shoulder','Elbow'),('Elbow','Wrist')]]:
        bone=skin.data.edit_bones.new('Cloth'+name)
        bone.head=D[name].matrix_world.translation;bone.tail=D[child].matrix_world.translation
    bpy.ops.object.mode_set(mode='OBJECT')
    def garment(name,vs,fs,ws,uvs,colors):
        bpy.data.objects.remove(D[name],do_unlink=True)
        obj=mesh(name,skin,vs,fs,colors)
        groups={}
        for i,weights in enumerate(ws):
            for n,w in weights.items():
                if w<=0:continue
                if n not in groups:groups[n]=obj.vertex_groups.new(name='Cloth'+n)
                groups[n].add([i],w,'REPLACE')
        mod=obj.modifiers.new('连袖蒙皮','ARMATURE');mod.object=skin
        uv=obj.data.uv_layers.new(name='布纹方向')
        for loop in obj.data.loops:uv.data[loop.index].uv=uvs[loop.vertex_index]
        return obj
    profile=np.array([[.982,.150,.103],[1.075,.157,.108],[1.17,.167,.108],[1.27,.189,.115],
                      [1.35,.209,.113],[1.397,.213,.100],[1.425,.204,.088],[1.454,.151,.073],[1.483,.076,.069]])
    rows,cols=46,80;low,high,half=27,40,9
    sleeve_edges=[]
    vs=[];faces=[];ws=[];uv=[];dye=[]
    for j in range(rows+1):
        t=j/rows;z=.982+.501*t
        rx,ry=[float(np.interp(z,profile[:,0],profile[:,k])) for k in [1,2]]
        for i in range(cols):
            a=TAU*i/cols;c=math.cos(a);s=math.sin(a)
            fade=math.sin(math.pi*t)**.7
            fold=fade*(.005*math.sin(3*a+3*t)+.004*math.sin(7*a-6*t))
            if s>.0:
                bias=z+.32*rx*c
                fold+=s*s*fade*sum(h*math.exp(-((bias-at)/width)**2) for at,h,width in [(1.14,.012,.019),(1.183,-.009,.012),(1.255,.008,.017)])
            vs.append(Vector(((rx+fold)*c,.005+(ry+fold)*s,z-.022*abs(c)**3*smooth(.72,.98,t))))
            suf='R' if c>=0 else 'L'
            influence=.40*smooth(.115,.194,abs(vs[-1].x))*smooth(1.212,1.32,z)
            ws.append({'Torso':1-influence,'Shoulder'+suf:influence})
            uv.append((i/cols,t));dye.append(tuple(v*(.99+fold*2.) for v in (.584,.558,.505)))
    idx=lambda j,i:j*cols+i%cols
    for j in range(rows):
        for i in range(cols):
            sector=min((i+.5)%40,40-(i+.5)%40)
            if low<=j<high and sector<half: continue
            faces.append((idx(j,i),idx(j,i+1),idx(j+1,i+1),idx(j+1,i)))
    # The flat opening in the cylinder follows the slope of a real sleeve head.
    for s,cidx,sg in [('L',40,-1),('R',0,1)]:
        path=([idx(high,i) for i in range(cidx-half,cidx+half)]
              +[idx(j,cidx+half) for j in range(high,low,-1)]
              +[idx(low,i) for i in range(cidx+half,cidx-half,-1)]
              +[idx(j,cidx-half) for j in range(low,high)])
        if sg<0:path.reverse()
        loops=len(path);pv=[];pw=[];pf=[];pu=[];pc=[];length=40
        angles=[math.atan2((vs[i].y-.005)/.074,(vs[i].z-1.338)/.072) for i in path]
        elbow=skin.data.bones['ClothElbow'+s].head_local
        for row in range(length+1):
            t=row/length;m=smooth(0,.33,t)
            for k,i in enumerate(path):
                a=angles[k];c=math.cos(a);sa=math.sin(a)
                d=t*.373
                crease=sum(h*math.exp(-((d-at-.032*math.sin(a+phase))/w)**2)
                           for at,h,w,phase in [(.16,.008,.021,.4),(.218,-.012,.013,-.5),(.262,.016,.024,-.3),(.318,-.010,.012,.9),(.351,.012,.019,1)])
                crease*=.14+.82*(.5+.5*math.cos(a-3.6*t+sg*.53))**2
                rad=.057+.005*math.sin(t*math.pi)-.010*smooth(.75,1.,t)+crease
                tuck=smooth(.81,.975,t)
                center=Vector((sg*(.203+.011*t),.005,0)).lerp(Vector((elbow.x,elbow.y,0)),smooth(.60,.88,t))
                loc=center+Vector((sg*c*(rad*(1.-tuck)+.034*tuck),sa*(rad*1.01*(1.-tuck)+.038*tuck),
                                   1.387-d+.035*c*(1-t)**2))
                pv.append(vs[i].lerp(loc,m) if row else vs[i].copy())
                bend=smooth(.49,.84,t)
                w_torso=ws[i]['Torso']*(1.-smooth(0,.38,t))
                pw.append({'Torso':w_torso,'Shoulder'+s:1.-w_torso-bend,'Elbow'+s:bend})
                pu.append((k/loops,t));col=(.574,.549,.498) if t<.94 else (.418,.398,.356)
                pc.append(tuple(x*(1.+crease*2.5) for x in col))
                if row:
                    h=row*loops+k;n=row*loops+(k+1)%loops
                    # Ring winding differs with the cylinder side and path orientation.
                    pf.append((h-loops,h,n,n-loops))
        jacket=garment('Gathered upper sleeve '+s,pv,pf,pw,pu,pc)
        # Make the lateral sleeve surface outward-facing throughout.
        poly=jacket.data.polygons[len(pf)//2];v=poly.center
        outward=Vector((v.x-sg*.219,v.y-.005,0))
        if poly.normal.dot(outward)<0:jacket.data.flip_normals()
        sleeve_edges.append((jacket,path))
    used=sorted({i for face in faces for i in face});remap={i:k for k,i in enumerate(used)}
    torso=garment('Bias-cut bodice',[vs[i] for i in used],[[remap[i] for i in f] for f in faces],
                  [ws[i] for i in used],[uv[i] for i in used],[dye[i] for i in used])
    # Two editable panels share a stitch and its shading normal at the sleeve head.
    normals=[v.normal.copy() for v in torso.data.vertices]
    for sleeve,path in sleeve_edges:
        arm=[v.normal.copy() for v in sleeve.data.vertices]
        for k,i in enumerate(path):
            idx=remap[i];n=(normals[idx]+arm[k]).normalized()
            normals[idx]=n;arm[k]=n;arm[len(path)+k]=arm[len(path)+k].lerp(n,.42).normalized()
        sleeve.data.normals_split_custom_set_from_vertices(arm)
    torso.data.normals_split_custom_set_from_vertices(normals)
    tree=BVHTree.FromPolygons([v.co for v in torso.data.vertices],[list(f.vertices) for f in torso.data.polygons])
    origin=D['Torso'].matrix_world.translation
    for sign in [-1,1]:
        name='Folded lapel '+str(sign);bpy.data.objects.remove(D[name],do_unlink=True)
        pv=[];pf=[];pc=[]
        for j in range(41):
            t=j/40;z=1.467-(.378 if sign<0 else .143)*t
            cx=sign*(.061-(.184 if sign<0 else .054)*t)
            for i in range(7):
                u=i/6;width=.039+.018*t if sign<0 else .039-.009*t
                x=cx+(u-.5)*width
                hit=tree.ray_cast((x,.50,z),(0,-1,0))[0]
                if not hit:hit=tree.find_nearest((x,.080,z))[0]
                y=hit.y+(.007 if sign<0 else .003)+.003*math.sin(math.pi*u)
                y-=.012*(1.-smooth(.0,.07,t))
                if sign<0:y-=.028*(1.-smooth(1.09,1.135,z))
                pv.append(Vector((x,y,z))-origin)
                pc.append(tuple(k*(.91+.09*math.sin(math.pi*u)) for k in ((.765,.704,.593) if sign<0 else (.653,.614,.529))))
                if i and j:
                    k=len(pv)-1;pf.append((k-8,k-7,k,k-1))
        mesh(name,D['Torso'],pv,pf,pc)
    for name in ['Deep wrapped sash']+['Crosswise waist cloth '+str(i) for i in range(3)]:
        bpy.data.objects.remove(D[name],do_unlink=True)
    pv=[];pf=[];pc=[]
    for j in range(20):
        t=j/19
        for i in range(84):
            a=TAU*i/84
            z=1.011+.098*t+.005*math.cos(a-.4)+.006*math.sin(a+.4)*t
            rib=.0018*math.sin(TAU*t*2+.59*math.sin(a*2))
            rx=float(np.interp(z,profile[:,0],profile[:,1]))+.010+rib
            ry=float(np.interp(z,profile[:,0],profile[:,2]))+.012+rib
            pv.append(Vector((rx*math.cos(a),.005+ry*math.sin(a),z))-origin)
            pc.append(tuple(k*(.91+.1*math.sin(10*t+.4*a)) for k in (.245,.217,.188)))
            if j:
                k=j*84+i;n=j*84+(i+1)%84;pf.append((k-84,n-84,n,k))
    mesh('Deep wrapped sash',D['Torso'],pv,pf,pc)

def groom_scalp(D):
    """One combed surface follows the skull from the hairline to the crown."""
    head=D['Carved face and jaw']
    # The anatomical head has openings; the cap spans them over its cranial envelope.
    hull=bmesh.new()
    for o in (head,D['Combed scalp hair']):
        for p in o.data.vertices:hull.verts.new(p.co)
    bmesh.ops.convex_hull(hull,input=list(hull.verts))
    skull=BVHTree.FromBMesh(hull);hull.free()
    bpy.data.objects.remove(D['Combed scalp hair'],do_unlink=True)
    center=Vector((0,-.012,.131));v=[];f=[];c=[];rows,cols=32,144
    crown=skull.ray_cast((center.x,center.y,.40),(0,0,-1))[0]
    for j in range(1,rows+1):
        t=j/rows
        for i in range(cols):
            a=TAU*i/cols
            line=.132+.050*math.cos(a)+.007*math.cos(3*a-.4)+.006*math.sin(a)**2
            level=crown.z-(crown.z-line)*(1.-math.cos(t*math.pi*.5))
            twist=a+.47*(1.-t)**2
            radial=Vector((math.sin(twist),math.cos(twist),0))
            hit=skull.ray_cast(Vector((center.x,center.y,level))+radial*.26,-radial,.52)[0]
            n=(hit-center).normalized()
            crest=(.5+.5*math.cos(25*a+.6*math.sin(3*a)+.8*t))**2
            width=.0018+.0012*crest*math.sin(math.pi*t)**.55
            v.append(hit+n*width);c.append(tuple(k*(.78+.32*crest) for k in (.135,.137,.134)))
            if j>1:
                k=(j-1)*cols+i;m=(j-1)*cols+(i+1)%cols
                f.append((k-cols,m-cols,m,k))
    v.append(crown+Vector((0,0,.0018)));c.append((.12,.12,.119))
    for i in range(cols):f.append((len(v)-1,(i+1)%cols,i))
    surface('Combed scalp hair',D['Head'],v,f,c)

def night_hair(D):
    head=D['Head'];root=Vector((0,-.053,.224))
    v=[];f=[];c=[];cols=40;rows=14
    for j in range(1,rows):
        polar=math.pi*j/rows
        for i in range(cols):
            a=TAU*i/cols;channel=math.cos(7*a+2.6*polar)
            r=math.sin(polar)*(.047+.002*channel)
            v.append(root+Vector((r*math.sin(a),r*.96*math.cos(a),.051*math.cos(polar))))
            c.append(tuple(k*(.89+.10*channel) for k in (.145,.137,.13)))
            if j>1:
                k=(j-1)*cols+i;m=(j-1)*cols+(i+1)%cols
                f.append((k-cols,m-cols,m,k))
    for z,row,up in [(.051,0,True),(-.051,rows-2,False)]:
        tip=len(v);v.append(root+Vector((0,0,z)));c.append((.12,.115,.11))
        for i in range(cols):
            k=row*cols+i;m=row*cols+(i+1)%cols
            f.append((tip,m,k) if up else (tip,k,m))
    surface('HairBun',head,v,f,c)
    for k in [0,1]:
        v=[];f=[];c=[]
        for j in range(33):
            t=j/32
            p=root+Vector((-.010-(.246+.058*k)*t,-.017-.132*t,
                           -.021+.033*math.sin(2.4*math.pi*t+k*.82)-(.036+.042*k)*t))
            w=.009+.008*math.sin(math.pi*t)**.7-.006*t**5
            for a in [-1,0,1]:
                v.append(p+Vector((0,a*w*(.58+.22*t),a*w+(.002 if a==0 else 0.))))
                c.append((.17,.16,.155) if a==0 else (.13,.128,.123))
            if j:
                n=j*3;f.extend([(n-3,n,n+1,n-2),(n-2,n+1,n+2,n-1)])
        surface('HeadBand tie '+str(k+1),head,v,f,c)

def fit_hat(D,mesh):
    head=D['Head']
    for ob in list(head.children):
        if ob.name.startswith(('Woven','Bound straw')):bpy.data.objects.remove(ob,do_unlink=True)
    v=[];f=[];colors=[]
    def roof(u,t):
        a=TAU*u
        return Vector((.296*t*math.cos(a),-.004+.281*t*math.sin(a),
                .267-.155*t**1.09+.010*t*math.sin(a)-.009*t*math.cos(a)+.004*t*t*math.cos(a*3+.4)))
    def point(p,col):
        v.append(p);colors.append(col);return len(v)-1
    nu,nv=112,25
    for lower in [False,True]:
        start=len(v)
        for j in range(nv+1):
            t=.042+.958*j/nv
            for i in range(nu):
                u=i/nu;a=TAU*u;p=roof(u,t)
                p.z-=.004 if lower else 0
                shade=(.76 if lower else 1.)*(1.+.08*math.cos(28*a+.4)*(.35+.65*t)+.025*math.cos(j*1.9))
                point(p,tuple(shade*k for k in (.365,.318,.233)))
            if j:
                for i in range(nu):
                    a=start+(j-1)*nu+i;b=start+(j-1)*nu+(i+1)%nu
                    face=(a,a+nu,b+nu,b);f.append(tuple(reversed(face)) if lower else face)
    offset=(nv+1)*nu
    roof_faces=list(f[:nv*nu])
    for i in range(nu):
        a=nv*nu+i;b=nv*nu+(i+1)%nu
        f.append((a,a+offset,b+offset,b))
    for base,drop in [(0,0.),(offset,.004)]:
        tip=roof(0,0);tip.z-=drop
        peak=point(tip,(.365,.318,.233))
        for i in range(nu):
            cap=(peak,base+i,base+(i+1)%nu)
            f.append(cap if base==0 else tuple(reversed(cap)))
            if base==0:roof_faces.append(cap)
    # A sparse set of raised bound ribs and concentric lashings sits above the woven shell.
    for k in range(32):
        start=len(v)
        for j in range(nv+1):
            t=.043+.954*j/nv
            for shift in [-1,1]:
                u=k/32+shift*.00064/max(.18,t);p=roof(u,t);p.z+=.0014
                point(p,(.467,.393,.265))
            if j:f.append((start+2*j-2,start+2*j,start+2*j+1,start+2*j-1))
    for t in [.065,.29,.52,.75,.985]:
        start=len(v)
        for i in range(nu):
            for r in [t-.003,t+.003]:
                p=roof(i/nu,r);p.z+=.0025;point(p,(.46,.39,.27))
        for i in range(nu):
            a=start+2*i;b=start+2*((i+1)%nu);f.append((a,a+1,b+1,b))
    hat=mesh('Woven rain hat',head,v,f,colors)
    # Exact underside clearance. Only the concealed scalp is allowed to move.
    tree=BVHTree.FromPolygons(v,roof_faces)
    for name in ('Combed scalp hair','Carved face and jaw'):
        ob=D[name]
        for pt in ob.data.vertices:
            hit=tree.ray_cast((pt.co.x,pt.co.y,.5),(0,0,-1))[0]
            if hit and pt.co.z>hit.z-.007:pt.co.z=hit.z-.007
    scalp=[BVHTree.FromPolygons([p.co for p in D[n].data.vertices],[f.vertices[:] for f in D[n].data.polygons])
           for n in ('Combed scalp hair','Carved face and jaw')]
    def band_point(a,z):
        radial=Vector((math.cos(a),math.sin(a),0));center=Vector((0,-.008,z))
        hits=[h[0] for surface in scalp if (h:=surface.ray_cast(center+.22*radial,-radial,.22))[0] is not None]
        return max(hits,key=lambda p:(p-center).dot(radial))+radial*.0015
    bv=[];bf=[];bc=[];count=64
    for i in range(count):
        a=TAU*i/count
        for z in (.171,.191):
            bv.append(band_point(a,z));bc.append((.25,.202,.15))
        n=2*i;k=2*((i+1)%count)
        bf.append((n,k,k+1,n+1))
    for i in range(0,count,16):
        n=2*i+1;k=2*((i+1)%count)+1;j=len(bv)
        for idx in (n,k):
            p=bv[idx];top=tree.ray_cast((p.x,p.y,.5),(0,0,-1))[0]
            bv.append(top-Vector((0,0,.004)));bc.append((.31,.254,.18))
        bf.append((n,k,j+1,j))
    mesh('Bound straw headband',head,bv,bf,bc)
    for s in ('-1','1'):
        cord=D['Hat cord '+s];tip=max(cord.data.vertices,key=lambda v:v.co.z).co.copy()
        goal=band_point(math.atan2(tip.y+.008,tip.x),.179)
        for v in cord.data.vertices:v.co+=(goal-tip)*smooth(.111,.175,v.co.z)

def riding_panels(D,doc,mesh):
    for patch in doc['patches']:
        name=patch['name']
        if not name.startswith(('Front','Back')):continue
        front=name.startswith('Front');s=-1 if name.endswith('L') else 1
        par=D[patch['anchor']];origin=par.matrix_world.translation
        def point(u,t):
            if front:
                middle=.29*(1.-t)-.25*t
                angle=middle+(-s*.078)*(1.-.65*t)+(s*1.72-middle+s*.078)*u
                length=.465+.186*u+.035*math.sin(2.4*u+s*.52)+(.048 if s<0 else 0)
            else:
                angle=s*(1.69+(math.pi-1.68)*u)
                length=.64+.132*math.sin(u*math.pi*.7)+(.048 if s>0 else 0)
            weight=math.sin(t*math.pi*.85)
            fold=(.012+.010*t)*weight*(math.cos(2.2*TAU*u+.83*t+.32*s)+.25*math.cos(4*TAU*u-t))
            layer=.013 if front and s>0 else .002 if front else -.012
            if not front and s>0:layer-=.013*smooth(.82,1.,u)
            rx=.170+.125*t+fold+layer;ry=.125+.109*t+fold+layer
            world=Vector((rx*math.sin(angle)-.040*t*t,ry*math.cos(angle)-(.036 if front else .137)*t*t,
                          1.018-length*t+.011*math.sin(TAU*u+.3)*t*t))
            return world-origin
        for i in range(len(patch['points'])):
            p=point((i%patch['cols'])/(patch['cols']-1),(i//patch['cols'])/(patch['rows']-1))
            patch['points'][i]=[round(p.x,6),round(p.z,6),round(-p.y,6)]
        obj=patch['parts'][0];bpy.data.objects.remove(D[obj],do_unlink=True)
        v=[];uv=[];f=[];c=[];nu,nv=36,38
        for j in range(nv+1):
            t=j/nv
            for i in range(nu+1):
                u=i/nu;v.append(point(u,t));uv.append((u,1.-t))
                tone=.94+.055*math.cos(2.2*TAU*u+.83*t+.32*s)*math.sin(math.pi*t*.85)
                base=(.572,.542,.488) if front and s>0 else (.538,.507,.451) if front else (.481,.46,.411)
                c.append(tuple(k*tone for k in base))
                if i and j:
                    n=len(v)-1;face=(n-nu-2,n-1,n,n-nu-1)
                    f.append(face if s<0 else tuple(reversed(face)))
        ob=mesh(obj,par,v,f,c)
        for n in ('经纬','布料坐标'):
            layer=ob.data.uv_layers.new(name=n)
            for l in ob.data.loops:layer.data[l.index].uv=uv[l.vertex_index]

def taper_waist(D,pattern,scholar=False):
    """Refit the outer robe, sash, attachments and their simulation grid together."""
    def waist(p):
        w=smooth(.78,.995,p.z)*(1.-smooth(1.125,1.305,p.z))
        return Vector((p.x*(1.-(.105 if scholar else .115)*w),p.y*(1.-.125*w),p.z))
    def relative(ob,p):
        return ob.matrix_world.inverted()@waist(ob.matrix_world@p)
    bpy.context.view_layer.update()
    for ob in D:
        if ob.type!='MESH' or not ob.name.startswith(('Bias-cut','Deep wrapped','Folded lapel','Inner cloth',
                'Crosswise waist','Braided girdle','Cinnabar','Girdle','Jade','Pendant','Scholar pendant','Stone ring',
                'Sword belt','Worn bronze','Front riding','Back riding','Open robe')): continue
        keys=ob.data.shape_keys
        for block in (keys.key_blocks if keys else [ob.data]):
            verts=block.data if keys else block.vertices
            for v in verts:v.co=relative(ob,v.co)
    mount=D.get('ScabbardMount')
    if mount:mount.location=relative(mount.parent,mount.location)
    for patch in pattern['patches']:
        if not patch['name'].startswith(('Front','Back')):continue
        anchor=D[patch['anchor']]
        def fitted(ob,point):
            x,y,z=point;p=relative(ob,Vector((x,-z,y)))
            return [round(p.x,6),round(p.z,6),round(-p.y,6)]
        patch['points']=[fitted(anchor,p) for p in patch['points']]
        for pin in patch['pin_targets'].values():pin['local']=fitted(D[pin['joint']],pin['local'])
