from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter,ImageFont,ImageOps
import numpy as np

root=Path(__file__).resolve().parent
old=Image.open(root/"porter_thanks_7.png").convert("RGBA")
overlay=Image.open(root/"breakdown_3.png").convert("RGBA")

points=[(171,128),(193,126),(208,136),(219,155),(225,174),(243,191),
        (259,185),(279,182),(302,182),(308,189),(325,192),(336,186),
        (341,168),(424,164),(428,226),(409,247),(315,250),(289,244),
        (248,239),(205,238),(171,229)]
matte=Image.new("L",old.size)
ImageDraw.Draw(matte).polygon(points,fill=255)
weight=np.asarray(matte.filter(ImageFilter.GaussianBlur(2.1)),dtype=float)/255
yy,xx=np.indices(weight.shape)
weight*=np.clip((252-yy)/4,0,1)
weight*=np.clip((yy-119)/7,0,1)
weight[(xx>=301)&(xx<=332)&(yy<=182)]=0
a=np.asarray(old,dtype=float)/255
for name,scale,x,y in [("lower",1.15,-47,0),("reach",1.22,-57,-3),("slightly lower",1.17,-48,4)]:
 t=overlay.transform(old.size,Image.Transform.AFFINE,(1/scale,0,-x/scale,0,1,-y),resample=Image.Resampling.BICUBIC)
 g=np.asarray(t,dtype=float)/255
 w=weight[:,:,None]
 alpha=a[:,:,3:]*(1-w)+g[:,:,3:]*w
 color=(a[:,:,:3]*a[:,:,3:]*(1-w)+g[:,:,:3]*g[:,:,3:]*w)
 color=np.divide(color,alpha,out=np.zeros_like(color),where=alpha>0)
 rgba=np.rint(np.concatenate([color,alpha],axis=2)*255).astype(np.uint8)
 inactive=(weight==0) | ((alpha[:,:,0]==0)&(a[:,:,3]==0))
 rgba[inactive]=np.asarray(old)[inactive]
 Image.fromarray(rgba).save(root/(name+".png"))

f=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",19)
paper=Image.new("RGB",(1416,782),"#e3dccd")
draw=ImageDraw.Draw(paper)
for i,(label,file) in enumerate([("初修，两个袖口挤在一起","porter_thanks_final.png"),("低一点","lower.png"),
                         ("送远一点","reach.png"),("低一些","slightly lower.png")]):
 p=Image.open(root/file).convert("RGBA")
 small=ImageOps.mirror(p).resize((350,350),Image.Resampling.LANCZOS)
 paper.paste(small,(i*354,38),small)
 draw.text((i*354+7,3),label,font=f,fill="#291c14")
 crop=ImageOps.mirror(p.crop((164,117,428,256))).resize((350,184),Image.Resampling.LANCZOS)
 paper.paste(crop,(i*354,459),crop)
paper.save(root/"双手分开检查.png")
