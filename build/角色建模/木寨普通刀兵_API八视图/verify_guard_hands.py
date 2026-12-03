"""Check the recorded game poses, the wrapped hilt, finger surfaces and sewn wrist rings."""
import sys,os,json
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
project,model_path,recording=map(Path,sys.argv[1:4])
sys.path.insert(0,str(Path(os.environ['TEMP'])/'fupai-contact-python-deps'))
import trimesh
sys.path.insert(0,str(project/'build/art-source/hunyuan'))
from game_figures import read_glb,array,transforms
d,b=read_glb(model_path);lookup={n['name'].split('__')[-1]:i for i,n in enumerate(d['nodes'])};_,world=transforms(d)
def load(key):
 pr=d['meshes'][d['nodes'][lookup[key]]['mesh']]['primitives'][0]
 return {k:array(d,b,i) for k,i in pr['attributes'].items()},array(d,b,pr['indices']).reshape(-1,3)
a,faces=load('InkPartTunic');v=a['POSITION'];W=a['WEIGHTS_0'];J=a['JOINTS_0']
reg=np.load(model_path.with_suffix('.regions.npz'));right=reg['Rids'];left=reg['Lids'];groups=reg['Rdigits'].copy();q=reg['Rq']
gp,gt=load('GripBinding');gp=gp['POSITION']
eg=gt[:,[0,1,1,2,2,0]].reshape(-1,2);ll=connected_components(coo_matrix((np.ones(len(eg)),eg.T),shape=(len(gp),len(gp))),directed=False)[1]
gt=gt[ll[gt[:,0]]==np.argmax(np.bincount(ll))];tm=trimesh.Trimesh(gp,gt,process=True)
print('wrap',tm.is_watertight,tm.is_winding_consistent,tm.volume,'hand groups',np.unique(groups,return_counts=True),flush=True)
ms=json.loads(recording.read_text(encoding='utf8'))
bones=[d['nodes'][i]['name'] for i in d['skins'][0]['joints']]
shaft=world[lookup['GripBinding']]
def to_grip(local,x):return (x-local[:3,3])@np.linalg.inv(local[:3,:3]).T
thumbweb=reg['Rweb'];back=reg['Rdorsal']
for row in ms:
 time=row.get('time',row.get('ms',0))
 if int(round(time)) not in [18500,21200,21500,23500]:continue
 mats=np.array([row['bones'][s] for s in bones]).reshape(-1,3,4)
 moved=np.einsum('vj,vjai,vi->va',W[right],mats[J[right]],np.c_[v[right],np.ones(len(right))])
 g=np.asarray(row['grip']).reshape(3,4);xyz=to_grip(g,moved)
 dep=trimesh.proximity.signed_distance(tm,xyz)
 print('frame',time,'surface depth mm', [(key,round(float(dep[mask].max()*1000),2),int((dep[mask]>0).sum())) for key,mask in [(n,groups==n) for n in ['Thumb','Index','Middle','Ring','Little','palm']]+[('web',thumbweb),('back',back)]],flush=True)
 # Sample each triangle on a barycentric grid, including the retained proximal palm and rolled wrist.
 regface=reg['Rtri']; nearset=(np.linalg.norm(xyz[:,:2],axis=1)<.033)
 f=regface[nearset[regface].any(1)]
 bary=np.array([[i/6,j/6,1-(i+j)/6] for i in range(7) for j in range(7-i)])
 pts=(xyz[f][:,None,:,:]*bary[None,:,:,None]).sum(2)
 candidate=(np.linalg.norm(pts[:,:,:2],axis=2)<.0188)&(pts[:,:,2]<.052)&(pts[:,:,2]>-.118)
 tri_id,bary_id=np.nonzero(candidate);samples=pts[tri_id,bary_id];glabel=groups[f[tri_id,bary[bary_id].argmax(1)]]
 dvals=trimesh.proximity.signed_distance(tm,samples)
 print("TRIANGLES",int(round(time)), [(name,round(float(max(dvals[glabel==name],default=-.1))*1000,2)) for name in ['Thumb','Index','Middle','Ring','Little','palm']],flush=True)
 ws=thumbweb[f].sum(axis=1)>=2;print('web surface penetration mm',round(dvals[ws[tri_id]].max()*1000,2))
 dorsal=regface[back[regface].sum(1)>=2];bd=(xyz[dorsal][:,None,:,:]*bary[None,:,:,None]).sum(2).reshape(-1,3);bd=bd[np.linalg.norm(bd[:,:2],axis=1)<.042];print('back triangle clearance mm',round(-trimesh.proximity.signed_distance(tm,bd).max()*1000,2))
 wrist=reg['Rwrist']
 upper=(v[:,1]>=wrist[1]-.018)&(v[:,1]<wrist[1]+.058)&(np.linalg.norm(v[:,[0,2]]-wrist[[0,2]],axis=1)<.088)
 h=np.c_[v[upper],np.ones(np.count_nonzero(upper))];pu=to_grip(g,np.einsum('vj,vjai,vi->va',W[upper],mats[J[upper]],h));print("old palm clearance",np.round(-trimesh.proximity.signed_distance(tm,pu).max()*1000,2))
# Welding removes only atlas seam duplication. Every edge around each wrist join must have two incident faces.
vs,inv=np.unique(v.round(6),axis=0,return_inverse=True)
ff=inv[faces]
ordered=ff[:,[0,1,1,2,2,0]].reshape(-1,2)
edges,index,uses=np.unique(np.sort(ordered,axis=1),axis=0,return_counts=True,return_inverse=True)
direction=np.bincount(index,weights=np.sign(ordered[:,1]-ordered[:,0]))
for side,tag in [(-1,"L"),(1,"R")]:
    ring=np.unique(inv[np.r_[reg[tag+'outer'],reg[tag+'inner']]])
    seam=np.isin(edges,ring).any(1)
    assert np.all(uses[seam]==2),tag+" wrist has an open or nonmanifold edge"
    assert np.all(direction[seam]==0),tag+" inconsistent wrist winding"
    print(tag,"closed wrist seam",int(seam.sum()),"edges")
    ids=reg[tag+"ids"];tris=reg[tag+"tri"];group=reg[tag+"digits"];q=reg[tag+"q"]
    for a,n in enumerate(["Thumb","Index","Middle","Ring","Little"]):
        # Exclude the shared web at the base so opposing surfaces are compared independently.
        sel=(group==n)&(q[:,0]>(.067 if n=="Thumb" else .098));ta=tris[sel[tris].all(1)]
        first=trimesh.Trimesh(v[ids],ta,process=True)
        cm=trimesh.collision.CollisionManager();cm.add_object(n,first)
        for m in ["Thumb","Index","Middle","Ring","Little"][a+1:]:
            sel=(group==m)&(q[:,0]>(.067 if m=="Thumb" else .098));tb=tris[sel[tris].all(1)]
            second=trimesh.Trimesh(v[ids],tb,process=True)
            yes,details=cm.in_collision_single(second,return_data=True)
            print(tag,n,m,"crossing",len(details) if yes else 0,"gap mm",round(cm.min_distance_single(second)*1000,2))
