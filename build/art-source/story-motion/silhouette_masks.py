"""Bake the cast's hair, facial hair and exposed skin into flat ink masks."""
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, map_coordinates, maximum_filter
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "build/art-source/hunyuan"))
from game_figures import array, read_glb

SIZE = 2048
PLATE = (800, 320)
OUTPUT = ROOT / "assets/art/story/silhouette_masks"


def points(line):
    return np.array([tuple(map(int, point.split(","))) for point in line.split()])


def project(position, frame):
    top, bottom, axis_x, axis_z = frame
    x, y, z = position.T
    x, z = x - axis_x, axis_z - z
    angle = np.arctan2(x, z)
    return angle, (top - y) * PLATE[1] / (top - bottom), np.hypot(x, z)


def painted_distance(vertices, x, y):
    plate = Image.new("1", PLATE)
    ImageDraw.Draw(plate).polygon([tuple(point) for point in vertices], fill=1)
    region = np.tile(np.asarray(plate), (1, 3))
    distance = distance_transform_edt(region) - distance_transform_edt(~region)
    return map_coordinates(distance, [y, x + PLATE[0]], order=1, mode="constant", cval=-50.)


def contour_distance(position, profile, colors):
    angle, y, radius = project(position, profile["projection"])
    x = (angle / (2 * np.pi) + .5) * PLATE[0]
    if "helmet_opening" in profile:
        signed = painted_distance(points(profile["helmet_opening"]), x, y)
        signed[radius > .165] = -50.
        return signed

    neckline = points(profile["neckline"])
    signed = np.interp(x, neckline[:, 0], neckline[:, 1]) - y
    # The collars and bands share triangles with the hair and skin. Refine the
    # painted neckline near the trace and use the original indigo to keep the band.
    rgb = colors.astype(float)
    edge = np.abs(signed) < 10.
    features = np.column_stack((np.sin(angle)*115., np.cos(angle)*115., y, radius*380., rgb*1.8))
    distances = []
    for sign in (1., -1.):
        seed = (signed*sign >= 6.) & (signed*sign < 24.)
        distances.append(cKDTree(features[seed]).query(features[edge])[0])
    signed[edge] = .72*signed[edge] + .72*(distances[1] - distances[0])
    if "indigo_band" in profile:
        start, end = profile["indigo_band"]
        band = (y >= start) & (y <= end)
        signed[band] = np.minimum(signed[band], 2. - (rgb[band, 2] - rgb[band, 0]))
    if "red_binding_max" in profile:
        binding = y <= profile["red_binding_max"]
        signed[binding] = np.minimum(signed[binding], 25. - (rgb[binding, 0] - rgb[binding, 1]))
    return signed


