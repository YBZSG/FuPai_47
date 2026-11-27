"""Run in a background Blender; verify the roof and gable winding."""
import sys
from pathlib import Path
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'build/art-source/campaign'))
from bridge_master import DetailedGeometry

geometry = DetailedGeometry()
geometry.group = 'Probe'
geometry.house(0., 0., 0.)
vertices, faces, _ = geometry.groups['Probe__Roof']
roof_count = 0
for face in faces:
    a, b, c = (Vector(vertices[i]) for i in face[:3])
    assert (b-a).cross(c-a).z > 0., f'Roof normal points inward: {face}'
    roof_count += 1

vertices, faces, _ = geometry.groups['Probe__Wall']
gable_count = 0
for face in faces:
    points = [Vector(vertices[i]) for i in face]
    if len(face) != 3 or min(p.z for p in points) < 2.599 or max(p.z for p in points) < 2.7:
        continue
    center = sum(points, Vector()) / 3.
    gable_center = Vector((2.1 if center.x > 0. else -2.1, 0., 2.6+.8/3.))
    normal = (points[1]-points[0]).cross(points[2]-points[0])
    assert normal.dot(center-gable_center) > 0., f'Gable normal points inward: {face}'
    gable_count += 1
assert gable_count == 4, gable_count
print(f'PASS outward roof faces {roof_count}; outward gable triangles {gable_count}', flush=True)
