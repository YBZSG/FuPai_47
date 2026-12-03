"""Add the poleman's exposed forearms between the rolled sleeves and the wrist wraps."""
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, median_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hunyuan"))
from game_figures import array, read_glb


def bake_pole_arms(glb, mask_path):
    doc, blob = read_glb(glb)
    garments = next(node for node in doc["nodes"] if node["name"] == "pole__FittedGarments")
    primitive = doc["meshes"][garments["mesh"]]["primitives"][0]
    attrs = primitive["attributes"]
    position = array(doc, blob, attrs["POSITION"])
    uv = array(doc, blob, attrs["TEXCOORD_0"]) - [4., 0.]
    faces = array(doc, blob, primitive["indices"]).reshape(-1, 3)
    mask = np.array(Image.open(mask_path).convert("L"))
    size = mask.shape[0]
    mask_uv = uv * size - .5
    pixels = np.rint(mask_uv).astype(int)
    dye_view = doc["bufferViews"][doc["images"][0]["bufferView"]]
    start = dye_view.get("byteOffset", 0)
    dye = Image.open(io.BytesIO(blob[start:start + dye_view["byteLength"]])).convert("RGB")
    dye = np.asarray(dye.resize((size, size), Image.Resampling.LANCZOS))

    # Removing the upper arm from the welded rest mesh separates both sleeves from the coat panels.
    welded, indices = np.unique(position.round(5), axis=0, return_inverse=True)
    corners = indices[faces]
    low = corners[welded[corners, 1].min(axis=1) < .95]
    edges = low[:, [0,1,1,2,2,0]].reshape(-1, 2)
    adjacency = coo_matrix((np.ones(len(edges)), edges.T), shape=(len(welded), len(welded)))
    _, labels = connected_components(adjacency, directed=False)
    angles = np.arange(0, 801, 25)
    sleeve = {
        -1: [277,271,263,258,258,258,259,260,265,271,277,285,295,305,313,326,332,337,340,342,343,344,344,342,338,335,332,328,323,316,308,297,277],
         1: [283,297,306,316,322,327,332,335,339,342,344,344,343,341,339,335,331,321,312,301,290,280,274,268,264,260,259,259,259,261,265,274,283],
    }
    wrap = np.array([370,362,355,351,350,352,356,362,369,378,388,398,409,417,425,432,440,446,446,438,427,415,404,397,392,389,386,381,382,385,383,378,370])
    for side in (-1, 1):
        wrist = np.argmax(np.where(abs(welded[:, 1] - .85) < .012, side * welded[:, 0], -999.))
        limb = np.all(labels[corners] == labels[wrist], axis=1)
        arm = welded[labels == labels[wrist]]
        heights = np.arange(.685, .961, .007)
        origins = []
        for h in heights:
            ring = arm[abs(arm[:, 1] - h) < .010]
            origins.append(np.percentile(ring[:, [0,2]], [3,97], axis=0).mean(axis=0) if len(ring) else [np.nan, np.nan])
        origins = np.array(origins)
        has_ring = np.isfinite(origins[:, 0])

        owner_image = Image.new("I", (size, size), -1)
        draw = ImageDraw.Draw(owner_image)
        for i in np.flatnonzero(limb):
            draw.polygon([tuple(p) for p in pixels[faces[i]]], fill=int(i))
        owner = np.asarray(owner_image)
        ys, xs = np.nonzero(owner >= 0)
        tri = faces[owner[ys, xs]]
        cloth_uv = mask_uv[tri]
        delta = np.column_stack([xs, ys]) - cloth_uv[:, 0]
        a, b = cloth_uv[:, 1] - cloth_uv[:, 0], cloth_uv[:, 2] - cloth_uv[:, 0]
        det = a[:, 0]*b[:, 1] - a[:, 1]*b[:, 0]
        valid = abs(det) > 1e-6
        w1 = np.divide(delta[:, 0]*b[:, 1]-delta[:, 1]*b[:, 0], det, where=valid, out=np.zeros_like(det))
        w2 = np.divide(a[:, 0]*delta[:, 1]-a[:, 1]*delta[:, 0], det, where=valid, out=np.zeros_like(det))
        weights = np.clip(np.column_stack([1.-w1-w2, w1, w2]), 0., 1.)
        weights /= weights.sum(axis=1)[:, None]
        points = np.einsum("ni,nij->nj", weights, position[tri])
        offsets = []
        for component, axis in [(0, 0), (1, 2)]:
            mid = median_filter(np.interp(heights, heights[has_ring], origins[has_ring, component]), 3)
            offsets.append(points[:,axis] - np.interp(points[:,1], heights, mid))
        angle = (np.arctan2(offsets[0], offsets[1])/(2.*np.pi) + .5) * 800.
        row = (1.04 - points[:, 1])*1500.
        from_cuff = row - np.interp(angle, angles, sleeve[side])
        from_wrap = np.interp(angle, angles, wrap if side < 0 else wrap[::-1]) - row
        near_linen = (from_cuff < 12.) & (dye[ys,xs].min(1) > 123)
        coverage = np.clip(.5 + np.minimum(from_cuff, from_wrap)/1.8, 0., 1.)
        coverage[near_linen] = 0.
        field = np.zeros_like(mask)
        field[ys, xs] = np.rint(255.*coverage).astype(np.uint8)
        gap, nearest = distance_transform_edt(owner < 0, return_indices=True)
        pad = (owner < 0) & (gap < 3.)
        field[pad] = field[nearest[0,pad], nearest[1,pad]]
        mask = np.maximum(mask, field)
    temp = mask_path.with_suffix(".forearms.png")
    Image.fromarray(mask).save(temp, optimize=True)
    temp.replace(mask_path)


if __name__ == "__main__":
    bake_pole_arms(Path(sys.argv[1]), Path(sys.argv[2]))
