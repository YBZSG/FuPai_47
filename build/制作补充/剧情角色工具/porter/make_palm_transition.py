from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
import numpy as np

root=Path(__file__).resolve().parent
prev=Image.open(root/"porter_thanks_6.png").convert("RGBA")
last=Image.open(root/"porter_thanks_final.png").convert("RGBA")

# Replace the outgoing forearm and follow each painted cuff and open palm. The
# source mask reaches into the section of sack the outgoing hand was covering.
outgoing=[(186,146),(206,128),(214,131),(224,163),(234,193),(231,216),
          (223,237),(210,251),(182,268),(154,283),(136,282),(131,265),
          (141,249),(160,234),(174,217),(173,194)]
incoming=[
 [(177,177),(202,165),(223,172),(236,203),(227,243),
  (211,275),(192,297),(157,297),(143,276),(155,256),(171,227)],
 [(180,176),(204,167),(228,178),(232,207),(235,223),(249,237),
  (266,237),(300,239),(300,264),(270,278),(228,278),(207,261),(175,247)],
 [(179,176),(198,156),(217,163),(229,190),(231,207),(247,214),
  (270,218),(335,219),(342,249),(313,260),(257,258),(227,254),(181,244)],
]
def paste_arm(base,source,raw_mask):
    mask=np.asarray(raw_mask.filter(ImageFilter.GaussianBlur(2.4)),dtype=float)/255
    y,x=np.indices(mask.shape)
    mask*=np.clip((298-y)/4,0,1)
    base=np.asarray(base,dtype=float)/255
    source=np.asarray(source,dtype=float)/255
    blend=mask[:,:,None]
    alpha=base[:,:,3:]*(1-blend)+source[:,:,3:]*blend
    color=base[:,:,:3]*base[:,:,3:]*(1-blend)+source[:,:,:3]*source[:,:,3:]*blend
    color=np.divide(color,alpha,out=np.zeros_like(color),where=alpha>0)
    pixels=np.rint(np.concatenate([color,alpha],axis=2)*255.).astype(np.uint8)
    dry=(mask==0)|((alpha[:,:,0]==0)&(base[:,:,3]==0))
    pixels[dry]=np.rint(base[dry]*255).astype(np.uint8)
    return Image.fromarray(pixels)

new=[]
for i,pol in enumerate(incoming):
    source=Image.open(root/f"breakdown_{i}.png").convert("RGBA")
    mat=Image.new("L",prev.size)
    drawing=ImageDraw.Draw(mat)
    drawing.polygon(outgoing,fill=255)
    drawing.polygon(pol,fill=255)
    new.append(paste_arm(prev,source,mat))

sheet=Image.new("RGBA",(3*512,512))
for index,pose in enumerate(new):
    sheet.paste(pose,(index*512,0))
sheet.save(root/"porter_thanks_opening.png",compress_level=6)

canvas=Image.new("RGB",(1500,660),"#e6dfd0")
d=ImageDraw.Draw(canvas)
f=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",18)
for n,pose in enumerate([prev,*new,last]):
    text=["现第7格","补帧一","补帧二","补帧三","修后第8格"][n]
    whole=ImageOps.mirror(pose).resize((300,300),Image.Resampling.LANCZOS)
    canvas.paste(whole,(n*300,28),whole)
    crop=ImageOps.mirror(pose.crop((130,121,417,290))).resize((295,174),Image.Resampling.LANCZOS)
    canvas.paste(crop,(n*300,358),crop)
    d.text((n*300+8,3),text,font=f,fill="#30271a")
canvas.save(root/"桥上打开手掌过渡候选.png")

