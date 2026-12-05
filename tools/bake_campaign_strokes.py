"""Bake the hand-painted campaign key poses to foot-registered inbetweens.

Authoring only: NumPy, Pillow and OpenCV. The game reads ordinary PNG atlases.
Control points below are head, belt, grip and blade tip (thrower's other hand)
on the 1330 px reference layout: four sheets displayed at 645 x 484 px.
"""
from pathlib import Path
import argparse
import json

import cv2
import numpy as np
from PIL import Image


ART = Path(__file__).resolve().parents[1] / 'assets/art/campaign'
CELL = (272, 224)
FOOT = np.array([136., 214.])
SCALE = .56
STEPS = 8
FORMS = {
    'thrower': ((0, 20), [0, 1, 2, 3, 4, 5, 7, 0], {
        0: (62,47, 84,99, 42,114, 124,115), 1: (213,79, 241,117, 223,166, 272,128),
        2: (364,48, 389,98, 347,131, 441,108), 3: (545,48, 566,103, 621,46, 500,107),
        4: (71,203, 84,261, 100,195, 18,269), 5: (209,210, 245,262, 151,239, 278,252),
        7: (524,218, 572,260, 496,279, 617,256)}),
    'pole': ((665, 20), [11, 0, 1, 2, 4, 5, 7, 11], {
        11: (1225,372, 1240,423, 1207,417, 1153,416),
        0: (760,58, 758,108, 730,106, 680,106), 1: (915,58, 924,104, 894,102, 846,99),
        2: (1091,55, 1096,100, 1046,70, 998,50), 4: (758,208, 758,248, 713,236, 679,231),
        5: (917,207, 923,248, 871,232, 823,231), 7: (1226,210, 1242,256, 1202,247, 1163,236)}),
    'captain': ((0, 528), [11, 0, 1, 2, 4, 5, 6, 11], {
        11: (568,891, 587,943, 534,934, 478,920),
        0: (77,593, 101,636, 57,645, 9,665), 1: (239,580, 252,621, 202,585, 254,534),
        2: (352,578, 373,620, 381,554, 467,543), 4: (68,735, 85,778, 52,718, 130,699),
        5: (222,748, 244,789, 193,792, 144,825), 6: (358,752, 384,795, 333,807, 298,821)}),
    'knife': ((665, 528), [0, 1, 2, 3, 5, 7, 8, 0], {
        0: (738,571, 751,622, 708,631, 675,643), 1: (890,572, 908,617, 873,610, 833,620),
        2: (1051,567, 1068,617, 1036,600, 1006,575), 3: (1234,561, 1240,615, 1196,560, 1163,530),
        5: (893,718, 903,782, 880,700, 939,712), 7: (1240,737, 1244,786, 1184,744, 1142,746),
        8: (742,884, 754,946, 773,905, 813,896)}),
    'stockade_guard': ((0, 0), [0, 1, 2, 3, 8, 4, 9, 10, 11, 6, 5, 7, 0], {
        0: (76.93,42.10, 92.45,87.39, 56.71,104.46, 21.25,115.26),
        1: (230.57,41.40, 248.19,87.04, 214.72,97.84, 187.12,71.01),
        2: (391.10,41.40, 407.23,87.39, 375.27,79.38, 348.59,39.31),
        3: (549.11,44.67, 560.56,88.65, 537.36,23.73, 588.75,14.31),
        4: (60.93,204.96, 77.65,251.38, 57.41,181.57, 110.52,185.41),
        5: (233.97,207.47, 250.95,251.42, 210.54,261.19, 178.91,283.51),
        6: (389.92,210.10, 409.29,252.37, 374.36,273.68, 340.90,286.61),
        7: (556.75,206.27, 574.34,252.03, 538.57,269.84, 502.51,280.32),
        8: (62.18,363.00, 75.36,409.60, 55.47,341.89, 108.22,331.08),
        9: (225.93,363.88, 245.36,410.43, 206.50,391.40, 181.02,348.71),
        10: (388.62,369.94, 416.54,411.65, 379.10,414.23, 334.73,422.46),
        11: (542.96,374.39, 572.16,412.98, 530.42,442.31, 494.51,460.07)}),
}
# The paper holds at frame 32, lands its cut at 40 and returns to idle at 56.
GUARD_TICKS = [0, 8, 15, 24, 29, 32, 35, 38, 40, 47, 50, 53, 56]
# Sword-side cuff, shoulder and free hand on the foot-registered painted cells.
GUARD_JOINTS = [
    (100,127, 114,89, 190,131), (102,125, 116,88, 188,129), (94,123, 112,91, 189,128),
    (80,77, 102,90, 187,126), (85,70, 99,83, 185,131), (83,124, 105,92, 189,111),
    (86,135, 99,99, 184,116), (87,130, 108,94, 185,130), (79,68, 97,82, 191,124),
    (79,114, 96,85, 185,126), (88,128, 98,92, 193,107), (68,147, 86,100, 183,106),
]


