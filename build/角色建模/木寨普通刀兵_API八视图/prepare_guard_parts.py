from pathlib import Path
from io import BytesIO
import json, os, sys
import numpy as np
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from PIL import Image
sys.path.insert(0,str(Path.cwd()/"build/art-source/hunyuan"))
from game_figures import read_glb, array

def load_mesh(glb):
    d,b=read_glb(glb)
    parents={c:i for i, n in enumerate(d["nodes"]) for c in n.get("children",[])}
    t, f, uv, nrm, labels = [],[],[],[],[]
    source_names=[]
    def matrix(i):
        node=d["nodes"][i]
        m=np.eye(4)
        if "matrix" in node:
            m=np.asarray(node["matrix"]).reshape(4,4).T
        else:
            m[:3,:3]=Rotation.from_quat(node.get("rotation",[0.,0.,0.,1.])).as_matrix() @ np.diag(node.get("scale",[1,1,1]))
            m[:3,3]=node.get("translation",[0,0,0])
        return matrix(parents[i])@m if i in parents else m
    offset=0
    for i,n in enumerate(d["nodes"]):
        if "mesh" not in n: continue
        source_names.append(n.get("name",""))
        transform=matrix(i)
        for pr in d["meshes"][n["mesh"]]["primitives"]:
            assert pr.get("mode",4)==4, glb
            at=pr["attributes"]
            v=array(d,b,at["POSITION"])@transform[:3,:3].T+transform[:3,3]
            tri=array(d,b,pr["indices"]).reshape(-1,3).astype("i")
            t.append(v)
            f.append(tri+offset)
            if "TEXCOORD_0" in at: uv.append(array(d,b,at["TEXCOORD_0"])[tri])
            if "NORMAL" in at: nrm.append(array(d,b,at["NORMAL"])@np.linalg.inv(transform[:3,:3]))
            labels.append(np.full(len(tri),len(source_names)-1,"i"))
            offset+=len(v)
    return d,b,np.vstack(t).astype("f"),np.vstack(f),np.vstack(uv) if uv else None,np.vstack(nrm) if nrm else None,np.concatenate(labels),source_names

def normalize(v):
    lo,hi=v.min(0),v.max(0)
    middle=np.array([(lo[0]+hi[0])*.50,lo[1],(lo[2]+hi[2])*.50])
    return ((v-middle)/(hi[1]-lo[1])).astype("f")

def harmonize(template, source, front_axis):
    # Calibrate relative silhouette from the full bodies. The top of a plume
    # can shift without moving the helmet, hips or hooves.
    template=normalize(template)
    source=normalize(source)
    if front_axis=="horse":
        template=template[:,[2,1,0]]*[-1.,1.,1.]
    tc=np.unique(np.around(template,5),axis=0)
    rng=np.random.default_rng(1259)
    subset=source[rng.choice(len(source),min(12000,len(source)),replace=False)]
    modes=[]
    for rotation in ([1.,1.,1.],[-1.,1.,-1.]):
        q=tc*np.array(rotation)
        h=1.
        # Use percentile, because some template parts have a long narrow tail.
        ext=(np.quantile(subset,.985,axis=0)-np.quantile(subset,.015,axis=0))
        ref=(np.quantile(q,.985,axis=0)-np.quantile(q,.015,axis=0))
        scaling=np.clip(ext/np.maximum(ref,1e-6),.83,1.18)
        scaling[1]=1.
        q=q*scaling
        offset=np.zeros(3)
        for _ in range(3):
            ds,ix=cKDTree(q+offset).query(subset,workers=4)
            good=ds<=np.quantile(ds,.78)
            delta=np.median(subset[good]-(q[ix[good]]+offset),axis=0)
            delta[1]*=.44
            offset+=delta
        ds=cKDTree(q+offset).query(subset,workers=4)[0]
        modes.append((float(np.mean(np.sort(ds)[:int(.88*len(ds))])),rotation,scaling,offset))
    score,rotation,scaling,offset=min(modes,key=lambda x:x[0])
    return source,template*np.array(rotation)*scaling+offset,score,rotation,scaling,offset

