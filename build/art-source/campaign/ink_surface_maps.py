"""Deterministic periodic relief, metres interpreted in the material, not in base color."""
from pathlib import Path
import numpy as np
from PIL import Image
N=256
OUT=Path(__file__).resolve().parents[3]/'assets/art/campaign/normals'
OUT.mkdir(parents=True,exist_ok=True)
x,y=np.meshgrid(np.arange(N)/N,np.arange(N)/N)
T=2*np.pi
def wave(a,b,phase=0.): return np.sin(T*(a*x+b*y)+phase)
def norm(name,h):
    a=(np.roll(h,-1,1)-np.roll(h,1,1))*N*.5
    b=(np.roll(h,-1,0)-np.roll(h,1,0))*N*.5
    n=np.stack([-a,b,np.ones_like(h)],axis=2)
    n/=np.linalg.norm(n,axis=2,keepdims=True)
    Image.fromarray(np.rint(np.clip(n*.5+.5,0.,1.)*255).astype(np.uint8)).save(OUT/f'{name}.png')
# One minor relief layer; primary silhouettes, tile lips and cracks must be geometry.
fibre=wave(0,7,.12+wave(1,0)*.32)+.33*wave(1,19,.5+wave(2,0)*.21)
norm('wood_fibre',.0047*fibre+.0017*wave(3,4,.6))
norm('plaster',.0013*wave(3,4,.37+.9*wave(1,1))+.0009*wave(9,-6,.75+.5*wave(2,1))+.0007*wave(17,21,1.1)+.0004*wave(33,-15))
valley=np.exp(-((np.cos(T*(4*x+.10*wave(0,2)))-1.)/.22)**2)
overlap=np.exp(-((np.cos(T*(5*y+.06*wave(3,0)))-1.)/.27)**2)
norm('fired_tile',-.0060*valley-.0039*overlap+.0019*wave(7,8,.8))
seam_y=np.exp(-((np.cos(T*4*y)-1.)/.21)**2)
seam_x=np.exp(-((np.cos(T*(3*x+.22*wave(0,2)))-1.)/.24)**2)
norm('dressed_stone',-.0062*seam_y-.0046*seam_x+.0016*wave(11,10,.4)+.0009*wave(19,-13,1.))
seams = np.exp(-((np.cos(T*(5*y+.16*wave(1,0)+.045*wave(4,3)))-1.)/.14)**2)
norm('creek_shale',-.0058*seams+.0018*wave(3,13,.2)+.00095*wave(14,-19,1.2))