def guard_layers(index, cell):
    rgba, marks = cell
    grip, tip = marks[2:4]
    cuff, shoulder, free_hand = np.reshape(GUARD_JOINTS[index], (3,2))
    y,x = np.mgrid[:CELL[1],:CELL[0]]
    pixels = np.dstack((x,y))

    def strip(start, end, width, behind):
        delta = end-start
        axis = delta/np.linalg.norm(delta)
        along = (pixels-start) @ axis
        across = (pixels-start) @ np.array([-axis[1],axis[0]])
        return (along >= -behind) & (along <= np.linalg.norm(delta)+3) & (abs(across) <= width)

    # These two ink cutouts rotate about the cuff and the fist. Both retain the
    # original brush edges. A small overlap at each seam travels under the cuff.
    steel = strip(grip,tip,9,5)
    arm = strip(cuff,grip,9,3) & (rgba[:,:,:3].max(axis=2)<75)
    _, pieces = cv2.connectedComponents(((rgba[:,:,3]>0) & ~(steel|arm)).astype('uint8'))
    belt_x,belt_y = np.rint(marks[1]).astype(int)
    steel |= (pieces!=0) & (pieces!=pieces[belt_y,belt_x])
    painted = rgba.astype('float32')/255
    painted[:,:,:3] *= painted[:,:,3,None]
    body = painted * (~(steel|arm))[:,:,None]
    forearm = painted * arm[:,:,None]
    weapon = painted * steel[:,:,None]
    pins = np.vstack((marks[[0,1,4,5]], shoulder, cuff, free_hand))
    return body,forearm,weapon,pins,grip,tip


def guard_between(a, b, t):
    pins = (1-t)*a[3]+t*b[3]
    cuff = pins[5]

    def swing(start, end):
        z0,z1 = complex(*start),complex(*end)
        angle = np.angle(z0)+t*np.angle(z1/z0)
        return ((1-t)*abs(z0)+t*abs(z1))*np.array([np.cos(angle),np.sin(angle)])

    grip = cuff+swing(a[4]-a[3][5], b[4]-b[3][5])
    tip = grip+swing(a[5]-a[4], b[5]-b[4])

    def pivot(layer, origin, edge, dest, target):
        z = complex(*(target-dest))/complex(*(edge-origin))
        basis = np.array([[z.real,-z.imag],[z.imag,z.real]])
        return cv2.warpAffine(layer,np.column_stack((basis,dest-basis@origin)),CELL)

    # One opaque drawing per exposure keeps the head and robe edges in solid ink.
    body,arm,weapon,old,hand,blade_tip = a if t<.5 else b
    torso = cv2.remap(body,inverse_map(pins,old),None,cv2.INTER_LINEAR)
    arm = pivot(arm,old[5],hand,cuff,grip)
    blade = pivot(weapon,hand,blade_tip,grip,tip)
    figure = torso+arm*(1-torso[:,:,3,None])
    frame = blade+figure*(1-blade[:,:,3,None])
    frame[:,:,:3] /= np.maximum(frame[:,:,3,None],1e-7)
    return np.rint(frame.clip(0,1)*255).astype('uint8'),grip


def registered_keys(form, offset, keys):
    source = np.array(Image.open(ART / f'{form}_motion.png'))
    h, w = source.shape[:2]
    count, labels, stats, _ = cv2.connectedComponentsWithStats((source[:, :, 3] > 75).astype('uint8'))
    figures = [i for i in range(1, count) if stats[i, cv2.CC_STAT_AREA] > 10000]
    assert len(figures) == 12, (form, len(figures))
    figures.sort(key=lambda i: (round((stats[i, 1]+stats[i, 3]/2-h/6)/(h/3)), stats[i, 0]))
    out = {}
    for key, anchors in keys.items():
        label = figures[key]
        mask = (labels == label).astype('uint8')
        ys, xs = np.where(mask)
        floor = ys.max()
        toes = xs[ys > floor-15]
        left, right = np.percentile(toes, [4, 96])
        # Feet have a shared ground line. Never fit each pose to its own height.
        pivot = np.array([(left+right)/2, floor])
        points = (np.reshape(anchors, (-1, 2))-offset) * [w/645, h/484]
        points = np.vstack((points, [left, floor], [right, floor]))
        points = (points-pivot)*SCALE+FOOT
        rgba = source.copy()
        rgba[:, :, 3] *= cv2.dilate(mask, np.ones((7, 7), np.uint8))
        transform = np.float32([[SCALE,0,FOOT[0]-pivot[0]*SCALE],[0,SCALE,FOOT[1]-floor*SCALE]])
        rgba = cv2.warpAffine(rgba, transform, CELL, flags=cv2.INTER_AREA)
        out[key] = rgba, points
    return out


