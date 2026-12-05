from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
root=Path("F:/音游/FuPai_47")
review=root/"build/评审/2026-12-05_木寨小兵二维"
qa=Path(__file__).parent
plate=Image.new("RGB",(1000,520),"#eee8da")
draw=ImageDraw.Draw(plate)
ink="#292924"
sub="#534f45"
font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",19)
def label(x,y,t,fill=ink):
    draw.text((x,y),t,font=font,fill=fill)
def put_cel(file,k,left,right,baseline,target_width,ratio):
    im=Image.open(root/"assets/art/campaign"/file).convert("RGBA")
    w,h=im.width//4,im.height//3
    x,y=k%4*w,k//4*h
    im=im.crop((x,y,x+w,y+h))
    box=im.getchannel("A").point(lambda a:255 if a>15 else 0).getbbox()
    im=im.crop(box)
    scale=min(ratio,target_width/im.width)
    im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS)
    plate.paste(im,((left+right-im.width)//2,baseline-im.height),im)
label(24,12,"原有画风　桥头投手")
label(247,12,"新绘原画　木寨普通刀兵")
put_cel("thrower_motion.png",0,12,213,213,180,.47)
for index,(k,l,r) in enumerate([(0,231,416),(3,420,603),(10,607,797),(11,802,987)]):
    put_cel("stockade_guard_motion.png",k,l,r,213,r-l-4,.48)
draw.line((221,19,221,214),fill="#c8c0ad")
for left,title,tag,box in [(18,"卷三 · 4.25 秒　普通刀兵","paper-4250",(344,353,621,488)),(510,"卷三 · 115.00 秒　寨主","chiefpaper-115000",(438,352,715,487))]:
    label(left+4,237,title,sub)
    im=Image.open(qa/"pigment/game"/(tag+".png")).crop(box)
    plate.paste(im.resize((472,230),Image.Resampling.LANCZOS),(left,273))
plate.save(review/"小兵原画与关卡对照.jpg",quality=95,subsampling=0)
