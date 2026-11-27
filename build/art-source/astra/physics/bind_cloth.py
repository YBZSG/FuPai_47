"""Bind authored cloth surfaces to live, regular-grid physics cages in Godot space."""
from pathlib import Path
import argparse, json, struct, sys, shutil
import numpy as np
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator
from scipy.spatial.transform import Rotation
from limb_fit import fitted_limb, local_capsules, outer_shell, segment_dist

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
TYPES={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
FORMATS={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}

class Glb:
    def __init__(self,file):
        data=file.read_bytes()
        size=struct.unpack_from('<I',data,12)[0]
        self.doc=json.loads(data[20:20+size])
        self.bin=bytearray(data[28+size:])
        self.names={n['name']:i for i,n in enumerate(self.doc['nodes'])}
        self.parents={k:i for i,node in enumerate(self.doc['nodes']) for k in node.get('children',[])}
    def world(self,i):
        n=self.doc['nodes'][i];m=np.eye(4)
        if 'matrix' in n:m=np.array(n['matrix']).reshape(4,4).T
        else:
            m[:3,:3]=Rotation.from_quat(n.get('rotation',(0,0,0,1))).as_matrix()@np.diag(n.get('scale',(1,1,1)))
            m[:3,3]=n.get('translation',(0,0,0))
        return self.world(self.parents[i])@m if i in self.parents else m
    def prim(self,name):
        return self.doc['meshes'][self.doc['nodes'][self.names[name]]['mesh']]['primitives'][0]
    def array(self,index):
        a=self.doc['accessors'][index];v=self.doc['bufferViews'][a['bufferView']]
        dt=np.dtype(FORMATS[a['componentType']]);dim=TYPES[a['type']]
        return np.ndarray((a['count'],dim),dtype=dt,buffer=self.bin,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',dim*dt.itemsize),dt.itemsize)).copy()
    def surface(self,part,anchor):
        prim=self.prim(part);parts=prim['attributes']
        uv=self.array(parts['TEXCOORD_0']);xyz=self.array(parts['POSITION'])
        mat=np.linalg.solve(self.world(self.names[anchor]),self.world(self.names[part]))
        return uv,(xyz@mat[:3,:3].T+mat[:3,3])
    def put_array(self,index,values):
        a=self.doc['accessors'][index];v=self.doc['bufferViews'][a['bufferView']]
        off=v.get('byteOffset',0)+a.get('byteOffset',0)
        dims=values.shape[1];dest=np.ndarray(values.shape,dtype='<f4',buffer=self.bin,offset=off,strides=(v.get('byteStride',dims*4),4))
        dest[:]=values
        if 'min' in a:a['min']=values.min(0).astype(float).tolist()
        if 'max' in a:a['max']=values.max(0).astype(float).tolist()
    def update_shape(self,name,anchor,positions):
        prim=self.prim(name);att=prim['attributes']
        matrix=np.linalg.solve(self.world(self.names[name]),self.world(self.names[anchor]))
        local=(positions@matrix[:3,:3].T+matrix[:3,3]).astype('<f4')
        old=self.array(att['POSITION'])
        tris=self.array(prim['indices']).ravel().reshape(-1,3)
        # Preserve authored split normals by applying only the change in area-
        # weighted normals; unmodified surfaces keep their original normals.
        def normals(p):
            a,b,c=(p[tris[:,i]] for i in range(3));face=np.cross(b-a,c-a)
            vertex=np.zeros(p.shape);[np.add.at(vertex,tris[:,i],face) for i in range(3)]
            return vertex/np.maximum(np.linalg.norm(vertex,axis=1,keepdims=True),1e-10)
        orig=self.array(att['NORMAL']);adjusted=orig+normals(local)-normals(old)
        adjusted/=np.maximum(np.linalg.norm(adjusted,axis=1,keepdims=True),1e-10)
        self.put_array(att['POSITION'],local);self.put_array(att['NORMAL'],adjusted)
    def put_uv2(self,part,uv):
        prim=self.prim(part);values=np.clip(uv,0,1).astype('<f4');raw=values.tobytes()
        while len(self.bin)%4:self.bin.append(0)
        off=len(self.bin);self.bin.extend(raw)
        views=self.doc['bufferViews'];views.append(dict(buffer=0,byteOffset=off,byteLength=len(raw),target=34962))
        acc=self.doc['accessors'];acc.append(dict(bufferView=len(views)-1,componentType=5126,count=len(values),type='VEC2'))
        prim['attributes']['TEXCOORD_1']=len(acc)-1
    def save(self,path):
        self.doc['buffers'][0]['byteLength']=len(self.bin)
        desc=json.dumps(self.doc,ensure_ascii=False,separators=(',',':')).encode()
        desc+=b' '*(-len(desc)%4);self.bin+=b'\x00'*(-len(self.bin)%4)
        path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(desc)+len(self.bin))+struct.pack('<I4s',len(desc),b'JSON')+desc+struct.pack('<I4s',len(self.bin),b'BIN\0')+self.bin)

