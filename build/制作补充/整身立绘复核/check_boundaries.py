from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import subprocess

qa=Path(__file__).parent
d=qa/'实机关键帧'
points=[12,277,956,1647,1872,2239,2464,4640,4905]
samples=sorted(set(p+offset for p in points for offset in [-2,-1,0,1]))
choose='+'.join(f'eq(n\\,{k})' for k in samples)
subprocess.run(['ffmpeg','-loglevel','error','-y','-i',str(qa/'whole-master.avi'),'-vf','select='+choose,'-fps_mode','vfr','-q:v','2',str(d/'bound-%02d.jpg')],check=True)
label=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',14)
for batch, subset in enumerate([points[:5],points[5:]]):
    sheet=Image.new('RGB',(4*325,len(subset)*208),(222,216,197)); draw=ImageDraw.Draw(sheet)
    for row,p in enumerate(subset):
        for col, k in enumerate(range(p-2,p+2)):
            with Image.open(d/('bound-%02d.jpg'%(samples.index(k)+1))) as frame:
                sheet.paste(frame.resize((322,181),Image.Resampling.LANCZOS),(col*325,row*208))
            draw.text((col*325+3,row*208+183),str(k)+' / '+str(k-p),font=label,fill=(22,21,19))
    sheet.save(d/f'boundaries-{batch+1}.jpg',quality=94)
