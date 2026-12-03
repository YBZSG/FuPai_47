"""Bind the original bridge poleman to the gameplay markers and his cloth cages."""
from pathlib import Path
import copy
import io
import json
import sys
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.ndimage import distance_transform_edt,gaussian_filter
from PIL import Image,ImageDraw
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'build/art-source/hunyuan'))
from game_figures import GameGLB,read_glb,array,transforms
SOURCE_DIR=ROOT/'build/角色建模/2026-12-03_桥头角色重制/04_桥头长杆手'
SOURCE=SOURCE_DIR/'原始带色整身.glb'
TEMPLATE=SOURCE_DIR/'握杆骨架.glb'

def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

def normals(p,f):
    n=np.zeros_like(p)
    area=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
    for i in range(3):np.add.at(n,f[:,i],area)
    return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12)

def add_image(glb,im,fmt,name):
    data=io.BytesIO();im.save(data,fmt,**({'quality':96,'subsampling':0} if fmt=='JPEG' else {}))
    raw=data.getvalue();glb.binary.extend(b'\0'*(-len(glb.binary)%4))
    i=len(glb.doc['bufferViews']);glb.doc['bufferViews'].append({'buffer':0,'byteOffset':len(glb.binary),'byteLength':len(raw)});glb.binary.extend(raw)
    num=len(glb.doc['images']);glb.doc['images'].append({'name':name,'bufferView':i,'mimeType':'image/jpeg' if fmt=='JPEG' else 'image/png'});glb.doc['textures'].append({'source':num})

