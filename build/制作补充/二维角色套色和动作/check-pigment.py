from pathlib import Path
import numpy as np,json
from PIL import Image
q=Path(__file__).parent/'pigment';p=Path('assets/art/campaign')
src=np.array(Image.open(p/'stockade_guard_motion.png'))
old=np.array(Image.open(q/'original-motion.png'))
assert np.array_equal(src[:,:,3],old[:,:,3])
a=np.array(Image.open(p/'stockade_guard_strokes.png'))
b=np.array(Image.open(q/'original-strokes.png'))
pts=json.loads((p/'stroke_hands.json').read_text())['stockade_guard']
assert len(pts)==57
mins=[1,1,1,1];ious=[]
for i,(gx,gy) in enumerate(pts):
    yy=i//8*224;xx=i%8*272
    im=a[yy:yy+224,xx:xx+272];pre=b[yy:yy+224,xx:xx+272]
    mask=im[:,:,3]>75
    pm=pre[:,:,3]>75
    oy,ox=np.nonzero(mask);assert min(np.min(oy),np.min(ox),223-np.max(oy),271-np.max(ox))>0
    assert im[round(gy+214),round(gx+136),3]>192
    ious.append(np.sum(mask&pm)/np.sum(mask|pm))
assert np.array_equal(a[:224,:272],a[7*224:8*224,:272])
print('57 grips, padded cells and loop verified. Worst pose alpha IoU:',min(ious))
for x,y in [(210,99),(249,174),(165,316)]:
 for name,im in [('v1',old),('v2',src)]:
  print(x,y,name,np.median(im[y-3:y+4,x-3:x+4,:],axis=(0,1)).astype(int))
