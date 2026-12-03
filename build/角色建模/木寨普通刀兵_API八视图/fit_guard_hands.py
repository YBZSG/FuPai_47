"""Retopologize both palms onto this guard's original wrist rings and fit the right fingers to his wrapped hilt.

Usage: python fit_guard_hands.py PROJECT BOUND_GUARD.glb guard_surface.npz OUTPUT.glb
The .regions.npz next to the output stores final vertex indices, finger labels and diagnostic skin zones.
"""
from pathlib import Path
import numpy as np
import sys
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation
from scipy.interpolate import RegularGridInterpolator
# The script can run outside the project by passing the repository as its first argument.
project=Path(sys.argv[1]).resolve()
sys.path[:0]=[str(project/'build/art-source/hunyuan'),str(project/'build/art-source/campaign/bridge_figures')]
from game_figures import DTYPES,GameGLB,array,read_glb,transforms
from fit_hands import source_hand,DIGITS,frame
def normalize(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)
def smooth(v):
    t=np.clip(v,0,1);return t*t*(3-2*t)
def boundary(faces):
    e=np.unique(np.sort(faces[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1),axis=0,return_counts=True)
    return e[0][e[1]==1]
def normals(v,f):
    n=np.zeros_like(v);f=f.reshape(-1,3);a,b,c=v[f].transpose(1,0,2)
    for k in range(3):np.add.at(n,f[:,k],np.cross(b-a,c-a))
    return normalize(n)
def ordered_ring(edges,points,center):
    links={}
    for i,j in edges:
        links.setdefault(i,[]).append(j);links.setdefault(j,[]).append(i)
    assert all(len(a)==2 for a in links.values()),"Broken palm section"
    start=next(iter(links));seq=[start];previous=-1
    while True:
        nxt=next(j for j in links[seq[-1]] if j!=previous)
        if nxt==start:break
        previous=seq[-1];seq.append(nxt)
    assert len(seq)==len(links),"The cut crosses more than one ring"
    seq=np.array(seq);local=points[seq][:,[0,2]]-center[[0,2]];nxt=np.roll(local,-1,axis=0)
    if np.sum(local[:,0]*nxt[:,1]-local[:,1]*nxt[:,0])<0:seq=seq[::-1]
    rel=points[seq][:,[0,2]]-center[[0,2]]
    seq=np.roll(seq,-np.argmin(np.abs(np.arctan2(rel[:,1],rel[:,0]))))
    q=points[seq];length=np.linalg.norm(np.roll(q,-1,axis=0)-q,axis=1)
    return seq,np.r_[0.,np.cumsum(length)[:-1]]/length.sum()
class Grip:
    def __init__(self,doc,blob,lookup,world):
        idx=lookup['GripBinding'];node=doc['nodes'][idx]
        pr=doc['meshes'][node['mesh']]['primitives'][0]
        pts=array(doc,blob,pr['attributes']['POSITION']);f=array(doc,blob,pr['indices']).reshape(-1,3)
        e=f[:,[0,1,1,2,2,0]].reshape(-1,2)
        _,lab=connected_components(coo_matrix((np.ones(len(e)),e.T),shape=(len(pts),)*2),directed=False)
        f=f[lab[f[:,0]]==np.argmax(np.bincount(lab))]
        self.axes=world[idx][:3,:3]@np.array([[0.,-1.,0.],[-1.,0.,0.],[0.,0.,1.]])
        self.origin=world[idx][:3,3];v=pts@np.array([[0.,-1.,0.],[-1.,0.,0.],[0.,0.,1.]])
        # Intersect horizontal sections of the actual wrap with radial rays. Its two ends are outside the fingers.
        zgrid=np.linspace(-.103,.048,64);angles=np.linspace(-np.pi,np.pi,145)
        edge=v[f[:,[0,1,1,2,2,0]].reshape(-1,2)]
        rho=[]
        for z in zgrid:
            seg=edge[(edge[:,0,2]<z)!=(edge[:,1,2]<z)]
            u=(z-seg[:,0,2])/(seg[:,1,2]-seg[:,0,2])
            samples=seg[:,0,:2]+(seg[:,1,:2]-seg[:,0,:2])*u[:,None]
            theta=np.arctan2(samples[:,1],samples[:,0]);dist=np.linalg.norm(samples,axis=1)
            order=np.argsort(theta);th=theta[order];r=dist[order]
            rho.append(np.interp(angles,th,r,period=2*np.pi))
        self.zgrid=zgrid
        self.radius=RegularGridInterpolator((zgrid,angles),np.array(rho),bounds_error=False,fill_value=None)
    def coords(self,x):return (x-self.origin)@self.axes
    def world(self,x):return self.origin+x@self.axes.T
    def gap(self,x):
        r=np.linalg.norm(x[:,:2],axis=1);theta=np.arctan2(x[:,1],x[:,0])
        return r-self.radius(np.column_stack((np.clip(x[:,2],self.zgrid[0],self.zgrid[-1]),theta)))
def topology(wrist,side,palm_width,grip):
    native,quads,sk,skin=source_hand()
    knuckle=np.array([sk[f'finger{i}-1'][0] for i in range(2,6)])
    basis=frame(knuckle.mean(0)-sk['wrist'][0],knuckle[0]-knuckle[-1])
    def local(v):return .097*(v-sk['wrist'][0])@basis
    q=local(native)
    # Measure the width from the original guard, independent for the two hands.
    width_scale=float(np.clip(palm_width/(.094 if side==1 else .110),.82,1.07))
    def mapped(q):
        if side==1:
            base=grip.coords(wrist)
            lift=.018*smooth((q[:,0]-.015)/.058)
            return np.c_[base[0]+lift-.87*q[:,2],base[1]+.90*q[:,0],base[2]-width_scale*q[:,1]-.16*q[:,0]]
        return wrist+np.c_[.84*q[:,2]-.012*smooth(q[:,0]/.09),-.90*q[:,0],-width_scale*q[:,1]-.010*smooth(q[:,0]/.08)]
    p=mapped(q)
    wt=np.stack([skin[d+str(k)] for d in DIGITS for k in [1,2,3]],axis=1).reshape(len(p),5,3)
    labels=np.array(['palm']+list(DIGITS))[np.argmax(np.c_[skin['Forearm']+skin['Hand'],wt.sum(2)],axis=1)]
    base_weight=skin['Forearm']+skin['Hand'];result=p*base_weight[:,None]
    for digit_i,name in enumerate(DIGITS):
        finger=digit_i+1
        chain=local(np.array([sk[f'finger{finger}-{k}'][0] for k in (1,2,3)]+[sk[f'finger{finger}-3'][1]]))
        chain=mapped(chain);vectors=np.diff(chain,axis=0);lens=np.linalg.norm(vectors,axis=1)
        mass=wt[:,digit_i];ids=mass.sum(1)>.5
        if side==1:
            if name=='Thumb':
                goals=np.array([[.012,-.025,-.025],[-.007,-.020,-.043],[-.021,-.004,-.037]])
            else:
                goals=[];point=chain[0].copy();z0=point[2]
                for k,length in enumerate(lens):
                    rz=np.linalg.norm(point[:2]);phi=np.arctan2(point[1],point[0])
                    z=z0+([.000,.001,.004,.006][digit_i-1]-.001)*(k+1)/3
                    rad=(.0248,.0237,.0203)[k]-(.001 if name=='Little' else 0.)
                    delta=np.arccos(np.clip((rz*rz+rad*rad+(z-point[2])**2-length**2)/(2*rz*rad),-1.,1.))
                    phi+=delta
                    point=np.array([rad*np.cos(phi),rad*np.sin(phi),z]);goals.append(point)
                goals=np.array(goals)
        else:
            # Opposing a weapon, the relaxed hand stays loosely cupped. The thumb follows the index side.
            if name=="Thumb":
                directions=np.array([[.18,-.96,-.24],[.32,-.94,-.05],[.32,-.93,.17]])
            else:
                angles=np.deg2rad([[18,45,64],[27,61,83],[39,78,101],[52,91,112]][digit_i-1])
                # Later fingers point progressively toward the center of the palm.
                converging=[-.025,.021,-.056,-.12][digit_i-1]
                directions=np.c_[np.sin(angles),-np.cos(angles),np.full(3,converging)]
            goals=chain[0]+np.cumsum(normalize(directions)*lens[:,None],axis=0)
        basis_rot=[]
        origin=chain[0].copy()
        for k,v in enumerate(vectors):
            u=normalize(v);dest=normalize(goals[k]-origin);axis=np.cross(u,dest)
            r=Rotation.from_rotvec(normalize(axis)*np.arctan2(np.linalg.norm(axis),u@dest))
            basis_rot.append(r);origin+=r.apply(v)
        bases=Rotation.concatenate(basis_rot)
        def pose(turn,xyz,w):
            bends=Rotation.from_rotvec(turn.reshape(3,3))*bases
            a=chain[0].copy();out=np.zeros_like(xyz);joints=[]
            for k,rot in enumerate(bends):
                out+=w[:,k,None]*(a+rot.apply(xyz-chain[k]));a+=rot.apply(vectors[k]);joints.append(a.copy())
            return out,np.array(joints)
        angles=np.zeros(9)
        if side==1:
            selected=p[ids];m=mass[ids]
            def err(r):
                out,joints=pose(r,selected,m);out+=selected*(1-m.sum(1))[:,None];gap=grip.gap(out)
                tip=gap[m[:,2]>.60];middle=gap[m[:,1]>.60]
                return np.r_[np.minimum(gap+.00035,0.)*3.,(np.percentile(tip,6)+.0008)*4.,
                             (np.percentile(middle,9)-.0012)*1.4,(joints-goals).ravel()*.99,r*.0021]
            angles=least_squares(err,angles,bounds=(-.68,.68),max_nfev=69).x
        result+=pose(angles,p,mass)[0]
    result/=np.maximum(base_weight+wt.sum((1,2)),1e-12)[:,None]
    if side==1:
        # The actual binding is ridged. Flatten the soft pads only where the posed skin reaches the wrap.
        gap=grip.gap(result);correction=np.maximum(-.0012-gap,0.)
        correction*=smooth((q[:,0]-.012)/.031)
        result[:,:2]+=normalize(result[:,:2])*correction[:,None]
        result=grip.world(result)
    faces=np.array([[f[0],f[k],f[k+1]] for f in quads for k in range(1,len(f)-1)])
    # Retain the guard's proximal palm. The replacement begins below the cut and grows into the existing wrist web.
    use=(q[:,0]>.019);faces=faces[use[faces].all(1)]
    keep,faces=np.unique(faces,return_inverse=True);faces=faces.reshape(-1,3)
    result=result[keep];q=q[keep];labels=labels[keep]
    rim=np.unique(boundary(faces))
    assert len(rim)>10
    return result,faces,rim,q,labels
def build(src_path,scan_path,destination):
    doc,old=read_glb(src_path);game=GameGLB();game.doc=doc;game.binary=bytearray(old)
    _,world=transforms(doc);nodes={n['name'].split('__')[-1]:i for i,n in enumerate(doc['nodes'])}
    body=doc['nodes'][nodes['InkPartTunic']];sk=doc['skins'][body['skin']]
    bones=[doc['nodes'][i]['name'] for i in sk['joints']]
    pr=doc['meshes'][body['mesh']]['primitives'][0];attrs=pr['attributes']
    a={k:array(doc,old,v) for k,v in attrs.items()};v=a['POSITION'];faces=array(doc,old,pr['indices']).reshape(-1,3)
    scan=np.load(scan_path);uv=scan['uv'];raw=scan['xyz'].copy()
    raw-=[(raw[:,0].min()+raw[:,0].max())/2,raw[:,1].min(),(raw[:,2].min()+raw[:,2].max())/2]
    raw*=np.array([-1.,1.,-1.])*1.55/np.ptp(raw[:,1]);raw[:,1]-=.038
    # The body primitive retains the chart vertices in ascending source order.
    # A mirrored atlas can map unrelated sides of the sculpt to the same UV.
    src=scan['src']; chart_faces=scan['faces']
    rigid_sole=raw[src[chart_faces],1].max(1)<.030
    corners=np.unique(chart_faces[~rigid_sole].ravel())
    np.testing.assert_allclose(a['TEXCOORD_0']-[4.,0.],uv[corners],atol=1.e-5)
    native=raw[src[corners]]
    grip=Grip(doc,old,nodes,world)
    weights=a['WEIGHTS_0'];joints=a['JOINTS_0']
    extra={k:[] for k in attrs};gone=np.zeros(len(faces),bool);new_faces=[];regions=[];rings={}
    def push(row):
        idx=len(v)+len(extra['POSITION'])
        for k in attrs:extra[k].append(row[k])
        return idx
    def blenderow(i,j,t):
        row={k:(1-t)*data[i]+t*data[j] for k,data in a.items() if k not in ('WEIGHTS_0','JOINTS_0')}
        row['NORMAL']=normalize(row['NORMAL'])
        total=np.zeros(len(bones));np.add.at(total,joints[i],weights[i]*(1-t));np.add.at(total,joints[j],weights[j]*t)
        top=np.argsort(-total)[:4];row['JOINTS_0']=top;row['WEIGHTS_0']=total[top]/total[top].sum()
        return row
    for side,tag in [(-1,'L'),(1,'R')]:
        bone=bones.index('ClothWrist'+tag); wrist=world[nodes['Wrist'+tag]][:3,3]
        cut=wrist[1]-.020
        belong=(((joints==bone)*weights).sum(1)>.40)&(v[:,0]*side>.10)
        remove=belong&(v[:,1]<cut)
        affected=remove[faces].any(1);cross=affected&~remove[faces].all(1)
        gone|=affected
        ring_dict={};seam_edges=[];edge_cache={}
        for tri in faces[cross]:
            poly=[];ends=[]
            for k in range(3):
                i,j=tri[k-1],tri[k]
                if remove[i]!=remove[j]:
                    assert (v[i,1]-cut)*(v[j,1]-cut)<=1.e-9,'plane did not cross selected arm'
                    edge=tuple(sorted((int(i),int(j))))
                    if edge not in edge_cache:
                        i0,i1=edge;t=(cut-v[i0,1])/(v[i1,1]-v[i0,1]);row=blenderow(i0,i1,t)
                        edge_cache[edge]=(push(row),row)
                    index,row=edge_cache[edge];poly.append(index)
                    key=tuple(np.round(row['POSITION'],6));ring_dict.setdefault(key,(index,row));ends.append(key)
                if not remove[j]:poly.append(j)
            seam_edges.append(ends)
            for k in range(1,len(poly)-1):new_faces.append([poly[0],poly[k],poly[k+1]])
        seam_ids=np.array([i for i,row in ring_dict.values()]);seams=np.array([row['POSITION'] for i,row in ring_dict.values()])
        # Compare the proximal palm of this sculpt with the actual sewn wrist section.
        cut_source=np.median(native[belong&(abs(v[:,1]-cut)<.005),1])
        source=belong&(native[:,1]>cut_source-.047)&(native[:,1]<cut_source-.008)
        width=np.ptp(native[source,2]);pos,tri,inner,q,labels=topology(wrist,side,width,grip)
        center=(seams.max(0)+seams.min(0))*.5;rim=pos[inner]
        rim_center=(rim.max(0)+rim.min(0))*.5
        inner,ai=ordered_ring(boundary(tri),pos,rim_center)
        seam_index={key:i for i,key in enumerate(ring_dict)}
        outer_idx,ao=ordered_ring([(seam_index[i],seam_index[j]) for i,j in seam_edges],seams,center)
        outer=seam_ids[outer_idx]
        target=np.stack([np.interp(ai,np.r_[ao,1.],np.r_[seams[outer_idx,n],seams[outer_idx[0],n]]) for n in range(3)],axis=1)
        target[:,1]=cut-.005;target[:,[0,2]]=center[[0,2]]+(target[:,[0,2]]-center[[0,2]])*.99
        delta=target-pos[inner]
        radius=pos[inner][:,[0,2]]-rim_center[[0,2]]
        angles=np.arctan2(radius[:,1],radius[:,0]);order=np.argsort(angles)
        xy=pos[:,[0,2]]-rim_center[[0,2]];angle=np.arctan2(xy[:,1],xy[:,0])
        factor=1.-smooth((q[:,0]-np.max(q[inner,0]))/.026)
        pos+=np.stack([np.interp(angle,angles[order],delta[order,n],period=2*np.pi) for n in range(3)],axis=1)*factor[:,None]
        pos[inner]=target
        if side==1:
            inside=grip.coords(pos);depth=grip.gap(inside)
            inside[:,:2]+=normalize(inside[:,:2])*(np.maximum(-.0010-depth,0.)*smooth((cut-.005-pos[:,1])/.010))[:,None]
            pos=grip.world(inside)
        # On this short transition, the new ring shares the original blend instead of sliding around the wrist.
        seamtree=cKDTree(seams);near=seamtree.query(pos)[1];seamrows=[r for i,r in ring_dict.values()]
        orig_ids=np.flatnonzero(belong)
        donor=orig_ids[cKDTree(v[orig_ids]).query(pos)[1]]
        offset=len(v)+len(extra['POSITION'])
        ids=offset+np.arange(len(pos))
        rings[tag]=[outer,ids[inner],wrist]
        # Orient the continuous hand surface outward. It is reflected once on the right side.
        centroid=pos.mean(0);pts=pos[tri]-centroid;vol6=np.sum(pts[:,0]*np.cross(pts[:,1],pts[:,2]))
        if vol6<0:tri=tri[:,[0,2,1]]
        # Bridge the two complete loops in the same winding as the finger surface.
        aa=bb=0;stitch=[]
        while aa<len(inner) or bb<len(outer):
            i,j=ids[inner[aa%len(inner)]],outer[bb%len(outer)]
            n1=ai[(aa+1)%len(ai)]+(1. if aa+1>=len(ai) else 0.)
            n2=ao[(bb+1)%len(ao)]+(1. if bb+1>=len(ao) else 0.)
            if aa<len(inner) and (bb==len(outer) or n1<n2):
                stitch.append([i,j,ids[inner[(aa+1)%len(inner)]]]);aa+=1
            else:
                stitch.append([i,j,outer[(bb+1)%len(outer)]]);bb+=1
        stitch=np.array(stitch)
        pack={k:np.asarray(vv) for k,vv in extra.items()};combined=np.vstack([v,pack['POSITION'],pos])
        faces3=combined[stitch];rad=faces3.mean(1)-center;rad[:,1]=0.
        if np.sum(np.cross(faces3[:,1]-faces3[:,0],faces3[:,2]-faces3[:,0])*rad)<0:stitch=stitch[:,[0,2,1]]
        pn=normals(pos,tri)
        for k in inner:
            pn[k]=normalize(pos[k]-np.array([center[0],pos[k,1],center[2]]))
        for k,pt in enumerate(pos):
            row={name:val[donor[k]].copy() for name,val in a.items()}
            row['POSITION']=pt;row['NORMAL']=pn[k]
            ow=np.zeros(len(bones));ow[bone]=1.-factor[k];sr=seamrows[near[k]]
            np.add.at(ow,sr['JOINTS_0'],factor[k]*sr['WEIGHTS_0'])
            js=np.argsort(-ow)[:4];row['JOINTS_0']=js;row['WEIGHTS_0']=ow[js]/ow[js].sum()
            row['COLOR_0'][3]=0.;row['TEXCOORD_1']=np.zeros(2)
            push(row)
        new_faces.extend(ids[tri]);new_faces.extend(stitch)
        regions.append((tag,ids,labels,q,tri))
        print(tag,'original palm width',round(width*1000,1),'mm, wrist join',len(outer),len(inner),'points',len(pos),'faces',len(tri),flush=True)
    newf=np.vstack([faces[~gone],new_faces]);used,ix=np.unique(newf,return_inverse=True);ix=ix.reshape(-1,3)
    res={k:np.vstack([vv,np.array(extra[k],dtype=vv.dtype)])[used] for k,vv in a.items()}
    # Blend the narrowed scan wrist into the new palm on the connected surface. Finger pads and the forearm above the crease are fixed.
    xyz=res['POSITION'];unique,inv=np.unique(xyz.round(6),axis=0,return_inverse=True)
    wf=inv[ix];area=np.linalg.norm(np.cross(xyz[ix[:,1]]-xyz[ix[:,0]],xyz[ix[:,2]]-xyz[ix[:,0]]),axis=1)
    vertex_area=np.zeros(len(unique));np.add.at(vertex_area,wf.ravel(),np.repeat(area,3));original=unique.copy()
    mobility=np.zeros(len(unique))
    arm_surface=np.zeros(len(unique),bool)
    for tag,ids,labels,q,tri in regions:
        wrist=rings[tag][2]
        joint_indices=[bones.index('Cloth'+piece+tag) for piece in ('Wrist','Elbow')]
        on_arm=(np.isin(res['JOINTS_0'],joint_indices)*res['WEIGHTS_0']).sum(1)>.40
        arm_surface[inv[on_arm]]=True
        amt=smooth((wrist[1]+.003-xyz[:,1])/.015)*smooth((xyz[:,1]-wrist[1]+.027)/.007)
        amt*=on_arm&(np.linalg.norm(xyz[:,[0,2]]-wrist[[0,2]],axis=1)<.092)
        at=np.searchsorted(used,ids)
        amt[at]=(1-smooth((q[:,0]-.026)/.043))*((labels=='palm')|(labels=='Thumb'))
        np.maximum.at(mobility,inv,amt)
    active=np.flatnonzero(mobility>.001)
    arms=np.flatnonzero(arm_surface)
    tree=cKDTree(unique[arms]);links=tree.query_ball_point(unique[active],.023)
    ii=np.repeat(np.arange(len(active)),[len(row) for row in links]);jj=arms[np.concatenate(links).astype(int)]
    dist=np.linalg.norm(unique[active[ii]]-unique[jj],axis=1)
    heat=np.exp(-.5*(dist/.0110)**2)*vertex_area[jj]
    neighbor=coo_matrix((heat,(ii,jj)),shape=(len(active),len(unique))).tocsr()
    total=np.asarray(neighbor.sum(1)).ravel()
    for _ in range(12):
        delta=neighbor@unique/total[:,None]-unique[active]
        unique[active]+=.56*mobility[active,None]*delta
    delta=unique-original
    # Preserve original UV splits and the full proximal forearm stencil.
    moved=np.linalg.norm(delta[inv],axis=1)>1.e-8
    xyz[moved]=unique[inv[moved]]
    normal_delta=(normals(unique,wf)-normals(original,wf))[inv]
    update=np.any(abs(normal_delta)>1.e-7,axis=1)
    res['NORMAL'][update]=normalize(res['NORMAL'][update]+normal_delta[update])
    # Replace the old body buffers in place in the table. Images, materials, bones and other meshes keep their indices.
    replacement={}
    for index,data in [(attrs[key],val) for key,val in res.items()]+[(pr['indices'],ix.reshape(-1,1))]:
        spec=doc['accessors'][index]
        if index==pr['indices']:spec['componentType']=5125 if len(used)>=65535 else 5123
        val=np.asarray(data,dtype=DTYPES[spec['componentType']])
        spec['count']=len(val);spec['min']=val.min(0).tolist();spec['max']=val.max(0).tolist()
        replacement[spec['bufferView']]=val.tobytes()
    packed=bytearray()
    for i,view in enumerate(doc['bufferViews']):
        offset=view.get('byteOffset',0)
        payload=replacement[i] if i in replacement else old[offset:offset+view['byteLength']]
        packed.extend(bytes(-len(packed)%4))
        view['byteOffset']=len(packed);view['byteLength']=len(payload);packed.extend(payload)
    game.binary=packed;game.write(destination)
    groups={}
    for tag,ids,labels,q,tri in regions:
        groups[tag+'ids']=np.searchsorted(used,ids);groups[tag+'digits']=labels;groups[tag+'q']=q;groups[tag+'tri']=tri
        groups[tag+'outer']=np.searchsorted(used,rings[tag][0]);groups[tag+'inner']=np.searchsorted(used,rings[tag][1]);groups[tag+'wrist']=rings[tag][2]
        groups[tag+'web']=(labels=='palm')&(q[:,1]>.017)&(q[:,0]>.050)&(q[:,0]<.084)&(q[:,2]>-.013)
        groups[tag+'dorsal']=(labels=='palm')&(q[:,2]<-.005)&(q[:,0]>.045)
    np.savez(destination.with_suffix('.regions.npz'),**groups)
if __name__=='__main__':
    build(Path(sys.argv[2]),Path(sys.argv[3]),Path(sys.argv[4]))