def grid_points(uv,xyz,cols,rows,sleeve=False):
    # Average outer and inner sides of the fabric. On the sleeve, lateral surfaces
    # collapse to a single midsurface so the closed cuff and both sides share motion.
    xy,inv=np.unique(np.round(uv,5),axis=0,return_inverse=True)
    pos=np.zeros((len(xy),3));np.add.at(pos,inv,xyz);pos/=np.bincount(inv)[:,None]
    if sleeve:
        # Opposing sides have the same depth coordinate. Unweighted extrema
        # remove exporter seam duplication bias at the arm centreline.
        lo=np.full(len(xy),np.inf);hi=np.full(len(xy),-np.inf)
        np.minimum.at(lo,inv,xyz[:,0]);np.maximum.at(hi,inv,xyz[:,0])
        pos[:,0]=(lo+hi)*.5
    u,v=np.meshgrid(np.linspace(0,1,cols),np.linspace(0,1,rows))
    grid=np.stack((u.ravel(),v.ravel()),axis=1)
    points=LinearNDInterpolator(xy,pos)(grid)
    outside=~np.isfinite(points[:,0])
    if outside.any():points[outside]=NearestNDInterpolator(xy,pos)(grid[outside])
    return points

def cloth_uv(uv):
    return np.column_stack((uv[:,0],(0.95-uv[:,1])/.90)).clip(0,1)

def streamer_uv(uv,xyz,t0,t1):
    # Each authored streamer has 21 transverse rows. Recover the rows at each
    # width sample from the monotone back-to-front direction; split surfaces and
    # seam duplicates belong to the same row even after glTF vertex reordering.
    result=np.zeros_like(uv);result[:,0]=uv[:,0]
    for u in np.unique(uv[:,0]):
        group=np.flatnonzero(uv[:,0]==u);order=group[np.argsort(xyz[group,2])]
        gaps=np.diff(xyz[order,2]);cuts=np.sort(np.argpartition(gaps,-20)[-20:])+1
        for row,indices in enumerate(np.split(order,cuts)):
            result[indices,1]=t0+(t1-t0)*row/20
    return result

def colliders(g):
    result=[]
    def add(name,a,b,u,v,r):
        result.append(dict(name=name,a_joint=a,b_joint=b,a=u,b=v,radius=r))
    add('chest','Torso','Torso',[0,.075,0],[0,.35,0],.112)
    add('head','Head','Head',[0,.045,0],[0,.164,0],.077)
    for l in ('L','R'):
        result.extend(fitted_limb(g,l,True));result.extend(fitted_limb(g,l,False))
        add('upper_arm'+l,'Shoulder'+l,'Elbow'+l,[0,-.042,0],[0,.04,0],.057)
        add('forearm'+l,'Elbow'+l,'Wrist'+l,[0,-.018,0],[0,.021,0],.034)
    return result

