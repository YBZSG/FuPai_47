from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageOps
import sys,numpy as np
root=Path.cwd(); q=Path(sys.argv[1]);art=root/'assets/art';paper=(235,227,206)
font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',16)
def tile(im,w,h):
    im=im.convert('RGBA');bb=im.getchannel('A').getbbox();im=im.crop(bb) if bb else im
    im.thumbnail((w,h),Image.Resampling.LANCZOS); bg=Image.new('RGB',(w,h),paper); bg.paste(im,((w-im.width)//2,(h-im.height)//2),im);return bg
roles=['thrower','pole','captain','knife']
can=Image.new('RGB',(920,4*160+170),paper);d=ImageDraw.Draw(can)
for row,role in enumerate(roles):
    im=Image.open(art/'campaign'/(role+'_strokes.png'));print(role,im.size)
    for j,idx in enumerate([0,9,18,29,39,45,51]):
        x,y=idx%8*272,idx//8*224
        a=tile(im.crop((x,y,x+272,y+224)),126,127);can.paste(a,(j*131,row*160));d.text((j*131,row*160+128),role+' '+str(idx),font=font,fill='black')
tmp=Path('C:/Users/21293/AppData/Local/Temp')
for j,name in enumerate(['dea60613-efa2-42e2-a915-eccdd4a07755','f4a0566e-123a-45f2-b8d5-c9430dce1f66']):
    a=tile(Image.open(tmp/('codex-clipboard-'+name+'.png')),175,164);can.paste(a,(j*185,640))
can.save(q/'matches.jpg',quality=96)
can=Image.new('RGB',(960,4*176),paper);d=ImageDraw.Draw(can)
for r,(role,still,cell_idx,nrows) in enumerate([('shop_cake','townsfolk',3,2),('shore_neighbor_call','harbour_folk',1,1),('night_shopkeeper_whisper','harbour_folk',2,1)]):
    im=Image.open(art/'story'/(still+'.png')); ww,hh=im.width//3,im.height//nrows;x,y=(cell_idx%3)*ww,(cell_idx//3)*hh;can.paste(tile(im.crop((x,y,x+ww,y+hh)),218,160),(0,r*176))
    act=Image.open(art/'story/portrait_animations'/(role+'.png'))
    for j in range(3):
        x=j*512;can.paste(tile(act.crop((x,0,x+512,512)),218,160),((j+1)*228,r*176))
    d.text((5,r*176+154),role,font=font,fill='black')
ref=Image.open(tmp/'codex-clipboard-5382f7a0-ab29-468f-970b-0716f9d0eb8b.png');can.paste(tile(ref,270,166),(0,530))
can.save(q/'story-pairs.jpg',quality=94)
