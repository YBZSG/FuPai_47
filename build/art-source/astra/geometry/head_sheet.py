from PIL import Image
from pathlib import Path
import os
source=Path(__file__).resolve().parent;p=Path(os.environ.get('FU_CLOTH_OUTPUT',source));o=Image.new('RGB',(1020,640),'#dddddd')
for i,phase in enumerate(('base','hair')):
 for j,ang in enumerate(('front','threequarter','side')):
  im=Image.open(p/('fan_master_head_'+phase+'_'+ang+'.png'));im.thumbnail((245,320));o.paste(im,(245*j,320*i))
r=Image.open(source/'user-head.jpg');r.thumbnail((260,170));o.paste(r,(745,0))
r=Image.open(source.parent/'costume-study.png');w,h=r.size;r=r.crop((int(.61*w),0,int(.83*w),int(.32*h)));r.thumbnail((245,320));o.paste(r,(745,320));o.save(p/'head-review.jpg')
