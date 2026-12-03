"""Transfer painted low-mesh texels onto the original high-detail UV triangles."""
from pathlib import Path
import os,sys
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
root=Path(__file__).resolve().parent
sys.path.insert(0,str(Path(os.environ['TEMP'])/'fupai-cast-4b72/dependencies'))
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh

def normalized(v):
    return v/np.maximum(1e-8,np.linalg.norm(v,axis=1,keepdims=True))

def bilinear(tex,uv):
    h,w=tex.shape[:2]
    x=np.clip(uv[:,0]*w-.5,0,w-1);y=np.clip((1.-uv[:,1])*h-.5,0,h-1)
    ix=x.astype(int);iy=y.astype(int);nx=np.minimum(ix+1,w-1);ny=np.minimum(iy+1,h-1)
    wx=(x-ix)[:,None];wy=(y-iy)[:,None]
    return (1-wy)*((1-wx)*tex[iy,ix]+wx*tex[iy,nx])+wy*((1-wx)*tex[ny,ix]+wx*tex[ny,nx])

def transfer(path,destination):
    hi=np.load(root/'work/guard-labeled.npz');lo=np.load(root/'work/guard-blender-low.npz')
    hpos,htri,hn,hu=(hi[k] for k in ['pos','tri','normals','uv'])
    lp,lf,lu=(lo[k] for k in ['pos','tri','uv'])
    surface=EmbreeScene();ls=TriangleMesh(surface,np.ascontiguousarray(lp,'f'),np.ascontiguousarray(lf,'i'))
    atlas=EmbreeScene()
    slots=hu.reshape(-1,2)
    hs=TriangleMesh(atlas,np.c_[slots,np.zeros(len(slots),'f')],np.arange(len(slots),dtype='i').reshape(-1,3))
    dye=np.asarray(Image.open(path).convert('RGB'))
    height,width=dye.shape[:2]
    target=dye.copy().reshape(-1,3)
    coverage=np.zeros(len(target),bool)
    valid_hits=0
    for start in range(0,len(target),65536):
        ids=np.arange(start,min(start+65536,len(target)))
        origins=np.c_[(ids%width+.5)/width,1.-(ids//width+.5)/height,np.ones(len(ids))].astype('f')
        hit=atlas.run(origins,np.tile(np.array([0.,0.,-1.],'f'),(len(ids),1)),query='INTERSECT',output=1)
        has=hit['primID']>=0
        if not has.any():continue
        j=hit['primID'][has];u=hit['u'][has];v=hit['v'][has];b=np.stack((1-u-v,u,v),1)
        out_ids=ids[has];coverage[out_ids]=True
        p=np.einsum('pki,pk->pi',hpos[htri[j]],b)
        n=normalized(np.einsum('pki,pk->pi',hn[htri[j]],b))
        least=np.full(len(j),np.inf,'f')
        sample=np.zeros((len(j),2),'f')
        for direction in (-1.,1.):
            rays=np.ascontiguousarray(n*direction,'f')
            intersection=surface.run(np.ascontiguousarray(p-.00006*rays,'f'),rays,query='INTERSECT',output=1)
            dist=np.abs(intersection['tfar']-.00006)
            ok=(intersection['primID']>=0)&(dist<least)&(dist<.013)&((normalized(intersection['Ng'])*n).sum(1)>.34)
            if not ok.any():continue
            a=intersection['u'][ok];bb=intersection['v'][ok];weights=np.stack((1-a-bb,a,bb),1)
            sample[ok]=np.einsum('pki,pk->pi',lu[intersection['primID'][ok]],weights)
            least[ok]=dist[ok]
        found=np.isfinite(least)
        delta=(sample[found]-origins[has,:2][found])*[width,height]
        # Exact original parameterization retains every already-correct detailed texel.
        needs=np.linalg.norm(delta,axis=1)>.37
        if needs.any():
            target[out_ids[found][needs]]=np.rint(bilinear(dye,sample[found][needs])).astype(np.uint8)
        valid_hits+=int(found.sum())
    mask=coverage.reshape(height,width)
    nearest=distance_transform_edt(~mask,return_indices=True,return_distances=False)
    padded=target.reshape(height,width,3)[tuple(nearest)]
    if destination.suffix.lower()=='.png':
        Image.fromarray(padded[:,:,0]).save(destination)
    else:
        Image.fromarray(padded).save(destination,quality=98,subsampling=0)
    print('HIGH_COLOUR_TRANSFER',int(mask.sum()),valid_hits,destination,flush=True)

if __name__=='__main__':
    transfer(root/'guard_dye_painted.jpg',root/'work/guard_dye_painted_high.jpg')

