from pathlib import Path
from PIL import Image
import numpy as np
from scipy import ndimage

game = Path('F:/音游/FuPai_47')
images = Path('C:/Users/21293/.codex/generated_images/01a23642-1ed3-7191-aaf6-37d19e38d5ee')
dest = game / 'assets/art/story/portrait_animations'
dest.mkdir(exist_ok=True)
jobs = {
    'traveler_depart': ('0f18342b', 1.075, 482, 0),
    'porter_thanks': ('589ed95f', 1.115, 501, 0),
    'traveler_grain': ('51335e3b', 1.045, 482, 0),
    'traveler_ask': ('ac79c21d', 1.10, 482, 210),
    'traveler_leaf': ('45a0c34a', 1.075, 482, 218),
    'porter_point': ('2c0ff46a', 1.17, 501, 101),
}
def clean(cell):
    pixels = np.asarray(cell).copy()
    a = pixels[:,:,3]
    labels,count = ndimage.label(a>24)
    areas = np.bincount(labels.ravel())
    keep = (areas[labels]>25) & (labels!=0)
    near = ndimage.binary_dilation(keep, iterations=3)
    a[:] = np.where(near, np.clip((a.astype(float)-6)*255/249,0,255), 0).astype(np.uint8)
    return Image.fromarray(pixels)
for name, (source, scale, baseline, foot_x) in jobs.items():
    src = Image.open(next(images.glob('exec-'+source+'*')))
    w,h = src.size
    sheet = Image.new('RGBA',(4096,512))
    for i in range(8):
        col,row=i%4,i//4
        cell = clean(src.crop((round(col*w/4),round(row*h/2),round((col+1)*w/4),round((row+1)*h/2))))
        a = np.asarray(cell)[:,:,3]
        sole = np.where((a>155).sum(axis=1)>5)[0][-1]
        if name=='traveler_grain':
            # The back foot bears the load for the lift; the leading foot takes it on drawing four.
            dx = (209 - [181,179,180][i]*scale) if i<3 else (322 - [285,296,295,293,286][i-3]*scale)
        elif name=='traveler_depart':
            # After the passing pose, the boot now behind him is the same planted boot.
            dx = (275 - [276,276,278,279,273,219,182][i]*scale) if i<7 else (467 - 369*scale)
        elif name=='porter_thanks':
            dx = 191 - [178,179,177,167,164,174,168,162][i]*scale
        else:
            feet = np.where(a[sole-14:sole+1]>170)[1]
            dx = foot_x - np.percentile(feet,10)*scale
        dy = baseline - 2 - sole*scale
        frame = cell.transform((512,512),Image.Transform.AFFINE,(1/scale,0,-dx/scale,0,1/scale,-dy/scale),Image.Resampling.BICUBIC)
        bounds = frame.getchannel('A').point(lambda x:255 if x>28 else 0).getbbox()
        assert min(bounds[:2])>1 and max(bounds[2:])<511,(name,i,bounds)
        sheet.paste(frame,(i*512,0))
    sheet.save(dest/(name+'.png'),compress_level=6)
    print(name,sheet.size)
