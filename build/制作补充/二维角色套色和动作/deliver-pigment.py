from pathlib import Path
import os,shutil,hashlib
root=Path('F:/音游/FuPai_47')
q=Path('G:/FuPai-QA/2026-12-05-二维角色核对/pigment')
out=root/'build/符拍-角色对齐版'
review=root/'build/评审/2026-12-05_木寨小兵二维'
pairs=[(q/'package'/n,out/n) for n in ('符拍.exe','符拍.apk','符拍.apk.idsig')]
pairs += [(q/'灰绿校色前后.jpg',review/'小兵灰绿校色前后.jpg'),(q/'final-swing.mp4',review/'小兵二维挥刀-第三章实录.mp4')]
local=[]
def digest(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
for src,dest in pairs:
    temp=dest.with_name(dest.name+'.pigment-new')
    shutil.copyfile(src,temp)
    assert digest(temp)==digest(src),dest
    local.append((temp,dest))
for temp,dest in local:
    os.replace(temp,dest)
    print('Verified',dest.name,dest.stat().st_size)
