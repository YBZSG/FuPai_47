from pathlib import Path
from PIL import Image
import numpy as np
import re, shutil, hashlib

here=Path("H:/FuPai-CastReview-20261204/porter")
source=Path("F:/音游/FuPai_47/assets/art/story/portrait_animations")
source_frames=(source/"porter_thanks.tres").read_text(encoding="utf-8")
old='  {"duration": 4.0, "texture": SubResource("Cel_6")},'
assert source_frames.count(old)==1
texture='[ext_resource type="Texture2D" path="res://assets/art/story/portrait_animations/porter_thanks.png" id="1"]'
extra='[ext_resource type="Texture2D" path="res://assets/art/story/portrait_animations/porter_thanks_opening.png" id="2"]'
assert source_frames.count(texture)==1
resources=['']
exposures=['  {"duration": 1.0, "texture": SubResource("Cel_6")},']
for index in range(3):
 resources += [f'[sub_resource type="AtlasTexture" id="Palm_{index}"]',
               'atlas = ExtResource("2")',f'region = Rect2({512*index+1}, 1, 510, 510)',
               'filter_clip = true','metadata/standing_anchor = Vector2(0.458, 0.9775)',
               'metadata/foot_x = 0.5108','']
 exposures.append(f'  {{"duration": 1.0, "texture": SubResource("Palm_{index}")}},')
new=source_frames.replace(texture,texture+"\n"+extra).replace("[resource]", "\n".join(resources)+"\n[resource]")
new=new.replace(old,"\n".join(exposures))
durations=lambda text:[float(x) for x in re.findall('"duration": \s*([0-9.]+)',text)]
assert sum(durations(source_frames))==sum(durations(new))==29
original_lengths=durations(source_frames)
proposed_lengths=durations(new)
assert original_lengths[:6]==proposed_lengths[:6] and original_lengths[-1]==proposed_lengths[-1]
atlas=Image.open(here/"porter_thanks_opening.png").convert("RGBA")
old_body=np.asarray(Image.open(here/"porter_thanks_6.png").convert("RGBA"))[298:]
for index in range(3):
 pose=np.asarray(atlas.crop((512*index,0,512*(index+1),512)))
 assert np.array_equal(pose[298:],old_body)
width=512
images=[Image.open(here/"porter_thanks_6.png").convert("RGBA"),*[atlas.crop((i*width,0,(i+1)*width,width)) for i in range(3)],
        Image.open(here/"porter_thanks_final.png").convert("RGBA")]
areas=[(133,227,212,282),(147,241,227,296),(199,238,299,278),(222,214,345,261),(279,201,396,243)]
centers=[]
for image,box in zip(images,areas,strict=True):
    rgba = np.asarray(image.crop(box))
    yy,xx=np.nonzero((rgba[:,:,3]>230)&(rgba[:,:,:3].max(2)<72))
    assert len(xx)>120
    centers.append(round(box[0]+np.median(xx),1))
assert centers==sorted(centers)
print("Palm centers, source pixels:",centers)
print("Previous exposure:",original_lengths,"New exposure:",proposed_lengths)
print("Max palm travel per step",max(np.diff(centers)), "vs",round(centers[-1]-centers[0],1))
(here/"porter_thanks.tres").write_text(new,encoding="utf-8",newline="\n")
for file in ("porter_thanks_opening.png","porter_thanks.tres"):
 print(file,hashlib.sha256((here/file).read_bytes()).hexdigest())
test_root=here/"resource_probe"
dest=test_root/"assets/art/story/portrait_animations"
dest.mkdir(parents=True,exist_ok=True)
for origin,name in [(here/"porter_thanks.corrected.png","porter_thanks.png"),(here/"porter_thanks.tres","porter_thanks.tres"),(here/"porter_thanks_opening.png","porter_thanks_opening.png")]:
 shutil.copyfile(origin,dest/name)
(test_root/"project.godot").write_text('[application]\nconfig/name="Porter transition check"\n',encoding="utf-8")

