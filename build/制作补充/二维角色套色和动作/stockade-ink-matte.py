from pathlib import Path
from PIL import Image
import numpy as np,cv2
q=Path(__file__).parent/'pigment'
a=np.array(Image.open(q/'original-motion.png'))
atlas=np.array(Image.open(q/'stockade_guard_motion.png'))
mask=np.zeros(a.shape[:2],dtype=np.uint8)
for i in range(12):
 s=np.s_[i//4*370:(i//4+1)*370,i%4*440:(i%4+1)*440]
 cell=a[s];rgb=cell[:,:,:3].astype('int16')
 ink=(cell[:,:,3]>48)&(rgb.max(2)<61)&(np.ptp(rgb,axis=2)<8)
 n,label,stats,centers=cv2.connectedComponentsWithStats(np.uint8(ink))
 parts=sorted(range(1,n),key=lambda j:stats[j,4],reverse=True)[:3]
 m=np.uint8(np.isin(label,parts))*255
 m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((3,3),np.uint8))
 m=cv2.GaussianBlur(cv2.dilate(m,np.ones((3,3),np.uint8)),(5,5),.8)
 mask[s]=m
Image.fromarray(mask).save(q/'skin-matte.png')
print('ink RGB medians',np.median(atlas[:,:,:3][mask==255],axis=0))
