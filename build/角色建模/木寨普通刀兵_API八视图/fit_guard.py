"""Bind the cloud eight-view grey-green guard and his rope-tied tunic to the campaign rig."""
from pathlib import Path
import copy
import json
import sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

work = Path(__file__).resolve().parent
project = work.parents[2]
sys.path.insert(0, str(project/'build/art-source/hunyuan'))
from game_figures import GameGLB, read_glb, array, transforms
from guard_arm_surface import arm_connections
from guard_connected_skin import fit_connected_sleeves

def ramp(low, high, v):
    t = np.clip((v-low)/(high-low),0.,1.)
    return t*t*(3.-2.*t)

def pair(x,y,z):
    return {tag: np.array([sign*x,y,z]) for tag,sign in [('L',-1.),('R',1.)]}

template = Path(sys.argv[1])
out = Path(sys.argv[2]) if len(sys.argv)>2 else work/'base'
out.mkdir(exist_ok=True,parents=True)
mesh = np.load(work/'guard_surface.npz')
m, faces, uv = mesh['src'], mesh['faces'], mesh['uv']
geom = m[faces]
raw = mesh['xyz'].astype(float)
raw -= [np.mean([raw[:,0].min(),raw[:,0].max()]),raw[:,1].min(),np.mean([raw[:,2].min(),raw[:,2].max()])]
raw *= np.array([-1.,1.,-1.])*1.55/np.ptp(raw[:,1]); raw[:,1] -= .038
x,y,z = raw.T
src = {'shoulder':pair(.141,1.181,.016),'elbow':pair(.199,.966,.021),'wrist':pair(.257,.801,-.015)}
dst = {'shoulder':pair(.141,1.181,.012),'elbow':pair(.190,.971,.013),'wrist':pair(.234,.795,-.012)}
branches = arm_connections(raw,geom,src['shoulder'],src['elbow'],src['wrist'])
edges = np.unique(np.sort(geom[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1),axis=0)
a,b = edges.T
neighbors = coo_matrix((np.ones(2*len(a)),(np.r_[a,b],np.r_[b,a])),shape=(len(x),len(x))).tocsr()
degree = np.asarray(neighbors.sum(axis=1)).ravel().clip(1.)
arms = np.zeros(len(x))
for tag, sign in [('L',-1),('R',1)]:
    split = branches[tag]['height']
    branch = branches[tag]['arm_vertices']
    arms[branch] = 1.
    upper = (x*sign>0)&(y>=split)
    arms[upper] = ramp(.077,.185,np.abs(x[upper]))*(1.-ramp(1.165,1.247,y[upper]))
for _ in range(10):
    arms = .42*arms + .58*(neighbors@arms)/degree
body = 1.-arms
rig, blob = read_glb(template)
skin = rig['skins'][0]
bones = [rig['nodes'][j]['name'].removeprefix('Cloth') for j in skin['joints']]
weights = np.zeros((len(y),len(bones)))
def assign(bone, value):
    weights[:,bones.index(bone)] += value

# Straight game leg chains keep floor-marked steps exact. The source boots,
# knees and hips each have their own socket on the new silhouette.
target = {'Pelvis':np.array([0.,.816,0.]), 'Torso':np.array([0.,.899,-.008]), 'Head':np.array([0.,1.266,.014])}
p = raw.copy()
shin = 1.-ramp(.338,.471,y)
ankle = 1.-ramp(.049,.138,y)
legs = (1.-ramp(.660,.867,y))*(1.-.20*ramp(.55,.69,y))
# Under the hanging rope ends, the short overlap of fabric follows the waistband.
# Letting the centre of that small panel ride up with a raised thigh folds it over the knot.
at_knot=1.-ramp(.028,.094,np.hypot(x+.124,z+.082))
legs*=1.-.90*at_knot*ramp(.668,.747,y)*(1.-ramp(.832,.896,y))
torso = ramp(.781,.951,y)
head = ramp(1.220,1.286,y)
left_right = ramp(-.078,.078,x)*ramp(.56,.676,y)+(x>=0)*(1.-ramp(.56,.676,y))
elbow = 1.-ramp(.908,1.039,y)
wrist = 1.-ramp(.767,.830,y)
cap = .47*ramp(1.044,1.165,y)
for tag,sign in [('L',-1.),('R',1.)]:
    side = (sign*x)>=0
    arm = arms*side
    upper = arm*(1.-elbow)
    assign('Shoulder'+tag,upper*(1.-cap)); assign('SleeveCap'+tag,upper*cap)
    assign('Elbow'+tag,arm*(elbow-wrist)); assign('Wrist'+tag,arm*wrist)
    shifts = [dst[name][tag]-src[name][tag] for name in ('wrist','elbow','shoulder')]
    arm_levels = [src[name][tag][1] for name in ('wrist','elbow','shoulder')]
    for dim in range(3):
        p[:,dim] += arm*np.interp(y,arm_levels,[delta[dim] for delta in shifts])
    leg = body*legs*(left_right if tag=='R' else (1.-left_right))
    assign('Thigh'+tag,leg*(1.-shin));assign('Shin'+tag,leg*(shin-ankle));assign('Ankle'+tag,leg*ankle)
    # The foot controller places a sole 4 cm below its virtual ankle in standing poses.
    lane=sign*.103
    target['Thigh'+tag]=np.array([lane,.816,0.]);target['Shin'+tag]=np.array([lane,.403,0.]);target['Ankle'+tag]=np.array([lane,float(raw[side,1].min())+.040,0.])
    for name in ('shoulder','elbow','wrist'):
        target[name.title()+tag]=dst[name][tag]
    target['SleeveCap'+tag]=dst['shoulder'][tag]
    p[:,0] += body*side*sign*np.interp(y,[.085,.403,.576,.816,.919],[-.022,-.004,.012,.003,0.])
p[:,2] += body*np.interp(y,[.09,.403,.60,.816,.97,1.18,1.27],[-.036,-.018,-.008,.009,.007,-.004,0.])
assign('Pelvis',body*(1.-legs)*(1.-torso));assign('Torso',body*(1.-legs)*torso*(1.-head));assign('Head',body*(1.-legs)*torso*head)
weights, branches = fit_connected_sleeves(raw,p,geom,weights,bones,src,dst)
order=np.argsort(-weights,axis=1)[:,:4]
w=np.take_along_axis(weights,order,axis=1).clip(0.)
w/=w.sum(axis=1,keepdims=True)

# The rope sits at .90 m. The straight tunic ends at .64 m in front and
# rises to .66 m on the sides. Within that band, the outermost surface is
# the shirt. The trouser legs and the underside of the hem occupy the same heights.
cloth={'patches':[],'colliders':[]}
colors=np.ones((len(y),4));colors[:,3]=0.
uv2=np.zeros((len(y),2))
angles=np.arctan2(p[:,0],-p[:,2]); radius=np.hypot(p[:,0],p[:,2])
upper=.891
hem=.636+.023*np.abs(np.sin(angles))+.004*(1.-np.cos(angles))*.5
h=(upper-y)/(upper-hem)
band=(arms<.08)&(y>=hem-.006)&(y<upper+.012)
band_ids=np.flatnonzero(band)
parameter=np.c_[np.sin(angles)*.15,np.cos(angles)*.15,y]
tree=cKDTree(parameter[band])
local=band_ids[tree.query(parameter[band],k=17)[1]]
shell_weight=np.zeros(len(y))
shell_weight[band_ids]=1.-ramp(.009,.024,radius[local].max(1)-radius[band])
cols,rows=7,6
for index,(tag,sign) in enumerate([('L',-1.),('R',1.)]):
    angle=(sign*angles)%(2*np.pi)
    use=(angle<=np.pi)&band&(shell_weight>.01)
    verts=np.where(use)[0]
    origin=target['Thigh'+tag]
    pts=[]
    for row in range(rows):
        for col in range(cols):
            desired_angle=col/(cols-1)*np.pi
            da=np.arctan2(np.sin(angle[verts]-desired_angle),np.cos(angle[verts]-desired_angle))
            error=(.15*da)**2+((h[verts]-row/(rows-1))*(upper-hem[verts]))**2+(.012*(1.-shell_weight[verts]))**2
            pts.append((p[verts[error.argmin()]]-origin).round(6).tolist())
    collider='leg'+tag
    cloth['colliders'].append(dict(name=collider,a_joint='Thigh'+tag,b_joint='Shin'+tag,a=[0,0,0],b=[0,0,0],radius=.077))
    waist={str(c):{'joint':'Pelvis','local':(pts[c]+origin-target['Pelvis']).round(6).tolist()} for c in range(cols)}
    cloth['patches'].append(dict(name='GuardSkirt'+tag,anchor='Thigh'+tag,cols=cols,rows=rows,points=pts,inv_mass=[0]*cols+[1]*(cols*(rows-1)),pin_targets=waist,colliders=['legL','legR'],max_slack=.041,drape_residual=True))
    show=use
    colors[show,3]=(.59*ramp(.06,.91,h)*ramp(-.006,.006,y-hem)*shell_weight)[show]
    uv2[show,0]=(.5+angle[show]/np.pi*(cols-1))/8.
    uv2[show,1]=index*(rows+1)+.5+np.clip(h[show],0,1)*(rows-1)
cloth['seams']=[dict(a_patch='GuardSkirtL',b_patch='GuardSkirtR',pairs=[[j,j] for row in range(1,rows) for j in (row*cols,row*cols+cols-1)])]

# Slim marker template contains the inherited saber and hilt only.
game=GameGLB();doc=game.doc
for key in ('nodes','scenes','scene','skins'):doc[key]=copy.deepcopy(rig[key])
doc['asset']['generator']='FuPai | grey-green short tunic stockade guard | fitted game skeleton'
parents,base_rest=transforms(rig)
tag_to_node={n['name'].split('__')[-1]:i for i,n in enumerate(rig['nodes'])}
for name,pos in target.items():
    i=tag_to_node[name]
    parent=parents[i];parent_name=rig['nodes'][parent]['name'].split('__')[-1]
    origin=target[parent_name] if parent_name in target else base_rest[parent][:3,3]
    doc['nodes'][i]['translation']=(pos-origin).tolist()
    doc['nodes'][skin['joints'][bones.index(name)]]['translation']=pos.tolist()
_,rest=transforms(doc)
doc['skins'][0]['inverseBindMatrices']=game.accessor([np.linalg.inv(rest[i]).T.flatten() for i in skin['joints']],'MAT4')
doc['images']=[];doc['textures']=[]
for i,(name,mime) in enumerate([('guard_dye.jpg','image/jpeg'),('guard_normal.png','image/png')]):
    image=(work/('guard_dye_painted.jpg' if i==0 else name)).read_bytes();game.binary.extend(bytes((-len(game.binary))%4))
    view=len(doc['bufferViews']);doc['bufferViews'].append({'buffer':0,'byteOffset':len(game.binary),'byteLength':len(image)})
    game.binary.extend(image);doc['images'].append(dict(name=Path(name).stem,bufferView=view,mimeType=mime));doc['textures'].append(dict(source=i))
doc['materials']=[dict(name='短袖刀兵布衣',pbrMetallicRoughness=dict(baseColorTexture={'index':0},metallicFactor=0.,roughnessFactor=.92),normalTexture={'index':1},doubleSided=True)]
normal=np.zeros_like(p);cross=np.cross(p[geom[:,1]]-p[geom[:,0]],p[geom[:,2]]-p[geom[:,0]])
for k in range(3):np.add.at(normal,geom[:,k],cross)
normal/=np.linalg.norm(normal,axis=1,keepdims=True).clip(1.e-10)
sole=p[geom,1].max(1)<.030
def surface(mask, node, skinned):
    corners,indices=np.unique(faces[mask].ravel(),return_inverse=True)
    v=m[corners]
    pa=p[v] if skinned else p[v]-rest[node][:3,3]
    attrs={'POSITION':game.accessor(pa,'VEC3'),'NORMAL':game.accessor(normal[v],'VEC3'),'TEXCOORD_0':game.accessor(uv[corners]+[4,0],'VEC2'),'COLOR_0':game.accessor(colors[v],'VEC4')}
    if skinned:
        attrs.update(JOINTS_0=game.accessor(order[v],'VEC4',5123),WEIGHTS_0=game.accessor(w[v],'VEC4'),TEXCOORD_1=game.accessor(uv2[v],'VEC2'))
    return {'attributes':attrs,'indices':game.accessor(indices,'SCALAR',5123 if len(v)<65536 else 5125),'material':0}
for i,node in enumerate(doc['nodes']):
    name=node['name'].split('__')[-1]
    if name=='InkPartTunic':
        primitive=surface(~sole,i,True);node['skin']=0
    elif name in ('ShoeL','ShoeR'):
        primitive=surface(sole&((p[geom].mean(1)[:,0]>0)==(name=='ShoeR')),i,False)
    elif name in ('Blade','GripBinding'):
        primitive=copy.deepcopy(rig['meshes'][node['mesh']]['primitives'][0])
        for key,idx in list(primitive['attributes'].items()):
            spec=rig['accessors'][idx];primitive['attributes'][key]=game.accessor(array(rig,blob,idx),spec['type'],spec['componentType'])
        idx=primitive['indices'];primitive['indices']=game.accessor(array(rig,blob,idx),'SCALAR',rig['accessors'][idx]['componentType']);primitive.pop('material',None)
    else:
        continue
    node['mesh']=game.mesh(name,primitive)
game.write(out/'stockade_guard.glb')
(out/'stockade_guard_cloth.json').write_text(json.dumps(cloth,separators=(',',':')),encoding='utf8')
print('BOUND',len(geom),'faces; sole',int(sole.sum()),'triangles; cloth',int((colors[:,3]>.01).sum()),'vertices; arm joins',[round(branches[tag]['height'],4) for tag in ('L','R')])

