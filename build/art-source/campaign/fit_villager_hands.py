"""Install open anatomical hands on the boatman and child, sewing the wrists to their existing skin."""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

PROJECT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(PROJECT/'build/art-source/hunyuan'))
from game_figures import GameGLB, read_glb, array
from fit_child_sleeves import seat_sleeves


def normalize(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1.e-9)


def articulated(hand,angle):
    span=np.clip(-hand[:,2]-.076,0.,.119)
    thumb=(1.-np.clip((hand[:,0]+.068)/.023,0.,1.))*np.clip((hand[:,2]+.135)/.036,0.,1.)
    radius=.119/angle
    phi=span/radius
    shaped=hand.copy()
    shaped[:,0]*=1.-.21*(span/.119)*(1.-thumb)
    shaped[:,1]+=(1.-np.cos(phi))*radius*(1.-.70*thumb)
    shaped[:,2]+=(span-radius*np.sin(phi))*(1.-.70*thumb)
    return shaped


def hand_target(model, pos, fs, normals, native_count, response, sign, scale):
    delta=np.zeros_like(pos)
    delta[:native_count,0]=-sign*response[:,1]*scale[0]
    delta[:native_count,1]=response[:,2]*scale[1]
    delta[:native_count,2]=response[:,0]*scale[2]
    changed=pos+delta
    n2=np.zeros_like(changed)
    cross=np.cross(changed[fs[:,1]]-changed[fs[:,0]],changed[fs[:,2]]-changed[fs[:,0]])
    for col in range(3):np.add.at(n2,fs[:,col],cross)
    n2=normalize(n2);n2[native_count:]=normals[native_count:]
    return {'POSITION':model.accessor(delta,'VEC3'),'NORMAL':model.accessor(n2-normals,'VEC3')}


