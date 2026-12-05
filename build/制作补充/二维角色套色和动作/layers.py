import sys
from pathlib import Path
sys.path.insert(0,str(Path.cwd()/'tools'))
import bake_campaign_strokes as b
import numpy as np
from PIL import Image,ImageDraw
p=b.FORMS['stockade_guard'];keys=b.registered_keys('stockade_guard',p[0],p[2]);out=Image.new("RGB",(272*4,224*3),'#e9e1d1');d=ImageDraw.Draw(out)
for k,cell in keys.items():
    body,arm,blade,*_=b.guard_layers(k,cell)
    preview=body.copy();preview[:,:,:3]/=np.maximum(preview[:,:,3,None],.001)
    im=Image.fromarray((preview.clip(0,1)*255).astype('uint8'));x=k%4*272;y=k//4*224;out.paste(im,(x,y),im);d.text((x,y),str(k),fill='black')
out.save(Path(__file__).parent/'cutouts.jpg',quality=96)