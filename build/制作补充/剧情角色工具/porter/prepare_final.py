from hashlib import sha256
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageOps
from scipy import ndimage
import numpy as np

out=Path("H:/FuPai-CastReview-20261204/porter")
runtime=Path("F:/音游/FuPai_47/assets/art/story/portrait_animations/porter_thanks.png")
expected="26cf3e7935ed79865e7d3833a282cbc0afd489ab0dfca5c039b1f7dfe829b8b5"
original=runtime.read_bytes()
assert sha256(original).hexdigest()==expected, "Runtime atlas changed since baseline"
backup=out/"porter_thanks.before.png"
if backup.exists():
    assert backup.read_bytes()==original
else:
    backup.write_bytes(original)
sheet=Image.open(backup).convert("RGBA")
pose=Image.open(out/"elbow.png").convert("RGBA")
assert sheet.size==(4096,512) and pose.size==(512,512)
old=np.asarray(sheet.crop((3584,0,4096,512)))
new=np.array(pose)
invisible=(new[:,:,3]==0) & (old[:,:,3]==0)
new[invisible]=old[invisible]
pose=Image.fromarray(new)
pose.save(out/"porter_thanks_final.png",compress_level=6)
changed=np.any(old!=new,axis=2)
yy,xx=np.where(changed)
print("Changed box:",(int(xx.min()),int(yy.min()),int(xx.max()+1),int(yy.max()+1)), "pixels:",len(xx))
assert np.any(changed) and not changed[:126].any() and not changed[225:].any() and not changed[:,309:].any()
assert np.all((new[changed,3]!=0) | (old[changed,3]!=0))
def components(arr):
    labels,count=ndimage.label(arr[:,:,3]>128)
    return sorted((int(n) for n in np.bincount(labels.reshape(-1))[1:] if n>3),reverse=True)
print("Ink components:",components(old),components(new))
assert len(components(new))<=len(components(old))
sheet.paste(pose,(3584,0))
path=out/"porter_thanks.corrected.png"
sheet.save(path,compress_level=6)
with Image.open(path) as output:
    assert np.array_equal(np.asarray(output)[:,:3584],np.asarray(Image.open(backup))[:,:3584])
font=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",18)
cards=Image.new("RGB",(1424,650),"#e8e2d4")
pen=ImageDraw.Draw(cards)
for n in range(8):
    im=ImageOps.mirror(sheet.crop((n*512,0,(n+1)*512,512))).resize((178,178),Image.Resampling.LANCZOS)
    cards.paste(im,(n*178,39),im)
    pen.text((n*178+8,8),f"第{n+1}格",font=font,fill="#231d18")
for row,(title,im) in enumerate([("修前",Image.fromarray(old)),("修后",pose)]):
    x=0 if row==0 else 707
    crop=ImageOps.mirror(im.crop((164,115,417,243))).resize((390,197),Image.Resampling.LANCZOS)
    cards.paste(crop,(x+312,329),crop)
    whole=ImageOps.mirror(im).resize((327,327),Image.Resampling.LANCZOS)
    cards.paste(whole,(x+20,297),whole)
    pen.text((x+38,251),title,font=font,fill="#231d18")
cards.save(out/"实机尺寸袖臂逐格对照.png")
print("Atlas checksum:",sha256(path.read_bytes()).hexdigest())