def bake(role, profile):
    doc, data = read_glb(ROOT / "assets/world" / (role + ".glb"))
    tunic = next(n for n in doc["nodes"] if n["name"].endswith("InkPartTunic"))
    surface = doc["meshes"][tunic["mesh"]]["primitives"][0]
    attrs = surface["attributes"]
    position = array(doc, data, attrs["POSITION"])
    uv = array(doc, data, attrs["TEXCOORD_0"])
    faces = array(doc, data, surface["indices"]).reshape(-1, 3)
    faces = faces[uv[faces, 0].min(1) > 3.95]
    texels = (uv - [4., 0.]) * SIZE - .5
    material = doc["materials"][surface["material"]]["pbrMetallicRoughness"]
    image_id = doc["textures"][material["baseColorTexture"]["index"]]["source"]
    view = doc["bufferViews"][doc["images"][image_id]["bufferView"]]
    start = view.get("byteOffset", 0)
    dye = Image.open(io.BytesIO(data[start:start + view["byteLength"]])).convert("RGB")
    dye = np.asarray(dye.resize((SIZE, SIZE), Image.Resampling.LANCZOS))

    islands = Image.new("I", (SIZE, SIZE), -1)
    draw = ImageDraw.Draw(islands)
    pixels = np.rint(texels).astype(int)
    for index, corners in enumerate(pixels[faces]):
        draw.polygon([tuple(point) for point in corners], fill=index)
    owners = np.asarray(islands)
    target = position[faces, 1].max(1) > profile["projection"][1] - .015
    forearms = profile.get("forearms")
    arm_weights = {}
    if forearms:
        warm_cuff = "skin_red_green" in forearms
        if warm_cuff:
            target |= (position[faces, 1].max(1) > forearms["projection"][0] - .20) & (position[faces, 1].min(1) < forearms["projection"][0])
        joints = array(doc, data, attrs["JOINTS_0"])
        weights = array(doc, data, attrs["WEIGHTS_0"])
        bones = [doc["nodes"][i]["name"] for i in doc["skins"][tunic["skin"]]["joints"]]
        for side in ("L", "R"):
            arm = [bones.index("Cloth" + joint + side) for joint in ("Shoulder", "Elbow", "Wrist")]
            share = (weights * np.isin(joints, arm)).sum(1)
            arm_weights[side] = share
            target |= (share[faces].max(1) > .5) & (position[faces, 1].min(1) < forearms["projection"][0])

    row, col = np.nonzero((owners >= 0) & target[owners])
    triangles = faces[owners[row, col]]
    a, b, c = np.moveaxis(texels[triangles], 1, 0)
    ab, ac = b - a, c - a
    delta = np.column_stack((col, row)) - a
    denom = ab[:, 0] * ac[:, 1] - ab[:, 1] * ac[:, 0]
    # Rasterized slivers may cover a texel even when their UV area is zero.
    valid = np.abs(denom) > 1.e-7
    u = np.divide(delta[:, 0] * ac[:, 1] - delta[:, 1] * ac[:, 0], denom, where=valid, out=np.full(len(a), 1 / 3))
    v = np.divide(ab[:, 0] * delta[:, 1] - ab[:, 1] * delta[:, 0], denom, where=valid, out=np.full(len(a), 1 / 3))
    barycentric = np.clip(np.column_stack((1 - u - v, u, v)), 0., 1.)
    barycentric /= barycentric.sum(1, keepdims=True)
    rest = np.einsum("nij,ni->nj", position[triangles], barycentric)

    signed = np.full(len(row), -50.)
    head = rest[:, 1] > profile["projection"][1] - .015
    signed[head] = contour_distance(rest[head], profile, dye[row[head], col[head]])
    if forearms:
        top, bottom, center_x, center_z = forearms["projection"]
        near_cuff = np.zeros(len(rest), dtype=bool)
        if warm_cuff:
            rgb = dye[row, col].astype(int)
            # The boatman's cuff shares some skin vertices with the jacket.
            # At that join, use the warm dye below the traced cloth edge.
            near_cuff = (rest[:, 1] > top - .20) & (rgb[:, 0] - rgb[:, 1] > forearms["skin_red_green"])
        for side, sign, key in (("L", -1, "left"), ("R", 1, "right")):
            share = (arm_weights[side][triangles] * barycentric).sum(1)
            arm = ((share > .60) | near_cuff) & (rest[:, 1] < top)
            angle, y, radius = project(rest[arm], [top, bottom, sign*center_x, center_z])
            x = (angle / (2 * np.pi) + .5) * PLATE[0]
            cuff = points(forearms[key])
            cut = y - np.interp(x, cuff[:, 0], cuff[:, 1])
            # A cuff is traced on the posed arm plate. Reject the nearby torso
            # pixels that share its projection but never reach the sleeve.
            cut[radius > .090] = -50.
            signed[arm] = np.maximum(signed[arm], cut)
    coverage = np.zeros((SIZE, SIZE), dtype=np.uint8)
    coverage[row, col] = np.rint(255 * np.clip(.5 + signed / 1.8, 0., 1.)).astype(np.uint8)

    gap, nearest = distance_transform_edt(owners < 0, return_indices=True)
    padding = (owners < 0) & (gap <= 12)
    coverage[padding] = coverage[nearest[0, padding], nearest[1, padding]]
    coverage = maximum_filter(coverage, size=3)
    out = OUTPUT / (role.split("/")[-1] + ".png")
    Image.fromarray(coverage).save(out, optimize=True)
    print(role, np.count_nonzero(coverage > 127), "ink texels", flush=True)


def bake_poleman():
    sys.path.insert(0, str(ROOT / "build/art-source/campaign"))
    from fit_pole_person import SOURCE, dyes, face_mask

    doc, data = read_glb(SOURCE)
    part = doc["meshes"][0]["primitives"][0]
    attrs = part["attributes"]
    raw = array(doc, data, attrs["POSITION"]) * [-1., 1., -1.] / 1.83
    uv = array(doc, data, attrs["TEXCOORD_0"])
    faces = array(doc, data, part["indices"]).reshape(-1, 3)
    dye, _ = dyes(doc, data, uv, faces, raw)
    face_mask(dye, uv, faces, raw).save(OUTPUT / "pole.png")


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    contours = json.loads(Path(__file__).with_name("silhouette_contours.json").read_text(encoding="utf-8"))
    for role, parameters in contours.items():
        bake(role, parameters)
    bake_poleman()
