from pathlib import Path
import math

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector


out = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(out.parent / 'truedrape' / 'fan_master.blend'))
pelvis = bpy.data.objects['Pelvis']


def trim_underlayer(mesh, point, normal):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    cut = bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                                 plane_co=point, plane_no=normal, clear_outer=True)
    rim = [e for e in cut['geom_cut'] if isinstance(e,bmesh.types.BMEdge) and e.is_valid and e.is_boundary]
    bmesh.ops.holes_fill(bm, edges=rim, sides=0)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def sew_scholar_sleeve(side):
    sleeve = bpy.data.objects['Hanging rectangular sleeve ' + side]
    old = sleeve.data
    # Pick up the yoke's existing stitch line so the new cut fits the bodice.
    seam = {}
    for loop, uv in zip(old.loops, old.uv_layers[0].data):
        u, v = uv.uv
        if abs(v - .05) < .0001:
            seam.setdefault(round(u % 1., 6), []).append(old.vertices[loop.vertex_index].co[:])
    stations = np.array(sorted(seam))
    neckline = np.array([np.mean(seam[u], axis=0) for u in stations])
    ink = np.median([sample.color[:] for sample in old.color_attributes['Ink'].data], axis=0)
    sign = 1. if side == 'R' else -1.
    around, length = 64, 36
    points, pattern, tones, faces, weft = [], [], [], [], []

    def face(indices, uv):
        faces.append(indices)
        weft.extend(uv)

    for row in range(length + 1):
        t = row / length
        ease = min(t / .30, 1.)
        ease *= ease * (3. - 2. * ease)
        for i in range(around):
            u = i / around
            a = math.tau * u
            c, s = math.cos(a), math.sin(a)
            drop = (1. - s) * .5
            arch = math.sin(math.pi * t)
            # Two long bias folds spread from the wrist into the loose sleeve.
            fold = (.010 * math.cos(2. * a - 2.7 * t + sign * .31)
                    + .005 * math.cos(3. * a + 1.8 * t)) * arch
            width = .064 + .029 * arch - .015 * t + fold
            depth = (.078 - .016 * t + .014 * arch if s >= 0.
                     else .082 + .073 * t + .018 * arch) + fold
            cut = np.array((sign * (.021 * t + .023 * drop * t) + width * c,
                            .005 * t + depth * s,
                            .014 - .524 * t - .210 * drop**1.35 * t**1.24
                            + .012 * sign * c * t + .36 * fold))
            top = np.array([np.interp(u, stations, axis, period=1.) for axis in neckline.T])
            top[2] -= .524 * t
            points.append((top * (1. - ease) + cut * ease).tolist())
            pattern.append((drop, 1. - t))
            tones.append(1. - .09 * max(0., (t - .96) / .04))
        if row:
            for i in range(around):
                j = (i + 1) % around
                lo, hi = (row - 1) * around, row * around
                u, v = i / around, (i + 1) / around
                a, b = .05 + .75 * (row - 1) / length, .05 + .75 * t
                face((lo+i, hi+i, hi+j, lo+j), ((u,a), (u,b), (v,b), (v,a)))

    # Close the bag with the sleeve's own edge vertices. The old sewn insert
    # laid two independent shells on top of each other at the fan-hand seam.
    cuff = length * around
    slit = around // 2 + 2
    def opposite(i):
        return (around // 2 - i) % around
    for i in range(slit, 3 * around // 4):
        ring = [i, opposite(i), opposite(i+1), i+1]
        if ring[2] == ring[3]:
            ring.pop()
        cap_uv = [(.5 + .43 * math.cos(math.tau*k/around),
                   .83 - .075 * math.sin(math.tau*k/around)) for k in ring]
        face(tuple(cuff+k for k in ring), cap_uv)

    # Only the mouth shows the turned lining. Leave the inside open at that
    # return and at the shoulder, as on the actual layered garment.
    opening = list(range(opposite(slit), around)) + list(range(slit+1))
    center = np.mean([points[cuff+i] for i in opening], axis=0)
    inside = []
    for i in opening:
        p = np.array(points[cuff+i])
        inner = p + (center-p) * .075 + np.array((0.,0.,.010))
        inside.append(len(points))
        points.append(inner.tolist())
        pattern.append(pattern[cuff+i])
        tones.append(.66)
    for k, i in enumerate(opening):
        j = (k+1) % len(opening)
        u, v = k/len(opening), (k+1)/len(opening)
        face((cuff+opening[j], cuff+i, inside[k], inside[j]),
             ((v,.93), (u,.93), (u,.97), (v,.97)))

    mesh = bpy.data.meshes.new('Bias sleeve with turned wrist ' + side)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    mesh.materials.append(old.materials[0])
    dye = mesh.color_attributes.new(name='Ink', type='FLOAT_COLOR', domain='POINT')
    for sample, tone in zip(dye.data, tones):
        sample.color = (*np.clip(ink[:3] * tone, 0., 1.), 1.)
    painted = mesh.uv_layers.new(name='Weft')
    motion = mesh.uv_layers.new(name='Physics coordinates')
    for loop in mesh.loops:
        painted.data[loop.index].uv = weft[loop.index]
        motion.data[loop.index].uv = pattern[loop.vertex_index]
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    sleeve.data = mesh
    bpy.data.objects.remove(bpy.data.objects['Sewn lower sleeve end ' + side], do_unlink=True)


# One sewn skirt hangs from the sash. The thighs continue to move the collision forms.
for side in ('L', 'R'):
    sew_scholar_sleeve(side)

    for piece in ('Front riding gore ', 'Back riding gore ', 'Open robe facing '):
        panel = bpy.data.objects[piece + side]
        local = pelvis.matrix_world.inverted() @ panel.matrix_world
        panel.data.transform(local, shape_keys=True)
        panel.parent = pelvis
        panel.matrix_parent_inverse = Matrix.Identity(4)
        panel.matrix_basis = Matrix.Identity(4)

        # Press a few broad pleats into the pattern; match both thickness surfaces.
        coords = panel.data
        facing = piece.startswith('Open')
        uv = coords.uv_layers[1 if facing else 0]
        pattern = {}
        for loop in coords.loops:
            s, t = uv.data[loop.index].uv
            pattern[loop.vertex_index] = (s, 1.-t if facing else (t-.05)/.9)
        for i, v in enumerate(coords.vertices):
            s, t = pattern[i]
            t = max(0., min(1., t))
            width = math.sin(math.pi * max(0., min(1., s))) ** 2
            amount = width * math.sin(math.pi*t*.83) * (.008 + .008*t)
            phase = math.tau * (s*1.65 + .14*t + .035*math.sin(4.*t))
            xy = Vector((v.co.x, v.co.y, 0.)).normalized()
            offset = xy * amount * math.cos(phase)
            if coords.shape_keys:
                for key in coords.shape_keys.key_blocks:
                    key.data[i].co += offset
            else:
                v.co += offset
        coords.update()

    # A lifted boot can be seen through the back vent. Narrow the complete
    # underlayers inside their fitting forms so the silhouette stays connected.
    trousers = bpy.data.objects['Gathered breeches ' + side]
    gaiter = bpy.data.objects['Wrapped gaiter ' + side]
    trousers.data.transform(Matrix.Diagonal(Vector((.57, .57, 1., 1.))), shape_keys=True)
    gaiter.data.transform(Matrix.Diagonal(Vector((.78, .78, 1., 1.))), shape_keys=True)

    # The sleeve slit only exposes the wrist binding. The full forearm collision
    # form is still supplied to the cloth binder from the untrimmed fitting file.
    bracer = bpy.data.objects['Wrapped bracer ' + side]
    wrist = bpy.data.objects['Wrist' + side]
    to_wrist = wrist.matrix_world.inverted() @ bracer.matrix_world
    point = to_wrist.inverted() @ Vector((0.,0.,.022))
    normal = to_wrist.to_3x3().transposed() @ Vector((0.,0.,1.))
    trim_underlayer(bracer.data, point, normal)

bpy.context.view_layer.update()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'fan_master.blend'), compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/'creek_fan_master_form.glb'),use_visible=True,
                          export_apply=True,export_animations=False,export_materials='NONE',
                          export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
