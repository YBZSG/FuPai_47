"""Compare exported sRGB base colors in matching orthographic, unlit views."""
from pathlib import Path
from io import BytesIO
import json,os,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import gaussian_filter
src=Path(__file__).resolve().parent
sys.path.insert(0,str(src))
from prepare_guard_parts import load_mesh,normalize
sys.path.insert(0,str(Path(os.environ['TEMP'])/'fupai-cast-4b72/dependencies'))
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh
HEIGHT=620
WIDTH=320
BODY=588
def read_scene(path):
    d,b,world,f,uv,n,_,_=load_mesh(path)
    idx=d['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']
    img=d['images'][d['textures'][idx]['source']]
    view=d['bufferViews'][img['bufferView']];off=view['byteOffset']
    a=np.asarray(Image.open(BytesIO(b[off:off+view['byteLength']])).convert('RGB'))
    scene=EmbreeScene();mesh=TriangleMesh(scene,np.ascontiguousarray(normalize(world),'f'),np.ascontiguousarray(f,'i'))
    return scene,mesh,uv,a
def render(scene,angle):
    world,mesh,uv,pixels=scene
    theta=-np.deg2rad(angle);cam=np.array([np.sin(theta),0.,np.cos(theta)])
    right=np.cross([0.,1.,0.],cam)
    row,col=np.mgrid[:HEIGHT,:WIDTH]
    xx=(col+.5-WIDTH/2)/BODY
    yy=.5+(HEIGHT/2-row-.5)/BODY
    pix=xx[:,:,None]*right+yy[:,:,None]*[[0,1,0]]+cam*1.8
    hit=world.run(np.ascontiguousarray(pix.reshape(-1,3),'f'),np.ascontiguousarray(np.tile(-cam,(HEIGHT*WIDTH,1)),'f'),query='INTERSECT',output=1)
    take=hit['primID']>=0
    j=hit['primID'][take];u=hit['u'][take];v=hit['v'][take]
    q=np.einsum('pak,pa->pk',uv[j],np.stack((1-u-v,u,v),1))
    h,w=pixels.shape[:2]
    gx=np.clip(q[:,0]*w-.5,0,w-1);gy=np.clip(q[:,1]*h-.5,0,h-1)
    x=gx.astype(int);y=gy.astype(int);nx=(x+1).clip(0,w-1);ny=(y+1).clip(0,h-1)
    tx=(gx-x)[:,None];ty=(gy-y)[:,None]
    c=(1-ty)*((1-tx)*pixels[y,x]+tx*pixels[y,nx])+ty*((1-tx)*pixels[ny,x]+tx*pixels[ny,nx])
    out=np.full((HEIGHT*WIDTH,3),[243,240,232],'u1');out[take]=np.rint(c)
    return Image.fromarray(out.reshape(HEIGHT,WIDTH,3))
def artist(angle):
    im=Image.open(src/'原稿八视图'/({0:'front',45:'right_front',180:'back'}[angle]+'.png')).convert('RGBA')
    im=im.crop(im.getbbox());im=im.resize((round(im.width/im.height*BODY),BODY),Image.Resampling.LANCZOS)
    reg=Image.new('RGB',(WIDTH,HEIGHT),(243,240,232));reg.paste(im,((WIDTH-im.width)//2,(HEIGHT-BODY)//2),im)
    return reg
def lab(rgb):
    lin=np.array(rgb)/255.
    lin=np.where(lin>.04045,((lin+.055)/1.055)**2.4,lin/12.92)
    xyz=np.dot(np.array([[.4124564,.3575761,.1804375],[.2126729,.7151522,.0721750],[.0193339,.1191920,.9503041]]),lin)/[.95047,1,1.08883]
    e=(6/29)**3;f=np.where(xyz>e,np.cbrt(xyz),xyz/(3*(6/29)**2)+4/29)
    return np.array([116*f[1]-16,500*(f[0]-f[1]),200*(f[1]-f[2])])
def metrics(im,box):
    area=np.asarray(im.crop(box)).astype(float)
    rgb=np.median(area.reshape(-1,3),axis=0)
    lum=area@[.2126,.7152,.0722];freq=lum-gaussian_filter(lum,2.2)
    return rgb,float(np.mean(freq[3:-3,3:-3]**2)**.5)
if __name__=='__main__':
    files=[src/'高模.glb',src/'云端高模_原稿灰绿.glb',src/'低模_原稿灰绿.glb']
    scenes=[read_scene(p) for p in files]
    font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',19)
    names=['用户定色原稿','云端原高模','修色高模','修色低模']
    sheet=Image.new('RGB',(4*WIDTH,1072),(246,243,235))
    draw=ImageDraw.Draw(sheet)
    output={}
    for i,name in enumerate(names):draw.text((i*WIDTH+9,5),name,font=font,fill='black')
    front=[artist(0),*[render(s,0) for s in scenes]]
    for i,im in enumerate(front):sheet.paste(im,(i*WIDTH,36))
    for j,(angle,box,tag) in enumerate([(0,(100,122,224,228),'正面衣纹'),(45,(95,235,225,345),'右前下襟'),(180,(102,122,222,229),'背部衣纹')]):
        row=front if angle==0 else [artist(angle),*[render(s,angle) for s in scenes]]
        roi={0:(123,144,195,193),45:(136,268,172,307),180:(123,144,195,193)}[angle]
        rgb_ref=metrics(row[0],roi)[0];line={}
        for i,(name,im) in enumerate(zip(names,row)):
            y=665+j*132
            piece=im.crop(box)
            draw.text((i*WIDTH+10,y+34),tag,font=font,fill='black')
            sheet.paste(piece,(i*WIDTH+112,y+2))
            rgb,contrast=metrics(im,roi)
            line[name]={'RGB中位数':rgb.astype(int).tolist(),'对原稿中位色DeltaE76':round(float(np.linalg.norm(lab(rgb)-lab(rgb_ref))),2),'细纹高通RMS':round(contrast,2)}
        output[tag]=line
    sheet.save(src/'原稿灰绿-高低模无光照复核.jpg',quality=95)
    (src/'work'/'原稿中性配色检查.json').write_text(json.dumps(output,ensure_ascii=False,indent=2),encoding='utf8')
    print(json.dumps(output,ensure_ascii=False,indent=1))



