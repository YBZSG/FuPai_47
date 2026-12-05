from pathlib import Path
import itertools,json,sys
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import label,find_objects

qa=Path(__file__).parent
art=Path('F:/音游/FuPai_47/assets/art/story')
output=qa/'鞋底与构图';output.mkdir(exist_ok=True)
lists={'travelers':['traveler','grandfather','boy','hermit','boatman','child'], 'townsfolk':['porter','pole','chief','shop','steward','driver'], 'harbour_folk':['deckhand','shore_neighbor','night_shopkeeper'], 'traveler_gestures':['traveler_grain','traveler_leaf','traveler_guard','traveler_stride','traveler_map','traveler_ask'], 'village_gestures':['boy_point','grandfather_wait','hermit_fan','porter_point','steward_dispatch','boatman_guide'], 'road_gestures':['pole_bar','chief_beckon','night_shopkeeper_whisper','driver_rope','shop_cake','shore_neighbor_call']}

def measure(cell, detail):
    rgba=np.asarray(cell); a=rgba[:,:,3]; hh,ww=a.shape
    marks={}
    labels,n=label(a>=64,structure=np.ones((3,3),dtype=bool));counts=np.bincount(labels.ravel());counts[0]=0
    silhouette=labels==counts.argmax()
    for limit in ([64,128,176,208] if detail else [176]):
        body=silhouette & (a>=limit); ys,xs=np.nonzero(body)
        top,bottom=ys.min(),ys.max();height=bottom-top
        # Treat only a contiguous opaque sole wider than three sample texels as ground contact.
        lowest=bottom
        for y in range(bottom,bottom-13,-1):
            line=np.flatnonzero(body[y]); runs=np.split(line,np.nonzero(np.diff(line)>1)[0]+1)
            if max(map(len,runs),default=0)>=max(3,round(ww*.008)):
                lowest=y; break
        # Estimate the projected hips from the longest torso run at each height; sacks and sleeves can be detached in a row.
        hip=[]
        for y in range(int(top+height*.51),int(top+height*.69)):
            line=np.flatnonzero(body[y]);runs=np.split(line,np.nonzero(np.diff(line)>1)[0]+1);span=max(runs,key=len)
            if len(span): hip.append((span[0]+span[-1])*.5)
        foot=np.flatnonzero(np.any(body[max(0,lowest-round(height*.067)):lowest+1],axis=0))
        marks[limit]=(float(np.median(hip)),int(lowest),(int(foot[0]),int(foot[-1])),int(bottom))
    bx,y,foot,_=marks[176]
    return {'cell':[ww,hh], 'axis':round((bx-.5)/(ww-2),5),'sole':round((y-.5)/(hh-2),5),'sole_y':y,'body_x':round(bx,1),'feet_x':foot,'thresholds':[(k,v[1],v[3]) for k,v in marks.items()]}

mode=sys.argv[1]
results={};preview=[]
if mode=='static':
    for filename,names in lists.items():
        with Image.open(art/(filename+'.png')) as src:
            src=src.convert('RGBA');w=src.width//3;h=src.height//(len(names)//3)
            for i,name in enumerate(names):
                x,y=i%3*w,i//3*h;cell=src.crop((x,y,x+w,y+h)); results[name]=[measure(cell,True)];preview.append((name,cell.copy(),results[name][0]))
else:
    for file in sorted((art/('portrait_motion' if mode=='dense' else 'portrait_animations')).glob('*.png')):
        with Image.open(file) as src:
            src=src.convert('RGBA'); n=113 if mode=='dense' else 8; cols=11 if mode=='dense' else n;w=src.width//cols;h=w;results[file.stem]=[]
            for i in range(n):
                x,y=i%cols*w,i//cols*h;cell=src.crop((x,y,x+w,y+h)); value=measure(cell,i==0); results[file.stem].append(value)
                if i in {0,n-1}:preview.append((file.stem+' '+str(i),cell.copy(),value))
for name,rows in results.items():
    a=rows[0];print(name,str(a['cell']),f"axis={a['axis']:.4f} startsole={a['sole']:.4f} span={min(x['sole_y'] for x in rows)}-{max(x['sole_y'] for x in rows)} hip={a['body_x']}->{rows[-1]['body_x']} feet={a['feet_x']} alphas={a['thresholds']}")
(output/(mode+'.json')).write_text(json.dumps(results),encoding='utf-8')
sheet=Image.new('RGB',(5*190,((len(preview)+4)//5)*202),'#ddd7c6');draw=ImageDraw.Draw(sheet)
for i,(name,im,measurements) in enumerate(preview):
    bx,by=measurements['body_x'],measurements['sole_y'];canvas=Image.new('RGB',im.size,'#dedccd'); canvas.paste(im,mask=im.getchannel('A')); ink=ImageDraw.Draw(canvas);ink.line([(0,by),(im.width,by)],fill='#be1d53',width=2);ink.line([(bx,0),(bx,im.height)],fill='#2b9b99',width=2); x=i%5*190;y=i//5*202;sheet.paste(canvas.resize((178,178),Image.Resampling.LANCZOS),(x+6,y));draw.text((x+4,y+180),name,fill='black')
sheet.save(output/(mode+'-contacts.jpg'),quality=92)