def bake(src,dst,tag,paint=False,fitting_form=None):
    g=Glb(src);patches=[];reports=[];bodies=colliders(Glb(fitting_form) if fitting_form else g);body_by_name={c['name']:c for c in bodies}
    long_robe = tag=='fan_master' and src.stem.endswith('_form')
    if long_robe:
        for side in ('L','R'):
            joint='Ankle'+side
            _,shoe=g.surface('Soft boot '+side,joint)
            mid=(shoe.max(axis=0)+shoe.min(axis=0))*.5
            heel=mid.copy();toe=mid.copy()
            heel[2]=shoe[:,2].max()-.035;toe[2]=shoe[:,2].min()+.040
            cap=dict(name='boot'+side,a_joint=joint,b_joint=joint,a=heel.tolist(),b=toe.tolist(),
                     radius=round(float(segment_dist(shoe,heel,toe).max())+.002,6))
            bodies.append(cap);body_by_name[cap['name']]=cap
    for l in ('L','R'):
        for which in ('Back','Front','Scarf','Sleeve'):
            travel_sleeve=which=='Sleeve' and tag=='traveler' and 'TEXCOORD_1' in g.prim('Gathered upper sleeve '+l)['attributes']
            if which=='Sleeve' and tag=='traveler' and not travel_sleeve:continue
            continuous=False
            if which in ('Back','Front'):
                parts=[which+' riding gore '+l];anchor=g.doc['nodes'][g.parents[g.names[parts[0]]]]['name']
                if which=='Front' and 'Open robe facing '+l in g.names:parts.append('Open robe facing '+l)
                nu,nv=(8,12) if long_robe else (6,7);cs=[limb+side for side in ('L','R') for limb in ('hip','thigh','knee','calf','ankle')]
                if long_robe:cs.extend(('bootL','bootR'))
            elif which=='Scarf':
                parts=['ScarfFold'+l,'ScarfFly'+l];anchor='Ribbon'+l
                nu,nv=3,8;cs=['head','chest','upper_armL','upper_armR']
            elif travel_sleeve:
                parts=['Gathered upper sleeve '+l];anchor='Shoulder'+l
                nu,nv=8,9;cs=['chest','upper_arm'+l,'forearm'+l]
            else:
                parts=['Hanging rectangular sleeve '+l]
                cuff='Sewn lower sleeve end '+l
                if cuff in g.names:parts.append(cuff)
                anchor='Elbow'+l
                continuous=g.doc['nodes'][g.parents[g.names[parts[0]]]]['name']=='Shoulder'+l
                if continuous:anchor='Shoulder'+l
                nu,nv=5,(9 if continuous else 7);cs=['chest','thighL','thighR','forearm'+l]
                if continuous:cs.append('upper_arm'+l)
            grids=[];positions=[]
            for i,n in enumerate(parts):
                uv,pos=g.surface(n,anchor)
                authored=g.prim(n)['attributes'].get('TEXCOORD_1')
                if authored is not None and (which in ('Scarf','Sleeve') or n.startswith('Open robe facing ')):
                    mapped=g.array(authored)
                elif which=='Scarf':
                    mapped=streamer_uv(uv,pos,.52 if i else 0,1 if i else .52)
                elif which=='Sleeve':
                    k=cloth_uv(uv)
                    a=2*np.pi*k[:,0] if i==0 else -.13-(np.pi-.26)*k[:,0]
                    mapped=np.column_stack(((1-np.sin(a))*.5,k[:,1] if i==0 else np.ones(len(k))))
                else:mapped=cloth_uv(uv)
                if which in ('Back','Front'):
                    caps=local_capsules(g,anchor,[body_by_name[c] for c in cs])
                    center=(np.linalg.solve(g.world(g.names[anchor]),g.world(g.names['Pelvis']))@np.array([0,0,0,1]))[:3]
                    clearance=.025 if which=="Front" and l=="R" else .013
                    pos=outer_shell(pos,mapped,caps,center,clearance)
                    g.update_shape(n,anchor,pos)
                g.put_uv2(n,mapped)
                if i==0 or which=='Scarf':
                    grids.append(mapped);positions.append(pos)
            points=grid_points(np.concatenate(grids),np.concatenate(positions),nu,nv,which=='Sleeve' and not travel_sleeve)
            if which in ('Back','Front'):
                U,V=np.meshgrid(np.linspace(0,1,nu),np.linspace(0,1,nv))
                points=outer_shell(points,np.stack((U.ravel(),V.ravel()),axis=1),caps,center,clearance)
            masses=[];special={}
            anchor_matrix=g.world(g.names[anchor])
            def point_to_joint(pos,joint):
                return (np.linalg.solve(g.world(g.names[joint]),anchor_matrix@np.r_[pos,1]))[:3]
            def distance_to_segment(p,a,b):
                ab=b-a;t=np.clip((p-a)@ab/(ab@ab),0,1)
                return np.linalg.norm(p-a-t*ab)
            if continuous or travel_sleeve:
                joints={}
                for jn in ('Shoulder'+l,'Elbow'+l,'Wrist'+l):
                    joints[jn]=(np.linalg.solve(anchor_matrix,g.world(g.names[jn]))@np.array([0.,0.,0.,1.]))[:3]
            for row in range(nv):
                for col in range(nu):
                    pin=(row==0) or (which=='Sleeve' and (col==0 or (col==2 and row<6)))
                    if continuous:
                        idx=row*nu+col;pos=points[idx]
                        shoulder=joints['Shoulder'+l];elbow=joints['Elbow'+l];wrist=joints['Wrist'+l]
                        # Fixed support follows the upper arm and forearm inside the
                        # garment; the upper lip of the hand slit follows the wrist.
                        du=distance_to_segment(pos,shoulder,elbow)
                        df=distance_to_segment(pos,elbow,wrist)
                        pin=row==0 or col==0
                        if row==0:
                            special[str(idx)]={'joint':'Torso','local':np.round(point_to_joint(pos,'Torso'),7).tolist()}
                        elif pin:
                            joint=('Wrist'+l if row==nv-1 and col==0 else ('Elbow'+l if row>=(nv-1)*.5 and df<du+.042 else anchor))
                            if joint!=anchor:special[str(idx)]={'joint':joint,'local':np.round(point_to_joint(pos,joint),7).tolist()}
                    if travel_sleeve:
                        idx=row*nu+col;pin=(row in (0,nv-1)) or (col%4==0 and row in (2,4,6))
                        # Snug cloth caught between the upper arm and the trunk
                        # follows its support instead of projecting across the body.
                        wp=(anchor_matrix@np.r_[points[idx],1])[:3]
                        support=None;deepest=0
                        for cap in (body_by_name[c] for c in cs):
                            aa=(g.world(g.names[cap['a_joint']])@np.r_[cap['a'],1])[:3];bb=(g.world(g.names[cap['b_joint']])@np.r_[cap['b'],1])[:3]
                            overlap=cap['radius']+.001-distance_to_segment(wp,aa,bb)
                            if overlap>deepest:support=cap;deepest=overlap
                        if support is not None:pin=True
                        if pin:
                            joint='Torso' if row==0 else ('Elbow'+l if row>=6 else anchor)
                            if support is not None and row not in (0,nv-1):joint='Torso' if support['name']=='chest' else ('Elbow'+l if support['name'].startswith('forearm') else anchor)
                            if joint!=anchor:special[str(idx)]={'joint':joint,'local':np.round(point_to_joint(points[idx],joint),7).tolist()}
                    masses.append(0 if pin else (.42 if row==1 else 1))
            patches.append(dict(name=which+l,anchor=anchor,cols=nu,rows=nv,
                                points=np.round(points,6).tolist(),inv_mass=masses,pin_targets=special,parts=parts,colliders=cs))
            if continuous:
                patches[-1]['hanging_sleeve']=True
            if long_robe and which in ('Front','Back'):
                patches[-1]['ground_contact']=True
                patches[-1]['hem_joints']=['ShinL','AnkleL','ShinR','AnkleR']
            # Record neutral distances that govern rest lengths and avoid degenerate constraints.
            grid=points.reshape(nv,nu,3)
            lengths=np.concatenate((np.linalg.norm(np.diff(grid,axis=0),axis=2).ravel(),np.linalg.norm(np.diff(grid,axis=1),axis=2).ravel()))
            assert lengths.min()>.002,(tag,which,l,lengths.min())
            reports.append(dict(patch=which+l,count=len(points),pinned=masses.count(0),min_edge_m=round(float(lengths.min()),5),max_edge_m=round(float(lengths.max()),5)))
    manifest=dict(version=1,space='godot_local',patches=patches,colliders=bodies)
    if long_robe:
        panels={p['name']:p for p in patches}
        seams=[]
        for an,ae,bn,be,end in [('FrontR',-1,'BackR',0,1),('BackR',-1,'BackL',-1,.65),('BackL',0,'FrontL',-1,1),('FrontL',0,'FrontR',0,1)]:
            a,b=panels[an],panels[bn];pairs=[]
            for row in range(a['rows']):
                if row/(a['rows']-1)>end:continue
                pairs.append([row*a['cols']+ae%a['cols'],row*b['cols']+be%b['cols']])
            seams.append(dict(a_patch=an,b_patch=bn,pairs=pairs))
        # Every sewn edge shares a single neutral world location. Position
        # constraints on the common waist all follow Pelvis, including for
        # panels whose correction atlas is expressed in a moving thigh.
        pelvis=g.world(g.names['Pelvis'])
        for panel in panels.values():
            if not panel.get('ground_contact'):continue
            anchor=g.world(g.names[panel['anchor']])
            for idx in range(panel['cols']):
                pos=anchor @ np.r_[panel['points'][idx],1]
                panel['pin_targets'][str(idx)]={'joint':'Pelvis','local':np.round(np.linalg.solve(pelvis,pos)[:3],7).tolist()}
        for seam in seams:
            a,b=panels[seam['a_patch']],panels[seam['b_patch']]
            am,bm=g.world(g.names[a['anchor']]),g.world(g.names[b['anchor']])
            for ia,ib in seam['pairs']:
                wp=(am @ np.r_[a['points'][ia],1]+bm @ np.r_[b['points'][ib],1])*.5
                for patch,i,m in [(a,ia,am),(b,ib,bm)]:
                    patch['points'][i]=np.round(np.linalg.solve(m,wp)[:3],7).tolist()
                    if patch['inv_mass'][i]==0:patch['pin_targets'][str(i)]={'joint':'Pelvis','local':np.round(np.linalg.solve(pelvis,wp)[:3],7).tolist()}
        manifest['seams']=seams
    if paint:
        sys.path.insert(0,str(HERE.parent/'reference_cut'));import paint_atlas
        painted=[]
        for name in g.names:
            chart=paint_atlas.which(tag,name)
            if chart is None:continue
            prim=g.prim(name);att=prim['attributes'];uv=g.array(att['TEXCOORD_0']);xyz=g.array(att['POSITION'])
            puv=g.array(att['TEXCOORD_1']) if 'TEXCOORD_1' in att else None
            rect_uv=paint_atlas.local_uv(chart,name,uv,xyz,puv)
            offset,span=paint_atlas.rect(chart);coords=offset+rect_uv*span;coords[:,0]+=2
            g.put_array(att['TEXCOORD_0'],coords)
            painted.append(name)
        manifest['painted_parts']=painted
        manifest['paint_atlas']='costume-paint.png'

    dst.mkdir(parents=True,exist_ok=True)
    (dst/(tag+'.json')).write_text(json.dumps(manifest,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
    g.save(dst/('creek_'+tag+'_live.glb'))
    return reports
if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('--source',type=Path,default=HERE.parent/'tailored/clean');ap.add_argument('--suffix',default='clean');ap.add_argument('--paint',action='store_true');ap.add_argument('--out',type=Path,default=ROOT/'assets/world/creek_cloth')
    args=ap.parse_args()
    report={tag:bake(args.source/('creek_'+tag+'_'+args.suffix+'.glb'),args.out,tag,args.paint) for tag in ('traveler','fan_master')}
    if args.paint:shutil.copyfile(HERE.parent/'reference_cut/costume-paint.png',args.out/'costume-paint.png')
    (HERE/'cage-checks.json').write_text(json.dumps(report,indent=2))
    for tag,items in report.items():print(tag,sum(x['count'] for x in items),'points',sum(x['pinned'] for x in items),'pinned')
