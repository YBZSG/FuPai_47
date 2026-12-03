"""Measure the underarm opening directly on a welded, Y-up garment hull."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

def arm_connections(vertices, faces, shoulder, elbow, wrist):
    edges = np.unique(np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0)
    a, b = edges.T
    links = coo_matrix((np.ones(2 * len(a)), (np.r_[a, b], np.r_[b, a])),
                       shape=(len(vertices), len(vertices))).tocsr()
    # A wrist seed is picked by distance to the anatomical joint, then restricted
    # to its connected component. It never jumps to the nearby torso shell.
    y = vertices[:, 1]
    sides = {}
    for side in ('L', 'R'):
        s, e, w = (np.asarray(x[side]) for x in (shoulder, elbow, wrist))
        length = np.linalg.norm(s - e)
        wrist_seed = int(np.argmin(np.linalg.norm(vertices - w, axis=1)))
        centre = .5 * (np.asarray(elbow["L"]) + np.asarray(elbow["R"]))
        centre[1] = e[1] - .32 * length
        core_seed = int(np.argmin(np.linalg.norm(vertices - centre, axis=1)))
        def disconnected(height):
            used = y <= height
            mapping = np.flatnonzero(used)
            labels = connected_components(links[used][:, used], directed=False)[1]
            arm_label, body_label = labels[np.searchsorted(mapping, [wrist_seed, core_seed])]
            return arm_label != body_label, mapping[labels == arm_label]
        lower = max(y[wrist_seed], y[core_seed]) + .001 * length
        upper = s[1] + .2 * length
        separate, _ = disconnected(lower)
        if not separate:
            raise ValueError(f"{side}: wrist and torso already share a surface below the elbow. Inspect the source arms.")
        through_shoulder, branch = disconnected(upper)
        if through_shoulder:
            split = upper
        else:
            for _ in range(10):
                middle = .5 * (lower + upper)
                distinct, _ = disconnected(middle)
                if distinct:
                    lower = middle
                else:
                    upper = middle
            split = lower
            _, branch = disconnected(split)
        sides[side] = dict(height=float(split), separate_at_shoulder=bool(through_shoulder),
                           arm_vertices=branch, wrist_seed=wrist_seed, torso_seed=core_seed)
    return sides

