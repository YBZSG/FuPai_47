from pathlib import Path
import sys,os
import numpy as np
from scipy.sparse.csgraph import connected_components
from scipy.sparse import coo_matrix,diags
from scipy.sparse.linalg import spsolve
sys.path.insert(0,'build/art-source/hunyuan')
from game_figures import GameGLB,array,read_glb,smooth
def restore(source, scan, output):
    d,b=read_glb(source); model=GameGLB();model.doc,model.binary=d,bytearray(b)
    lo=np.load(scan);p=lo['pos'][:,[0,2,1]]*[-1.,1.,1.];f=lo['tri'];part=lo['part'];uv=lo['uv'].copy()
    uv[:,:,1]=1.-uv[:,:,1]
    groups={};orig=np.zeros_like(p); data={}
    J=[d['nodes'][i]['name'] for i in d['skins'][0]['joints']]
    for node in d['nodes']:
        if 'skin' not in node:continue
        pr=d['meshes'][node['mesh']]['primitives'][0];a=pr['attributes']
        isleg=np.isin(part,[4,5,6,7]);use=isleg if node['name'].endswith('Legs') else ~isleg
        uvp=uv[use].astype('f').reshape(-1,2);uvp[:,0]+=4.
        vid=f[use].ravel()
        _,first,ix=np.unique(np.column_stack([vid,uvp.view('i')]),axis=0,return_index=True,return_inverse=True)
        mapped=vid[first];old=array(d,b,a['POSITION']);assert len(old)==len(mapped)
        assert np.array_equal(uvp[first],array(d,b,a['TEXCOORD_0']))
        orig[mapped]=old;groups[node['name']]=mapped;data[node['name']]=a
    hi=p[:,1]>.86*np.ptp(p[:,1])
    factor=np.median((orig[hi,1]-.002)/p[hi,1])
    base=p*factor*[1.03,1.,1.]+[0,.002,.065]
    h=(base[:,1]-.002)/1.95
    edges=np.unique(np.sort(np.vstack([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),axis=1),axis=0)
    below=h<.39
    elow=edges[below[edges].all(1)]
    n=len(p)
    _,cc=connected_components(coo_matrix((np.ones(len(elow)),elow.T),shape=(n,n)),directed=False)
    large=np.where(np.bincount(cc)>300)[0]
    limbs={}
    for k in large:
        x,y,z=base[cc==k].mean(0)
        if abs(x)>.06:limbs[('Back' if z>.3 else 'Front')+('L' if x<0 else 'R')]=k
    assert len(limbs)==4
    conduct=1./np.maximum(np.linalg.norm(base[edges[:,0]]-base[edges[:,1]],axis=1),.004)
    graph=coo_matrix((np.tile(conduct,2),(np.r_[edges[:,0],edges[:,1]],np.r_[edges[:,1],edges[:,0]])),shape=(n,n)).tocsr()
    lap=diags(graph.sum(1).A1)-graph
    fixed=below|(h>.565)
    L=np.column_stack([(cc==k).astype(float) for k in limbs.values()])
    L[~fixed]=spsolve(lap[~fixed,:][:,~fixed].tocsc(),-lap[~fixed,:][:,fixed]@L[fixed])
    tail_edges=edges[(h[edges]<.605).all(1)]
    _,tail_groups=connected_components(coo_matrix((np.ones(len(tail_edges)),tail_edges.T),shape=(n,n)),directed=False)
    counts=np.bincount(tail_groups)
    means=np.bincount(tail_groups,weights=base[:,2])/counts
    on_tail=(means[tail_groups]>.93)
    values=base.copy()
    for i,k in enumerate(limbs.values()):
        sole=(cc==k)&(h<.10)
        delta=np.median(orig[sole]-base[sole],axis=0)
        values+=L[:,i,None]*delta
    face_area=np.cross(values[f[:,1]]-values[f[:,0]],values[f[:,2]]-values[f[:,0]])
    normal=np.zeros_like(values)
    for j in f.T:np.add.at(normal,j,face_area)
    normal/=np.maximum(np.linalg.norm(normal,axis=1,keepdims=True),1e-10)
    for name,mapped in groups.items():
        a=data[name];oldw=array(d,b,a['WEIGHTS_0']);indices=array(d,b,a['JOINTS_0'])
        w=np.zeros((len(mapped),len(J)))
        for k in range(4):np.add.at(w,(np.arange(len(mapped)),indices[:,k]),oldw[:,k])
        for i,key in enumerate(limbs):
            local=L[mapped,i]
            shin=1.-smooth(.20,.32,h[mapped]);hoof=1.-smooth(.035,.09,h[mapped])
            for sub,mass in [('',1.-shin),('Shin',shin*(1.-hoof)),('Hoof',shin*hoof)]:
                w[:,J.index('Cloth'+key+sub)]=local*mass
        # A point cannot follow the tail when it is on the separated hock.
        leg=L[mapped].sum(1)
        tail_index=J.index('ClothHorseTail')
        authored=w[:,tail_index]*(1.-leg)
        mix=1.-smooth(.58,.605,h[mapped])
        w[:,tail_index]=authored*(1.-mix)+on_tail[mapped]*mix
        body=J.index('ClothHorseBody')
        w[:,body]=0.
        w[:,body]=np.maximum(0.,1.-w.sum(1))
        top=np.argsort(-w,axis=1)[:,:4];mass=np.take_along_axis(w,top,axis=1)
        a['WEIGHTS_0']=model.accessor(mass/mass.sum(1)[:,None],'VEC4')
        a['JOINTS_0']=model.accessor(top,'VEC4',5121)
        a['POSITION']=model.accessor(values[mapped],'VEC3')
        a['NORMAL']=model.accessor(normal[mapped],'VEC3')
    model.write(output)
if __name__=='__main__':restore(*map(Path,sys.argv[1:]))

