from pathlib import Path
import re, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

qa = Path(__file__).parent
dst = qa / '实机关键帧'
dst.mkdir(exist_ok=True)
log = (qa/(sys.argv[1] if len(sys.argv)>1 else 'whole-master.log')).read_text(encoding='utf-8')
cuts = [(name,int(first),int(end)) for name,first,end in re.findall(r'WHOLE_CUT (\w+) (\d+) (\d+)',log)]
keys = dict(boy_point=80,grandfather_wait=80,hermit_fan=48,traveler_leaf=64,traveler_grain=80,porter_thanks=48,traveler_ask=96,porter_point=112,traveler_depart=96,boatman_guide=80)
index = 0
selected = []
for action, first, last in cuts:
    frames = [(int(i),int(n)) for i,n in re.findall(r'DRAWFULL '+action+r' (\d+) movie_frame=(\d+)',log)]
    _, focus = min(frames,key=lambda item:abs(item[0]-keys[action]))
    selected += [(action,'first',index),(action,'pose',index+focus-first),(action,'last',index+last-first-1)]
    index += last-first

targets = sorted({frame for _,_,frame in selected})
select = '+'.join(f'eq(n\\,{frame})' for frame in targets)
subprocess.run(['ffmpeg','-v','error','-y','-i',str(qa/'守望-有声立绘动作实机.mp4'),'-map','0:v:0','-vf','select='+select,'-fps_mode','vfr','-q:v','2',str(dst/'sample-%02d.jpg')],check=True)
number = {n:i+1 for i,n in enumerate(targets)}
font = ImageFont.truetype('C:/Windows/Fonts/consola.ttf',14)
for part in range(2):
    sheet=Image.new('RGB',(3*415,5*261),(226,220,201))
    draw=ImageDraw.Draw(sheet)
    for i,(action,kind,frame) in enumerate(selected[part*15:part*15+15]):
        x,y=(i%3)*415,(i//3)*261
        with Image.open(dst/('sample-%02d.jpg'%number[frame])) as art:
            sheet.paste(art.resize((410,231),Image.Resampling.LANCZOS),(x+2,y+2))
        draw.text((x+4,y+237),f'{action} {kind} | frame {frame}',font=font,fill=(33,32,29))
    sheet.save(dst/f'cuts-{part+1}.jpg',quality=94)
for item in selected:
    print(item,'sample-%02d.jpg'%number[item[2]])
