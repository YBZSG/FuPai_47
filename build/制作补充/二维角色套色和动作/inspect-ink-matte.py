from pathlib import Path
from PIL import Image
import numpy as np,cv2
q=Path(__file__).parent/'pigment'
a=np.array(Image.open(q/'original-motion.png'))
for i in range(12):
 cell=a[(i//4)*370:(i//4+1)*370,(i%4)*440:(i%4+1)*440,:]
 rgb=cell[:,:,:3].astype('int16')
 neutral=(cell[:,:,3]>48)&(rgb.max(2)<61)&(rgb.max(2)-rgb.min(2)<8)
 n,label,stats,centers=cv2.connectedComponentsWithStats(neutral.astype('uint8'),connectivity=8)
 pieces=sorted(range(1,n),key=lambda n:stats[n,4],reverse=True)
 print(i,[(stats[j,4],np.rint(centers[j]).astype(int).tolist()) for j in pieces[:5]])
src=Image.open("C:/Users/21293/.codex/generated_images/01a235c1-1dd0-7941-9312-5de9736b28ee/exec-8e94bf58-74a6-4759-8a51-4471b55bf175.png").convert('RGBA')
a=np.array(src)
print('master',src.size, np.median(a[255:335,620:661],axis=(0,1)),np.median(a[620:650,1014:1032],axis=(0,1)))
