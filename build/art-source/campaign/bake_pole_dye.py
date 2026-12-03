"""Bake the poleman's sewn red coat from its front and rear modeling views."""
from pathlib import Path
import sys,io
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt,gaussian_filter,map_coordinates
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.interpolate import RegularGridInterpolator

PROJECT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(PROJECT/'build/art-source/hunyuan'))
from game_figures import GameGLB,read_glb,array

def ramp(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3.-2.*t)

def red_cloth(file):
    image=np.array(Image.open(file).convert('RGBA'))/255.
    r,g,b=image[:,:,:3].transpose(2,0,1)
    y,x=np.indices(r.shape)
    # Leave the photograph's cream collar, skin and waistbelt to the actual mesh parts.
    red=(r-b>.31*r)&(r-g>.095)&(g>b+.003)&(r>.18)&(image[:,:,3]>.95)
    red&=(y>192)&(y<620)&(x>310)&(x<710)
    near=distance_transform_edt(~red,return_distances=False,return_indices=True)
    return gaussian_filter(image[near[0],near[1],:3],(.58,.58,0))

def sample(view,y,x):
    return np.stack([map_coordinates(view[...,ch],[y,x],order=1,mode='nearest') for ch in range(3)],axis=-1)

def make_patch(views,kind,sign,geom):
    pad=8;w=1008;h=660
    u,v=np.meshgrid(np.clip((np.arange(w)-pad)/(w-2*pad-1),0.,1.),np.clip((np.arange(h)-pad)/(h-2*pad-1),0.,1.))
    a=u*2.*np.pi-np.pi
    xview=(1.+np.cos(a))*.5
    blend=ramp(-.37,.37,np.sin(a))
    if kind=='skirt':
        p=geom(np.stack((v,u),-1))
        xview=(p[:,:,0]/.27+1.)*.5
        blend=ramp(-.065,.065,p[:,:,2])
    source=[]
    y0,y1=(.86,1.30) if kind=='torso' else (.90,1.24)
    height=y0+(1.-v)*(y1-y0)
    for k,view in enumerate(views):
        along=1.-xview if k==0 else xview
        if kind=='torso':
            y=np.interp(height,[.86,.90,1.,1.17,1.24,1.30],[370,367,338,273,235,207])
            width=np.interp(y,[203,223,286,330,368],[67.,94.,84.,79.,76.])
            x=509.+width*(2.*along-1.)
        elif kind=='sleeve':
            y=np.interp(height,[.90,.94,1.,1.09,1.17,1.24],[381,363,343,310,270,230])
            left=np.interp(y,[230,270,310,343,363,381],[405.,383.,360.,342.,327.,327.])
            right=np.interp(y,[230,270,310,343,363,381],[440.,427.,417.,407.,397.,391.])
            x=(left+along*(right-left) if (sign>0)==(k==0) else 1020.-right+along*(right-left))
        else:
            # Follow the rise of each photographed vent so the hem never samples the trousers.
            q=np.clip(np.abs(p[:,:,0])/(.189+.067*v),0.,1.)
            left_panel=(sign>0)==(k==0)
            if left_panel:
                waist_x=507.-75.*q
                edge_x=507.-119.*q
                edge_y=481.+106.*q
            else:
                waist_x=510.+73.*q
                edge_x=569.+65.*q
                edge_y=593.-24.*q
            x=waist_x*(1.-v)+edge_x*v
            y=432.+(edge_y-432.)*v
        source.append(sample(view,y,x))
    color=source[0]*(1.-blend[...,None])+source[1]*blend[...,None]
    value=color@np.array([.32,.55,.13])
    red=np.array([.575,.398,.328])
    color=np.clip(.78*color+.22*red+.16*(value-gaussian_filter(value,6))[...,None],.03,1.)
    if kind=='sleeve':
        hem=.934+.006*np.cos(a+.32*sign)
        binding=1.-ramp(hem-.0015,hem+.0015,height)
    elif kind=='skirt':
        # Bind the real hem and the two edges of each split panel.
        edge=np.minimum(u,1.-u)
        binding=np.maximum(ramp(.968,.975,v),(1.-ramp(.011,.015,edge))*ramp(.02,.08,v))
    else:
        binding=np.zeros_like(u)
    linen=np.array([.751,.669,.548])*(.94+.14*np.clip(value-.33,-.25,.25))[...,None]
    color=color*(1.-binding[...,None])+linen*binding[...,None]
    # Restrict relief to short cloth creases; the engine lights the garment's large forms.
    high=value-gaussian_filter(value,9.)
    dy,dx=np.gradient(gaussian_filter(high,1.1))
    xy=np.stack([-dx*2.8,dy*2.0],-1).clip(-.19,.19)*(1.-binding[...,None])
    normal=np.concatenate((xy,np.sqrt(1.-np.sum(xy*xy,axis=-1))[...,None]),-1)
    return np.uint8(color*255+.5),np.uint8((normal*.5+.5)*255+.5)

def chart_coords(p):
    height=p[:,1]
    rows=np.linspace(height.min(),height.max(),28)
    centers=[];radii=[]
    for y in rows:
        r=p[np.abs(height-y)<np.ptp(height)/23][:,[0,2]]
        centers.append((r.max(0)+r.min(0))*.5)
        radii.append(np.maximum((r.max(0)-r.min(0))*.5,.006))
    center=np.stack([np.interp(height,rows,x) for x in np.array(centers).T],1)
    radii=np.stack([np.interp(height,rows,x) for x in np.array(radii).T],1)
    d=(p[:,[0,2]]-center)/radii
    return (np.arctan2(d[:,1],d[:,0])+np.pi)/(2.*np.pi)

