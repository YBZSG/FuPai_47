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
def bind(image, markers):
    bones=np.array(markers); alpha=np.asarray(image)[:,:,3]
    height,width=alpha.shape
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
    for y in range(0,height,12):
        for x in range(0,width,12):
            y2=min(height,y+12);x2=min(width,x+12)
            if not alpha[y:y2,x:x2].max():continue
            a,b,c,e=vertex(x,y),vertex(x2,y),vertex(x2,y2),vertex(x,y2)
            tris.extend([a,b,c,a,c,e])
    return {'joints':dict(zip(names,bones.tolist())),'vertices':verts,'triangles':tris}

rigs={name:bind(image,markers) for (name,image),markers in zip([('archer',archer),('sage',sage),('salute',salute)],handles)}
(OUT/'valley_enemy_rigs.json').write_text(json.dumps(rigs,separators=(',',':'))+'\n',encoding='utf8')


# New campaign opponents share the same thirteen anatomical markers. For the
# horse the arm chain starts at the withers and ends at the muzzle.
chapter_atlas=Image.open(OUT/'chapter_fighters.png').convert('RGBA')
chapter_handles={
    'thrower': [(257,307),(238,216),(230,155),(317,157),(152,246),(64,218),(345,253),(380,193),(383,375),(156,400),(124,478),(371,408),(396,478)],
    'keeper': [(276,293),(267,209),(268,139),(357,149),(175,239),(130,199),(406,227),(389,279),(385,373),(163,405),(106,477),(407,405),(443,477)],
    'captain': [(256,292),(245,217),(229,146),(330,141),(144,222),(101,154),(358,239),(421,295),(416,372),(139,409),(98,475),(383,412),(426,476)],
    'knife': [(254,297),(235,225),(234,161),(360,156),(155,239),(98,218),(335,258),(380,293),(366,339),(145,395),(104,467),(358,392),(399,466)],
    'horse': [(251,250),(149,215),(99,130),(155,125),(71,155),(42,200),(132,271),(118,344),(427,302),(202,365),(183,465),(392,369),(423,462)],
    'general': [(257,273),(257,208),(253,136),(319,94),(177,239),(134,193),(355,248),(405,283),(387,231),(167,384),(126,465),(356,382),(389,465)]}
campaign={}
for index,(name,markers) in enumerate(chapter_handles.items()):
    x,y=index%3*512,index//3*512
    campaign[name]=bind(chapter_atlas.crop((x,y,x+512,y+512)),markers)
(OUT/'chapter_fighter_rigs.json').write_text(json.dumps(campaign,separators=(',',':'))+'\n',encoding='utf8')
