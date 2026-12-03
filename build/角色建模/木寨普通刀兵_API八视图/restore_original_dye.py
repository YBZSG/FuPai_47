"""Project the eight original ink drawings onto the API mesh, keeping its 4K UV layout."""
import sys
from pathlib import Path
import numpy as np, cv2, trimesh
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from finish_surface import raster,row_landmarks
work=Path(sys.argv[1]); size=4096
layout=np.load(work/'guard_surface.npz')
p=layout['xyz'];mapping=layout['src'];faces=layout['faces'];tex=layout['uv'];parts=layout['part']
model=trimesh.Trimesh(p,mapping[faces],process=False)
def normalise(a):
    return a/np.maximum(1e-8,np.linalg.norm(a,axis=-1,keepdims=True))
def smooth_norm(mesh,iters):
    edge=mesh.edges_unique
    a,b=np.r_[edge[:,0],edge[:,1]],np.r_[edge[:,1],edge[:,0]]
    matrix=coo_matrix((1/np.bincount(a)[a],(a,b)),shape=(len(mesh.vertices),)*2).tocsr()
    n=np.array(mesh.vertex_normals)
    for _ in range(iters): n=.55*n+.45*(matrix@n)
    return normalise(n)
p=np.asarray(model.vertices)
f=model.faces.astype('int32'); vn=smooth_norm(model,4)
views=[]; height=np.ptp(p[:,1])
# The guard's drawings include six azimuths plus overhead and sole views.
azimuths={'front':0.,'right_front':45.,'right':90.,'back':180.,'left':270.,'left_front':315.}
for name in list(azimuths)+['top','bottom']:
    ref=np.array(Image.open(work/'原稿八视图'/(name+'.png')).convert('RGBA'))
    mask=ref[:,:,3]>165
    resolution=mask.shape[0]
    if name in azimuths:
        angle=np.deg2rad(azimuths[name])
        across=np.array([np.cos(angle),0.,np.sin(angle)])
        down=np.array([0.,-1.,0.])
        camera=np.array([-np.sin(angle),0.,np.cos(angle)])
    else:
        across=np.array([1.,0.,0.])
        down=np.array([0.,0.,-1. if name=='top' else 1.])
        camera=np.array([0.,1. if name=='top' else -1.,0.])
    ys,xs=mask.nonzero()
    x=p@across; y=p@down
    scale=(ys.max()-ys.min())/np.ptp(y) if name in azimuths else (xs.max()-xs.min())/np.ptp(x)
    xx=(x-.5*(x.max()+x.min()))*scale+.5*(xs.max()+xs.min())
    yy=(y-.5*(y.max()+y.min()))*scale+.5*(ys.max()+ys.min())
    depth=np.asarray(p@camera,'f');coords=np.column_stack((xx,yy)).astype('f')
    owner,_,z=raster(coords,f,resolution,depth)
    src,dst=row_landmarks(owner>=0),row_landmarks(mask)
    xi,yi=np.rint(coords).astype(int).clip(0,resolution-1).T
    slope=ndimage.gaussian_filter1d((dst[:,7]-dst[:,1])/np.maximum(4,src[:,7]-src[:,1]),5).clip(.73,1.30)
    shift=ndimage.gaussian_filter1d(dst[:,4]-src[:,4],4)
    adjusted=src[yi,4]+shift[yi]+(xx-src[yi,4])*slope[yi]
    if name in azimuths:
        for row in np.unique(yi):
            keep=yi==row
            adjusted[keep]+=.75*np.clip(np.interp(xx[keep],src[row],dst[row])-adjusted[keep],-38,38)
    visible=np.exp(-np.maximum(0,ndimage.maximum_filter(z,3)[yi,xi]-depth-.003*height)/(.006*height))
    # Give broad panels a stable source so the collar, waist cord and wrap borders stay registered.
    facing=np.maximum(vn@camera,0)
    if name in ('front','back'):
        ideal=np.maximum(np.abs(vn[:,2]),.2)
        facing=.48*facing+.52*np.maximum(0,(vn@camera)*.40+.60*ideal*(np.sign(camera[2])*vn[:,2]>0))
    gain={'front':5.8,'back':4.6,'left':1.1,'right':1.1,'top':.75,'bottom':.85}.get(name,.85)
    weight=gain*(.027+facing)**10*(.00004+.99996*visible)
    rel=(p[:,1]-p[:,1].min())/height
    if name in ('bottom','top'):
        weight*=np.where(rel<.027 if name=='bottom' else rel>.74,1.,.0000001)
    else:
        # The crossed puttees wind around a calf. Tiny changes in local normals must
        # not switch to a different drawing in the middle of one crossing.
        shin=rel<.34
        for side in (-1,1):
            cx=(p[:,0].min()+p[:,0].max())*.5
            leg=shin&((p[:,0]-cx)*side>0.)
            ids=np.flatnonzero(leg)
            bins=np.floor(rel[ids]*64).astype(int)
            radial=np.zeros((len(ids),2))
            for h in np.unique(bins):
                local=bins==h
                pts=p[ids[local]][:,[0,2]]
                lower,upper=np.percentile(pts,[4,96],axis=0)
                radial[local]=(pts-(lower+upper)*.5)/np.maximum(.01,(upper-lower)*.5)
            radial=normalise(radial)
            viewcos=np.maximum(0,radial@camera[[0,2]])
            if name in ('front','back'):
                viewcos=np.maximum(viewcos,np.maximum(vn[ids]@camera,0)*.46)
            alt=(.025+viewcos)**8*(.00002+.99998*visible[ids])*({'front':18.,'back':8.}.get(name,1.))
            # Upward toe box follows the front shoe reference at its real height.
            if name=='front':
                alt+=.48*(rel[ids]<.052)*(radial[:,1]>.08)*visible[ids]
            mix=np.clip((.34-rel[ids])/.045,0,1)
            weight[ids]=(1-mix)*weight[ids]+mix*alt
    inside=ndimage.binary_erosion(mask,iterations=2)
    nearest=ndimage.distance_transform_edt(~inside,return_distances=False,return_indices=True)
    drawn_y=yy
    if name in azimuths:
        # The API sculpt's waist cord and shirt hem sit lower than in the drawings.
        # Register them before projecting strokes so the cord and hem each appear once.
        phase=(yy-ys.min())/(ys.max()-ys.min())
        drawn_y=ys.min()+np.interp(phase,[0.,.15,.394,.568,.80,1.],[0.,.15,.3755,.546,.803,1.])*(ys.max()-ys.min())
    views.append((np.column_stack((adjusted,drawn_y)).astype('f'),weight.astype('f'),ref[:,:,:3][tuple(nearest)]))