def inverse_map(current, original):
    # Moving least-squares similarities keep the blade straight while it turns.
    x, y = np.meshgrid(np.linspace(0, CELL[0]-1, 137), np.linspace(0, CELL[1]-1, 113))
    grid = (x+1j*y)[:, :, None]
    p = current[:, 0]+1j*current[:, 1]
    q = original[:, 0]+1j*original[:, 1]
    weight = 1/(abs(grid-p)**2+2)**1.35
    weight /= weight.sum(axis=2, keepdims=True)
    pc = (weight*p).sum(axis=2, keepdims=True)
    qc = (weight*q).sum(axis=2, keepdims=True)
    factor = (weight*(p-pc).conj()*(q-qc)).sum(axis=2, keepdims=True)/(weight*abs(p-pc)**2).sum(axis=2, keepdims=True)
    uv = (qc+factor*(grid-pc))[:, :, 0]
    return cv2.resize(np.dstack((uv.real,uv.imag)).astype('float32'), CELL, interpolation=cv2.INTER_LINEAR)


def sample_between(a, b, t, blade):
    first, pa = a
    second, pb = b
    points = pa*(1-t)+pb*t
    if t == 0: return first, points[2]
    if blade:
        va, vb = pa[3]-pa[2], pb[3]-pb[2]
        angle = np.angle(complex(*va))+t*np.angle(complex(*vb)/complex(*va))
        points[3] = points[2]+(np.linalg.norm(va)*(1-t)+np.linalg.norm(vb)*t)*np.array([np.cos(angle),np.sin(angle)])
    mapped = []
    y,x = np.mgrid[:CELL[1],:CELL[0]]
    grid = np.dstack((x,y)).astype('float32')
    for rgba, anchors in (a,b):
        body = [0,1,4,5]
        core = inverse_map(points[body], anchors[body])
        detail = inverse_map(points, anchors)
        shift = np.clip(core-grid,-14,14)+np.clip(detail-core,-6,6)
        uv = grid+cv2.GaussianBlur(shift,(0,0),7.)
        mapped.append(cv2.remap(rgba, uv, None, cv2.INTER_LINEAR))
    # Follow pigment within the moving silhouette. Keep one clean line drawing
    # through a hand/face occlusion instead of averaging two outlines away.
    source, target = (mapped[0],mapped[1]) if t<.5 else (mapped[1],mapped[0])
    def value(rgba):
        alpha = rgba[:,:,3]/255.
        return (cv2.cvtColor(rgba[:,:,:3],cv2.COLOR_RGB2GRAY)*alpha+224*(1-alpha)).astype('uint8')
    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    residual = flow.calc(value(target),value(source),None)
    uv = grid+cv2.GaussianBlur(np.clip(residual,-10,10),(0,0),4.)*min(t,1-t)
    return cv2.remap(source,uv,None,cv2.INTER_LINEAR),points[2]


def bake(only=None):
    output = ART/'stroke_hands.json'
    palms = json.loads(output.read_text(encoding='utf8')) if only else {}
    for form, (offset, order, anchors) in FORMS.items():
        if only and form != only: continue
        keys = registered_keys(form, offset, anchors)
        ticks = GUARD_TICKS if form == 'stockade_guard' else range(0, len(order)*STEPS, STEPS)
        layers = {k: guard_layers(k,cell) for k,cell in keys.items()} if form == 'stockade_guard' else {}
        frames = []
        for a,b,start,end in zip(order,order[1:],ticks,ticks[1:]):
            frames.append((keys[a][0],keys[a][1][2]))
            for tick in range(start+1,end):
                t = (tick-start)/(end-start)
                frames.append(guard_between(layers[a],layers[b],t) if layers else sample_between(keys[a],keys[b],t,form!='thrower'))
        frames.append((keys[order[-1]][0],keys[order[-1]][1][2]))
        if layers:
            # Leave a filter gutter beyond the low tip in the lunge.
            scale = .96
            fit = np.float32([[scale,0,FOOT[0]*(1-scale)],[0,scale,FOOT[1]*(1-scale)]])
            frames = [(cv2.warpAffine(im,fit,CELL),FOOT+scale*(hand-FOOT)) for im,hand in frames]
        sheet = Image.new('RGBA', (CELL[0]*8, CELL[1]*8))
        for index,(im,_) in enumerate(frames):
            sheet.paste(Image.fromarray(im), (index%8*CELL[0], index//8*CELL[1]))
        sheet.save(ART/f'{form}_strokes.png')
        palms[form] = [[round(float(v),2) for v in point-FOOT] for _,point in frames]
    output.write_text(json.dumps(palms,separators=(',',':'))+'\n',encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('form', nargs='?', choices=FORMS)
    bake(parser.parse_args().form)
