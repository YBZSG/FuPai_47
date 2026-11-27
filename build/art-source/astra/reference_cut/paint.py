from pathlib import Path
import numpy as np
from PIL import Image,ImageFilter
out=Path(__file__).resolve().parent
src=Image.open(out.parent/'costume-study.png').convert('RGB')
# Four points are upper-left, upper-right, lower-right, lower-left. Matte luminance
# is sampled from clothed regions; colored jewelry and paper background are excluded.
regions={
 'hero_bodice':[(367,208),(455,188),(463,302),(337,319)],
 'hero_sleeve':[(470,194),(505,203),(549,337),(486,350)],
 'hero_lower':[(476,294),(536,279),(551,345),(489,361)],
 'hero_gore':[(343,441),(376,442),(525,647),(357,614)],
 'hero_back':[(438,524),(500,541),(641,711),(566,735)],
 'hero_leg':[(265,690),(307,661),(311,777),(248,806)],
 'hero_obi':[(347,322),(438,314),(447,351),(335,360)],
 'hero_red':[(356,161),(445,142),(443,171),(370,195)],
 'scholar_bodice':[(1000,176),(1035,145),(1064,207),(1019,249)],
 'scholar_sleeve':[(969,232),(1009,253),(986,409),(928,422)],
 'scholar_lower':[(981,317),(1016,320),(938,476),(890,511)],
 'scholar_gore':[(1160,425),(1185,423),(1261,921),(1124,918)],
 'scholar_back':[(1083,551),(1115,523),(1086,910),(972,947)]}
result={}
for name,(a,b,c,d) in regions.items():
    patch=src.transform((150,190),Image.Transform.QUAD,a+d+c+b,resample=Image.Resampling.BICUBIC)
    lum=np.array(patch.convert('L').filter(ImageFilter.GaussianBlur(.8)),dtype=float)
    # Use robust light and dark points so the written strokes stay attached to
    # artistic folds in real-size play, instead of layering high frequency grain.
    lo,hi=np.percentile(lum,[3,88]);v=np.clip((lum-lo)/max(1,hi-lo),0,1.15)
    result[name]=v.astype('f4')
np.savez_compressed(out/'costume-tones.npz',**result)
