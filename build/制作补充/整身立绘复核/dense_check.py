from pathlib import Path
import hashlib,sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import label

qa=Path(__file__).parent
art=Path("F:/音游/FuPai_47/assets/art/story")
out=qa/"密集画格检查"
out.mkdir(exist_ok=True)

def matte(im):
    canvas=Image.new("RGB",im.size,"#dedbce")
    canvas.paste(im,mask=im.getchannel("A"))
    return canvas

for p in sorted((art/"portrait_motion").glob("*.png")):
    if len(sys.argv)>1 and p.stem not in sys.argv[1:]: continue
    grid=Image.open(p).convert("RGBA")
    assert grid.size==(3960,3960),p
    keys=Image.open(art/"portrait_animations"/p.name).convert("RGBA")
    imgs=[grid.crop((i%11*360,i//11*360,i%11*360+360,i//11*360+360)) for i in range(121)]
    originals=[keys.crop((i*512,0,i*512+512,512)).resize((360,360),Image.Resampling.LANCZOS) for i in range(8)]
    distinct=len({hashlib.sha256(matte(im).tobytes()).digest() for im in imgs[:113]})
    spare=max(im.getchannel("A").getextrema()[1] for im in imgs[113:])
    soles=[]; edge=False; diffs=[]
    for i,im in enumerate(imgs[:113]):
        a=np.asarray(im.getchannel("A"))
        groups,n=label(a>70)
        counts=np.bincount(groups.ravel()); counts[0]=0
        ys,xs=np.nonzero(groups==counts.argmax())
        soles.append(int(ys.max()));edge |= xs.min()==0 or xs.max()==359 or ys.min()==0 or ys.max()==359
        if i%16==0:
            old=np.asarray(matte(originals[i//16]),dtype=float)
            new=np.asarray(matte(im),dtype=float)
            fg=(a>40)|(np.asarray(originals[i//16].getchannel("A"))>40)
            diffs.append(round(float(np.abs(old[fg]-new[fg]).mean()),2))
    print(p.stem, "distinct",distinct,"spare_alpha",spare,"key_mae",diffs,"sole_band",(min(soles),max(soles)),"edge",edge)
    plate=Image.new("RGB",(6*176,7*194),"#dedbce")
    draw=ImageDraw.Draw(plate)
    for j in range(7):
        for col,num in enumerate([0,4,6,10,12,16]):
            i=j*16+num
            plate.paste(matte(imgs[i]).resize((176,176),Image.Resampling.LANCZOS),(col*176,j*194))
            draw.text((col*176+5,j*194+176),str(i),fill="#222620")
    plate.save(out/(p.stem+"-phases.jpg"),quality=92)
