from pathlib import Path
import os,sys
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt
from PIL import Image
output_dir=Path(__file__).resolve().parent
w=output_dir/"work"
sys.path.insert(0,str(Path(os.environ["TEMP"])/"fupai-cast-4b72"/"dependencies"))
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh

def unit(v):
    return v/np.maximum(np.linalg.norm(v,axis=1,keepdims=True),1e-10)

def bake(role):
    high=np.load(w/(role+"-labeled.npz"))
    low=np.load(w/(role+"-blender-low.npz"))
    V,F=high["pos"],high["tri"]
    P,I=low["pos"],low["tri"]
    NU=low["uv"]
    source=EmbreeScene()
    hmesh=TriangleMesh(source,np.ascontiguousarray(V,"f"),np.ascontiguousarray(F,"i"))
    atlas=EmbreeScene()
    u=NU.reshape(-1,2)
    umesh=TriangleMesh(atlas,np.c_[u,np.zeros(len(u),"f")],np.arange(len(u),dtype="i").reshape(-1,3))
    source_norm=high["normals"]
    ln,lt,ls=low["normal"],low["tangent"],low["sign"]
    baked=np.full((2048*2048,3),[128,128,255],"u1")
    covered=np.zeros(len(baked),bool)
    seen=0
    projected=0
    distance=np.float32(.026)
    for start in range(0,len(baked),65536):
        ids=np.arange(start,min(start+65536,len(baked)))
        pix=np.c_[(ids%2048+.5)/2048.,1.-(ids//2048+.5)/2048.,np.ones(len(ids))]
        down=np.tile([0.,0.,-1.],(len(pix),1)).astype("f")
        hit=atlas.run(np.ascontiguousarray(pix,"f"),down,query="INTERSECT",output=1)
        mask=hit["primID"]>=0
        if not mask.any():
            continue
        dst=ids[mask]
        j=hit["primID"][mask]
        b,c=hit["u"][mask],hit["v"][mask]
        weights=np.c_[1-b-c,b,c]
        point=np.einsum("ijk,ij->ik",P[I[j]],weights)
        normal=unit(np.einsum("ijk,ij->ik",ln[j],weights))
        tangent=unit(np.einsum("ijk,ij->ik",lt[j],weights))
        tangent=unit(tangent-normal*(tangent*normal).sum(1)[:,None])
        bitangent=np.cross(normal,tangent)*np.sign((ls[j]*weights).sum(1))[:,None]
        selected=np.full(len(j),np.inf,"f")
        shading=normal.copy()
        for s in (-1.,1.):
            direction=normal*s
            cast=source.run(np.ascontiguousarray(point-direction*.00006,"f"),
                            np.ascontiguousarray(direction,"f"),query="INTERSECT",output=1)
            valid=(cast["primID"]>=0)&(cast["tfar"]<distance)&(cast["tfar"]<selected)&((unit(cast["Ng"])*normal).sum(1)>.40)
            if not valid.any():
                continue
            hi=cast["primID"][valid]
            r,t=cast["u"][valid],cast["v"][valid]
            b3=np.c_[1-r-t,r,t]
            shade=unit(np.einsum("ijk,ij->ik",source_norm[F[hi]],b3))
            shading[valid]=shade
            selected[valid]=cast["tfar"][valid]
        hit_valid=np.isfinite(selected)
        tex=unit(np.c_[(shading*tangent).sum(1),(shading*bitangent).sum(1),
                       np.maximum(.20,(shading*normal).sum(1))])
        # An unhit texel keeps its continuous low-surface shading.
        tex[~hit_valid]=[0.,0.,1.]
        baked[dst]=np.rint(tex*.5*255+127.5).clip(0,255).astype("u1")
        covered[dst]=True
        seen+=len(dst)
        projected+=int(hit_valid.sum())
    covered=covered.reshape(2048,2048)
    near=distance_transform_edt(~covered,return_indices=True,return_distances=False)
    padded=baked.reshape(2048,2048,3)[tuple(near)]
    Image.fromarray(padded).save(output_dir/"guard_normal.png",compress_level=4)
    print(role,"texels",seen,"source hits",projected,"ratio",round(projected/max(seen,1),3),flush=True)

if __name__=="__main__":
    bake("guard")