def fit(src,out,child):
    doc,old=read_glb(src)
    model=GameGLB();model.doc=doc;model.binary=bytearray(old)
    node=next(n for n in doc['nodes'] if n['name'].endswith('__InkPartTunic'))
    mesh=doc['meshes'][node['mesh']]
    assert len(mesh['primitives'])==1, 'Input already contains replacement hands'
    prim=mesh['primitives'][0];attrs=prim['attributes']
    A={k:array(doc,old,i) for k,i in attrs.items()}
    tri=array(doc,old,prim['indices']).reshape(-1,3)
    p=A['POSITION'];v,inv=np.unique(p.round(6),axis=0,return_inverse=True)
    f=inv[tri];edges=np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]])
    cut=.735
    e=edges[(v[edges,1]<cut).all(axis=1)]
    _,groups=connected_components(coo_matrix((np.ones(len(e)),e.T),shape=(len(v),len(v))),directed=False)
    names=[doc['nodes'][k]['name'] for k in doc['skins'][node['skin']]['joints']]
    mat=doc['materials'][prim['material']]['pbrMetallicRoughness']['baseColorTexture']['index']
    view=doc['bufferViews'][doc['images'][doc['textures'][mat]['source']]['bufferView']]
    start=view.get('byteOffset',0)
    dye=np.array(Image.open(io.BytesIO(old[start:start+view['byteLength']])).convert('RGB'))
    uv=A['TEXCOORD_0']-[4.,0.]
    rgb=dye[np.rint(uv[:,1]*(dye.shape[0]-1)).astype(int),np.rint(uv[:,0]*(dye.shape[1]-1)).astype(int)]
    native=json.loads((PROJECT/'build/art-source/campaign/anatomy/parts.json').read_text(encoding='utf8'))['hand']
    hand=np.array(native['vertices']);quads=np.array(native['faces'])
    hand_faces=np.vstack([quads[:,[0,1,2]],quads[:,[0,2,3]]])
    circumference=np.concatenate([quads[:,[0,1]],quads[:,[1,2]],quads[:,[2,3]],quads[:,[3,0]]])
    ed,ct=np.unique(np.sort(circumference,axis=1),axis=0,return_counts=True)
    native_ring=np.unique(ed[ct==1])
    assert len(native_ring)==22
    append={k:[] for k in A}
    new_main=[]
    cut_away=np.zeros(len(tri),bool)
    def mix(a,b,t):
        item={k:(1.-t)*arr[a]+t*arr[b] for k,arr in A.items() if k not in ('JOINTS_0','WEIGHTS_0')}
        weights=np.zeros(len(names))
        np.add.at(weights,A['JOINTS_0'][a],(1.-t)*A['WEIGHTS_0'][a])
        np.add.at(weights,A['JOINTS_0'][b],t*A['WEIGHTS_0'][b])
        idx=np.argsort(-weights)[:4]
        item['JOINTS_0']=idx;item['WEIGHTS_0']=weights[idx]/weights[idx].sum()
        item['NORMAL']=normalize(item['NORMAL'])
        return item
    for side,sign in [('L',-1),('R',1)]:
        near=np.argmin(np.linalg.norm(v-[sign*.223,.662,-.012],axis=1))
        marked=(groups==groups[near])[inv]
        assert p[marked,1].min()>.50 and np.ptp(p[marked,0])<.14
        affected=marked[tri].any(axis=1)
        crossing=affected&~marked[tri].all(axis=1)
        cut_away|=affected
        boundary={}
        for f in tri[crossing]:
            poly=[]
            for j in range(3):
                a,b=f[j-1],f[j]
                if marked[a]!=marked[b]:
                    t=(cut-p[a,1])/(p[b,1]-p[a,1])
                    row=mix(a,b,t)
                    index=len(p)+len(append['POSITION'])
                    for k in A:append[k].append(row[k])
                    poly.append(index)
                    boundary[tuple(np.round(row['POSITION'],6))]=row
                if not marked[b]:poly.append(b)
            for j in range(1,len(poly)-1):
                new_main.append([poly[0],poly[j],poly[j+1]])
        rows=list(boundary.values());ring=np.array([r['POSITION'] for r in rows])
        center=ring.mean(0)
        outer_radius=np.maximum(np.ptp(ring[:,[0,2]],axis=0)*.5,[.014,.019])
        # The thumb rests towards the front of the body. Curl the free fingers less on the hand offered to the traveler.
        receiving=(side=='R') if child else (side=='L')
        q=articulated(hand,1.06 if child else .88)
        open_hand=articulated(hand,.30) if receiving else q.copy()
        response=open_hand-q
        xyz=np.empty_like(q)
        xyz[:,0]=center[0]-sign*q[:,1]*(.63 if child else .70)
        xyz[:,1]=cut-.017+(q[:,2]-.008)*(.70 if child else .75)
        xyz[:,2]=center[2]+q[:,0]*(.62 if child else .67)
        # Match the wound at the retained forearm. The hand proper keeps its measured knuckle arc.
        edge=xyz[native_ring]
        base=edge.mean(0)
        radius=np.maximum(np.ptp(edge[:,[0,2]],axis=0)*.5,1e-5)
        gate=np.clip((hand[:,2]+.047)/.051,0,1)
        for j,col in enumerate((0,2)):
            fitted=(xyz[:,col]-base[col])*(outer_radius[j]*.95/radius[j])+center[col]
            xyz[:,col]+=gate*(fitted-xyz[:,col])
        # Sample real dye on the replaced hand, which keeps the worker's and the child's skin tones distinct.
        valid=marked&(rgb[:,0].astype(int)-rgb[:,2]>9)&(rgb[:,0]>52)
        tree=cKDTree(p[valid])
        def sample(points):
            dist,idx=tree.query(points,k=18)
            weight=1./np.maximum(dist,.003)**2
            val=(rgb[valid][idx]*weight[:,:,None]).sum(axis=1)/weight.sum(axis=1)[:,None]/255.
            return np.where(val<=.04045,val/12.92,((val+.055)/1.055)**2.4)
        colors=sample(xyz)
        fixed_ring=np.array([r['POSITION'] for r in rows])
        outer=len(xyz)+np.arange(len(rows))
        pos=np.vstack([xyz,fixed_ring])
        outer_weights=np.array([r['WEIGHTS_0'] for r in rows]);outer_joints=np.array([r['JOINTS_0'] for r in rows])
        j0=np.zeros((len(xyz),4),np.uint16);j0[:,0]=names.index('ClothWrist'+side)
        w0=np.zeros((len(xyz),4));w0[:,0]=1.
        j0=np.vstack((j0,outer_joints));w0=np.vstack((w0,outer_weights))
        finger=hand_faces.copy()
        # Match the seam by the polar angle around the forearm. Both boundary rings are convex at this cut.
        def sorted_ring(indices):
            rad=np.arctan2(pos[indices,2]-center[2],pos[indices,0]-center[0]);order=np.argsort(rad);return indices[order],rad[order]
        inner,ang1=sorted_ring(native_ring);outer,ang2=sorted_ring(outer)
        i=j=0;stitch=[]
        while i<len(inner) or j<len(outer):
            ii=inner[i%len(inner)];jj=outer[j%len(outer)]
            next1=ang1[(i+1)%len(inner)]+(2*np.pi if i+1>=len(inner) else 0.)
            next2=ang2[(j+1)%len(outer)]+(2*np.pi if j+1>=len(outer) else 0.)
            if i<len(inner) and (j==len(outer) or next1<next2):
                stitch.append([ii,jj,inner[(i+1)%len(inner)]]);i+=1
            else:
                stitch.append([ii,jj,outer[(j+1)%len(outer)]]);j+=1
        def fix_outside(fs,anchor):
            pts=pos[fs]
            ns=np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0])
            val=np.sum(ns*(pts.mean(1)-anchor),axis=1)
            return fs[:,[0,2,1]] if np.sum(val)<0 else fs
        finger=fix_outside(finger,xyz.mean(0))
        collar=fix_outside(np.asarray(stitch),np.array([*center]))
        fs=np.vstack([finger,collar])
        normals=np.zeros_like(pos)
        cross=np.cross(pos[fs[:,1]]-pos[fs[:,0]],pos[fs[:,2]]-pos[fs[:,0]])
        for col in range(3):np.add.at(normals,fs[:,col],cross)
        normals=normalize(normals)
        normals[len(xyz):]=np.array([r['NORMAL'] for r in rows])
        work={'POSITION':pos,'NORMAL':normals,'COLOR_0':np.column_stack((np.vstack([colors,sample(fixed_ring)]),np.ones(len(pos)))),
              'TEXCOORD_0':np.zeros((len(pos),2)),'TEXCOORD_1':np.zeros((len(pos),2)),'WEIGHTS_0':w0,'JOINTS_0':j0}
        at={k:model.accessor(a, 'VEC'+str(a.shape[1]),5123 if k=='JOINTS_0' else 5126) for k,a in work.items()}
        scale=(.63,.70,.62) if child else (.70,.75,.67)
        targets=[hand_target(model,pos,fs,normals,len(q),response,sign,scale)]
        if child:
            targets.append(hand_target(model,pos,fs,normals,len(q),articulated(hand,2.08)-q,sign,scale))
        mesh['primitives'].append({'attributes':at,'indices':model.accessor(fs,'SCALAR',5123),'material':prim['material'],'targets':targets,'mode':4})
        print(side,len(ring),'seam samples',float(np.max(np.abs(fixed_ring[:,1]-cut))),'5 separated digits',len(hand))
    for k,a in A.items():
        vals=np.vstack([a,np.asarray(append[k])]).astype(a.dtype)
        acc=attrs[k];spec=doc['accessors'][acc]
        attrs[k]=model.accessor(vals,spec['type'],spec['componentType'])
    mesh['extras']={'targetNames':['OfferHand','JogHand'] if child else ['OfferHand']}
    mesh['weights']=[0.]*len(mesh['extras']['targetNames'])
    neutral=np.zeros((len(p)+len(append['POSITION']),3),dtype=np.float32)
    zero=model.accessor(neutral,'VEC3')
    prim['targets']=[{'POSITION':zero,'NORMAL':zero} for _ in mesh['weights']]
    cleaned=np.vstack([tri[~cut_away],new_main])
    prim['indices']=model.accessor(cleaned,'SCALAR',5125 if max(cleaned.ravel())>=65536 else 5123)
    # Repack referenced views so the removed closed hands occupy no duplicate vertex buffers in the source GLB.
    active=set()
    for m in doc['meshes']:
        for pr in m['primitives']:
            active.update(pr['attributes'].values());active.add(pr['indices'])
            for target in pr.get('targets',[]):active.update(target.values())
    active.update(s['inverseBindMatrices'] for s in doc['skins'])
    old_accessors=doc['accessors'];remap={j:k for k,j in enumerate(sorted(active))}
    doc['accessors']=[old_accessors[i] for i in sorted(active)]
    for m in doc['meshes']:
        for pr in m['primitives']:
            pr['indices']=remap[pr['indices']];pr['attributes']={k:remap[v] for k,v in pr['attributes'].items()}
            if 'targets' in pr:pr['targets']=[{k:remap[v] for k,v in target.items()} for target in pr['targets']]
    for s in doc['skins']:s['inverseBindMatrices']=remap[s['inverseBindMatrices']]
    views=doc['bufferViews'];entries=doc['accessors']+doc['images'];needed=sorted({v['bufferView'] for v in entries})
    remap={j:k for k,j in enumerate(needed)};packed=bytearray()
    new_views=[]
    for i in needed:
        view=views[i].copy();o=view.get('byteOffset',0);packed.extend(b'\0'*(-len(packed)%4));view['byteOffset']=len(packed)
        packed.extend(model.binary[o:o+view['byteLength']]);new_views.append(view)
    for row in entries:row['bufferView']=remap[row['bufferView']]
    doc['bufferViews']=new_views;model.binary=packed
    if child: seat_sleeves(doc,model.binary)
    model.write(out)

if __name__=='__main__':
    for name in ('porter','child'):
        fit(Path(sys.argv[1])/(name+'.glb'),Path(sys.argv[2])/(name+'.glb'),name=='child')
