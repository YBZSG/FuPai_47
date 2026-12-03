"""Locate the raised cloth windings and their hanging ends on the scholar's UV atlas."""
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from game_figures import array


# One interior texel per UV island of the two windings on the 2K author atlas.
# These islands end at the mesh seams against the bun and scalp, including
# the portion hidden by the hairpin in the front and profile references.
WRAP_TEXELS = [
    (703, 1929), (1333, 1409), (789, 153), (951, 1573), (1737, 1593),
    (471, 1374), (1439, 1263), (155, 1668), (1074, 1131), (514, 832),
    (80, 1465), (1677, 558), (1848, 1604), (1164, 754), (1434, 1928),
    (954, 914), (819, 1628), (325, 967), (368, 36), (824, 411), (1030, 376),
]


def fabric_faces(doc, data, atlas_owner):
    head = next(mesh for mesh in doc["meshes"] if mesh["name"] == "InkPartHead")
    prim = head["primitives"][0]
    attrs = prim["attributes"]
    faces = array(doc, data, prim["indices"]).reshape(-1, 3)
    position = array(doc, data, attrs["POSITION"])
    uv = array(doc, data, attrs["TEXCOORD_0"])
    cloth_uv = array(doc, data, attrs["TEXCOORD_1"])
    vertices, welded = np.unique(np.column_stack((position, uv)).round(5), axis=0, return_inverse=True)
    edges = welded[faces[:, [0, 1, 1, 2, 2, 0]]].reshape(-1, 2)
    graph = coo_matrix((np.ones(len(edges)), edges.T), shape=(len(vertices), len(vertices)))
    _, chart = connected_components(graph, directed=False)
    face_chart = chart[welded[faces[:, 0]]]
    col, row = np.asarray(WRAP_TEXELS).T
    seeds = atlas_owner[row, col]
    if np.any((seeds < 0) | (seeds >= len(faces))):
        raise ValueError("The wrap selection no longer falls inside the scholar's head atlas.")
    wrap = np.unique(face_chart[seeds])
    if len(wrap) != len(WRAP_TEXELS):
        raise ValueError("The scholar's wrap UV islands have changed.")
    # The free ends already carry cloth simulation coordinates. Follow their
    # UV islands up to the pinned knot where the motion weights reach zero.
    ribbon = face_chart[(cloth_uv[faces, 1] > 1.).any(axis=1)]
    return np.isin(face_chart, np.union1d(wrap, ribbon))


def fabric_tone(x, y, z):
    # The valley between the two windings, sampled from radial mesh sections.
    # It rises toward the forehead and disappears into the knot at the nape.
    angle = np.abs(np.degrees(np.arctan2(x, .035 - z)))
    valley = np.interp(angle, np.arange(0, 181, 15), [
        1.7108, 1.7095, 1.7076, 1.7049, 1.7013, 1.6979, 1.6948,
        1.6916, 1.6885, 1.6855, 1.6835, 1.6820, 1.6818,
    ])
    offset = y - valley
    overlap = np.clip((158. - angle) / 28., 0., 1.)
    lower_turn = np.clip(.5 - offset / .0035, 0., 1.)
    tone = .32 + overlap * (.26 * lower_turn - .13 - .17 * np.exp(-(offset / .0014) ** 2))
    free_end = np.clip((1.680 - y) / .018, 0., 1.)
    return tone + (1. - tone) * free_end


def bake(source, output):
    from bake_hermit_neck import make_mask

    make_mask(source).getchannel("G").save(output)


if __name__ == "__main__":
    bake(Path(sys.argv[1]), Path(sys.argv[2]))
