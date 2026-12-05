from pathlib import Path
from hashlib import sha256
from PIL import Image
from scipy import ndimage
import numpy as np

root=Path(__file__).resolve().parent
frame=np.array(Image.open(root/"two arms C.png").convert("RGBA"))
old=np.asarray(Image.open(root/"porter_thanks_7.png").convert("RGBA"))
labels,_=ndimage.label(frame[:,:,3]>32)
sizes=np.bincount(labels.ravel())
sizes[0]=0
fragments=(labels!=0)&(labels!=sizes.argmax())
fragments=ndimage.binary_dilation(fragments,iterations=2)
frame[fragments]=old[fragments]
assert ndimage.label(frame[:,:,3]>32)[1]==1
for box in [(0,0,512,125),(0,251,512,512),(0,125,183,251)]:
 x1,y1,x2,y2=box
 assert np.array_equal(frame[y1:y2,x1:x2],old[y1:y2,x1:x2]),box
changed=np.any(frame!=old,axis=2)
yy,xx=np.where(changed)
print("Final changed bounds and pixel count:",(int(xx.min()),int(yy.min()),int(xx.max()+1),int(yy.max()+1)),len(xx))
pose=Image.fromarray(frame)
pose.save(root/"porter_thanks_final.png",compress_level=6)
sheet=Image.open(root/"porter_thanks.before.png").convert("RGBA")
sheet.paste(pose,(3584,0))
sheet.save(root/"porter_thanks.corrected.png",compress_level=6)
assert np.array_equal(np.asarray(sheet)[:,:3584],np.asarray(Image.open(root/"porter_thanks.before.png"))[:,:3584])
for name in ("porter_thanks.corrected.png","porter_thanks_final.png"):
 print(name,sha256((root/name).read_bytes()).hexdigest())
