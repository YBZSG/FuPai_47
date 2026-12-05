from pathlib import Path
from PIL import Image
import numpy as np
q=Path(__file__).parent
p=Path('assets/art/campaign')
for f,pts in [('stockade_guard_motion.png',[(210,99),(218,127),(249,174),(227,157),(216,183),(245,234),(299,288),(176,287)]),('thrower_motion.png',[(140,49),(180,113),(167,133),(186,160),(147,234)])]:
 a=np.asarray(Image.open(p/f).convert("RGBA"))
 mask=a[:,:,3]>30
 print(f,a.shape,"alpha quantiles", np.percentile(a[:,:,3][mask],[5,15,25,50,75,95,99,100]),"alpha mode",np.bincount(a[:,:,3][mask]).argsort()[-9:][::-1])
 for x,y in pts: print(x,y,np.median(a[y-3:y+4,x-3:x+4],axis=(0,1)).astype(int).tolist())
 inp=Image.open(p/f).convert('RGBA')
 w,h=inp.width//4,inp.height//3
 img=inp.crop((0,0,w,h));paper=Image.new("RGB",img.size,"#eee8da");paper.paste(img,mask=img.getchannel("A"));paper.save(q/(f.split('.')[0]+"-first.jpg"),quality=96)
for f in ['用户定色原稿.png','原稿灰绿-高低模无光照复核.jpg']:
 im=Image.open(Path('build/角色建模/木寨普通刀兵_API八视图')/f)
 print(f,im.size)
 im.thumbnail((750,640));im.save(q/('ref-'+f.split('.')[0]+'.png'))
