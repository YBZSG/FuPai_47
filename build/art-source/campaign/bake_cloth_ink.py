"""Trace broad painted folds on the game meshes' existing UV charts."""
import json
import struct
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, maximum_filter, map_coordinates

world = Path(__file__).resolve().parents[3] / "assets/world"
out = world / "cloth_ink"
out.mkdir(exist_ok=True)
size = 1024
models = {
    "stockade_guard": "campaign/stockade_guard", "captain": "campaign/captain",
    "knife": "campaign/night_swordsman", "pole": "campaign/pole",
    "porter": "campaign/porter", "child": "campaign/child",
    "rider": "hunyuan/rider", "thrower": "bridge_figures/Thrower",
    "carrier": "bridge_figures/Carrier",
}


def smooth(lo, hi, field):
    x = np.clip((field - lo) / (hi - lo), 0, 1)
    return x*x*(3-2*x)


def guard_fold_guide():
    # Draw in orthographic front/back rest views of the authored cloud mesh.
    # Soft tapered strokes indicate a few compression folds, independent of UV islands.
    source = world.parents[1] / "build/角色建模/木寨普通刀兵_API八视图/guard_surface.npz"
    with np.load(source) as body:
        xyz, uv, faces = body["xyz"], body["uv"], body["faces"]
        physical = body["src"][faces]
    chart = Image.new("I", (size, size), -1)
    draw = ImageDraw.Draw(chart)
    pixels = uv*size-.5
    for i, triangle in enumerate(np.rint(pixels[faces]).astype(int)):
        draw.polygon([tuple(p) for p in triangle], fill=i)
    owner = np.asarray(chart)
    yy, xx = np.nonzero(owner >= 0)
    ix = owner[yy,xx]
    a,b,c = pixels[faces[ix]].transpose(1,0,2)
    ab,ac = b-a,c-a
    q = np.stack((xx,yy), axis=1)-a
    det = ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
    valid = np.abs(det)>1e-5
    v = np.divide(q[:,0]*ac[:,1]-q[:,1]*ac[:,0],det,where=valid,out=np.zeros_like(det))
    w = np.divide(ab[:,0]*q[:,1]-ab[:,1]*q[:,0],det,where=valid,out=np.zeros_like(det))
    weights = np.clip(np.stack((1.-v-w,v,w),axis=1),0.,1.)
    positions = np.einsum("ij,ijk->ik", weights/weights.sum(1)[:,None], xyz[physical[ix]])
    drawings = {
        1: [ # front sleeve, waist, skirt and gathered trousers
            [(318,192),(322,208),(329,228),(325,242)],
            [(427,194),(427,211),(423,224),(422,239)],
            [(297,240),(307,241),(316,245),(321,250)],
            [(384,264),(398,268),(408,273),(414,274)],
            [(354,275),(367,274),(382,277),(392,279)],
            [(397,297),(394,306),(386,318),(380,325)],
            [(330,482),(335,489),(345,496),(353,501)],
            [(348,514),(337,517),(325,518),(317,524)],
            [(435,491),(428,497),(417,503),(410,510)],
            [(399,522),(408,520),(419,523),(429,529)],
        ],
        -1: [
            [(70,195),(77,212),(77,229),(81,238)],
            [(184,211),(178,222),(174,236),(175,243)],
            [(87,273),(100,270),(110,273),(119,275)],
            [(151,290),(150,298),(145,306),(139,315)],
            [(52,488),(59,491),(72,501),(78,506)],
            [(147,511),(165,507),(178,505),(186,501)],
        ],
    }
    result = np.zeros((size,size), np.float32)
    for side, strokes in drawings.items():
        projected_x = (375 if side == 1 else 125)-side*350*positions[:,0]
        projected_y = 650.-350*positions[:,1]
        image = Image.new("L",(510*3,690*3))
        brush = ImageDraw.Draw(image)
        for index, controls in enumerate(strokes):
            p = np.asarray(controls)
            for t in np.linspace(.008,.992,125):
                xy = (1-t)**3*p[0]+3*(1-t)**2*t*p[1]+3*(1-t)*t*t*p[2]+t**3*p[3]
                rad = (.96 if index<6 else 1.12)*3*np.sin(np.pi*t)**.66
                x,y = 3*xy
                brush.ellipse((x-rad,y-rad,x+rad,y+rad),fill=239)
        # Apply each drawing only to the visible surface at that position.
        depth = side*positions[:,2]
        px=np.rint(projected_x).astype(int);py=np.rint(projected_y).astype(int)
        front = np.full((690,510),-9.,np.float32)
        np.maximum.at(front,(py,px),depth)
        front = maximum_filter(front,size=3)
        cover = 1.-smooth(.014,.037,front[py,px]-depth)
        stroke = map_coordinates(np.asarray(image,dtype=np.float32)/255.,[3*projected_y,3*projected_x],order=1)
        result[yy,xx] = np.maximum(result[yy,xx], stroke*cover)
    nearest = distance_transform_edt(owner<0,return_indices=True,return_distances=False)
    return result[tuple(nearest)]


