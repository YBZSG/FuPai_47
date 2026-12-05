from pathlib import Path
import json
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from scipy.signal import fftconvolve

root=Path("H:/FuPai-CastReview-20261204")
temp=Path("C:/Users/21293/AppData/Local/Temp")
samples=[
 ("fff66672-840b-4e99-b95c-adabaa4025e6","shopkeeper",["新旧动作与领口对照.png","接缝修订对照.png","女店主原版与修订立绘.png","领口接缝放大.png","初次新旧动作对照.png","领口配准.png"]),
 ("191fac19-5d59-4453-8f15-b5ae2775ff55","porter",["near-arm-transition-grid.png","转掌路径候选.png","实机尺寸袖臂逐格对照.png","袖口修订候选.png"]),
 ("4b03a354-0807-4f6b-bc52-db1743cf129c","porter",["near-arm-transition-grid.png","转掌路径候选.png","实机尺寸袖臂逐格对照.png","袖口修订候选.png"])
]
def search(template, candidate):
 full=np.asarray(candidate.convert("L"),dtype=np.float32)
 f=np.pad(full,((1,0),(1,0))).cumsum(0,dtype=np.float64).cumsum(1)
 q=np.pad(full**2,((1,0),(1,0))).cumsum(0,dtype=np.float64).cumsum(1)
 def range_values(v,w,h):
  return v[h:,w:]-v[:-h,w:]-v[h:,:-w]+v[:-h,:-w]
 best=(-1,None)
 for scale in np.r_[np.linspace(.65,1.40,16),[1.0,1.5,1.65,1.8,2.0]]:
  w,h=(round(scale*dim) for dim in template.size)
  if w>=candidate.width or h>=candidate.height: continue
  t=np.asarray(template.resize((w,h),Image.Resampling.LANCZOS).convert("L"),dtype=np.float32)
  t-=t.mean()
  variance=range_values(q,w,h)-range_values(f,w,h)**2/(w*h)
  cov=fftconvolve(full,t[::-1,::-1],mode="valid")
  corr=cov/np.sqrt(np.maximum(variance,1.)*np.sum(t*t))
  index=np.unravel_index(int(np.argmax(corr)),corr.shape)
  score=float(corr[index])
  if score>best[0]:
   y,x=index
   best=(score,[int(x),int(y),int(x+w),int(y+h),float(scale)])
 return best

data=[]
board=Image.new("RGB",(1215,650),"#e9e3d7")
d=ImageDraw.Draw(board);font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",17)
for i,(tag,folder,files) in enumerate(samples):
 user=Image.open(temp/f"codex-clipboard-{tag}.png").convert("RGB")
 trial=[]
 for name in files:
  file=root/folder/name
  if not file.is_file(): continue
  with Image.open(file) as im:
   score,box=search(user,im)
  if box:trial.append((score,name,box))
 trial.sort(reverse=True)
 print(i+1,trial[:4],flush=True)
 data.append({"attachment":tag,"best":trial[:4]})
 score,name,box=trial[0]
 original=Image.open(root/folder/name).convert("RGB").crop(box[:4])
 rowx=i*405
 d.text((rowx+8,12),f"用户裁图 {i+1}",font=font,fill="#201c19")
 d.text((rowx+8,333),f"对应原画裁图 · {score:.3f}",font=font,fill="#201c19")
 for y,im in [(39,user),(361,original)]:
  width,height=im.size
  ratio=min(390/width,275/height)
  size=(round(width*ratio),round(height*ratio))
  board.paste(im.resize(size,Image.Resampling.NEAREST),(rowx+8+(390-size[0])//2,y))
board.save(root/"手部三张裁图配准.png")
(root/"hand-reference-registration.json").write_text(json.dumps(data,ensure_ascii=False,indent=2),"utf-8")
