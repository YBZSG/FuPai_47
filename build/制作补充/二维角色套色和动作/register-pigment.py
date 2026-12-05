from pathlib import Path
from PIL import Image
import cv2

import numpy as np
q=Path(__file__).parent/"pigment"
original=np.asarray(Image.open(q/"original-motion.png").convert("RGBA"))
painted=Image.open("C:/Users/21293/.codex/generated_images/01a235c1-1dd0-7941-9312-5de9736b28ee/exec-a65a37e6-b645-4572-b358-5bac35e4a4f1.png").convert("RGBA")
painted=np.array(painted.resize((original.shape[1],original.shape[0]),Image.Resampling.LANCZOS))
atlas=np.zeros_like(original)
h,w=370,440
y,x=np.mgrid[:h,:w].astype(np.float32)
grid=np.dstack((x,y))
flow_calc=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
flow_calc.setFinestScale(0)
def guide(cell):
    color=cv2.cvtColor(cell[:,:,:3],cv2.COLOR_RGB2GRAY).astype(float)
    alpha=cell[:,:,3]/255.
    lo,hi=np.percentile(color[alpha>.85],[6,94])
    value=(color-lo)/(hi-lo)
    return np.uint8(np.clip(alpha*(35+140*value)+(1-alpha)*240,0,255))
for i in range(12):
    sl=np.s_[(i//4)*h:(i//4+1)*h,(i%4)*w:(i%4+1)*w]
    old,new=original[sl],painted[sl]
    flow=flow_calc.calc(guide(old),guide(new),None)
    uv=grid+np.clip(flow,-16,16)
    a=new[:,:,3].copy()
    count,labels,stats,_=cv2.connectedComponentsWithStats((a>155).astype(np.uint8))
    main=1+np.argmax(stats[1:,4])
    valid=labels==main
    _,nearest=cv2.distanceTransformWithLabels((~valid).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
    rgb=np.ascontiguousarray(new[:,:,:3][valid][nearest-1])
    # Match the new drawings to the existing foot and sword registration.
    # Preserve original coverage through the brush edge at every key.
    remap=cv2.remap(rgb,uv,None,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    ma=cv2.remap(a,uv,None,cv2.INTER_LINEAR)>128
    mb=old[:,:,3]>128
    print('cel',i,'registered IoU',round((ma&mb).sum()/(ma|mb).sum(),4),'median alignment (px)',round(np.median(np.linalg.norm(flow[mb],axis=1)),2))
    atlas[sl][:,:,:3]=remap
    atlas[sl][:,:,3]=old[:,:,3]
    atlas[sl][old[:,:,3]==0]=0
Image.fromarray(atlas).save(q/'stockade_guard_motion.png')
for n,im in [('registered-key',atlas)]:
 out=Image.fromarray(im).crop((0,0,440,370))
 paper=Image.new('RGB',out.size,'#eee8da');paper.paste(out,mask=out.getchannel("A"));paper.save(q/(n+'.jpg'),quality=97)
for x,y in [(210,99),(218,127),(249,174),(246,168),(263,141),(216,183),(245,234),(195,255),(292,265),(165,316)]:
 print('patch',x,y,'before',np.median(original[y-3:y+4,x-3:x+4,:3],axis=(0,1)).astype(int).tolist(),'after',np.median(atlas[y-3:y+4,x-3:x+4,:3],axis=(0,1)).astype(int).tolist())