def bake(role, model):
    with (world / (model + ".glb")).open("rb") as handle:
        handle.seek(12)
        meta_len, _ = struct.unpack("<II", handle.read(8))
        gltf = json.loads(handle.read(meta_len))
        block_len, _ = struct.unpack("<II", handle.read(8))
        binary = handle.read(block_len)

    def vertices(index):
        a = gltf["accessors"][index]
        v = gltf["bufferViews"][a["bufferView"]]
        dtype = np.dtype({5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]])
        dims = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        return np.ndarray((a["count"], dims), dtype, binary,
                          v.get("byteOffset", 0) + a.get("byteOffset", 0),
                          (v.get("byteStride", dims*dtype.itemsize), dtype.itemsize))

    fabric = next(p for node in gltf["nodes"]
                  if "mesh" in node and node["name"].split("__")[-1] in
                  ("InkPartTunic", "FittedGarments", "CrossedJacket", "Jacket")
                  for p in gltf["meshes"][node["mesh"]]["primitives"])
    tex = gltf["materials"][fabric["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    image = gltf["images"][gltf["textures"][tex]["source"]]
    view = gltf["bufferViews"][image["bufferView"]]
    offset = view.get("byteOffset", 0)
    dye = Image.open(BytesIO(binary[offset:offset+view["byteLength"]])).convert("RGB")
    dye = np.asarray(dye.resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32)
    gray = dye @ np.array([.28, .57, .15], np.float32)
    # Only broad painted values steer the light. Grain and tiny facets never seed pen marks.
    narrow = gaussian_filter(gray, 5.)
    wide = gaussian_filter(gray, 23.)
    shade = np.clip((wide-narrow) / np.maximum(56., wide), -.30, .30)
    line = guard_fold_guide() if role == "stockade_guard" else np.zeros_like(gray)
    coverage = np.ones_like(line)
    if role in ("stockade_guard", "captain", "knife", "child", "porter"):
        # These bodies weld garments, headwear, boots and hands into one material.
        # Height is baked in the model's rest pose so the boundary follows each animation.
        pos = vertices(fabric["attributes"]["POSITION"])
        uv = vertices(fabric["attributes"]["TEXCOORD_0"]).copy()
        uv[:, 0] -= 4.
        tri = vertices(fabric["indices"]).reshape(-1, 3)
        height = pos[:, 1] / pos[:, 1].max()
        chart = Image.new("F", (size, size), -1.)
        draw = ImageDraw.Draw(chart)
        pixels = np.rint(uv * size - .5).astype(int)
        for face in tri[np.all(uv[tri, 0] >= 0., axis=1)]:
            draw.polygon([tuple(p) for p in pixels[face]], fill=float(height[face].mean()))
        chart = np.asarray(chart)
        chart = chart[tuple(distance_transform_edt(chart < 0., return_indices=True, return_distances=False))]
        coverage = smooth(.15, .21, chart)*(1.-smooth(.79, .84, chart))
        # Leave the colored scarf, tied waist cord and leather bindings in their original dye.
        red = (dye[:,:,0] - dye[:,:,1]) / np.maximum(dye[:,:,0], 20.)
        if role in ("child", "captain", "knife"):
            coverage *= 1.-smooth(.20, .35, red)
        if role == "stockade_guard":
            coverage *= 1.-smooth(.073, .16, red)*smooth(.38,.44,chart)*(1.-smooth(.59,.65,chart))
    guide = np.stack((line, .5+shade/.60, coverage), axis=2)
    Image.fromarray(np.rint(255*guide).astype(np.uint8)).save(out / (role+".png"), optimize=True)
    print(role, flush=True)


if __name__ == "__main__":
    for name, scene in models.items():
        bake(name, scene)
