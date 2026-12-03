"""Bake the traveler's art-directed lighting normals and contact shadows into his atlas."""
import json
from io import BytesIO
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ASSETS = Path(__file__).resolve().parents[2] / "assets" / "world" / "traveler_rig"
SIZE = 1024
FIELDS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
TYPES = {5123: np.dtype("<u2"), 5125: np.dtype("<u4"), 5126: np.dtype("<f4")}


def unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=1, keepdims=True), 1e-8)


def smooth(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def paint_fields(name, position, normal, tangent, triangles):
    x, y, z = position.T
    underside = 1 - smooth(-0.56, 0.18, normal[:, 1])
    strength = np.zeros(len(position))
    shadow = np.zeros(len(position))

    if name == "part_14":  # The whole woven hat, including the inner brim.
        brim = smooth(0.063, 0.099, np.hypot(x + 0.006, z))
        shadow = underside * (0.44 + 0.33 * brim)
        target = unit(normal + np.outer(brim * underside * 0.42, [0, -1, 0]))
    elif name in {"part_8", "part_13"}:  # Coat, hanging skirt panels and upper sleeves.
        arm = np.abs(x + 0.01)
        sleeve = smooth(0.074, 0.129, arm)
        shoulder = smooth(0.76, 0.88, y)
        armpit = np.linalg.norm(np.stack([
            (arm - 0.104) / 0.081, (y - 0.791) / 0.104, (z - 0.01) / 0.084,
        ], axis=1), axis=1)
        waist = smooth(0.45, 0.54, y) * (1 - smooth(0.62, 0.69, y))
        inside_hem = (1 - smooth(0.30, 0.50, y)) * underside
        shadow = np.maximum.reduce([
            0.65 * (1 - smooth(0.32, 1.0, armpit)) * (0.31 + 0.69 * underside),
            0.40 * waist * underside,
            0.28 * inside_hem,
        ])
        strength = 0.24 + 0.41 * np.maximum(sleeve * shoulder, 1 - smooth(0.53, 0.79, y))
        # Average only nearby, similarly facing vertices, retaining deliberate seams.
        welded = np.round(np.column_stack((position, normal * 0.018)), 5)
        _, first, ids = np.unique(welded, axis=0, return_index=True, return_inverse=True)
        corners = ids[triangles]
        forward = corners[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
        links = np.unique(np.concatenate((forward, forward[:, ::-1])), axis=0)
        a, b = links.T
        facing = np.maximum(0, np.sum(normal[first[a]] * normal[first[b]], axis=1))
        weight = facing ** 3
        count = np.zeros(len(first))
        np.add.at(count, a, weight)
        broad = normal[first].copy()
        for _ in range(4):
            joined = broad.copy()
            np.add.at(joined, a, broad[b] * weight[:, None])
            broad = unit((broad + joined / (1 + count[:, None])) * 0.5)
        target = unit(normal + (broad[ids] - normal) * strength[:, None])
    else:
        target = normal

    tangent_xyz = unit(tangent[:, :3] - np.sum(tangent[:, :3] * normal, axis=1)[:, None] * normal)
    bitangent = np.cross(normal, tangent_xyz) * tangent[:, 3, None]
    outward = np.maximum(0.8, np.sum(target * normal, axis=1))
    slope = np.column_stack((np.sum(target * tangent_xyz, axis=1), np.sum(target * bitangent, axis=1)))
    slope = np.clip(slope / outward[:, None], -0.52, 0.52)
    coat = np.full(len(position), 255.0 if name in {"part_8", "part_13"} else 0.0)
    if name == "part_13":
        # The black sash shares this shell with the gray coat. Locate its
        # crossing folds around the entire waist in the rest pose.
        waist = smooth(0.49, 0.555, y) * (1 - smooth(0.751, 0.800, y))
        waist *= 1 - smooth(0.121, 0.173, np.abs(x + 0.003))
        coat -= 127 * waist
    return np.column_stack((128 + 127 * slope, 255 * shadow, coat))


def rasterize(atlas, filled, uv, triangles, fields):
    points = uv * SIZE - 0.5
    for face in triangles:
        a, b, c = points[face]
        limits = np.asarray([a, b, c])
        x0, y0 = np.maximum(0, np.ceil(limits.min(axis=0)).astype(int))
        x1, y1 = np.minimum(SIZE - 1, np.floor(limits.max(axis=0)).astype(int))
        if x1 < x0 or y1 < y0:
            continue
        u, v = b - a, c - a
        det = u[0] * v[1] - u[1] * v[0]
        if abs(det) < 1e-8:
            continue
        ys, xs = np.ogrid[y0:y1 + 1, x0:x1 + 1]
        qx, qy = xs - a[0], ys - a[1]
        wa = (qx * v[1] - qy * v[0]) / det
        wb = (u[0] * qy - u[1] * qx) / det
        hit = (wa >= -1e-5) & (wb >= -1e-5) & (wa + wb <= 1 + 1e-5)
        raster = fields[face[0]] + wa[..., None] * (fields[face[1]] - fields[face[0]]) + wb[..., None] * (fields[face[2]] - fields[face[0]])
        atlas[y0:y1 + 1, x0:x1 + 1][hit] = np.clip(np.rint(raster[hit]), 0, 255).astype(np.uint8)
        filled[y0:y1 + 1, x0:x1 + 1][hit] = True


def bleed_texels(atlas, filled):
    for _ in range(4):
        source = filled.copy()
        for dy, dx in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)]:
            ymin, ymax = max(0, -dy), min(SIZE, SIZE - dy)
            xmin, xmax = max(0, -dx), min(SIZE, SIZE - dx)
            src = np.s_[ymin:ymax, xmin:xmax]
            dest = np.s_[ymin + dy:ymax + dy, xmin + dx:xmax + dx]
            extend = source[src] & ~filled[dest]
            atlas[dest][extend] = atlas[src][extend]
            filled[dest][extend] = True