def clean_labels(faces,vert_labels,points,label):
    tri=vert_labels[faces]
    count=len(tri)
    edges=np.concatenate((tri[:,[0,1]],tri[:,[1,2]],tri[:,[2,0]]))
    owners=np.tile(np.arange(count,dtype="i"),3)
    edges.sort(1)
    keys=edges[:,0].astype("i8")<<32 | edges[:,1].astype("i8")
    order=np.argsort(keys)
    keys=keys[order];owners=owners[order]
    adjacent=np.flatnonzero(keys[1:]==keys[:-1])
    i,j=owners[adjacent],owners[adjacent+1]
    valid=i!=j
    i,j=i[valid],j[valid]
    graph=coo_matrix((np.ones(2*len(i),bool),(np.r_[i,j],np.r_[j,i])),shape=(count,count)).tocsr()
    degree=np.asarray(graph.sum(1)).ravel()
    number=int(label.max())+1
    for k in range(3):
        votes=(graph @ (label[:,None]==np.arange(number)).astype("i"))
        winner=votes.argmax(1)
        switch=(votes[np.arange(count),winner]>=2)&(votes[np.arange(count),label]<.39*degree)
        label[switch]=winner[switch]
    # Move specks at seams to the region across their shared border.
    same=label[i]==label[j]
    _,comp=connected_components(coo_matrix((np.ones(np.sum(same),bool),(i[same],j[same])),shape=(count,count)),directed=False)
    counts=np.bincount(comp)
    tiny=(counts[comp]<18)
    different=i!=j
    a,b=np.r_[i[different],j[different]],np.r_[j[different],i[different]]
    for start,end in zip(a[tiny[a]&~tiny[b]],b[tiny[a]&~tiny[b]]):
        label[start]=label[end]
    return label

def run(folder, turn):
    template_path=folder/'预拆分模板.glb'
    manifest=json.loads((folder/'预拆分模板.json').read_text('utf-8'))
    d,b,world,f,uv,normals,_,_=load_mesh(folder/'高模.glb')
    mats=[d['materials'][p.get('material',0)] for mesh in d['meshes'] for p in mesh['primitives']]
    bindings=[m['pbrMetallicRoughness']['baseColorTexture'] for m in mats]
    assert uv is not None and all(t['index']==bindings[0]['index'] and t.get('texCoord',0)==0 for t in bindings)
    image=d['images'][d['textures'][bindings[0]['index']]['source']]
    view=d['bufferViews'][image['bufferView']]; offset=view.get('byteOffset',0)
    encoded=b[offset:offset+view['byteLength']]
    color=Image.open(BytesIO(encoded));print('Cloud dye',color.format,color.size,flush=True)
    if image['mimeType']=='image/jpeg':
        (folder/'guard_dye.jpg').write_bytes(encoded)
        source_dye=folder/'guard_dye.jpg'
    else:
        assert image['mimeType']=='image/png'
        source_dye=folder/'云端原色.png';source_dye.write_bytes(encoded)
        color.convert('RGB').save(folder/'guard_dye.jpg',quality=98,subsampling=0)
    source = normalize(world)*[turn,1.,turn]
    if normals is None:
        normals=np.zeros_like(world)
        cross=np.cross(world[f[:,1]]-world[f[:,0]],world[f[:,2]]-world[f[:,0]])
        for i in range(3):np.add.at(normals,f[:,i],cross)
    normals*=np.array([turn,1.,turn])
    normals/=np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1e-10)
    _,_,template,tf,_,_,labels,original_names=load_mesh(template_path)
    names=[m['name'] for m in manifest]
    assert len(names)==len(original_names)
    _,tp,alignment,rotation,scale,offset=harmonize(template,source,'human')
    centers=source[f].mean(1)
    tree=cKDTree(tp[tf].mean(1));parts=np.empty(len(f),'i')
    for i in range(0,len(f),40000):
        sl=slice(i,i+40000)
        dist,near=tree.query(centers[sl],k=5,workers=4)
        weights=1./np.maximum(dist,.0015)**2
        votes=((labels[near][:,:,None]==np.arange(len(names)))*weights[:,:,None]).sum(1)
        parts[sl]=votes.argmax(1)
    _,idx=np.unique(np.rint(source*1e7).astype('i'),axis=0,return_inverse=True)
    parts=clean_labels(f,idx,source,parts)
    pos=(source[:,[0,2,1]]*[1.,-1.,1.])*1.72
    normals=normals[:,[0,2,1]]*[1.,-1.,1.]
    # The user-facing source remains the untouched cloud GLB. These arrays are in Blender axes.
    cache=folder/'work';cache.mkdir(exist_ok=True)
    np.savez(cache/'guard-labeled.npz',pos=pos.astype('f'),tri=f,uv=np.dstack([uv[:,:,0],1.-uv[:,:,1]]).astype('f'),part=parts,
             normals=normals.astype('f'),names=np.array(names),material_path=str(source_dye.resolve()),alignment=alignment)
    print('Parts',dict(zip(names,np.bincount(parts).tolist())),'fit gap',alignment,'source turn',turn,'template turn',rotation,flush=True)

if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser()
    parser.add_argument('--front',choices=['+Z','-Z'],required=True)
    args=parser.parse_args()
    run(Path(__file__).resolve().parent,1 if args.front=='+Z' else -1)

