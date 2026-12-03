"""Bake the neck and the open crossing of the scholar's collar into their shared atlas."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt

from game_figures import array, read_glb
from bake_hermit_bun_wrap import fabric_faces, fabric_tone

ROOT = Path(__file__).resolve().parents[3]
# The seam follows the scanned stand collar around the nape, then the pale
# overlap down to the front V. Projected in 800 x 320 cylindrical coordinates.
SEAM = [
    52,48,48,47,46,46,46,46,47,48,49,51,53,55,58,60,63,65,68,71,
    75,79,82,86,90,93,96,99,102,105,108,111,114,117,120,123,125,128,132,135,
    139,143,147,151,155,160,165,170,176,182,184,179,173,167,162,157,153,149,145,142,
    139,135,132,129,126,123,119,116,113,110,107,104,101,98,95,91,88,84,81,78,
    74,71,68,66,63,60,57,54,51,51,50,49,48,48,47,47,46,47,47,47,52,
]


def make_mask(source):
    doc, data = read_glb(source)
    size = 2048
    charts = Image.new("I", (size, size), -1)
    draw = ImageDraw.Draw(charts)
    locations, coordinates = [], []
    start = 0
    for name in ("InkPartHead", "InkPartTunic"):
        node = next(n for n in doc["nodes"] if n["name"] == name)
        prim = doc["meshes"][node["mesh"]]["primitives"][0]
        att = prim["attributes"]
        faces = array(doc,data,prim["indices"]).reshape(-1,3)
        atlas = (array(doc,data,att["TEXCOORD_0"])[faces] - [4.,0.])*size-.5
        positions = array(doc,data,att["POSITION"])[faces]
        for i, face in enumerate(np.rint(atlas).astype(int)):
            draw.polygon([tuple(pt) for pt in face], fill=start+i)
        start += len(faces)
        locations.append(positions)
        coordinates.append(atlas)
    owner = np.asarray(charts)
    row, col = np.nonzero(owner>=0)
    tri = owner[row,col]
    atlas = np.concatenate(coordinates)[tri]
    a, b, c = np.moveaxis(atlas,1,0)
    u, v = b-a, c-a
    p = np.column_stack((col,row))-a
    area = u[:,0]*v[:,1]-u[:,1]*v[:,0]
    valid = np.abs(area)>1.e-7
    t = np.divide(p[:,0]*v[:,1]-p[:,1]*v[:,0],area,out=np.full(len(area),1/3),where=valid)
    w = np.divide(u[:,0]*p[:,1]-u[:,1]*p[:,0],area,out=np.full(len(area),1/3),where=valid)
    weights = np.clip(np.stack((1.-t-w,t,w),1),0.,1.)
    weights /= weights.sum(1)[:,None]
    x, y, z = np.einsum("nki,nk->ni",np.concatenate(locations)[tri],weights).T
    arc = (np.arctan2(x,-.007-z)/(2*np.pi)+.5)*800.
    limit = 1.55 - np.interp(arc,np.arange(0.,801.,8.),SEAM)*.205/320.
    signed = y-limit
    # In this height band the tunic extends far outside the throat. Those
    # outer shoulder texels must remain cloth even when they lie above the V.
    on_tunic = tri >= len(locations[0])
    signed[on_tunic] = np.minimum(signed[on_tunic],.084-np.hypot(x[on_tunic],z[on_tunic]+.007))
    mask = np.zeros((size,size,3),dtype="uint8")
    mask[row,col,0] = np.rint(255*np.clip(.5+signed/.0014,0.,1.))
    fabric = np.zeros(len(tri),dtype=bool)
    fabric[~on_tunic] = fabric_faces(doc,data,owner)[tri[~on_tunic]]
    mask[row[fabric],col[fabric],1] = 255
    mask[row[fabric],col[fabric],2] = np.rint(255*fabric_tone(x[fabric],y[fabric],z[fabric]))
    gap, near = distance_transform_edt(owner<0,return_indices=True)
    pad = (owner<0)&(gap<=12)
    mask[pad] = mask[near[0,pad], near[1,pad]]
    return Image.fromarray(mask)


def bake(band):
    output = make_mask(ROOT/"assets/world/hunyuan/hermit.glb")
    if band:
        output.putchannel("G",Image.open(band).convert("L"))
    output.save(ROOT/"assets/art/story/face_masks/hermit_neck.png",optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--headband",type=Path)
    bake(parser.parse_args().headband)
