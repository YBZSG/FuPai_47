from pathlib import Path
import numpy as np
from PIL import Image
out=Path(__file__).resolve().parent
src=np.asarray(Image.open(out.parent/'costume-study.png').convert('L')).astype(np.float32)/255
u,v=np.meshgrid(np.linspace(0,1,160),np.linspace(0,1,90))
a=np.deg2rad(-161+121*u);r=98+151*v
x=(980+(450+r*np.cos(a))/2).astype(int);y=(160+(302+r*np.sin(a))/2).astype(int)
np.save(out/'fan-paint.npy',src[y,x])
