from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
q=Path(__file__).parent
out=q/'pigment'
root=Path('F:/音游/FuPai_47')
art=root/'assets/art/campaign'
review=root/'build/评审/2026-12-05_木寨小兵二维'
paper='#eee8da'; dark='#292924'; labelcolor='#514e46'
font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',20)
pic=Image.new('RGB',(940,550),paper)
d=ImageDraw.Draw(pic)
def label(x,y,t): d.text((x,y),t,font=font,fill=dark)
def frame(src,k,area,top,bottom,body_height):
    im=Image.open(src).convert('RGBA')
    w,h=im.width//4,im.height//3
    x,y=(k%4)*w,(k//4)*h
    cell=im.crop((x,y,x+w,y+h))
    br=cell.getchannel('A').point(lambda x:255 if x>65 else 0).getbbox()
    cell=cell.crop(br)
    scale=min(body_height/cell.height,(area[1]-area[0]-16)/cell.width)
    cell=cell.resize((round(cell.width*scale),round(cell.height*scale)),Image.Resampling.LANCZOS)
    pic.paste(cell,((area[0]+area[1]-cell.width)//2,bottom-cell.height),cell)
label(26,15,'原有画风　桥头投手')
label(335,15,'调整前　普通刀兵')
label(645,15,'调整后　普通刀兵')
for a,src,bodyheight in [((8,305),art/'thrower_motion.png',176),((317,621),out/'original-motion.png',166),((631,934),art/'stockade_guard_motion.png',166)]:
    frame(src,0,a,53,227,bodyheight)
d.line((312,24,312,228),fill='#c8c0ad')
d.line((627,24,627,228),fill='#c8c0ad')
for left,text,fn in [(16,'调整前　卷三 · 4.25 秒',q/'final-game'/'paper-4250.png'),(477,'调整后　同一记下劈',out/'game/paper-4250.png')]:
    label(left+3,247,text)
    im=Image.open(fn).crop((344,345,621,500))
    pic.paste(im.resize((447,250),Image.Resampling.LANCZOS),(left,282))
pic.save(out/'灰绿校色前后.jpg',quality=95,subsampling=0)
