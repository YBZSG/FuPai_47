from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.signal import fftconvolve
from scipy.ndimage import uniform_filter
p=Path('H:/FuPai-CastReview-20261204/shopkeeper')
file=Path.home()/'AppData/Local/Temp/codex-clipboard-fff66672-840b-4e99-b95c-adabaa4025e6.png'
im=Image.open(file).convert('RGB')
t=np.array(im.convert('L'),dtype=np.float32)
t-=t.mean()
norm=np.linalg.norm(t)
r=[]
entries=[('harbour_folk.png',724,[2]),('road_gestures.png',512,[2]),('portrait_animations/night_shopkeeper_whisper.png',512,[0,1,2])]
for phase in ('orig','candidate1','candidate2','candidate3','final'):
 for rel,w,frames in entries:
  a=Image.open(p/phase/rel).convert('RGBA')
  for idx in frames:
   x,y=idx%3*w,idx//3*w
   bound=(int(.10*w),int(.085*w),int(.51*w),int(.40*w))
   aa=a.crop((x+bound[0],y+bound[1],x+bound[2],y+bound[3]))
   paper=Image.new('RGB',aa.size,(222,217,206)); paper.paste(aa,(0,0),aa)
   best=(0,None,None,None)
   for k in np.arange(.50,1.41,.01):
    sample=paper.resize((round(paper.width*k),round(paper.height*k)),Image.Resampling.LANCZOS)
    l=np.array(sample.convert('L'),dtype=np.float32)
    if l.shape[0]<t.shape[0] or l.shape[1]<t.shape[1]:continue
    ones=np.ones(t.shape,dtype=np.float32)
    sm=fftconvolve(l,ones,'valid')
    sm2=fftconvolve(l*l,ones,'valid')
    denom=np.sqrt(np.maximum(sm2-sm*sm/t.size,1))*norm
    match=fftconvolve(l,t[::-1,::-1],'valid')/denom
    gy,gx=np.unravel_index(match.argmax(),match.shape)
    score=float(match[gy,gx])
    if score>best[0]:
     best=(score,float(k),(int(gx),int(gy)),sample.crop((gx,gy,gx+im.width,gy+im.height)))
   r.append((best[0],phase,rel,idx,best[1],best[2],best[3],bound[:2]))
r.sort(key=lambda y:y[0],reverse=True)
for x in r[:13]:print(*(x[:6]),'bound',x[7])
board=Image.new('RGB',(7*185,355),'#e9e3d7');d=ImageDraw.Draw(board);f=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',19)
d.text((8,6),'user',font=f,fill='black'); board.paste(im.resize((172,316),Image.Resampling.NEAREST),(0,28))
for j,(v,ph,rel,idx,k,pos,c,b) in enumerate(r[:6],1):
 d.text((j*185+5,3),f'{ph}-{idx} {v:.3f}',font=f,fill='black')
 board.paste(c.resize((172,316),Image.Resampling.NEAREST),(j*185,28))
board.save(p/'用户裁图定位对照.png')
