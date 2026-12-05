from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json
from scipy import ndimage
base=Path('assets/art/campaign');q=Path(__file__).parent
font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',14)
tex=Image.open(base/'stockade_guard_strokes.png').convert('RGBA')
points=np.array(json.loads((base/'stroke_hands.json').read_text())['stockade_guard'])+[136,214]
frames=[];bounds=[];miss=[];change=[]
for k,(x,y) in enumerate(points):
    ox=k%8*272;oy=k//8*224
    im=tex.crop((ox,oy,ox+272,oy+224));frames.append(im)
    data=np.array(im)
    m=data[:,:,3]>75
    bounds.append(im.getchannel('A').point(lambda v:255 if v>75 else 0).getbbox())
    miss.append(round(float(ndimage.distance_transform_edt(~m)[round(y),round(x)]),1))
    if k:change.append((abs(data[:,:,3].astype(float)-np.array(frames[-2])[:,:,3]).mean(),k))
def mosaic(keys,name):
    out=Image.new('RGB',(216*6,192*((len(keys)+5)//6)),(235,227,209));d=ImageDraw.Draw(out)
    for j,k in enumerate(keys):
        im=frames[k].resize((215,177),Image.Resampling.LANCZOS);xx=j%6*216;yy=j//6*192
        out.paste(im,(xx,yy),im);px,py=points[k]
        d.ellipse((xx+px*215/272-2,yy+py*177/224-2,xx+px*215/272+2,yy+py*177/224+2),outline='cyan')
        d.text((xx+6,yy+171),str(k),font=font,fill='#353734')
    out.save(q/name,quality=95)
mosaic([0,8,15,18,19,20,21,22,24,29,32,33,34,35,36,37,38,39,40,43,47,50,53,56],'painted-sequence.jpg')
print('bounds',np.min(bounds,0),np.max(bounds,0),'palm misses',[(k,m) for k,m in enumerate(miss) if m>2],'max jumps',sorted(change,reverse=True)[:7],'loop',np.array_equal(frames[0],frames[-1]))
