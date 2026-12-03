"""Bake the ink silhouette to the cloud eight-view guard's final UV layout."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, median_filter, gaussian_filter, gaussian_filter1d
from scipy.optimize import minimize
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

work = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent
surface = np.load(work / "guard_surface.npz")
positions = surface["xyz"]
uv = surface["uv"]
faces = surface["faces"]
corners = surface["src"][faces]
dye = np.asarray(Image.open(work / "guard_dye.jpg").convert("RGB"))
size = dye.shape[0]
height = np.ptp(positions[:, 1])
top = positions[:, 1].max()

# Rasterize the whole chart so padding cannot jump into neighbouring clothing islands.
owner_image = Image.new("I", (size, size), -1)
draw = ImageDraw.Draw(owner_image)
pixels = np.rint(uv * size - .5).astype(int)
for face_id, face in enumerate(faces):
    draw.polygon([tuple(point) for point in pixels[face]], fill=face_id)
owner = np.asarray(owner_image)
occupied = owner >= 0
upper = positions[corners, 1].max(axis=1) > top - height * .24
# Under both sleeves the welded cloud mesh has three separate surfaces: two arms and the clothed torso.
cut = corners[positions[corners, 1].min(axis=1) < 1.132]
edges = cut[:, [0,1, 1,2, 2,0]].reshape(-1, 2)
graph = coo_matrix((np.ones(len(edges)), edges.T), shape=(len(positions), len(positions)))
_, labels = connected_components(graph, directed=False)
limbs = np.zeros(len(faces), dtype=np.int8)
for side in (-1, 1):
    wrist_group = labels[np.argmax(side * positions[:, 0])]
    limbs[np.all(labels[corners] == wrist_group, axis=1)] = side
ys, xs = np.nonzero(occupied & (upper | (limbs != 0))[owner])
selected = owner[ys, xs]
triangle_uv = uv[faces[selected]] * size - .5
point = np.column_stack((xs, ys)) - triangle_uv[:, 0]
a = triangle_uv[:, 1] - triangle_uv[:, 0]
b = triangle_uv[:, 2] - triangle_uv[:, 0]
det = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
valid = np.abs(det) > 1e-6
w1 = np.divide(point[:, 0]*b[:, 1]-point[:, 1]*b[:, 0], det, out=np.zeros_like(det), where=valid)
w2 = np.divide(a[:, 0]*point[:, 1]-a[:, 1]*point[:, 0], det, out=np.zeros_like(det), where=valid)
weights = np.clip(np.column_stack((1.-w1-w2, w1, w2)), 0., 1.)
weights /= weights.sum(axis=1)[:, None]
points = np.einsum("ni,nij->nj", weights, positions[corners[selected]])
head_height = (positions[:, 1] - positions[:, 1].min()) / height
temples = positions[(head_height > .895) & (head_height < .943)]
center = np.percentile(temples[:, [0, 2]], [3, 97], axis=0).mean(axis=0)
azimuth = np.arctan2(points[:, 0] - center[0], points[:, 2] - center[1]) / (2.*np.pi) + .5
down = (top - points[:, 1]) / height

# Trace the neckline in cylindrical surface coordinates: nape to left jaw, front V and right jaw.
arc = np.arange(0, 801, 16) / 800.
collar = np.array([
    207,208,210,212,210,212,212,212,214,216,219,222,226,230,235,240,245,
    251,257,263,270,278,287,297,308,317,308,297,287,278,271,263,257,251,
    245,239,234,230,226,222,219,215,214,211,209,208,207,207,207,208,207,
]) / 1500.
distance = np.interp(azimuth, arc, collar) - down
# The final dye has a cool-green shirt and warmer neck. Refine the line within the traced seam only.
colour = dye[ys, xs].astype(float)
warmth = colour[:, 0] - colour[:, 1]
distance += np.clip((warmth + 5.) * .00012, -.0018, .0018) * np.clip(1.-abs(distance)/.004, 0., 1.)
mask = np.zeros((size, size), dtype=np.uint8)
mask[ys, xs] = np.rint(255. * np.clip(.5 + distance/.0022, 0., 1.)).astype(np.uint8)
# Each line follows the lower edge of the rolled sleeve around the actual arm, including its inner wall.
cuff_curves = {
    -1: [243,240,236,232,227,224,220,217,216,216,217,217,216,212,205,201,198,198,
         199,200,200,200,204,203,209,212,216,224,235,243,247,248,249,248,249,250,
         251,252,252,251,252,253,253,253,253,252,252,250,248,246,243],
     1: [243,245,248,249,251,253,253,253,254,253,252,251,250,250,249,248,249,249,
         250,250,248,244,237,222,215,212,208,206,204,200,198,198,199,199,198,201,
         205,214,216,215,216,217,217,218,221,224,228,233,237,240,243],
}
blurred_dye = gaussian_filter(dye.astype(np.float32), sigma=(1.3,1.3,0.))
for side, curve in cuff_curves.items():
    limb_positions = positions[np.unique(corners[limbs == side])]
    levels = np.arange(.73, 1.151, .01)
    origins = []
    for level in levels:
        ring = limb_positions[np.abs(limb_positions[:, 1] - level) < .014]
        origins.append(np.percentile(ring[:, [0,2]], [3,97], axis=0).mean(axis=0) if len(ring) else [np.nan, np.nan])
    origins = np.array(origins)
    valid_levels = np.isfinite(origins[:, 0])
    use = limbs[selected] == side
    verts = points[use]
    offsets = []
    for axis, coord in [(0, 0), (1, 2)]:
        line = np.interp(levels, levels[valid_levels], origins[valid_levels, axis])
        centerline = median_filter(line, size=3)
        offsets.append(verts[:, coord] - np.interp(verts[:, 1], levels, centerline))
    angle = np.arctan2(offsets[0], offsets[1]) / (2.*np.pi) + .5
    cuff_height = 1.31 - np.interp(angle, arc, curve) / 1000.
    from_cuff = cuff_height - verts[:, 1]
    # Some inner-lining triangles lie below the outer sleeve edge. Fit a smooth conical
    # boundary around the arm using its warm dye and the neutral fabric on either side.
    radius = np.hypot(offsets[0],offsets[1])
    rgb = blurred_dye[ys[use],xs[use]]
    warm_skin = (rgb[:,0]-rgb[:,1])/np.maximum(24.,rgb[:,0])
    band = np.abs(from_cuff) < .024
    reliable = band & ((warm_skin < .030) | (warm_skin > .056))
    us, ds, rs = angle[reliable], from_cuff[reliable]*1000., radius[reliable]*1000.
    skin = np.where(warm_skin[reliable] > .056, 1., -1.)
    stations = np.arange(0., 1., 1./48)
    coefficients = []
    for u in stations:
        near = np.abs((us-u+.5)%1.-.5) < .036
        X = np.column_stack([np.ones(near.sum()), ds[near], rs[near]-45.])
        sign = skin[near]
        def loss(beta):
            logits = sign * (X @ beta)
            prior = beta - [0., .38, -.4]
            return np.logaddexp(0.,-logits).mean() + .0015 * np.sum(prior**2)
        fitted = minimize(loss, [0.,.38,-.4], method="L-BFGS-B", bounds=[(-10.,10.),(.03,2.),(-3.,0.)])
        coefficients.append(fitted.x)
    beta = gaussian_filter1d(np.asarray(coefficients),1.0,axis=0,mode="wrap")
    fit = [np.interp(angle, stations, column, period=1.) for column in beta.T]
    separation = fit[0] + fit[1]*from_cuff*1000. + fit[2]*(radius*1000.-45.)
    from_skin = separation / np.sqrt(fit[1]**2+fit[2]**2) / 1000.
    near_seam = np.clip((.028-np.abs(from_cuff))/.012,0.,1.)
    edge = (1.-near_seam)*from_cuff + near_seam*from_skin
    coverage = np.clip(.5 + edge/.0014,0.,1.)
    mask[ys[use], xs[use]] = np.rint(255.*coverage).astype(np.uint8)
gap, nearest = distance_transform_edt(~occupied, return_indices=True)
border = (~occupied) & (gap <= 10)
mask[border] = mask[nearest[0, border], nearest[1, border]]
Image.fromarray(mask).save(work / "guard_silhouette.png", optimize=True)
