from PIL import Image,ImageChops
from pathlib import Path
import os
source=Path(__file__).resolve().parent;p=Path(os.environ.get('FU_CLOTH_OUTPUT',source));ref=Image.open(source.parent/'costume-study.png');w,h=ref.size
for what in ('shoulders','reference'):
 out=Image.new('RGB',(1080,820),'#dad7cd')
 for i,role in enumerate(('traveler','fan_master')):
  im=Image.open(p/(role+'_'+what+'.png')).convert('RGB');bg=Image.new('RGB',im.size,im.getpixel((0,0)));mask=ImageChops.difference(im,bg).convert('L').point(lambda x:255 if x>10 else 0);bounds=mask.getbbox()
  if what=='reference':im=im.crop(bounds)
  im.thumbnail((270,355));out.paste(im,(i*540+(270-im.width)//2,355-im.height))
  box=(int(w*(.10 if i==0 else .59)),int(h*.06),int(w*(.38 if i==0 else .88)),int(h*.47)) if what=='shoulders' else (i*w//2,0,(i+1)*w//2,h)
  r=ref.crop(box);r.thumbnail((270,355));out.paste(r,(i*540+270+(270-r.width)//2,355-r.height))
 out.crop((0,0,1080,355)).save(p/(what+'-compare.jpg'))