owner,bary,_=raster(tex*size-.5,faces,size,np.zeros(len(mapping),'f'))
old=np.asarray(Image.open(work/'guard_dye.jpg').convert('RGB'))
painted=old.copy()
for start in range(0,size,40):
    sec=slice(start,start+40);ids=owner[sec];keep=ids>=0
    tri=faces[ids.clip(0)];verts=mapping[tri];b=bary[sec];weights=np.dstack((b,1.-b.sum(axis=2)))
    base=old[sec].astype('f')
    actual_ink=base[:,:,1]-base[:,:,0]
    is_green=np.clip((actual_ink-2.)/9.,0.,1.)
    part=parts[ids.clip(0)]
    body=np.isin(part,[1,6,7])
    height_field=((p[verts,1]*weights).sum(axis=2)-p[:,1].min())/height
    col=np.zeros_like(base);tot=np.zeros(ids.shape,'f')
    for (name,(coords,weight,src)) in zip(list(azimuths)+['top','bottom'],views):
        sample_xy=(coords[verts]*weights[:,:,:,None]).sum(2).astype('f')
        sample=cv2.remap(src,sample_xy,None,cv2.INTER_CUBIC,borderMode=cv2.BORDER_REPLICATE).astype('f')
        gain=(weight[verts]*weights).sum(2).clip(1.e-17)
        # In the side drawings the lowered hand hides part of the shirt. Borrow that
        # strip from the front and back drawings when painting the underlying material.
        if name in ('left','right','left_front','right_front'):
            hidden=body & (height_field>.425)&(height_field<.62)
            gain[hidden]*=np.where(is_green[hidden]>.25,.001,.4)
        ref_green=np.clip((9.-(sample[:,:,0]-sample[:,:,1]))/5.,0,1)
        gain*=1.-is_green*(1.-ref_green)*.9995
        col+=sample*gain[:,:,None];tot+=gain
    rgb=col/np.maximum(tot[:,:,None],1.e-19)
    # Anchor chroma to the untinted original drawing. Restore lightness variations
    # in the folded linen while keeping narrow cloud UV seams and the brown waist cord.
    lum=base@np.array([.299,.587,.114],dtype='f')
    corrected=base*(1.-is_green[:,:,None])+(lum[:,:,None]+[2.3,2.,-4.7])*is_green[:,:,None]
    cuffs=np.isin(part,[2,3]) & (height_field>.61)&(height_field<.69)&(lum>93.)
    amount=np.maximum(is_green*.94,np.where(cuffs,.61,0.))
    trousers=(height_field>.19)&(height_field<.435)&np.isin(part,[6,7])
    shins=(height_field>.047)&(height_field<=.19)&np.isin(part,[6,7,8,9])
    amount=np.maximum(amount,np.where(trousers,.75,np.where(shins,.47,0.)))
    # Do not project a face, palm, or the shadow of a shoe onto clothing trim.
    valid=(np.abs((rgb@np.array([.299,.587,.114]))-lum)<66.)
    amount=np.where(valid,amount,0.)
    out=corrected*(1.-amount[:,:,None])+rgb*amount[:,:,None]
    painted[sec][keep]=np.rint(out.clip(0,255)).astype('uint8')[keep]
nearest=ndimage.distance_transform_edt(owner<0,return_distances=False,return_indices=True)
Image.fromarray(painted[tuple(nearest)]).save(work/'guard_dye_painted.jpg',quality=97,subsampling=0)
print('Rebaked untinted reference drawings on cloud UV',int((owner>=0).sum()),flush=True)
