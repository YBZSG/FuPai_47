from PIL import Image
import numpy as np
from pathlib import Path
import cv2, sys
q=Path(__file__).parent/'pigment'
old=np.asarray(Image.open('assets/art/campaign/stockade_guard_motion.png').convert('RGBA'))
path=Path(r'C:/Users/21293/.codex/generated_images/01a235c1-1dd0-7941-9312-5de9736b28ee/exec-a16ef39a-67ae-4092-9d05-34600072ce65.png')
new=np.asarray(Image.open(path).convert('RGBA'))
print('dimensions:',old.shape,new.shape)
old=old.copy()
new=cv2.resize(new,(old.shape[1],old.shape[0]),interpolation=cv2.INTER_CUBIC)
def components(a):
 n,lab,stats,ctr=cv2.connectedComponentsWithStats((a[:,:,3]>75).astype(np.uint8)); cand=[i for i in range(1,n) if stats[i,4]>8000]; cand.sort(key=lambda i:(int(ctr[i,1]//370),ctr[i,0]))
 return [(np.asarray(stats[i,:4]),lab==i) for i in cand]
co,cn=components(old),components(new)
print('component counts',len(co),len(cn),'silhouette coverage:',((old[:,:,3]>128)&(new[:,:,3]>128)).sum()/((old[:,:,3]>128)|(new[:,:,3]>128)).sum())
for i,((bo,mo),(bn,mn)) in enumerate(zip(co,cn)):
 print(i,'Δ bounding box',(bn-bo).tolist(),'silhouette IoU:',round(np.logical_and(mo,mn).sum()/np.logical_or(mo,mn).sum(),3))
for name,im in [('old',old),('new',new)]:
 for (x,y) in [(210,99),(246,168),(263,141),(216,183),(245,234),(195,255),(292,265),(219,138),(165,316),(95,255)]:
  print(name,(x,y),np.median(im[y-3:y+4,x-3:x+4],axis=(0,1)).astype(int).tolist())
 out=Image.fromarray(im).crop((0,0,440,370))
 paper=Image.new('RGB',out.size,'#eee8da');paper.paste(out,mask=out.getchannel('A'));paper.save(q/(name+'-key.jpg'),quality=97)
