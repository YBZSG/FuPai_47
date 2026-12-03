"""Bake high-resolution surface normals and dye into the final mobile UV chart."""
from pathlib import Path
from io import BytesIO
import sys,json
import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree
from PIL import Image
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh
from reduce_figures import PARTS, load_glb
SIZE=2048

# Keep separate dyes for the collar, sash and footwear. The sleeves and lower
# panels of the carrier's jacket are cut from the same ochre fabric.
CLOTH_DYES = {
    "thrower": [("LapelAndSash",), ("Trousers",), ("Wrap_L","Wrap_R")],
    "carrier": [("Jacket","JacketHem","Sleeve_L","Sleeve_R"), ("Cuff_L","Cuff_R"),
                ("Lapel",), ("Sash",), ("Trousers",), ("Wrap_L","Wrap_R")],
}
def unit(a):return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-10)
def texel(image,uv):
    x=uv[:,0].clip(0,1)*(image.shape[1]-1);y=uv[:,1].clip(0,1)*(image.shape[0]-1)
    i=x.astype(int);j=y.astype(int);u=(x-i)[:,None];v=(y-j)[:,None]
    return ((1-u)*(1-v)*image[j,i]+u*(1-v)*image[j,np.minimum(i+1,image.shape[1]-1)]
          +(1-u)*v*image[np.minimum(j+1,image.shape[0]-1),i]+u*v*image[np.minimum(j+1,image.shape[0]-1),np.minimum(i+1,image.shape[1]-1)])
