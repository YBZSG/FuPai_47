from pathlib import Path
import json
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/art'
SOURCE = ROOT / 'build/art-source/valley_cast'
CELL = 362


def painted_cell(image, height, center):
    # Discard the nearly invisible matte around the brushwork before fitting.
    alpha = image.getchannel('A').point(lambda a: a if a > 6 else 0)
    image.putalpha(alpha)
    crop = image.crop(alpha.getbbox())
    fitted = crop.resize((round(crop.width * height / crop.height), height),
                         Image.Resampling.LANCZOS)
    cell = Image.new('RGBA', (CELL, CELL))
    cell.paste(fitted, (center - fitted.width // 2, 337 - height))
    return cell


cast = Image.open(SOURCE / 'ink_cast.png').convert('RGBA')
archer = painted_cell(Image.open(SOURCE / 'archer_draw.png').convert('RGBA'), 302, 181)
sage = painted_cell(cast.crop((724, 0, 1448, 724)), 303, 185)
salute = painted_cell(cast.crop((1448, 0, 2172, 724)), 283, 185)
fan = Image.new('RGBA', (CELL, CELL))
# (887, 850) in the painting is the brass pin. Its atlas position is (181, 200).
fan.paste(Image.open(SOURCE / 'ink_fan.png').resize((216, 108), Image.Resampling.LANCZOS),
          (73, 96))
atlas = Image.new('RGBA', (CELL * 4, CELL))
for col, part in enumerate([archer, sage, fan, salute]):
    atlas.paste(part, (col * CELL, 0))
atlas.save(OUT / 'valley_enemy_parts.png', optimize=True)

# A common crop keeps all three pairs at the same scale and on the same ground.
village = Image.open(SOURCE / 'village_steps.png')
village.crop((0, 104, village.width, 640)).save(OUT / 'village_steps.png', optimize=True)

# Each marker lies in painted material. Geodesic distances keep a nearby hat or
# an overlapping hem from inheriting the opposite hand's rotation.
names=['hip','chest','head','ribbon','sleeve','grip','elbow','hand','hem','knee_l','foot_l','knee_r','foot_r']
handles=[
[(190,180),(182,125),(184,60),(251,64),(109,110),(47,95),(276,88),(192,85),(287,218),(120,261),(77,331),(259,260),(300,330)],
[(169,178),(174,125),(170,68),(219,68),(124,158),(133,103),(234,162),(249,193),(236,247),(142,271),(122,330),(190,268),(217,330)],
[(194,200),(168,131),(115,95),(161,77),(165,168),(137,177),(182,177),(143,180),(243,244),(157,275),(139,331),(193,279),(200,331)]]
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

def bind_sage_robe(image, rig):
    # The painting has one uninterrupted skirt over two shoes. Weights based on
    # the nearest ankle reverse its central pleat when one foot passes the other.
    opaque = np.asarray(image)[:, :, 3] > 35
    below_sash = opaque.copy()
    below_sash[:212] = False
    islands, _ = nd.label(below_sash)
    skirt = islands == islands[274, 162]  # Excludes the hanging belt tip.
    nearest = nd.distance_transform_edt(~opaque, return_distances=False, return_indices=True)
    hip, left_knee, right_knee, left_shoe, right_shoe = (
        names.index(joint) for joint in ('hip', 'knee_l', 'knee_r', 'foot_l', 'foot_r'))
    for vertex in rig['vertices']:
        x, y = vertex[:2]
        row, col = nearest[:, min(y, CELL-1), min(x, CELL-1)]
        if y < 210 or not skirt[row, col]:
            continue
        if y < 268:
            v = np.clip((y-200)/68, 0, 1)
            top, bottom = (hip, hip), (left_knee, right_knee)
            half_width = 44 + 11*v
        else:
            v = np.clip((y-268)/62, 0, 1)
            top, bottom = (left_knee, right_knee), (left_shoe, right_shoe)
            sole = np.clip((y-317)/19, 0, 1)
            half_width = 55 + 15*v - 20*sole*sole*(3-2*sole)
        # Two triangles per band carry the width of the fabric down to the soles.
        u = np.clip(.5 + (x-170)/(2*half_width), 0, 1)
        if u+v <= 1:
            joints, weights = (*top, bottom[0]), (1-u-v, u)
        else:
            joints, weights = (top[1], bottom[1], bottom[0]), (1-v, u+v-1)
        vertex[2:] = [*joints, round(float(weights[0]), 4), round(float(weights[1]), 4)]


rigs={name:bind(image,markers) for (name,image),markers in zip([('archer',archer),('sage',sage),('salute',salute)],handles)}
bind_sage_robe(sage, rigs['sage'])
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