def bake():
    with (ASSETS / "Traveler.glb").open("rb") as model:
        model.read(12)
        metadata_size, _ = struct.unpack("<II", model.read(8))
        gltf = json.loads(model.read(metadata_size))
        binary_size, _ = struct.unpack("<II", model.read(8))
        binary = model.read(binary_size)

    def data(index):
        acc = gltf["accessors"][index]
        view = gltf["bufferViews"][acc["bufferView"]]
        dtype = TYPES[acc["componentType"]]
        width = FIELDS[acc["type"]]
        return np.ndarray((acc["count"], width), dtype, buffer=binary,
                          offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                          strides=(view.get("byteStride", width * dtype.itemsize), dtype.itemsize))

    atlas = np.empty((SIZE, SIZE, 4), np.uint8)
    atlas[:] = (128, 128, 0, 0)
    filled = np.zeros((SIZE, SIZE), bool)
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        for primitive in gltf["meshes"][node["mesh"]]["primitives"]:
            attrs = primitive["attributes"]
            triangles = data(primitive["indices"]).reshape(-1, 3)
            fields = paint_fields(node["name"], data(attrs["POSITION"]), unit(data(attrs["NORMAL"])),
                                  data(attrs["TANGENT"]), triangles)
            rasterize(atlas, filled, data(attrs["TEXCOORD_0"]), triangles, fields)
    bleed_texels(atlas, filled)

    # The albedo already contains the cut of the cloth. Pick out its darkest
    # narrow seams and folds, and store the strokes in the same atlas as the UVs.
    texture = gltf["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    image = gltf["images"][gltf["textures"][texture]["source"]]
    view = gltf["bufferViews"][image["bufferView"]]
    start = view.get("byteOffset", 0)
    albedo = Image.open(BytesIO(binary[start:start + view["byteLength"]]))
    gray = albedo.convert("L").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    paper = np.asarray(gray.filter(ImageFilter.GaussianBlur(4.0)), dtype=float)
    crease = np.asarray(gray.filter(ImageFilter.GaussianBlur(0.8)), dtype=float)
    strokes = smooth(4.5, 19.0, paper - crease) * smooth(42, 94, paper)
    coat = atlas[:, :, 3] > 0
    waist = np.clip((255.0 - atlas[:, :, 3]) / 127, 0, 1)
    cloth_value = smooth(80, 111, np.asarray(gray, dtype=float))
    # Use the painted dye to distinguish the black sash from nearby gray
    # folds. Leave the sash and its red cord to the original garment colors.
    coverage = 1 - waist * (1 - cloth_value)
    # Low alpha marks coat coverage. Stronger values add the baked ink lines.
    atlas[:, :, 3] = np.where(coat, np.rint(coverage * (48 + 202 * strokes)), 0).astype(np.uint8)
    Image.fromarray(atlas).save(ASSETS / "ink-shading.png", optimize=True)


if __name__ == "__main__":
    bake()
