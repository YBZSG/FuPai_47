"""Bake the hand-painted campaign key poses to foot-registered inbetweens.

Authoring only: NumPy, Pillow and OpenCV. The game reads ordinary PNG atlases.
Control points below are head, belt, grip and blade tip (thrower's other hand)
on the 1330 px reference layout: four sheets displayed at 645 x 484 px.
"""
from pathlib import Path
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
}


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


def bake():
    palms = {}
    for form, (offset, order, anchors) in FORMS.items():
        keys = registered_keys(form, offset, anchors)
        frames = [sample_between(keys[a],keys[b],tick/STEPS,form!='thrower')
                  for a,b in zip(order,order[1:]) for tick in range(STEPS)]
        frames.append((keys[order[-1]][0],keys[order[-1]][1][2]))
        sheet = Image.new('RGBA', (CELL[0]*8, CELL[1]*8))
        for index,(im,_) in enumerate(frames):
            sheet.paste(Image.fromarray(im), (index%8*CELL[0], index//8*CELL[1]))
        sheet.save(ART/f'{form}_strokes.png')
        palms[form] = [[round(float(v),2) for v in point-FOOT] for _,point in frames]
    (ART/'stroke_hands.json').write_text(json.dumps(palms,separators=(',',':'))+'\n',encoding='utf8')


if __name__ == '__main__':
    bake()
