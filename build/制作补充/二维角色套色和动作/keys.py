import sys
from pathlib import Path
sys.path.insert(0,str(Path.cwd()/'tools'))
import bake_campaign_strokes as bake
from PIL import Image,ImageDraw
p=bake.FORMS['stockade_guard'];keys=bake.registered_keys('stockade_guard',p[0],p[2])
out=Image.new("RGB",(4*272,3*224),"#e8e1d0")
for k,(raw,pts) in keys.items():
    tile=Image.fromarray(raw);x=(k%4)*272;y=(k//4)*224;out.paste(tile,(x,y),tile)
    d=ImageDraw.Draw(out)
    for u in range(0,272,20):
        d.line((x+u,y,x+u,y+223),fill='#a6aba966');d.text((x+u+1,y+8),str(u),fill='#333d56')
    for v in range(20,224,20):
        d.line((x,y+v,x+271,y+v),fill='#a6aba966');d.text((x+1,y+v),str(v),fill='#333d56')
    for point,col in zip(pts,['red','blue','cyan','orange','red','red']):
        dx,dy=point;d.ellipse((x+dx-2,y+dy-2,x+dx+2,y+dy+2),fill=col)
out.save(Path(__file__).parent/'key-grid.jpg',quality=97)
