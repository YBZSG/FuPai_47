"""Fit the child's rolled sleeves around the elbow, following the connected fabric."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from game_figures import array


def smooth(value):
    t = np.clip(value, 0., 1.)
    return t*t*(3.-2.*t)


def seat_sleeves(doc, binary):
    body = next(n for n in doc["nodes"] if n["name"].endswith("__InkPartTunic"))
    primitive = doc["meshes"][body["mesh"]]["primitives"][0]
    attrs = primitive["attributes"]
    positions = array(doc, binary, attrs["POSITION"])
    faces = array(doc, binary, primitive["indices"]).reshape(-1, 3)
    vertices, weld = np.unique(positions.round(6), axis=0, return_inverse=True)
    triangles = weld[faces]
    edges = np.vstack([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]])
    edges = np.unique(np.sort(edges, axis=1), axis=0)
    size = (len(vertices), len(vertices))
    distances = np.linalg.norm(vertices[edges[:, 1]] - vertices[edges[:, 0]], axis=1)
    graph = coo_matrix((distances, edges.T), shape=size).tocsr()

    # Below the armpit the shirt separates into a torso and two sleeves.
    low = edges[(vertices[edges, 1] < .977).all(axis=1)]
    _, islands = connected_components(coo_matrix((np.ones(len(low)), low.T), shape=size), directed=False)
    x, y = vertices[:, 0], vertices[:, 1]
    waist = islands[np.argmin(np.linalg.norm(vertices - [0., .91, -.08], axis=1))]
    chest = ((islands == waist) & (y > .88)) | ((abs(x) < .072) & (y > .97) & (y < 1.21))
    torso_dist = dijkstra(graph, directed=False, indices=np.flatnonzero(chest), min_only=True)

    joints = array(doc, binary, attrs["JOINTS_0"])
    weights = array(doc, binary, attrs["WEIGHTS_0"])
    names = [doc["nodes"][j]["name"] for j in doc["skins"][body["skin"]]["joints"]]
    fitted = np.zeros((len(positions), len(names)))
    np.add.at(fitted, (np.arange(len(positions))[:, None], joints), weights)
    initial = fitted.copy()
    torso = names.index("ClothTorso")
    ribbon = fitted[:, names.index("ClothRibbonL")] + fitted[:, names.index("ClothRibbonR")]
    shifted = positions.copy()
    height = positions[:, 1]
    for side, sign in (("L", -1.), ("R", 1.)):
        shoulder, elbow, wrist = [names.index("Cloth"+bone+side) for bone in ("Shoulder", "Elbow", "Wrist")]
        sleeve = islands[np.argmin(np.linalg.norm(vertices - [sign*.223, .82, -.01], axis=1))]
        assert sleeve != waist
        seam = ((islands == sleeve) & (y > .90)) | ((sign*x > .160) & (y > .985) & (y < 1.072))
        arm_dist = dijkstra(graph, directed=False, indices=np.flatnonzero(seam), min_only=True)
        connected = np.isfinite(arm_dist) & np.isfinite(torso_dist)
        fabric = np.zeros(len(vertices))
        fabric[connected] = smooth(.5 + (torso_dist[connected] - arm_dist[connected])/.145)
        mass = fitted[:, [shoulder, elbow, wrist, torso]].sum(axis=1)
        blend = smooth((height-.81)/.042) * smooth((1.095-height)/.114) * smooth((mass-.85)/.15)
        blend *= (sign*positions[:, 0] > .056) * (1.-smooth(ribbon/.05))
        sleeve_mass = fabric[weld]*mass
        fore = smooth((1.039-height)/.138)
        target = fitted.copy()
        target[:, wrist] = 0.
        target[:, elbow] = sleeve_mass*fore
        target[:, shoulder] = sleeve_mass*(1.-fore)
        target[:, torso] = mass-sleeve_mass
        fitted += (target-fitted)*blend[:, None]

        # Recenter the inner side of the rolled cuff and taper it into the forearm.
        correction = np.interp(height, [.82, .855, .89, .955, 1.04, 1.10], [0., .005, .014, .044, .037, 0.])
        taper = .26*smooth((height-.818)/.033)*smooth((.961-height)/.057)
        center = sign*np.interp(height, [.82, .86, .90, .955, 1.03], [.219, .207, .194, .161, .157])
        influence = blend*fabric[weld]
        shifted[:, 0] += influence*(sign*correction - taper*(positions[:, 0]-center))
        shifted[:, 2] -= influence*taper*(positions[:, 2]+.003)

    def normals(points):
        vertex_normals = np.zeros((len(vertices), 3))
        area = np.cross(points[faces[:, 1]]-points[faces[:, 0]], points[faces[:, 2]]-points[faces[:, 0]])
        for corner in range(3):
            np.add.at(vertex_normals, triangles[:, corner], area)
        return vertex_normals/np.maximum(np.linalg.norm(vertex_normals, axis=1, keepdims=True), 1.e-15)

    rotation = (normals(shifted)-normals(positions))[weld]
    normal = array(doc, binary, attrs["NORMAL"]) + rotation
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1.e-8)
    changed = np.any(abs(initial-fitted) > 1.e-6, axis=1)
    order = np.argsort(-fitted, axis=1)[:, :4]
    four = np.take_along_axis(fitted, order, axis=1)
    four /= four.sum(axis=1, keepdims=True)
    for key, values, mask in (("JOINTS_0", order, changed), ("WEIGHTS_0", four, changed),
                              ("POSITION", shifted, np.any(shifted != positions, axis=1)),
                              ("NORMAL", normal, np.any(abs(rotation) > 1.e-6, axis=1))):
        data = array(doc, binary, attrs[key])
        data[mask] = values[mask]
        accessor = doc["accessors"][attrs[key]]
        accessor["min"] = data.min(axis=0).tolist()
        accessor["max"] = data.max(axis=0).tolist()
        view = doc["bufferViews"][accessor["bufferView"]]
        assert data.nbytes == view["byteLength"]
        offset = view["byteOffset"]
        binary[offset:offset+data.nbytes] = data.tobytes()
