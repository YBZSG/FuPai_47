"""Bake exposed skin and beard fields into the cast's existing costume UVs."""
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
    collar = np.interp(x, neckline[:, 0], neckline[:, 1]) - y
    signed = collar.copy()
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
    if "collar_skin_red_fraction" in profile:
        # The V-neck exposes another layer of skin behind the rolled fabric.
        # Its dye is warmer than the linen, including in the darkest folds.
        red = rgb[:, 0] - rgb[:, 1]
        gold = rgb[:, 1] - rgb[:, 2]
        light = np.interp(y, [200., 280.], [1., 1.32])
        under_collar = np.minimum(red - rgb[:, 0] * profile["collar_skin_red_fraction"], red * light - gold)
        inner_layer = np.minimum(collar + 20., (.060 - radius) * 900.)
        signed = np.maximum(signed, np.minimum(inner_layer, under_collar * 1.8))
    if "indigo_band" in profile:
        start, end = profile["indigo_band"]
        band = (y >= start) & (y <= end)
        signed[band] = np.minimum(signed[band], 2. - (rgb[band, 2] - rgb[band, 0]))
    if "red_binding_max" in profile:
        binding = y <= profile["red_binding_max"]
        signed[binding] = np.minimum(signed[binding], 25. - (rgb[binding, 0] - rgb[binding, 1]))
    if "brown_hair_cord" in profile:
        first, last, threshold = profile["brown_hair_cord"]
        cord = (y >= first) & (y <= last)
        signed[cord] = np.minimum(signed[cord], threshold - (rgb[cord, 0] - rgb[cord, 1]))
    if "hairline" in profile:
        hairline = np.vstack((points(profile["hairline"]), [[PLATE[0], PLATE[1]], [0, PLATE[1]]]))
        signed = np.minimum(signed, painted_distance(hairline, x, y))
    return signed


def rider_cloth(rest, dye):
    x, y, z = rest.T
    r, g, b = dye.astype(float).T
    side = np.abs(x)
    def step(edge, value, width):
        return np.clip(.5 + (value - edge) / width, 0., 1.)
    # The trousers below the coat close above dark leather boots.
    trousers = step(.235, y, .01) * step(.016, (b-r)/np.maximum(r, 20.), .025)
    lower = np.minimum(trousers, step(-.832, -y, .015))
    # The central split in the hip armour exposes the front and rear of the robe.
    gap = .061 + .14 * (y - .84)
    centre = step(-gap, -side, .009)
    robe = centre * step(-1.044, -y, .009) * step(.082, (b-r)/np.maximum(r, 20.), .032)
    # The plate shoulder overlaps the upper sleeve. Keep the blues below its bottom lip.
    armhole = np.interp(y, [1.02, 1.16, 1.24, 1.32, 1.46], [.155, .135, .124, .104, .093])
    # In front and behind, the cloth rises into the gap between shoulder plate and cuirass.
    top = 1.225 + .43 * (.25-side) + .092 * step(.075, np.abs(z+.005), .045)
    cape_side = step(.09, -x, .025)
    top += .052 * cape_side
    sleeve = step(armhole, side, .014) * step(1.022, y, .009) * step(-top, -y, .030)
    sleeve *= step(.103, (b-r)/np.maximum(r, 20.), .050)
    # The right pauldron wraps from front to back. Its outer three rows
    # share the tunic UVs and dye hue, so exclude their physical footprint.
    plate_x = .091 + .75*(1.410-y)
    pauldron = step(plate_x,x,.008) * step(1.230,y,.008) * step(-.124,z,.012) * step(-.097,-z,.012)
    sleeve *= 1.-pauldron
    # A small under-collar is visible inside the V above the breastplate.
    collar_width = np.clip(.032+(y-1.39)*.62, 0., .075)
    collar = step(-collar_width, -side, .004) * step(1.368, y, .008) * step(-1.482, -y, .010) * step(-.047,-z,.012)
    # The rust woven cloak and its hanging ties have a red dye distinct from bronze and leather.
    shoulder_cloak = step(.090, -x, .012) * step(1.011, y, .010)
    shoulder_cloak *= np.maximum.reduce([step(1.146, y, .010), step(-.018, z, .013), step(.155, -x, .015)])
    sash_tails = step(-1.048, -y, .008) * step(-.153, -side, .012)
    cape = np.maximum(shoulder_cloak, sash_tails)
    cape *= step(.275,(r-g)/np.maximum(r,20.),.045)*step(.572,y,.016)*step(-1.476,-y,.010)
    return np.rint(255.*np.maximum.reduce([lower,robe,sleeve,collar,cape])).astype(np.uint8)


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

    if role == "hunyuan/rider":
        target[:] = True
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
    coverage = np.zeros((SIZE, SIZE, 3), dtype=np.uint8)
    coverage[row, col, 0] = np.rint(255 * np.clip(.5 + signed / 1.8, 0., 1.)).astype(np.uint8)
    if "beard" in profile:
        angle, y, _ = project(rest[head], profile["projection"])
        x = (angle / (2 * np.pi) + .5) * PLATE[0]
        beard = np.minimum(signed[head], painted_distance(points(profile["beard"]), x, y))
        coverage[row[head], col[head], 1] = np.rint(255 * np.clip(.5 + beard / 2., 0., 1.)).astype(np.uint8)

    if role == "hunyuan/rider":
        alpha = np.zeros((SIZE, SIZE), dtype=np.uint8)
        alpha[row, col] = rider_cloth(rest, dye[row, col])
        coverage = np.dstack((coverage, alpha))

    gap, nearest = distance_transform_edt(owners < 0, return_indices=True)
    padding = (owners < 0) & (gap <= 12)
    coverage[padding] = coverage[nearest[0, padding], nearest[1, padding]]
    coverage = maximum_filter(coverage, size=(3, 3, 1))
    if "hair_tie_mask" in profile:
        ribbon = np.asarray(Image.open(Path(__file__).with_name(profile["hair_tie_mask"])).convert("L"))
        coverage[:, :, 0] = np.minimum(coverage[:, :, 0], 255 - ribbon)
    out = ROOT / "assets/art/story/face_masks" / (role.split("/")[-1] + ".png")
    Image.fromarray(coverage).save(out, optimize=True)
    print(role, np.count_nonzero(coverage[:, :, 0] > 127), "ink texels", flush=True)


if __name__ == "__main__":
    contours = json.loads(Path(__file__).with_name("face_contours.json").read_text(encoding="utf-8-sig"))
    for role, parameters in contours.items():
        bake(role, parameters)

