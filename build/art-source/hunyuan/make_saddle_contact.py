"""Bake the mounted coat's radial contact surface from the equipped horse mesh."""
from pathlib import Path

import numpy as np
from PIL import Image

from game_figures import array, read_glb

root = Path(__file__).resolve().parents[3]
world = root / "assets/world"
model, blob = read_glb(world / "campaign/harbour_horse.glb")
body = next(node for node in model["nodes"] if node["name"] == "horse__HorseBody")
surface = next(node for node in model["nodes"] if node["name"] == "horse__InkPartTunic")
primitive = model["meshes"][surface["mesh"]]["primitives"][0]
points = array(model, blob, primitive["attributes"]["POSITION"]) - body["translation"]
triangles = points[array(model, blob, primitive["indices"]).reshape(-1, 3)]

# The rider only contacts the upper barrel and saddle. Sample horizontal angle
# around the dorsal axis at each longitudinal station, in HorseBody coordinates.
width, height = 160, 112
angles = ((np.arange(width) + .5) / width - .5) * 4.2
directions = np.stack((np.sin(angles), np.cos(angles)), axis=1)
radii = np.zeros((height, width))


def cross(a, b):
    return a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]


for row in range(height):
    z = -.53 + (row + .5) / height * 1.02
    active = triangles[(triangles[:, :, 2].min(1) < z) & (triangles[:, :, 2].max(1) >= z)]
    ends = np.roll(active, -1, axis=1)
    tri, edge = np.nonzero((active[:, :, 2] < z) != (ends[:, :, 2] < z))
    a, b = active[tri, edge], ends[tri, edge]
    fraction = (z - a[:, 2]) / (b[:, 2] - a[:, 2])
    sections = (a[:, :2] + fraction[:, None] * (b[:, :2] - a[:, :2])).reshape(-1, 2, 2)
    origin = sections[:, 0] - [0., -.10]
    span = sections[:, 1] - sections[:, 0]
    denom = cross(directions[:, None], span)
    with np.errstate(divide="ignore", invalid="ignore"):
        distance = cross(origin, span) / denom
        segment = cross(origin, directions[:, None]) / denom
    hits = (segment >= 0.) & (segment <= 1.) & (distance >= 0.)
    radii[row] = np.where(hits, distance, 0.).max(axis=1)

image = np.rint(np.clip(radii / .85, 0., 1.) * 255.).astype(np.uint8)
Image.fromarray(image).save(world / "hunyuan/rider_saddle_contact.png")
