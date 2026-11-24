from pathlib import Path
import json
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

# The original 362px paintings face left. Handles follow their silhouettes, so
# the two sleeves can pass in front of the chest without dragging the head.
OUT = Path('assets/art')
original = Image.open(OUT/'valley_opponents.png').convert('RGBA')
def cell(index):
    x,y=index%3*362,index//3*362
    return original.crop((x,y,x+362,y+362))
archer,sage=cell(9),cell(2)
m=Image.new('L',(362,362)); d=ImageDraw.Draw(m)
d.polygon([(-1,0),(133,0),(133,142),(107,150),(100,159),(81,165),(69,163),(61,168),(60,178),(66,184),(77,185),(101,184),(111,202),(117,212),(135,212),(136,232),(124,245),(117,252),(110,260),(-1,261)],fill=255)
archer.putalpha(Image.fromarray(np.where(np.array(m)>0,0,np.asarray(archer)[:,:,3]).astype('uint8')))
m=Image.new('L',(362,362));d=ImageDraw.Draw(m)
d.polygon([(18,141),(18,38),(152,38),(152,63),(110,123),(101,115),(88,120),(87,127)],fill=255)
rgba=np.array(sage);mask=np.array(m)>0
fan=rgba.copy();fan[:,:,3]*=mask
rgba[:,:,3]*=~mask
sage=Image.fromarray(rgba)
salute=cell(5)
atlas=Image.new('RGBA',(1448,362))
for col,part in enumerate([archer,sage,Image.fromarray(fan),salute]):atlas.paste(part,(col*362,0))
atlas.save(OUT/'valley_enemy_parts.png',optimize=True)

# Each marker lies in painted material. Geodesic distances keep a nearby hat or
# an overlapping hem from inheriting the opposite hand's rotation.
names=['hip','chest','head','ribbon','sleeve','grip','elbow','hand','hem','knee_l','foot_l','knee_r','foot_r']
handles=[
[(197,210),(195,153),(197,90),(285,92),(136,171),(69,172),(243,146),(290,134),(266,245),(123,274),(99,328),(236,280),(277,328)],
[(195,223),(186,163),(183,94),(277,120),(119,177),(102,124),(237,202),(295,203),(268,279),(138,277),(112,331),(222,287),(260,331)],
[(201,216),(171,160),(126,111),(218,109),(162,209),(142,217),(168,191),(150,211),(256,268),(167,281),(169,317),(212,283),(233,317)]]
rigs={}
for row,(name,image) in enumerate([('archer',archer),('sage',sage),('salute',salute)]):
    bones=np.array(handles[row]); alpha=np.asarray(image)[:,:,3]
    solid=nd.binary_dilation(alpha>35,iterations=2)[::3,::3]
    h,w=solid.shape
    iy,ix=np.nonzero(solid); nearest=nd.distance_transform_edt(~solid,return_distances=False,return_indices=True)
    indices=np.zeros((h,w),int);indices[iy,ix]=np.arange(len(ix))
    edges=[];cost=[]
    for dy,dx in [(0,1),(1,0),(1,1),(1,-1)]:
        y=iy+dy;x=ix+dx;valid=(y>=0)&(x>=0)&(y<h)&(x<w)
        valid[valid] &= solid[y[valid],x[valid]]
        edges.extend(zip(indices[iy[valid],ix[valid]],indices[y[valid],x[valid]]))
        cost.extend([3*np.hypot(dx,dy)]*int(valid.sum()))
    edges=np.array(edges)
    graph=coo_matrix((cost,edges.T),shape=(len(ix),len(ix))).tocsr()
    sy,sx=nearest[:,np.rint(bones[:,1]/3).astype(int),np.rint(bones[:,0]/3).astype(int)]
    dist=dijkstra(graph,directed=False,indices=indices[sy,sx])
    verts=[];indices_at={};tris=[]
    def vertex(x,y):
        if (x,y) not in indices_at:
            ny,nx=nearest[:,min(round(y/3),h-1),min(round(x/3),w-1)]
            costs=dist[:,indices[ny,nx]]
            if not np.isfinite(costs).any():costs=np.linalg.norm(bones-[x,y],axis=1)
            ids=np.argsort(costs)[:3];a=(costs[ids]**2+12**2)**-1.85
            weights=np.round(a/a.sum(),4)
            indices_at[x,y]=len(verts)
            verts.append([x,y,*map(int,ids),round(float(weights[0]),4),round(float(weights[1]),4)])
        return indices_at[x,y]
    for y in range(0,362,12):
        for x in range(0,362,12):
            y2=min(362,y+12);x2=min(362,x+12)
            if not alpha[y:y2,x:x2].max():continue
            a,b,c,e=vertex(x,y),vertex(x2,y),vertex(x2,y2),vertex(x,y2)
            tris.extend([a,b,c,a,c,e])
    rigs[name]={'joints':dict(zip(names,bones.tolist())),'vertices':verts,'triangles':tris}
(OUT/'valley_enemy_rigs.json').write_text(json.dumps(rigs,separators=(',',':'))+'\n',encoding='utf8')
