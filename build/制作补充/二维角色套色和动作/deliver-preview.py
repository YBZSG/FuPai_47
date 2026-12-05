from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
import sys
q=Path(__file__).parent
out=Path(sys.argv[1]); paper='#eee8da';ink='#292924';muted='#605c50'
def font(sz):return ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',sz)
fig=Image.new('RGB',(936,514),paper);draw=ImageDraw.Draw(fig)
draw.text((22,11),'木寨普通刀兵　·　二维原画',font=font(20),fill=ink)
atlas=Image.open('assets/art/campaign/stockade_guard_motion.png').convert('RGBA')
for n,k in enumerate([0,2,3,10,11]):
    x,y=(k%4)*440,(k//4)*370
    pose=atlas.crop((x,y,x+440,y+370))
    pose=pose.resize((185,156),Image.Resampling.LANCZOS)
    fig.paste(pose,(5+n*185,50),pose)
for x,lab,crop,tag in [(17,'第三章　4.25 秒　普通刀兵',(344,353,621,488),'paper-4250'),(475,'第三章　115.00 秒　寨主',(438,352,715,487),'chiefpaper-115000')]:
    draw.text((x+4,226),lab,font=font(18),fill=muted)
    im=Image.open(q/'final-game'/(tag+'.png')).crop(crop).resize((444,217),Image.Resampling.LANCZOS)
    fig.paste(im,(x,268))
fig.save(out/'小兵原画与关卡对照.jpg',quality=95,subsampling=0)
fig=Image.new('RGB',(960,463),paper);d=ImageDraw.Draw(fig)
for i,(fn,label,box) in enumerate([('night_shopkeeper-2-cel2','第四章　夜城店主',(726,62,1097,535)),('shop-1-cel2','第五章　糕铺摊主',(728,56,1131,535)),('shore_neighbor-3-cel2','终章　岸上乡亲',(737,55,1120,535))]):
    im=Image.open(q/'final-cast'/(fn+'.png')).crop(box)
    im.thumbnail((305,386),Image.Resampling.LANCZOS);fig.paste(im,(i*320+(320-im.width)//2,52+(386-im.height)//2))
    d.text((i*320+18,15),label,font=font(19),fill=ink)
fig.save(out/'女配关卡对白画面.jpg',quality=93)
