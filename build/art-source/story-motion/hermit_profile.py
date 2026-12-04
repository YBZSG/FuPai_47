"""Fit the same finished profile to the hermit's resting, gesturing and listening drawings."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


HERE = Path(__file__).resolve().parent
SOURCES = HERE / "portrait-sources"
STORY = HERE.parents[2] / "assets/art/story"
CELL = 512
# Collar centre, chin, nape, original ribbon knot, ribbon tip, profile scale and head angle.
# The nape and the undersurface of the jaw define the edge of the original costume.
POSES = [
    ((263, 83), (280, 77), (294, 25), 360, .102, 0.0),   # resting with the fan
    ((251, 143), (268, 116), (268, 67), 370, .099, 5.0),  # painted gesture still
    ((278, 99), (298, 91), (314, 40), 383, .103, 0.0),
    ((260, 122), (278, 99), (284, 51), 379, .101, 3.0),
    ((260, 122), (277, 99), (283, 51), 399, .101, 3.0),
    ((261, 122), (279, 100), (285, 51), 395, .101, 3.0),
    ((263, 134), (281, 109), (287, 58), 399, .100, 4.0),
    ((263, 137), (281, 112), (286, 60), 402, .100, 5.0),
    ((261, 130), (279, 106), (285, 57), 407, .100, 4.0),
    ((260, 115), (275, 99), (290, 46), 384, .102, 2.0),
]
PATCH = (184, 0, 414, 176)


def profile():
    head = Image.open(SOURCES / "hermit_profile.png").convert("RGBA")
    values = np.array(head)
    # Preserve the separate grey-brown hair, cloth wrap and wooden pin. The exposed
    # face, ear and neck use the same solid ink as the previous figure.
    mask = Image.new("L", head.size)
    ImageDraw.Draw(mask).polygon([
        (425,407),(501,404),(531,421),(583,424),(617,418),(651,402),(672,414),
        (680,451),(701,497),(721,541),(739,578),(750,614),(739,652),
        (768,626),(785,596),(802,566),(820,535),(844,521),(864,523),
        (889,532),(909,555),(914,593),(906,622),(889,650),(869,669),
        (897,691),(909,714),(898,745),(890,768),(906,920),(436,956)],
        fill=255)
    values[:, :, :3][np.asarray(mask) > 0] = (24, 22, 20)
    values[values[:, :, 3] < 12] = 0
    return Image.fromarray(values)


def registered(index, original, head):
    """Return just the corrected upper portion; all other source pixels stay untouched."""
    (cx, chin), (nx, ny), (rx, ry), tip, scale, angle = POSES[index]
    x0, _, x1, h = PATCH
    width = x1 - x0
    x, y = np.meshgrid(np.arange(x0, x1), np.arange(h))
    # Follow the jaw-to-collar junction. To the right, the first contiguous
    # opaque pixels up from the sleeve give the shoulder outline behind the ties.
    alpha = np.array(original)[:, :, 3]
    roof = np.interp(x[0], [x0, cx-15, nx, x1], [chin+6, chin+3, ny, ny + .83*(x1-nx)])
    for col in range(nx - x0, width):
        near = round(roof[col])
        lo, hi = max(0, near - 9), min(h - 1, near + 13)
        solid = np.flatnonzero(alpha[lo:hi + 1, col] > 140) + lo
        roof[col] = solid[0] if len(solid) else hi+1
    if index == 0:
        # The lower silk tie crosses the thin air gap directly above this shoulder.
        # Trace the actual robe edge so the original end is lifted with the ribbon.
        at = [280,286,291,297,307,319,325,339]
        on_shoulder = (x[0] >= at[0]) & (x[0] <= at[-1])
        roof[on_shoulder] = np.interp(x[0,on_shoulder],at,[77,80,88,96,104,112,120,147])
    cleared = (y < roof[np.newaxis, :]) & (x > cx - 58)
    # Follow the sleeve from its solid interior outwards. At these heights the
    # disconnected shapes across the air gap are silk ties; the connected edge
    # is the original robe, including the wider shoulder during the lunge.
    robe = np.zeros(alpha.shape,dtype=bool)
    for row in range(ny, h):
        start = cx-x0
        empty = np.flatnonzero(alpha[row,start:] < 48)
        end = min(width,start+int(empty[0])+2) if len(empty) else width
        robe[row,nx-x0+1:end] = alpha[row,nx-x0+1:end] >= 3
    cleared &= ~robe
    if index == 0:
        # Here the original silk and sleeve touch for seven rows. Follow the
        # sloping garment underneath the silk to uncover a continuous shoulder.
        for row, edge_x in enumerate((309,310,311,313,314,315,316,318),start=105):
            robe[row,edge_x-x0:321-x0] = False
            cleared[row,edge_x-x0:321-x0] = True
    # Lift both original fabric ends on their original arcs. Their free tips stay
    # where the action put them, while their roots join the smaller bun.
    edge = np.interp(y, [ry-4, ry+19, ny], [rx-1, rx+1, nx])
    ribbon_mask = (y >= ry-3) & (x > edge) & cleared
    ribbon_mask &= ~((y < ry+9) & (x > rx+14))
    ribbons = np.array(original)
    ribbons[~ribbon_mask] = 0
    body = np.array(original)
    body[cleared] = 0
    rad = np.deg2rad(angle)
    matrix = scale * np.array([[np.cos(rad), -np.sin(rad)], [np.sin(rad), np.cos(rad)]])
    offset = np.array([cx-x0, chin]) - matrix @ [750, 785]
    knot = matrix @ [870, 263] + offset + [x0, 0]
    dx, dy = knot - [rx, ry]
    span = tip-rx
    factor = 1-dx/span
    shift = dx * (1+(rx-x0)/span)
    transform = (1/factor, 0, -shift/factor,
                 dy/(span*factor), 1, -dy*(1+(rx-x0)/span) - dy*shift/(span*factor))
    back = Image.fromarray(ribbons).transform((width,h), Image.Transform.AFFINE,
                                               transform, Image.Resampling.BICUBIC)
    inv = np.linalg.inv(matrix)
    coeffs = np.column_stack((inv, -inv @ offset)).ravel()
    # Downsample the source with a reconstruction filter before the small rotation.
    sampled = head.resize((round(head.width*scale*2),round(head.height*scale*2)),
                          Image.Resampling.LANCZOS)
    sampling = np.repeat([sampled.width/head.width, sampled.height/head.height], 3)
    face = sampled.transform((width,h),Image.Transform.AFFINE,coeffs*sampling,Image.Resampling.BICUBIC)
    back.alpha_composite(face)
    base = Image.fromarray(body)
    base.alpha_composite(back)
    final = np.array(base)
    baseline = np.asarray(original)
    outside = ~cleared & ((alpha >= 12) | (y >= roof[np.newaxis,:]+3))
    outside |= robe
    final[outside] = baseline[outside]
    # Carry the same matte ink down the original neck to the V in the ivory collar.
    # The narrow connecting contour also closes the one-pixel hair/nape junction.
    neck_top = np.interp(x, [cx-13, nx+1], [chin-3, ny-4])
    value = np.max(baseline[:,:,:3], axis=2)
    neck = ((x >= cx-13) & (x <= nx+1) & (y >= neck_top) & (y <= chin+40) &
            (value < 70) & (alpha > 85))
    ink = np.clip((70.0 - value[neck]) / 17.0, 0., 1.)[:,np.newaxis]
    final[neck,:3] = np.rint((1-ink)*final[neck,:3] + ink * [24,22,20]).astype(np.uint8)
    final[neck,3] = np.maximum(final[neck,3],alpha[neck])
    return Image.fromarray(final)


def source_region(sheet, index):
    x, y = index%5*230, index//5*176
    return sheet.crop((x,y,x+230,y+176))


def raised_fan_patch():
    with Image.open(SOURCES / "hermit_fan_registration.png") as sheet:
        return registered(1, source_region(sheet, 1), profile())


def paint(outdir):
    source = Image.open(SOURCES / "hermit_fan_registration.png").convert("RGBA")
    head = profile()
    sheets = [("travelers.png", 3, [3]), ("village_gestures.png", 3, [2]),
              ("portrait_animations/hermit_fan.png", 8, range(8))]
    index = 0
    for name, columns, cells in sheets:
        image = Image.open(STORY / name).convert("RGBA")
        for cell in cells:
            old = source_region(source, index)
            image.paste(registered(index, old, head), (cell%columns*CELL+PATCH[0], cell//columns*CELL))
            index += 1
        target = outdir / name
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=STORY)
    paint(parser.parse_args().output)
