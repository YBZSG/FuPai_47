from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter,ImageFont,ImageOps
import numpy as np
p=Path(__file__).resolve().parent
o=Image.open(p/"porter_thanks_7.png").convert("RGBA")
g=Image.open(p/"imagegen-raw.png").convert("RGBA").resize(o.size,Image.Resampling.LANCZOS)
masks={
    "sleeve":((176,138),(192,129),(204,131),(217,152),(227,182),(244,192),
               (262,188),(269,175),(286,178),(299,189),(301,214),(293,223),
               (214,226),(183,224),(174,207)),
    "elbow":((174,164),(187,151),(205,156),(219,177),(238,194),(258,190),
              (266,183),(284,184),(298,186),(300,215),(288,223),(216,226),
              (183,225),(174,208)),
}
def repair(points):
 mask=Image.new("L",o.size)
 ImageDraw.Draw(mask).polygon(points,fill=255)
 mask=np.asarray(mask.filter(ImageFilter.GaussianBlur(2.1)),float)/255
 y,x=np.indices(mask.shape)
 # The original cuff and the knot are registered pacing anchors.
 mask*=np.clip((308-x)/8,0,1)
 mask*=np.clip((225-y)/4,0,1)*(y>126)
 src=np.asarray(o,dtype=float)/255
 gen=np.asarray(g,dtype=float)/255
 a=src[:,:,3:]*(1-mask[:,:,None])+gen[:,:,3:]*mask[:,:,None]
 pm=src[:,:,:3]*src[:,:,3:]*(1-mask[:,:,None])+gen[:,:,:3]*gen[:,:,3:]*mask[:,:,None]
 rgb=np.divide(pm,a,out=np.zeros_like(pm),where=a>0)
 rgba=np.rint(np.concatenate([rgb,a],axis=2)*255).astype(np.uint8)
 rgba[mask==0]=np.asarray(o)[mask==0]
 return Image.fromarray(rgba)
results=[("现版",o),*((name,repair(points)) for name,points in masks.items())]
ref=Image.open("C:/Users/21293/AppData/Local/Temp/codex-clipboard-000a4371-8805-42da-b810-36a8e7fda5de.png").convert("RGB")
s=Image.new("RGB",(1344,652),"#ded6c7")
d=ImageDraw.Draw(s)
font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",20)
ref.thumbnail((329,377),Image.Resampling.LANCZOS)
s.paste(ref,(0,40))
d.text((3,8),"用户截图",font=font,fill="#30281d")
for i,(name,cel) in enumerate(results,1):
 cel.save(p/(name+".png"))
 im=ImageOps.mirror(cel)
 im=im.resize((332,332),Image.Resampling.LANCZOS)
 s.paste(im,(336*i,40),im)
 z=ImageOps.mirror(cel.crop((164,124,417,239))).resize((332,151),Image.Resampling.LANCZOS)
 s.paste(z,(336*i,420),z)
 d.text((336*i+3,8),name,font=font,fill="#30281d")
s.save(p/"袖口修订候选.png")