def bake(role,folder,source):
    work=Path(folder);lo=np.load(work/(role+"-low.npz"));hi=np.load(work/(role+"-high.npz"))
    lv,lf,luv,ln,tangent,sign=[lo[k] for k in ("xyz","faces","uv","normals","tangent","sign")]
    v,f,uv,material_id=[hi[k] for k in ("xyz","faces","uvs","parts")]
    doc,data=load_glb(Path(source));mat=doc["materials"][0]
    def image(index):
        view=doc["bufferViews"][doc["images"][doc["textures"][index]["source"]]["bufferView"]];start=view["byteOffset"]
        return np.asarray(Image.open(BytesIO(data[start:start+view["byteLength"]])).convert("RGB"))
    dye=image(mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]);relief=image(mat["normalTexture"]["index"])
    hnorm=np.zeros_like(v);facecross=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]])
    for j in range(3):np.add.at(hnorm,f[:,j],facecross)
    hnorm=unit(hnorm)
    sc=EmbreeScene();geom=TriangleMesh(sc,np.ascontiguousarray(v),np.ascontiguousarray(f))
    uvtri=np.full((SIZE,SIZE),-1,np.int32);wmap=np.zeros((SIZE,SIZE,2),np.float32)
    sizes=luv*SIZE-.5
    for i,tri in enumerate(sizes):
        a,b,c=tri;l,h=np.maximum(0,np.ceil(tri.min(axis=0)).astype(int)),np.minimum(SIZE-1,np.floor(tri.max(axis=0)).astype(int))
        if (h<l).any():continue
        yy,xx=np.mgrid[l[1]:h[1]+1,l[0]:h[0]+1];xx=xx-c[0];yy=yy-c[1]
        da=a-c;db=b-c;det=da[0]*db[1]-da[1]*db[0]
        if abs(det)<1e-8:continue
        wa=(xx*db[1]-yy*db[0])/det;wb=(da[0]*yy-da[1]*xx)/det
        take=(wa>=-1e-6)&(wb>=-1e-6)&(wa+wb<=1.000001)
        region=np.s_[l[1]:h[1]+1,l[0]:h[0]+1]
        uvtri[region][take]=i;wmap[region][take]=np.stack((wa[take],wb[take]),axis=1)
    albedo=np.full((SIZE,SIZE,3),130,'u1');normal=np.full((SIZE,SIZE,3),(128,128,255),'u1')
    garment=np.full((SIZE,SIZE),-1,dtype=np.int16)
    uvpoints=np.column_stack(np.where(uvtri>=0));miss_count=0;total_angle=0.;bad_angle=0;nearest=None
    for start in range(0,len(uvpoints),65536):
        pix=uvpoints[start:start+65536];yy,xx=pix.T;idx=uvtri[yy,xx];w=wmap[yy,xx];w=np.c_[w,1-w.sum(1)]
        def mix(attr):return np.einsum("ijk,ij->ik",attr,w)
        pos=mix(lv[lf[idx]]);nb=unit(mix(ln[lf[idx]]));T=unit(mix(tangent[idx]));T=unit(T-(T*nb).sum(1)[:,None]*nb)
        B=np.cross(nb,T)*np.sign((sign[idx]*w).sum(1))[:,None]
        best=np.full(len(idx),np.inf);hit=np.full(len(idx),-1,"i");weights=np.zeros((len(idx),3),'f')
        for direction in (1.,-1.):
            ray=np.ascontiguousarray(nb*direction,'f');res=sc.run(np.ascontiguousarray(pos-ray*.000002,'f'),ray,query="INTERSECT",output=1)
            dist=res["tfar"];prim=res["primID"];ok=(prim>=0)&(dist<.024)&(dist<best)&((unit(res["Ng"])*nb).sum(1)>.18)
            hit[ok]=prim[ok];best[ok]=dist[ok];weights[ok]=np.stack((1-res["u"]-res["v"],res["u"],res["v"]),axis=1)[ok]
        missed=hit<0;miss_count+=missed.sum()
        if missed.any():
            if nearest is None:nearest=cKDTree(v[f].mean(1))
            _,ids=nearest.query(pos[missed],k=4)
            score=np.linalg.norm(pos[missed,None]-v[f[ids]].mean(2),axis=2)+.010*(1.-np.einsum("ijk,ik->ij",unit(facecross[ids]),nb[missed]))
            bestface=ids[np.arange(len(ids)),np.argmin(score,axis=1)]
            hit[missed]=bestface
            a,b,c=v[f[bestface]].transpose(1,0,2);p=pos[missed]-a
            q=b-a;r=c-a;qq=(q*q).sum(1);rr=(r*r).sum(1);qr=(q*r).sum(1);pq=(p*q).sum(1);pr=(p*r).sum(1)
            det=np.maximum(qq*rr-qr*qr,1e-20)
            u=(pq*rr-pr*qr)/det;z=(pr*qq-pq*qr)/det
            mw=np.clip(np.c_[1.-u-z,u,z],0.,1.);weights[missed]=mw/np.maximum(mw.sum(1,keepdims=True),1e-8)
        hn=unit(np.einsum("ijk,ij->ik",hnorm[f[hit]],weights))
        orig_uv=np.einsum("ijk,ij->ik",uv[hit],weights)
        pigment=texel(dye,orig_uv)
        # Carry the source cut into texture space: a quad that straddles a rolled
        # cuff must not paint the whole edge of the sleeve black in the game.
        ink_parts=(5,6,11,13) if role=="thrower" else (0,2,9,10)
        surface=lo["surface"][idx]
        garment[yy,xx]=np.where(surface==0,material_id[hit],-1)
        skin=np.isin(material_id[hit],ink_parts)
        pigment[skin]=[14,15,15]
        if role=="carrier":
            # The scanned chest between the two lapels spans Face, Collar and
            # Jacket. Follow the inner edges of the collar in the source pose.
            x,y,z=pos.T
            levels=[.910,.915,.924,.933,.942,.951,.960,.966,.974]
            left=np.interp(y,levels,[.006,.003,-.003,-.010,-.014,-.019,-.024,-.031,-.032])
            right=np.interp(y,levels,[.006,.010,.016,.020,.023,.028,.032,.041,.043])
            edge=np.minimum(x-left,right-x)
            neck=np.clip(edge/.0012+.5,0.,1.)*((y>=levels[0])&(y<=levels[-1])&(z>.002)&(surface==0))
            pigment+=neck[:,None]*(np.array([14.,15.,15.])-pigment)
            garment[yy[neck>0],xx[neck>0]]=-1
        linen=np.array([177,153,130] if role=="thrower" else [185,157,128])
        outside=np.isin(lo["parts"][idx],[PARTS[role].index(name) for name in PARTS[role] if name.startswith(("Cuff_","Sleeve_"))])
        pigment[skin & outside]=linen
        pigment[surface==2]=linen
        pigment[surface==3]=linen*.77
        pigment[surface==4]=[29,30,31]
        albedo[yy,xx]=np.rint(pigment).clip(0,255)
        # Include the source normal texture's shallow fibre grain in the geometric bake.
        du=uv[hit,1]-uv[hit,0];dv=uv[hit,2]-uv[hit,0];q=v[f[hit,1]]-v[f[hit,0]];r=v[f[hit,2]]-v[f[hit,0]]
        ori=np.sign(du[:,0]*dv[:,1]-du[:,1]*dv[:,0])[:,None]
        ht=unit((q*dv[:,1,None]-r*du[:,1,None])*ori)
        ht=unit(ht-hn*(hn*ht).sum(1)[:,None]);hb=-np.cross(hn,ht)*ori
        srcn=texel(relief,orig_uv)/127.5-1.
        hn=unit(hn+.26*(ht*srcn[:,0,None]+hb*srcn[:,1,None]))
        flat=(hn*nb).sum(1);bad_angle+=int((flat<.05).sum());total_angle+=float(np.arccos(flat.clip(-1,1)).sum())
        nt=unit(np.stack(((hn*T).sum(1),(hn*B).sum(1),flat.clip(.14,1.)),axis=1))
        fold=(surface==2)&outside&(~skin)
        nt[fold]=unit(nt[fold]*.22+np.array([0.,0.,.78]))
        nt[((surface==2)&(~fold))|(surface>=3)]=[0.,0.,1.]
        normal[yy,xx]=np.rint((nt*.5+.5)*255).clip(0,255)
    # Remove painted lighting from single-dye cloth before padding UV islands.
    # The residual keeps pigment and age marks; the normal map relights the weave.
    for panels in CLOTH_DYES[role]:
        zone=np.isin(garment,[PARTS[role].index(name) for name in panels])
        color=albedo[zone].astype(np.float32)
        value=color@np.array([.213,.715,.072],np.float32)
        dye_value=np.percentile(value,62)
        gain=np.power(dye_value/np.maximum(value,1.),.64)
        albedo[zone]=np.rint(color*gain[:,None]).clip(0,255)
    covered=uvtri>=0;dist,nearest=distance_transform_edt(~covered,return_indices=True)
    fill=(~covered)&(dist<18);ny,nx=nearest[:,fill]
    for img in (normal,albedo):img[fill]=img[ny,nx]
    Image.fromarray(normal).save(work/(role+"-normal.png"),compress_level=5)
    Image.fromarray(albedo).resize((1024,1024),Image.Resampling.LANCZOS).save(work/(role+"-baked.jpg"),quality=94,subsampling=0)
    stats=dict(role=role,texels=len(uvpoints),projected=int(len(uvpoints)-miss_count),nearest=int(miss_count),
               mean_surface_degrees=round(float(np.degrees(total_angle/len(uvpoints))),2),grazing=bad_angle)
    (work/(role+"-bake.json")).write_text(json.dumps(stats,indent=2))
    print(stats,flush=True)
if __name__=="__main__":bake(*sys.argv[1:])