def install(source,output,views):
    d,old=read_glb(source)
    if d.get('images'):
        raise ValueError('Use the original pole mesh with vertex-dyed garments as input')
    model=GameGLB();model.doc=d;model.binary=bytearray(old)
    dye=np.full((2048,2048,3),[143,96,80],np.uint8)
    normals=np.full((2048,2048,3),[128,128,255],np.uint8)
    slots={'torso':(10,10),'sleeveL':(1030,10),'sleeveR':(10,685),'WrapPanelL':(1030,685),'WrapPanelR':(10,1360)}
    for n in d['nodes']:
        tag=n['name'].split('__')[-1]
        if tag!='FittedGarments' and not tag.startswith('WrapPanel'):continue
        pr=d['meshes'][n['mesh']]['primitives'][0]; attrs=pr['attributes']
        A={k:array(d,old,i).copy() for k,i in attrs.items()};p=A['POSITION']
        faces=array(d,old,pr['indices']).reshape(-1,3).copy()
        patches=[]
        if tag=='FittedGarments':
            edge=faces[:,[0,1,1,2,2,0]].reshape(-1,2)
            _,g=connected_components(coo_matrix((np.ones(len(edge)),edge.T),shape=(len(p),len(p))),directed=False)
            for i in np.unique(g[faces[:,0]]):
                ids=np.flatnonzero(g==i);q=p[ids]
                if len(ids)<1400 or q[:,1].min()<.83:continue
                kind='torso' if np.ptp(q[:,0])>.35 else 'sleeve'
                sign=int(np.sign(q[:,0].mean()))
                key='torso' if kind=='torso' else 'sleeve'+('R' if sign>0 else 'L')
                y0,y1=(.86,1.30) if kind=='torso' else (.90,1.24)
                uv=np.stack((chart_coords(q),np.clip((y1-q[:,1])/(y1-y0),0.,1.)),1)
                patches.append((key,kind,sign,ids,uv,None))
        else:
            uv=A['TEXCOORD_1'];us,ui=np.unique(uv[:,0].round(5),return_inverse=True);vs,vi=np.unique(uv[:,1].round(5),return_inverse=True)
            grid=np.zeros((len(vs),len(us),3));grid[vi,ui]=p
            geom=RegularGridInterpolator((vs,us),grid,bounds_error=False,fill_value=None)
            patches.append((tag,'skirt',1 if tag.endswith('R') else -1,np.arange(len(p)),uv,geom))
        copies=[];copy_uv=[]
        for key,kind,sign,ids,uv,grid in patches:
            tx,ty=slots[key];im,no=make_patch(views,kind,sign,grid)
            dye[ty:ty+660,tx:tx+1008]=im;normals[ty:ty+660,tx:tx+1008]=no
            def atlas(uv):
                return ((uv*np.array([991.,643.])+np.array([tx+8.5,ty+8.5]))/2048.)+np.array([4.,0.])
            A['TEXCOORD_0'][ids]=atlas(uv);A['COLOR_0'][ids,3]=0
            if kind!='skirt':
                selected=np.flatnonzero(np.isin(faces[:,0],ids))
                uvall=np.zeros(len(p));uvall[ids]=uv[:,0]
                seam=selected[np.ptp(uvall[faces[selected]],axis=1)>.5]
                # Split UVs only at the cylinder seam. The wrapped chart is sampled up to its edge.
                for fi in seam:
                    tri=faces[fi];high=uvall[tri]>.5;across=1. if high.sum()>=2 else 0.
                    for j in np.where(high!=(across==1.))[0]:
                        orig=tri[j]; tex=A['TEXCOORD_0'][orig].copy()
                        tex[0]=4.+(tx+8.5+across*991.)/2048.
                        faces[fi,j]=len(p)+len(copies);copies.append(orig);copy_uv.append(tex)
        if copies:
            for k in A:
                extra=np.asarray(copy_uv) if k=='TEXCOORD_0' else A[k][copies]
                A[k]=np.concatenate((A[k],extra.astype(A[k].dtype)))
        for k,v in A.items():
            spec=d['accessors'][attrs[k]];new=model.accessor(v,spec['type'],spec['componentType'])
            if spec.get('normalized'):d['accessors'][new]['normalized']=True
            attrs[k]=new
        pr['indices']=model.accessor(faces.ravel(),'SCALAR',5123);pr['material']=0
    d['images']=[];d['textures']=[]
    for label,im,fmt in [('pole_reference_dye',dye,'JPEG'),('pole_crease_relief',normals,'PNG')]:
        data=io.BytesIO();Image.fromarray(im).save(data,fmt,**({'quality':96,'subsampling':0} if fmt=='JPEG' else {}));bin=data.getvalue()
        model.binary.extend(b'\0'*(-len(model.binary)%4));v=len(d['bufferViews'])
        d['bufferViews'].append({'buffer':0,'byteOffset':len(model.binary),'byteLength':len(bin)});model.binary.extend(bin)
        idx=len(d['images']);d['images'].append({'name':label,'bufferView':v,'mimeType':'image/jpeg' if fmt=='JPEG' else 'image/png'});d['textures'].append({'source':idx})
    d['materials']=[{'name':'PoleWovenWrap','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicFactor':0.,'roughnessFactor':1.},'normalTexture':{'index':1},'doubleSided':True}]
    model.write(output)

if __name__=='__main__':
    src,dst,ref=map(Path,sys.argv[1:])
    install(src,dst,[red_cloth(ref/k) for k in ('01_正图.png','06_背图.png')])
