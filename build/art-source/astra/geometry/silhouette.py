"""Overlay the rendered silhouette on the painted study using crown, sole and the waist as landmarks."""
import os
from pathlib import Path
import numpy as np
from scipy import ndimage
from PIL import Image,ImageDraw,ImageFont
src=Path(__file__).resolve().parent;root=Path(os.environ['FU_CLOTH_OUTPUT'])
ref=Image.open(src.parent/'costume-study.png').convert('RGB')
font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',17)
sheet=Image.new('RGB',(900,535),'#efe9d9');draw=ImageDraw.Draw(sheet)
for k,role in enumerate(('traveler','fan_master')):
    r=ref.crop((ref.width*k//2,0,ref.width*(k+1)//2,ref.height));a=np.array(r)
    # Remove the parchment and shadow cast on the page; both legs and
    # accessories are retained on the outline wherever they adjoin the actor.
    mask=(a.min(2)<146)&(a[:,:,0]<217);mask[1000:]=False
    labels,n=ndimage.label(mask);area=np.bincount(labels.ravel());area[0]=0;mask=labels==area.argmax()
    model=Image.open(root/(role+'_reference.png')).convert('RGB');v=np.array(model).astype(float);msk=np.max(abs(v-v[0,0]),2)>11
    yy,xx=np.where(msk);fy,fx=np.where(mask)
    def waistx(m,top,bottom):
        row=m[int(top+(bottom-top)*.365):int(top+(bottom-top)*.385)];return np.median(np.where(row)[1])
    xr=waistx(mask,fy.min(),fy.max());xm=waistx(msk,yy.min(),yy.max())
    scale=(fy.max()-fy.min())/(yy.max()-yy.min());M=np.array([[1/scale,0],[0,1/scale]])
    off=np.array([yy.min()-fy.min()/scale,xm-xr/scale])
    reg=ndimage.affine_transform(msk.astype(float),M,offset=off,output_shape=mask.shape,order=0)>.5
    roi=Image.fromarray(a);pix=np.array(roi).copy()
    for ma,color in ((mask,(146,83,48)),(reg,(22,137,164))):
        outline=ndimage.binary_dilation(ma,iterations=2)^ndimage.binary_erosion(ma,iterations=2);pix[outline]=color
    im=Image.fromarray(pix);im.thumbnail((430,480));sheet.paste(im,(k*450+(450-im.width)//2,48));draw.text((k*450+32,12),'侠客' if k==0 else '隐士',font=font,fill='#30302b')
draw.text((120,12),'青线为模型轮廓，棕线为原画轮廓',font=font,fill='#226576');sheet.save(root/'silhouette-overlay.jpg',quality=94)