def retouch_wrap(image, uv, tri, p, arm_low):
    # Sample the original dye in continuous garment coordinates across the UV island boundaries.
    height,width=image.shape[:2]
    texel=uv*[width-1,height-1]
    ys=p[tri,1]
    faces=tri[(ys.min(1)<.691)&(ys.max(1)>.394)&~arm_low[tri].any(1)]
    coords=np.zeros((height,width,3),np.float32)
    covered=np.zeros((height,width),bool)
    for face in faces:
        q=texel[face]
        lo=np.maximum(0,np.floor(q.min(0)).astype(int));hi=np.minimum([width-1,height-1],np.ceil(q.max(0)).astype(int))
        yy,xx=np.mgrid[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
        det=(q[0,0]-q[2,0])*(q[1,1]-q[2,1])-(q[1,0]-q[2,0])*(q[0,1]-q[2,1])
        if abs(det)<1e-8:continue
        u=((q[1,1]-q[2,1])*(xx-q[2,0])+(q[2,0]-q[1,0])*(yy-q[2,1]))/det
        v=((q[2,1]-q[0,1])*(xx-q[2,0])+(q[0,0]-q[2,0])*(yy-q[2,1]))/det
        w=1.-u-v
        inside=(u>=-.001)&(v>=-.001)&(w>=-.001)
        row=yy[inside];col=xx[inside]
        coords[row,col]=u[inside,None]*p[face[0]]+v[inside,None]*p[face[1]]+w[inside,None]*p[face[2]]
        covered[row,col]=True
    row,col=np.where(covered)
    x,y,z=coords[row,col].T
    angle=np.degrees(np.arctan2(x,-z));aa=np.abs(angle)
    # Keep the pale hem, side vent, and real sleeve. Both photographed wrists cross the belt.
    top=smooth(.515,.619,y)
    hem=np.interp(aa,[0,49,55,66,78,90,100,180],[.44,.427,.420,.415,.404,.398,.398,.41])
    alpha=smooth(48.,56.,aa)*(1.-smooth(91.5+top*14,97.+top*15,aa))
    alpha*=smooth(hem,hem+.007,y)*(1.-smooth(.657,.678,y))
    alpha*=1.-smooth(.098,.110,np.abs(x))*smooth(.644,.650,y)
    target=alpha>.0001
    donor=(aa>112)&(aa<161)&((y<.648)|(np.abs(x)<.112))
    donor_idx=np.flatnonzero(donor)
    tree=cKDTree(np.column_stack([np.deg2rad(angle[donor])*.105,y[donor]]))
    # The rear skirt is cut higher. Sample its intact cloth above the hem while keeping belt height.
    sample_angle=np.sign(angle[target])*(116.+(aa[target]-50.)*.75)
    sample_y=y[target]+.062*(1.-smooth(.465,.565,y[target]))
    query=np.column_stack([np.deg2rad(sample_angle)*.105,sample_y])
    dist,nearest=tree.query(query,k=3)
    weights=1./np.maximum(dist,.00010)**2
    colors=image[row[donor_idx[nearest]],col[donor_idx[nearest]]]
    copied=(colors*weights[:,:,None]).sum(1)/weights.sum(1)[:,None]
    a=alpha[target,None]
    result=image.copy()
    result[row[target],col[target]]=np.rint(image[row[target],col[target]]*(1.-a)+copied*a).astype(np.uint8)
    # Bleed only into empty UV space. Nearby islands can belong to the fingers and sleeve.
    occupied=Image.new('1',(width,height));pen=ImageDraw.Draw(occupied)
    corners=np.rint(texel).astype(int)
    for face in tri:pen.polygon([tuple(pt) for pt in corners[face]],fill=1)
    changed=np.zeros((height,width),bool);changed[row[target],col[target]]=True
    edge,near=distance_transform_edt(~changed,return_indices=True)
    pad=(~np.asarray(occupied))&(edge<5.)
    result[pad]=result[near[0][pad],near[1][pad]]
    return result



def dyes(src,blob,uv,tri,p,arm_low):
    view=src['bufferViews'][src['images'][0]['bufferView']];off=view.get('byteOffset',0)
    image=np.array(Image.open(io.BytesIO(blob[off:off+view['byteLength']])).convert('RGB'))
    h,w=image.shape[:2];region=Image.new('L',(w,h),0);pen=ImageDraw.Draw(region)
    xy=np.rint(uv*[w-1,h-1]).astype(int)
    for face in tri:
        loc=p[face].mean(0)
        z=1 if loc[1]<.305 else (2 if loc[1]>.85 else (3 if .52<loc[1]<.585 and abs(loc[0])>.125 else 0))
        if .60<loc[1]<.750 and .088<abs(loc[0])<.16 and (loc[2]>.008 or abs(loc[2])<.025):z=4
        if z: pen.polygon([tuple(i) for i in xy[face]],fill=z)
    region=np.asarray(region);value=image.mean(2)
    for j,cut in [(1,75),(2,116),(3,112)]:
        membership=region==j;bad=membership&(value>cut+28)
        ok=membership&(value<cut)&(value>17)
        near=distance_transform_edt(~ok,return_distances=False,return_indices=True)
        alpha=(smooth(cut+4,cut+45,value)*membership)[...,None]
        image=np.uint8(np.clip(image*(1-alpha)+image[tuple(near)]*alpha,0,255))
    # Remove the photographed cuff leaking onto the hidden torso wall when the arm lifts.
    zone=region==4;rgb=image.astype(float)
    valid=zone&((rgb[:,:,0]-rgb[:,:,1])>19)&((rgb[:,:,1]-rgb[:,:,2])>4)&(rgb.mean(2)<143)&(rgb.mean(2)>42)
    dist,near=distance_transform_edt(~valid,return_indices=True)
    wash=smooth(82.,129.,rgb.mean(2))*(1.-smooth(.19,.34,(rgb[:,:,0]-rgb[:,:,2])/np.maximum(rgb[:,:,0],1.)))*zone
    image=np.uint8(rgb*(1.-wash[...,None])+image[tuple(near)]*wash[...,None])
    image=retouch_wrap(image,uv,tri,p,arm_low)
    grey=image.astype(float).mean(2)/255.;dy,dx=np.gradient(gaussian_filter(grey,1.2)-gaussian_filter(grey,5.1));xy=np.stack((-dx*2.,dy*2.),-1).clip(-.17,.17)
    n=np.dstack([xy,np.sqrt(1.-(xy*xy).sum(2))])
    return Image.fromarray(image),Image.fromarray(np.uint8((.5+.5*n)*255.))


def face_mask(dye,uv,tri,raw):
    size=dye.width
    xy=uv*(size-1)
    tex=np.asarray(dye).astype(float)
    mask=np.zeros((size,size),float)
    taken=np.zeros((size,size),bool)
    for face in tri[raw[tri,1].max(1)>.785]:
        q=xy[face];lo=np.maximum(0,np.floor(q.min(0)).astype(int));hi=np.minimum(size-1,np.ceil(q.max(0)).astype(int))
        ys,xs=np.mgrid[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
        dd=(q[0,0]-q[2,0])*(q[1,1]-q[2,1])-(q[1,0]-q[2,0])*(q[0,1]-q[2,1])
        if abs(dd)<1e-7:continue
        w0=((q[1,1]-q[2,1])*(xs-q[2,0])+(q[2,0]-q[1,0])*(ys-q[2,1]))/dd
        w1=((q[2,1]-q[0,1])*(xs-q[2,0])+(q[0,0]-q[2,0])*(ys-q[2,1]))/dd
        w2=1.-w0-w1;valid=(w0>=-.005)&(w1>=-.005)&(w2>=-.005)
        if not valid.any():continue
        ypx,xpx=ys[valid],xs[valid];point=w0[valid,None]*raw[face[0]]+w1[valid,None]*raw[face[1]]+w2[valid,None]*raw[face[2]]
        xx,yy,zz=point.T;rgb=tex[ypx,xpx]
        angle=(np.arctan2(xx,-zz)/(2.*np.pi)+.5)*800.
        row=(1.012-yy)*320./.227
        neck=np.interp(angle,[0,88,147,198,250,293,340,373,401,437,475,515,557,604,657,712,763,800],
                      [192,193,195,200,219,234,258,286,303,277,254,233,217,204,196,192,192,192])
        # Keep the ochre tie at the crown and both visible faces of its loose tail.
        tie_zone=(row<96.)|((angle>589.)&(angle<723.)&(row<177.))
        tie=smooth(16.,22.,rgb[:,0]-rgb[:,2])*tie_zone
        tail_radius=np.interp(row,[69,81,91,108,125,170],[.039,.044,.050,.061,.080,.080])
        hanging_tail=(row>=69.)&(row<177.)&(angle>589.)&(angle<723.)&(np.hypot(xx,zz)>tail_radius)
        coverage=smooth(-2.,2.,neck-row)*(1.-np.maximum(tie,hanging_tail))
        mask[ypx,xpx]=coverage;taken[ypx,xpx]=True
    dist,nearest=distance_transform_edt(~taken,return_indices=True)
    mask=np.where(dist<9.5,mask[tuple(nearest)],0.)
    mask=gaussian_filter(mask,.55)
    return Image.fromarray(np.uint8(np.clip(mask,0,1)*255.))

def make(out):
    out.mkdir(exist_ok=True,parents=True)
    src,bt=read_glb(SOURCE);old,ob=read_glb(TEMPLATE)
    glb=GameGLB();d=glb.doc
    d['nodes']=copy.deepcopy(old['nodes']);d['scenes']=copy.deepcopy(old['scenes']);d['scene']=old['scene'];d['skins']=copy.deepcopy(old['skins']);d['images']=[];d['textures']=[]
    names={n['name']:i for i,n in enumerate(d['nodes'])};_,world=transforms(old)
    M={n['name'].split('__')[-1]:world[i][:3,3] for i,n in enumerate(old['nodes']) if n['name'].startswith('pole__')}
    for n in d['nodes']:n.pop('mesh',None);n.pop('skin',None)
    oldskin=old['skins'][0];js=d['skins'][0]['joints'];bone=[d['nodes'][i]['name'][5:] for i in js]
    ibm=list(array(old,ob,oldskin['inverseBindMatrices']))
    for child,parent in [('Head','Torso'),('WristL','ElbowL'),('WristR','ElbowR'),('AnkleL','ShinL'),('AnkleR','ShinR')]:
        idx=glb.node('Cloth'+child,js[bone.index(parent)],translation=(M[child]-M[parent]).tolist())
        ib=np.eye(4);ib[3,:3]=-M[child];js.append(idx);bone.append(child);ibm.append(ib.ravel())
    d['skins'][0]['inverseBindMatrices']=glb.accessor(np.asarray(ibm),'MAT4')
    def pack(attrs,f):
        used,inv=np.unique(f.ravel(),return_inverse=True);a={}
        for k,v in attrs.items():
            ar=v[used];a[k]=glb.accessor(ar,{2:'VEC2',3:'VEC3',4:'VEC4'}[ar.shape[1]],5123 if k=='JOINTS_0' else 5126)
        return {'attributes':a,'indices':glb.accessor(inv,'SCALAR',5123 if len(used)<65536 else 5125),'mode':4,'material':0}
    def setmesh(n,pr,skin=False):
        idx=names[n];val=d['nodes'][idx];val['mesh']=glb.mesh(n,pr)
        if skin:val['skin']=0
    for tag in ('AshShaft','HandL','HandR'):
        key='pole__'+tag;on=old['nodes'][names[key]];oo=old['meshes'][on['mesh']]['primitives'][0];av={}
        for k,idx in oo['attributes'].items():
            arr=array(old,ob,idx)
            if old['accessors'][idx].get('normalized'):arr=arr.astype(float)/np.iinfo(arr.dtype).max
            av[k]=arr
        setmesh(key,pack(av,array(old,ob,oo['indices']).reshape(-1,3)))
    pr=src['meshes'][0]['primitives'][0];dv=pr['attributes'];raw=array(src,bt,dv['POSITION'])*[-1.,1.,-1.]/1.83
    uv=array(src,bt,dv['TEXCOORD_0']);tri=array(src,bt,pr['indices']).reshape(-1,3)
    P,ids=np.unique(raw.round(6),axis=0,return_inverse=True);f=ids[tri];x,y,z=P.T;A=abs(x)
    edge=f[:,[0,1,1,2,2,0]].reshape(-1,2);ed=edge[(P[edge,1]<.650).all(1)]
    _,isle=connected_components(coo_matrix((np.ones(len(ed)),ed.T),shape=(len(P),)*2),directed=False)
    arm_low=np.zeros(len(P),bool)
    for k in np.where(np.bincount(isle)>200)[0]:
        mask=isle==k
        if abs(P[mask,0].mean())>.155:arm_low|=mask
    dye,normal=dyes(src,bt,uv,tri,raw,arm_low[ids])
    face_mask(dye,uv,tri,raw).save(out/'pole.png')
    add_image(glb,dye,'JPEG','poleman_albedo');add_image(glb,normal,'PNG','poleman_relief')
    d['materials']=[{'name':'BridgePoleman','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicFactor':0.,'roughnessFactor':1.},'normalTexture':{'index':1},'doubleSided':True}]
    arm_hi=smooth(np.interp(y,[.635,.69,.77,.81],[.107,.111,.078,.080])-.025,
                  np.interp(y,[.635,.69,.77,.81],[.107,.111,.078,.080])+.023,A)*(1-smooth(.793,.854,y))
    arm=np.where(y<.649,arm_low,arm_hi)
    e=np.r_[edge,edge[:,::-1]];g=coo_matrix((np.ones(len(e)),e.T),shape=(len(P),)*2).tocsr();g.data[:]=1.;degree=np.maximum(1.,np.array(g.sum(1)).ravel())
    for _ in range(8):arm=.64*arm+.36*(g@arm)/degree
    sy=[0.,.060,.275,.51,.79,.861,1.];gy=[-.030,.022,.41,.84,1.22,1.33,1.58]
    center=np.c_[x*1.63,np.interp(y,sy,gy),z*1.57]
    # The original scan has the shins and pelvis centered slightly behind the arms.
    center[:,2]-=np.interp(y,[0.,.13,.30,.53,.79,1.],[.035,.037,.012,-.007,.004,.0])
    W=np.zeros((len(P),len(bone)));dst=center.copy()
    head=smooth(.838,.88,y);spine=smooth(.508,.666,y);leg=(1.-arm)*(1.-smooth(.473,.555,y))
    body=1-arm-leg
    W[:,bone.index('Head')]=body*head
    W[:,bone.index('Torso')]=body*(1.-head)*spine
    W[:,bone.index('Pelvis')]=body*(1.-head)*(1.-spine)
    cut=.545;remove=(y<cut)&arm_low
    for side,sgn in [('L',-1),('R',1)]:
        same=x*sgn>0;w=arm*same
        wrist=M['Wrist'+side];el=M['Elbow'+side];sh=M['Shoulder'+side]
        q=P[(abs(y-cut)<.007)&arm_low&same];cw=(q.min(0)+q.max(0))*.5
        # Follow the source arm from the wrist through the elbow into the single shoulder surface.
        a=np.array([.125*sgn,.791,.005]);b=np.array([.165*sgn,.674,.003])
        lo=1.-smooth(.590,.741,y);palm=1.-smooth(cut+.004,cut+.034,y)
        W[:,bone.index('Wrist'+side)]=w*lo*palm;W[:,bone.index('Elbow'+side)]=w*lo*(1-palm);W[:,bone.index('Shoulder'+side)]=w*(1-lo)
        armfit=np.empty_like(P)
        for k in (0,2):
            local=np.interp(y,[cut,b[1],a[1]],[cw[k],b[k],a[k]])
            aim=np.interp(y,[cut,b[1],a[1]],[wrist[k],el[k],sh[k]])
            armfit[:,k]=aim+(P[:,k]-local)*1.48
        armfit[:,1]=np.interp(y,[cut,b[1],a[1],1.],[wrist[1]+.014,el[1],sh[1],1.57])
        near=1.-smooth(cut,cut+.037,y)
        # Fit the sleeve's last few millimetres around the original five-finger grip socket.
        grip_node=old['nodes'][names['pole__Hand'+side]]
        gp=old['meshes'][grip_node['mesh']]['primitives'][0]
        hp=array(old,ob,gp['attributes']['POSITION'])
        rim=hp[hp[:,1]>np.percentile(hp[:,1],87)]
        l,r=np.percentile(rim[:,[0,2]],[4,96],axis=0);ax=(l+r)/2.;rad=np.maximum((r-l)*.44,[.015,.015])
        vec=P[:,[0,2]]-cw[[0,2]];v=vec/np.maximum(1e-8,np.linalg.norm(vec,axis=1,keepdims=True))
        armfit[:,[0,2]]=(1.-near[:,None])*armfit[:,[0,2]]+near[:,None]*(wrist[[0,2]]+ax+v*rad)
        aim_y=wrist[1]+float(np.percentile(hp[:,1],86))-.004
        armfit[:,1]+=near*(aim_y-(wrist[1]+.014))
        dst+=(armfit-center)*w[:,None]
        lr=smooth(-.026,.026,x*sgn);lw=leg*lr;knee=1.-smooth(.185,.355,y);ankle=1.-smooth(.105,.230,y)
        W[:,bone.index('Ankle'+side)]=lw*knee*ankle;W[:,bone.index('Shin'+side)]=lw*knee*(1-ankle);W[:,bone.index('Thigh'+side)]=lw*(1-knee)
        dst[:,0]+=lw*np.interp(y,[.035,.275,.51],[M['Ankle'+side][0]-.099*sgn*1.63,M['Shin'+side][0]-.093*sgn*1.63,M['Thigh'+side][0]-.087*sgn*1.63])
    # Interpolate the two sewn skirt panels onto pelvic cloth cages, driven from the mesh itself.
    clip={'patches':[],'colliders':json.loads((ROOT/'assets/world/campaign/pole_cloth.json').read_text('utf8'))['colliders']}
    mass=np.zeros(len(P));cu=np.zeros((len(P),2));row=0
    for side,sgn in [('L',-1),('R',1)]:
        theta=np.arctan2(z+.006,np.maximum(.003,x*sgn));u=np.clip(theta/np.pi+.5,0,1)
        # Color and height distinguish the wrap from the trousers below its diagonal hem.
        floor=np.where(z<-.01,.39+.057*(1.-np.clip(A/.16,0,1)),.388+.038*(1.-np.clip(A/.16,0,1)))
        shell=(x*sgn>=0)&(y>floor-.081)&(y<.610)&(arm<.4)
        R=np.sqrt((x/.171)**2+((z+.008)/.098)**2);strength=smooth(.56,.79,R)
        v=np.clip((.595-y)/np.maximum(.07,.595-floor),0,1);mm=.39*smooth(.03,.82,v)*strength*smooth(floor-.079,floor+.026,y)
        mass[shell]=mm[shell];cu[shell,0]=(u[shell]*7+.5)/8.;cu[shell,1]=row+.5+v[shell]*7.
        use=np.flatnonzero(shell);tree=cKDTree(np.c_[u[use],v[use]])
        vv,uu=np.meshgrid(np.linspace(0.,1.,8),np.linspace(0.,1.,8),indexing='ij')
        dist,close=tree.query(np.stack((uu,vv),-1),k=5);ww=1./np.maximum(dist,.006)**2
        points=(dst[use[close]]*ww[:,:,:,None]).sum(2)/ww.sum(2)[:,:,None]-M['Pelvis']
        clip['patches'].append({'name':'WrapPanel'+side,'parts':[],'anchor':'Pelvis','cols':8,'rows':8,'points':points.reshape(-1,3).round(6).tolist(),'inv_mass':[0]*8+[1]*56,'pin_targets':{},'ground_contact':True,'hem_joints':['ShinL','AnkleL','ShinR','AnkleR'],'colliders':['ThighL','ThighR','CalfL','CalfR'],'max_slack':.033})
        row+=9
    # A single continuous surface keeps the shoulder and neck closed across material visibility.
    W=np.maximum(W,0.);W/=np.maximum(W.sum(1)[:,None],1e-12)
    W=W*(1.-mass[:,None]);W[:,bone.index('Pelvis')]+=mass
    for _ in range(14):
        W=.66*W+.34*(g@W)/degree[:,None]
    for side in ('L','R'):
        foot=(y<.087)&(x*(-1 if side=='L' else 1)>0)
        W[foot]=0.;W[foot,bone.index('Ankle'+side)]=1.
    idx=np.argsort(W,axis=1)[:,-4:][:,::-1];wg=np.take_along_axis(W,idx,axis=1);wg/=wg.sum(1,keepdims=True)
    colors=np.ones((len(P),4));colors[:,3]=mass
    N=normals(dst,f)
    av={'POSITION':dst[ids],'NORMAL':N[ids],'TEXCOORD_0':uv+[4.,0.],'TEXCOORD_1':cu[ids],'COLOR_0':colors[ids],'JOINTS_0':idx[ids],'WEIGHTS_0':wg[ids]}
    # Cut finger geometry only at the wrist; the existing wielding hands follow the actual rod sockets.
    affected=remove[f]
    keep=~affected.any(1)
    extra={k:[] for k in av};extra_tris=[]
    for fi in np.flatnonzero(affected.any(1)&~affected.all(1)):
        poly=[];face=tri[fi]
        for j,p0 in enumerate(face):
            p1=face[(j+1)%3];t0=raw[p0,1]-cut;t1=raw[p1,1]-cut
            if t0>=0:poly.append(p0)
            if (t0>=0)==(t1>=0):continue
            frac=t0/(t0-t1);ni=len(raw)+len(extra['POSITION']);poly.append(ni)
            for k,v in av.items():
                val=v[p0]*(1.-frac)+v[p1]*frac
                if k=='JOINTS_0':val=np.array([bone.index('Wrist'+('R' if raw[p0,0]>0 else 'L')),0,0,0])
                if k=='WEIGHTS_0':val=np.array([1.,0.,0.,0.])
                extra[k].append(val)
        for j in range(1,len(poly)-1):extra_tris.append([poly[0],poly[j],poly[j+1]])
    ff=np.vstack((tri[keep],extra_tris));yv=np.r_[raw[:,1],np.full(len(extra['POSITION']),cut)]
    for k in av:av[k]=np.vstack([av[k],extra[k]])
    head= yv[ff].mean(1)>.845
    feet=yv[ff].mean(1)<.075
    setmesh('pole__FittedGarments',pack(av,ff[~head&~feet]),True)
    neck=glb.node('pole__FittedHead',names['pole__TrouserRig'],mesh=glb.mesh('FittedHead',pack(av,ff[head])),skin=0)
    for side,sgn in [('L',-1),('R',1)]:
        subset=ff[feet&(av['POSITION'][ff,0].mean(1)*sgn>0)]
        dat={k:v for k,v in av.items() if k not in ('JOINTS_0','WEIGHTS_0')}
        dat['POSITION']=dat['POSITION']-M['Ankle'+side]
        setmesh('pole__Shoe'+side,pack(dat,subset))
    # Old silhouette nodes remain as transform markers only; the source head and coat supply all visible geometry.
    glb.write(out/'pole.glb')
    from bake_pole_exposed_skin import bake_pole_arms
    bake_pole_arms(out/'pole.glb',out/'pole.png')
    (out/'pole_cloth.json').write_text(json.dumps(clip,separators=(',',':')),'utf8')
    print('source tris',len(tri),'body incl footwear',len(ff),'clipped source fingers',len(tri)-len(ff),'bounds',dst.min(0),dst.max(0))
if __name__=='__main__':make(Path(sys.argv[1]))
