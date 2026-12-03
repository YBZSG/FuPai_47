"""Bedding exposed on the actual near-bank slopes of the two crossings."""
from math import cos, exp, pi, sin
from random import Random

from mathutils.bvhtree import BVHTree


def add_outcrops(g, shore_groups, x_at, water):
    vertices = []
    faces = []
    for name, (points, polygons, _) in shore_groups.items():
        if name.endswith('__Earth') and name.startswith(('QuayHead', 'VillageTerrace')):
            offset = len(vertices)
            vertices.extend(points)
            faces.extend(tuple(offset + j for j in face) for face in polygons)
    terrain = BVHTree.FromPolygons(vertices, faces)

    for index, (time, across, breadth, depth, lift) in enumerate((
        (15., -10.4, 4.1, 3.4, 1.08), (31., -8.9, 4.5, 4.0, 1.15),
        (62., -10.2, 3.6, 3.1, .62), (79., -9.4, 4.7, 4.5, 1.23),
        (113., -10.7, 4.0, 3.1, .88),
    )):
        g.group = f'NearBank_{index}'
        center = x_at(time)
        rng = Random(137 * index + 831)
        shear = rng.uniform(-.46, .46)
        phase = rng.uniform(0., 2. * pi)
        # The three exposed beds run obliquely into the bank. Their different
        # lengths, weathered brows and narrow joints continue below the soil.
        beds = [(-.47, -.19, .58, .36, .63), (.02, .02, .85, .43, 1.),
                (.52, .14, .49, .29, .69)]
        beds = [(u+rng.uniform(-.09,.09), v+rng.uniform(-.08,.08),
                 w*rng.uniform(.88,1.10), d*rng.uniform(.89,1.11), h)
                for u,v,w,d,h in beds]

        def surface(u, v):
            x = center + breadth * u
            y = across + depth * v
            hit = terrain.ray_cast((x, y, 40.), (0., 0., -1.))[0]
            ground = hit.z if hit is not None else water - 1.
            along = v + shear*u + .052*sin(4.1*u - phase)
            lift_at = 0.
            for ax, ay, length, width, high in beds:
                s = (v-ay) / length
                n = (u-ax + shear*v + .082*sin(v*3.8+phase)) / width
                margin = 1. - (abs(s)**2.7 + abs(n)**2.5)**.38
                amount = max(0., min(1., margin * (3.9 if n<0. else 2.2)))
                brow = amount*amount*(3. - 2.*amount)
                lift_at = max(lift_at, high*brow*(1. - .21*n + .10*s))
            joint = exp(-((along - .32 - .16*u)/.072)**2)
            relief = lift * lift_at * (1. - .27*joint
                                        + .068*sin(5.2*u + 2.7*v + phase)
                                        + .033*sin(11.*v - 5.8*u + phase))
            return x, y, ground, ground - .23 + relief

        points = []
        polygons = []
        nx, ny = 48, 34
        for row in range(ny+1):
            for col in range(nx+1):
                u = 2.5 * (col/nx - .5)
                v = 2.5 * (row/ny - .5)
                x, y, _, top = surface(u, v)
                points.append((x, y, top))
                if row and col:
                    p = row*(nx+1) + col
                    polygons.append((p-nx-2, p-nx-1, p, p-1))
        g.mesh('ShoreRock', points, polygons, '868b79')

        # Sedge grows in sheltered soil pockets at the seam. Narrow, bent
        # blades give the clumps a silhouette from either bridge approach.
        for u,v in ((-.64,.41),(.26,.47)):
            for _ in range(rng.randint(6,11)):
                xx, yy, ground, top = surface(u+rng.uniform(-.057,.057),v+rng.uniform(-.06,.06))
                base = max(ground, top) - .045
                if base < water + .04:
                    continue
                angle = rng.uniform(0., 2.*pi)
                dx, dy = cos(angle), sin(angle)
                lean, h = rng.uniform(.07,.31), rng.uniform(.16,.43)
                w = rng.uniform(.011,.021)
                mx, my = xx+dx*lean*.32, yy+dy*lean*.32
                blade = [(xx-dy*w,yy+dx*w,base),(xx+dy*w,yy-dx*w,base),
                         (mx+dy*w*.71,my-dx*w*.71,base+h*.67),
                         (mx-dy*w*.71,my+dx*w*.71,base+h*.67),
                         (xx+dx*lean,yy+dy*lean,base+h)]
                g.mesh('ShoreSedge', blade, [(0,1,2,3),(3,2,4)],
                       rng.choice(('68765d','778366','899071','707d65')))
