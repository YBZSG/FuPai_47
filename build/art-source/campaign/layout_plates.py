"""Lay out the Blender outputs at their measured camera scale (outside Blender)."""
import json
from pathlib import Path
import tempfile, sys
from PIL import Image, ImageDraw, ImageFont

HERE=Path(__file__).resolve().parent
OUT=HERE/'角色定稿'
PAPER='#f2efe7'; INK='#272a28'; MUTED='#646b64'; RULE='#c8c6b7'; RED='#85452e'
def font(size,bold=False):
    return ImageFont.truetype('C:/Windows/Fonts/'+('msyhbd.ttc' if bold else 'msyh.ttc'),size)
def paste(sheet,img,box):
    rgba=Image.open(img).convert('RGBA')
    x,y,w,h=box;rgba.thumbnail((w,h),Image.Resampling.LANCZOS)
    sheet.paste(rgba,(int(x+(w-rgba.width)*.5),int(y+(h-rgba.height)*.5)),rgba)
def title(draw,main,info,w):
    draw.text((54,30),main,font=font(46,True),fill=INK)
    draw.text((w-56,64),info,font=font(21),anchor='ra',fill=MUTED)
    draw.line((54,109,w-55,109),fill=MUTED,width=2)
def write_boards(name):
    cache=Path(tempfile.gettempdir())/'fupai_model_plates'/name
    m=json.loads((cache/'measure.json').read_text('utf8'))
    short={'行旅侠客':'侠客','溪上隐士':'隐士','夜城短刀客':'短刀客'}[name]
    w,h=2620,1320;sheet=Image.new('RGB',(w,h),PAPER);d=ImageDraw.Draw(sheet)
    title(d,name+'   /   实模三视图','同一装配体  ·  正交投影  ·  厘米',w)
    px=1060*m['metre']/100; zero=157+1060*(1-m['baseline'])
    for cm in range(0,int(m['height_cm'])+1,10):
        y=round(zero-px*cm)
        d.line((86,y,2540 if cm in (0,50,100,150) else 99,y),fill=RULE,width=2 if cm==0 else 1)
        d.text((78,y),str(cm),font=font(17),anchor='rm',fill=MUTED)
    for j,(key,label) in enumerate([('front','正面'),('right','角色右侧'),('back','背面')]):
        x=103+j*828
        paste(sheet,cache/(key+'.png'),(x,157,800,1060))
        d.text((x+400,1231),label,font=font(28,True),fill=INK,anchor='ma')
    sheet.save(OUT/(short+'-实模三视图.png'),optimize=True)
    w,h=2250,790;sheet=Image.new('RGB',(w,h),PAPER);d=ImageDraw.Draw(sheet)
    title(d,name+'   /   双手装配', '同倍率近景  ·  右手道具与左手分别隔离检视',w)
    for j,(key,label) in enumerate([('Rout','右手 · 手背'),('Rin','右手 · 掌侧'),('Lout','左手 · 手背'),('Lin','左手 · 掌侧')]):
        x=22+j*552;paste(sheet,cache/(key+'.png'),(x,126,546,594))
        d.text((x+273,727),label,font=font(24),anchor='ma',fill=INK)
    sheet.save(OUT/(short+'-手部近景.png'),optimize=True)
    groups=sorted(m['parts']);cols=5;rows=(len(groups)+cols-1)//cols
    w,h=2030,154+rows*370;sheet=Image.new('RGB',(w,h),PAPER);d=ImageDraw.Draw(sheet)
    title(d,name+'   /   分件图录','各件独立放大  ·  宽 × 深 × 高（厘米，绑定姿态）',w)
    for j,k in enumerate(groups):
        col=j%cols;row=j//cols;x=43+col*390;y=136+row*370
        part=m['parts'][k]
        d.text((x+4,y),k,font=font(22,True),fill=RED)
        d.text((x+49,y),part['part'],font=font(23,True),fill=INK)
        paste(sheet,cache/('part'+k+'.png'),(x+10,y+34,361,250))
        d.text((x+187,y+294),' × '.join(f'{a:g}' for a in part['cm']),font=font(19),fill=MUTED,anchor='ma')
        d.line((x+4,y+337,x+368,y+337),fill=RULE,width=1)
    sheet.save(OUT/(short+'-分件图录.png'),optimize=True)
    return short,m
if __name__=='__main__':
    for n in sys.argv[1:]:write_boards(n)
