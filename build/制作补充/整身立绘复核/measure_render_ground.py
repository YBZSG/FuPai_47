from pathlib import Path
import json,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import label,find_objects

out=Path(__file__).parent/'鞋底与构图'
font=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',15)

def actor(alpha,main):
    x0=0
    solid=main & (alpha>=176)
    ys,xs=np.nonzero(solid);top=ys.min();height=ys.max()-top
    for y in range(ys.max(),ys.max()-13,-1):
        row=np.flatnonzero(solid[y]);runs=np.split(row,np.flatnonzero(np.diff(row)>1)+1)
        if max(map(len,runs))>=3: break
    axis=[]
    for j in range(int(top+height*.51),int(top+height*.69)):
        row=np.flatnonzero(solid[j]);r=max(np.split(row,np.flatnonzero(np.diff(row)>1)+1),key=len)
        if len(r):axis.append((r[0]+r[-1])*.5+x0)
    hlow=int(y-height*.125)
    parts,_=label(main[hlow:y+1],structure=np.ones((3,3)))
    soles=[]
    for part,window in enumerate(find_objects(parts),start=1):
        sy,sx=window
        fragment=(parts[window]==part)&solid[hlow+sy.start:hlow+sy.stop,sx]
        yy,xx=np.nonzero(fragment)
        if len(xx)>40 and xx.max()-xx.min()>5:
            soles.append((len(xx),int(np.median(xx)+sx.start+x0),int(yy.max()+sy.start+hlow)))
    soles=sorted(sorted(soles,reverse=True)[:2],key=lambda a:a[1])
    toes=np.flatnonzero(solid[max(0,y-round(height*.067)):y+1].any(axis=0))
    return {'x':round(float(np.median(axis)),1),'ground_y':int(y),'edges':[int(toes[0]),int(toes[-1])],'soles_x_y':[pair[1:] for pair in soles]}

rows={}
for file in sorted(out.glob('*-black.png')):
    key=file.stem.removesuffix('-black');white=out/(key+'-white.png')
    if not white.exists(): continue
    bg0=np.asarray(Image.open(file).convert('RGB'),dtype=np.int16);bg1=np.asarray(Image.open(white).convert('RGB'),dtype=np.int16)
    alpha=(255-(bg1-bg0).mean(axis=2))[:534];h,w=alpha.shape
    groups,_=label(alpha>=64,structure=np.ones((3,3))); counts=np.bincount(groups.ravel());counts[0]=0
    selected=counts.argsort()[-2:];left,right=sorted([actor(alpha,groups==a) for a in selected],key=lambda item:item['x'])
    mid=(left['x']+right['x'])*.5
    rows[key]={'left':left,'right':right,'pair_mid':round(mid,1),'center_offset':round(mid-w*.5,1),'ground_gap':abs(left['ground_y']-right['ground_y'])}
for key, d in rows.items():
    if '-key-' not in key and '-still-' not in key: print(key,f"body x={d['left']['x']},{d['right']['x']} mid={d['pair_mid']} y={d['left']['ground_y']},{d['right']['ground_y']} shoes={d['left']['soles_x_y']},{d['right']['soles_x_y']}")
for width in [1280,1600]:
    for group in ['key','still','dense']:
        subset={k:v for k,v in rows.items() if k.startswith(str(width)+'-') and (('-key-' not in k and '-still-' not in k) if group=='dense' else '-'+group+'-' in k)}
        if subset:print('BATCH',width,group,len(subset),'ground',min(min(x['left']['ground_y'],x['right']['ground_y']) for x in subset.values()),max(max(x['left']['ground_y'],x['right']['ground_y']) for x in subset.values()),'worst gap',max(x['ground_gap'] for x in subset.values()))
    for tag in ['grain','point']:
        pics=sorted(out.glob(str(width)+'-candidate-'+tag+'-*.png'))
        if len(pics)!=5:continue
        sheet=Image.new('RGB',(2*630,3*305),'#e0ddce'); ink=ImageDraw.Draw(sheet)
        for i,file in enumerate(pics):
            with Image.open(file) as im:
                im.thumbnail((625,278),Image.Resampling.LANCZOS); x=i%2*630; y=i//2*305;sheet.paste(im,(x,y)); ink.text((x+3,y+279),file.stem,font=font,fill='black')
        sheet.save(out/(str(width)+'-'+tag+'-compare.jpg'),quality=93)
(out/'screen-grounds.json').write_text(json.dumps(rows,indent=1),encoding='utf-8')

walkdir=out/'步伐'; gait={}
for file in sorted(walkdir.glob('*-black.png')):
    key=file.stem.removesuffix('-black');white=walkdir/(key+'-white.png')
    a=np.asarray(Image.open(file).convert('RGB'),dtype=np.int16);b=np.asarray(Image.open(white).convert('RGB'),dtype=np.int16)
    alpha=(255-(b-a).mean(axis=2))[:534];groups,_=label(alpha>=64,structure=np.ones((3,3)));counts=np.bincount(groups.ravel());counts[0]=0
    gait[key]=actor(alpha,groups==counts.argmax())
for width in [1280,1600]:
    for name,pivot,edge in [('boy_point',64,1),('grandfather_wait',16,0),('hermit_fan',48,0),('boatman_guide',48,0),('traveler_depart',96,1)]:
        phases={int(k.rsplit('-',1)[1]):v for k,v in gait.items() if k.startswith(str(width)+'-'+name+'-')}
        if not phases:continue
        support=[row['edges'][edge] for t,row in phases.items() if t>=pivot]
        print('PLANTED',width,name,'phase',pivot,'edge',min(support),max(support),'at end',phases[112]['edges'][edge],'ground range',min(p['ground_y'] for p in phases.values()),max(p['ground_y'] for p in phases.values()))
(walkdir/'actual-root.json').write_text(json.dumps(gait,indent=1),encoding='utf-8')
