"""Measure the posed finger surfaces against the dynamically moving torso and skirts."""
import sys,os,json
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates
sys.path.insert(0,str(Path(os.environ['TEMP'])/'fupai-contact-python-deps'))
import trimesh
project,model,recording=map(Path,sys.argv[1:4])
sys.path.insert(0,str(project/'build/art-source/hunyuan'))
from game_figures import read_glb,array
d,b=read_glb(model)
byname={n['name'].split('__')[-1]:i for i,n in enumerate(d['nodes'])}
node=d['nodes'][byname['InkPartTunic']]
pr=d['meshes'][node['mesh']]['primitives'][0]
a={k:array(d,b,i) for k,i in pr['attributes'].items()}
faces=array(d,b,pr['indices']).reshape(-1,3)
bones=[d['nodes'][i]['name'] for i in d['skins'][node['skin']]['joints']]
reg=np.load(model.with_suffix('.regions.npz'))
W=a['WEIGHTS_0'];J=a['JOINTS_0']
v=a['POSITION'];hom=np.c_[v,np.ones(len(v))]; UV=a['TEXCOORD_1'];alpha=a['COLOR_0'][:,3]
arms=np.array([i for i,name in enumerate(bones) if any(k in name for k in ('Shoulder','Wrist','Elbow','SleeveCap'))])
clothes=(np.isin(J,arms)*W).sum(1)<.33
garment=faces[clothes[faces].all(1)]; idx,fabric=np.unique(garment,return_inverse=True);fabric=fabric.reshape(-1,3)
fingers=[reg[t+'ids'] for t in ('L','R')]
keep=np.unique(np.concatenate([idx,*fingers]));local=hom[keep]
fabric=np.searchsorted(keep,idx)[fabric]; W=W[keep];J=J[keep]
indices=[np.searchsorted(keep,hand) for hand in fingers]
hand_tri=[reg[t+'tri'] for t in ('L','R')]
x=UV[keep,0]*8.-.5;y=UV[keep,1]-.5;alpha=alpha[keep]
nearest=[(np.inf,0),(np.inf,0)]
intersection=[[],[]]
samples=json.loads(recording.read_text())
for row in samples:
 mats=np.array([row['bones'][n] for n in bones]).reshape(-1,3,4)
 at=np.einsum('vj,vjai,vi->va',W,mats[J],local)
 grid=np.array(row['cloth']).reshape(-1,8,3)
 off=np.stack([map_coordinates(grid[:,:,k],[y,x],order=1,mode='nearest',prefilter=False) for k in range(3)],axis=1)
 at+=off*alpha[:,None]*(alpha[:,None]>.003)
 vert=at[fabric];lo=vert.min(1);hi=vert.max(1)
 for i in (0,1):
  pts=at[indices[i]];bounds=[pts.min(0)-.060,pts.max(0)+.060]
  subset=fabric[np.all((hi>bounds[0])&(lo<bounds[1]),axis=1)]
  if len(subset)==0:continue
  manager=trimesh.collision.CollisionManager();manager.add_object('fingers',trimesh.Trimesh(pts,hand_tri[i],process=False))
  short,sub=np.unique(subset,return_inverse=True);garment_mesh=trimesh.Trimesh(at[short],sub.reshape(-1,3),process=False)
  crossing,contacts=manager.in_collision_single(garment_mesh,return_data=True)
  if crossing:intersection[i].append((row['ms'],len(contacts),round(max(contact.depth for contact in contacts)*1000,2)))
  gap=manager.min_distance_single(garment_mesh)
  if gap<nearest[i][0]:nearest[i]=(gap,row['ms'])
print('Frames',len(samples))
for i,tag in enumerate(('L','R')):print(tag,'nearest surface mm',nearest[i][0]*1000,'ms',nearest[i][1],'samples with crossing',len(intersection[i]),'bad',intersection[i][:20])
