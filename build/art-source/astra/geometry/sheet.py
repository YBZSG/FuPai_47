from PIL import Image
from pathlib import Path
import os
source=Path(__file__).resolve().parent;p=Path(os.environ.get('FU_CLOTH_OUTPUT',source));o=Image.new('RGB',(1500,740),'#dddddd')
for i,role in enumerate(('traveler','fan_master')):
 for j,angle in enumerate(('front','threequarter','side','back')):
  im=Image.open(p/(role+'_'+angle+'.png'));im.thumbnail((300,370));o.paste(im,(j*300,370*i))
 r=Image.open(source.parent/'costume-study.png');w,h=r.size;r=r.crop((w*i//2,0,w*(i+1)//2,h));r.thumbnail((300,370));o.paste(r,(1200,370*i))
o.save(p/'clay-review.jpg')
