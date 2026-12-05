import json,sys
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
q=Path(__file__).parent
font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",15)
paper=(235,227,206)
name=sys.argv[1]
im=Image.open(q/(name+".png")).convert("RGBA")
captain=Image.open("assets/art/campaign/captain_strokes.png").convert("RGBA")
hands=json.loads((q/(name+".json")).read_text())
keys=[0,8,16,24,32,36,40,44,48,52,56]
out=Image.new("RGB",(272*4,242*3+146),paper); draw=ImageDraw.Draw(out)
def cell(img,i):
    x,y=i%8*272,i//8*224
    return img.crop((x,y,x+272,y+224))
bounds=[]
for i in range(57):
    a=cell(im,i); alpha=np.asarray(a.getchannel("A"))
    bounds.append(a.getchannel("A").point(lambda x:255 if x>30 else 0).getbbox())
for j,i in enumerate(keys):
    a=cell(im,i);x,y=j%4*272,j//4*242
    out.paste(a,(x,y),a);draw.text((x+8,y+222),str(i)+" "+str(bounds[i]),font=font,fill="black")
for j,i in enumerate([0,24,40]):
    a=cell(captain,i);a.thumbnail((170,140));out.paste(a,(170*j,726),a)
ref=Image.open("C:/Users/21293/AppData/Local/Temp/codex-clipboard-f4a0566e-123a-45f2-b8d5-c9430dce1f66.png");ref.thumbnail((130,140));out.paste(ref,(600,730))
out.save(q/(name+"-qa.jpg"),quality=95)
print("bounds",np.min(bounds,axis=0),np.max(bounds,axis=0),"hands",hands[0],hands[40])