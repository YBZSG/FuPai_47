from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter,ImageFont,ImageOps
import numpy as np

root=Path(__file__).resolve().parent
base=Image.open(root/"porter_thanks_7.png").convert("RGBA")
authored=Image.open(root/"breakdown_3.png").convert("RGBA")

# Model the two forearms as one layer where they approach. Include all of the
# far cuff in the swapped area so a slice of the previous cuff cannot remain.
outline=[(176,127),(196,124),(220,127),(239,137),(258,150),(275,151),
         (287,143),(299,129),(308,106),(322,99),(354,99),(368,110),
         (386,112),(396,130),(376,147),(365,171),(366,183),(424,166),
         (431,237),(407,247),(322,248),(284,249),(254,239),(222,238),
         (186,232),(171,209)]
slot=Image.new("L",base.size)
brush=ImageDraw.Draw(slot)
brush.polygon(outline,fill=255)
brush.polygon([(345,161),(415,148),(432,186),(414,205),(346,203)],fill=255)
w=np.asarray(slot.filter(ImageFilter.GaussianBlur(2.0)),float)/255
yy,xx=np.indices(w.shape)
w *= np.clip((251-yy)/3,0,1)*np.clip((yy-125)/7,0,1)
w *= np.clip((xx-183)/6,0,1)
original=np.asarray(base,dtype=float)/255
all_candidates=[]
for name,dx,dy in (("two arms A",-10,-1),("two arms B",-9,1),("two arms C",-13,0)):
 fitted=authored.transform(base.size,Image.Transform.AFFINE,(1,0,-dx,0,1,-dy),resample=Image.Resampling.BICUBIC)
 donor=np.asarray(fitted,dtype=float)/255
 wa=w[:,:,None]
 a=original[:,:,3:]*(1-wa)+donor[:,:,3:]*wa
 prem=original[:,:,:3]*original[:,:,3:]*(1-wa)+donor[:,:,:3]*donor[:,:,3:]*wa
 rgb=np.divide(prem,a,out=np.zeros_like(prem),where=a>0)
 rgba=np.rint(np.concatenate([rgb,a],2)*255).astype(np.uint8)
 stable=(w==0)|((a[:,:,0]==0)&(original[:,:,3]==0))
 rgba[stable]=np.asarray(base)[stable]
 corrected=Image.fromarray(rgba)
 corrected.save(root/(name+".png"))
 all_candidates.append((name,corrected))

font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",18)
card=Image.new("RGB",(1440,690),"#e6dfd0")
pen=ImageDraw.Draw(card)
for i,(name,pose) in enumerate([("现修袖",Image.open(root/"porter_thanks_final.png").convert("RGBA")),*all_candidates]):
 dx=i*360
 p=ImageOps.mirror(pose).resize((355,355),Image.Resampling.LANCZOS)
 card.paste(p,(dx,33),p)
 pen.text((dx+6,4),name,font=font,fill="#352b20")
 crop=ImageOps.mirror(pose.crop((151,104,420,251))).resize((352,192),Image.Resampling.LANCZOS)
 card.paste(crop,(dx+4,419),crop)
card.save(root/"双臂同一层检查.png")


