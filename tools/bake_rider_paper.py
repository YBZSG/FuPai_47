"""Rig the mounted officer's ink painting into a trot, head turns and sword arm."""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


PROJECT = Path(__file__).resolve().parents[1]
ART = PROJECT / "assets/art/campaign"
PAINTING = PROJECT / "build/art-source/campaign/角色定稿/水门骑兵-水墨侧绘.png"
CELL = (288, 272)
ORIGIN = np.array((252., 469.))
REST = np.array([
    [(148, 313), (112, 375), (71, 449), (58, 468)],
    [(182, 313), (192, 392), (234, 436), (251, 455)],
    [(321, 311), (332, 375), (282, 436), (272, 457)],
    [(365, 304), (414, 358), (436, 438), (427, 469)],
], dtype=float)
LEG_OUTLINES = [
    [(31,308),(138,302),(164,323),(171,343),(162,358),(135,392),(90,476),(32,476)],
    [(152,310),(207,306),(211,338),(210,367),(218,396),(263,441),(263,471),(226,468),(174,411),(164,360),(163,343)],
    [(292,305),(340,305),(351,337),(352,394),(301,445),(294,475),(260,473),(261,427),(307,376),(301,346)],
    [(335,295),(399,294),(408,318),(404,338),(426,360),(451,424),(452,475),(409,475),(403,410),(393,379),(358,361),(330,341)],
]
ARM_CUT = [(91,66),(118,67),(209,141),(229,147),(250,131),(249,171),
           (220,180),(195,172),(183,157),(90,94)]
HEAD_OUTLINE = [(230,0),(374,0),(374,72),(297,72),(295,75),(291,77),
                (286,80),(282,83),(278,85),(231,85)]
HEAD_CELL = (144,94)
PIX_Y, PIX_X = np.mgrid[:512,:512].astype('float32')


def polygon_mask(shape, polygon):
    matte = np.zeros(shape, 'uint8')
    cv2.fillPoly(matte, [np.asarray(polygon, np.int32)], 255, lineType=cv2.LINE_AA)
    return matte


def masked(source, polygon):
    result = source.copy()
    matte = polygon_mask(source.shape[:2],polygon)
    result[:,:,3] = (source[:,:,3].astype('uint16') * matte // 255).astype('uint8')
    return result


def smooth(x):
    x = np.clip(x, 0, 1)
    return x*x*(3-2*x)


def normalize(v):
    return v / np.linalg.norm(v)


def foot_pose(index, phase, bob):
    hip, knee, fetlock, toe = REST[index]
    p = (phase - (0., .50, .53, .03)[index]) % 1
    stance = .49
    swing = max(0., (p-stance)/(1-stance))
    step = 43. if index < 2 else 40.
    x = step * (-1+2*p/stance) if p <= stance else step*(1-2*swing+(1+(1-stance)/stance)*np.sin(2*np.pi*swing)/np.pi)
    lift = np.sin(np.pi*swing)**1.5
    ground = 469. - (2.5 if index in (0,2) else 0.)
    toe_lift = 53. if index < 2 else 44.
    flex = -56. if index < 2 else 30.
    if index == 2:
        # The far hock folds earlier as it passes behind the supporting hind leg.
        # A slight depth offset keeps the two ink silhouettes legible in profile.
        x += 8. - 10.*lift
        ground -= 4.
        toe_lift += 10.
        flex -= 20.
    toe_to = np.array([hip[0]-9+x, ground-toe_lift*lift])
    angle = np.deg2rad(106. + flex*lift - 10.*np.sin(2*np.pi*swing))
    fetlock_to = toe_to - np.array([np.cos(angle), np.sin(angle)])*np.linalg.norm(toe-fetlock)
    hip_to = hip + [0., bob]
    v = fetlock_to-hip_to
    reach = np.linalg.norm(v)
    upper, lower = np.linalg.norm(knee-hip), np.linalg.norm(fetlock-knee)
    scale = max(1., (reach+.3)/(upper+lower))
    upper, lower = upper*scale, lower*scale
    along = (upper**2-lower**2+reach**2)/(2*reach)
    axis = v/reach
    bend = np.array([-axis[1],axis[0]]) * (1 if index<2 else -1)
    knee_to = hip_to + axis*along + bend*np.sqrt(max(0.,upper**2-along**2))
    return np.array([hip_to, knee_to, fetlock_to, toe_to])


def leg_image(source, joints, moving):
    # Inverse skinning on the joint bisectors preserves the painted knees and hocks.
    y0 = int(min(moving[:,1].min(),joints[:,1].min()))-40
    x0 = max(0,int(moving[:,0].min())-52)
    x1 = min(512,int(moving[:,0].max())+53)
    x,y = PIX_X[y0:,x0:x1],PIX_Y[y0:,x0:x1]
    maps, directions = [], []
    for a,b,c,d in zip(joints[:-1],joints[1:],moving[:-1],moving[1:]):
        old, new = b-a, d-c
        unit, dst = normalize(old), normalize(new)
        tangent = ((x-c[0])*dst[0]+(y-c[1])*dst[1])*np.linalg.norm(old)/np.linalg.norm(new)
        across = -(x-c[0])*dst[1]+(y-c[1])*dst[0]
        maps.append(np.stack([a[0]+unit[0]*tangent-unit[1]*across, a[1]+unit[1]*tangent+unit[0]*across],-1))
        directions.append(dst)
    uv = maps[0]
    for i in [1,2]:
        axis = normalize(directions[i-1]+directions[i])
        signed = (x-moving[i,0])*axis[0]+(y-moving[i,1])*axis[1]
        width = 12. if i==1 else 7.
        weight = smooth(.5+signed/(2*width))[:,:,None]
        uv = uv*(1-weight)+maps[i]*weight
    rgba = cv2.remap(source,uv.astype('float32'),None,cv2.INTER_LINEAR)
    return Image.fromarray(rgba), (x0,y0)


def head_turns(source):
    # Register the two profiles on every horizontal silhouette. A turned head
    # keeps its cranial volume while the nose crosses the black cheek.
    head = masked(source,HEAD_OUTLINE)[:94,230:374].copy()
    plume_outline = [(48,28),(49,19),(53,10),(70,8),(95,25),(141,28),(141,61),
                     (99,68),(75,54),(62,34),(57,27)]
    plume = masked(head,plume_outline)
    head[:,:,3] = np.minimum(head[:,:,3],255-polygon_mask(head.shape[:2],plume_outline))
    ys,xs=np.mgrid[:94,:144].astype('float32')
    axis=47
    reverse=cv2.remap(head,(2*axis-xs).astype('float32'),ys,cv2.INTER_LINEAR)
    layers=[]
    for t in np.linspace(0,1,13):
        uv1,uv2=xs.copy(),xs.copy()
        for row in range(85):
            ink = np.flatnonzero(head[row,:,3]>38)
            if not ink.size: continue
            lo,hi=ink[0],ink[-1]
            mid=(lo+hi)/2
            center=mid*(1-t)+(2*axis-mid)*t
            width=max(1.,hi-lo)
            projected=width*(1.-(.08 if row>57 else .035)*np.sin(np.pi*t))
            u=(xs[row]-center)/projected
            uv1[row]=mid+u*width
            uv2[row]=2*axis-mid+u*width
        front=cv2.remap(head,uv1,ys,cv2.INTER_LINEAR)
        back=cv2.remap(reverse,uv2,ys,cv2.INTER_LINEAR)
        face=Image.fromarray(cv2.addWeighted(front,1-t,back,t,0))
        crest=cv2.remap(plume,(xs+13.*t).astype('float32'),ys,cv2.INTER_LINEAR)
        face.alpha_composite(Image.fromarray(crest))
        layers.append(face)
    return layers


def arm_piece(source, size, pivot, start, end, length, outline, light):
    # Take the actual plate and bracer pigment from the painted arm. These
    # local patches rotate about the same joint as the hand holding the dao.
    y,x = np.mgrid[:size[1],:size[0]].astype('float32')
    direction = np.subtract(end,start)
    across = normalize(np.array([direction[1],-direction[0]]))
    uv = start + (x-pivot[0])[:,:,None]*direction/length + (.78*(y-pivot[1]))[:,:,None]*across
    section = cv2.remap(source,uv.astype('float32'),None,cv2.INTER_LINEAR)
    section[:,:,:3] = np.rint(section[:,:,:3]*light).astype('uint8')
    return Image.fromarray(masked(section,outline))


def bake():
    source = np.array(Image.open(PAINTING).convert('RGBA').resize((512,512),Image.Resampling.LANCZOS))
    legs = [masked(source, poly) for poly in LEG_OUTLINES]
    for far in (legs[0],legs[2]):
        far[:,:,:3] = np.rint(far[:,:,:3]*.89 + np.array([138,137,131])*.11).astype('uint8')
    # Immediately behind the breast and rump the umber paint continues underneath
    # the moving thigh. The boot, stirrup and saddlecloth stay over all four legs.
    torso = source.copy()
    for poly, y in zip(LEG_OUTLINES,[320,320,324,319]):
        cut = polygon_mask(source.shape[:2],poly)
        torso[y:,:,3] = np.minimum(torso[y:,:,3],255-cut[y:])
    torso[:,:,3] = np.minimum(torso[:,:,3],255-polygon_mask(source.shape[:2],ARM_CUT))
    # The far hand closes on the reins. Paint the chest under the near
    # sword arm so the original stacked sleeve cannot survive its lift.
    rein_body = Image.open(PAINTING.with_name("水门骑兵-持缰身片.png")).convert('RGBA')
    torso[97:220,199:332] = np.asarray(rein_body.resize((133,123),Image.Resampling.LANCZOS))
    # The light collar stays with the torso when the dark cheek turns.
    torso[:,:,3] = np.minimum(torso[:,:,3], 255-polygon_mask(source.shape[:2],HEAD_OUTLINE))
    sheet = Image.new('RGBA',(CELL[0]*8,CELL[1]*5))
    for frame in range(32):
        phase = frame/32
        bob = -3.6*np.cos(4*np.pi*(phase-.075))
        canvas = Image.new('RGBA',(512,512))
        for i in (0,2,1,3):
            layer, place = leg_image(legs[i],REST[i],foot_pose(i,phase,bob))
            canvas.alpha_composite(layer,place)
        # The mane, plume and cape tips lag the motion of the saddle.
        tail = smooth((PIX_X-399)/87)*smooth((PIX_Y-225)/65)
        cape = smooth((PIX_X-307)/90)*smooth((206-PIX_Y)/39)
        nod = smooth((202-PIX_X)/160)*smooth((328-PIX_Y)/85)
        dx = .75*nod*np.sin(4*np.pi*(phase-.16))
        dy = bob + (6.5*tail+2.9*cape)*np.sin(2*np.pi*(phase-.23)-2*tail) + 2.7*nod*np.sin(4*np.pi*(phase-.16))
        body = cv2.remap(torso,(PIX_X-dx).astype('float32'),(PIX_Y-dy).astype('float32'),cv2.INTER_LINEAR)
        canvas.alpha_composite(Image.fromarray(body))
        space = Image.new('RGBA',(576,544))
        space.alpha_composite(canvas,(32,48))
        painted = space.transpose(Image.Transpose.FLIP_LEFT_RIGHT).resize(CELL,Image.Resampling.LANCZOS)
        sheet.paste(painted,(frame%8*CELL[0],frame//8*CELL[1]))

    # Arm pieces point right in their own local frame. The separate hand and saber
    # are sampled together directly from the key painting, so the grip cannot slip.
    pauldron = arm_piece(source,(60,48),(7,23),(269,119),(261,162),47,
        [(0,20),(3,13),(9,7),(17,5),(26,6),(34,9),(44,13),(52,15),
         (57,20),(57,25),(53,31),(44,34),(32,37),(20,39),(11,37),(4,32),(0,27)],.84)
    bracer = arm_piece(source,(56,48),(5,23),(295,164),(257,186),46,
        [(0,21),(4,15),(10,10),(16,9),(25,11),(33,13),(42,15),(49,17),
         (54,20),(54,27),(48,30),(37,32),(28,34),(18,36),(10,35),(4,31),(1,27)],.80)
    sheet.paste(pauldron,(0,CELL[1]*4))
    sheet.paste(bracer,(64,CELL[1]*4))
    steel = masked(source,[(90,67),(116,74),(206,140),(219,147),(228,155),(228,170),
                          (220,178),(208,178),(189,169),(189,158),(90,92)])
    grip = (217,163)
    heading = np.rad2deg(np.arctan2(77-grip[1],102-grip[0]))
    transform = cv2.getRotationMatrix2D(grip,heading,1.)
    transform[:,2] += np.array([19,25])-grip
    weapon = cv2.warpAffine(steel,transform,(171,51))
    # Broaden the flexed knuckles towards the wrist, keeping the guard and
    # steel fixed in the same local frame as the grip and contact point.
    wy,wx = np.mgrid[:51,:171].astype('float32')
    palm = 1.-smooth((wx-23.)/7.)
    u = 28.+(wx-28.)/(1.+.20*palm)
    v = 23.+(wy-23.)/(1.+.20*palm)
    weapon = cv2.remap(weapon,u,v,cv2.INTER_LINEAR)
    # Reserve a thin band of paper inside the cutting edge where the returning
    # dao crosses the dark reins. The outer contour still takes the ink shader.
    y,x = np.mgrid[:51,:171]
    depth = y - (weapon[:,:,3]>96).argmax(axis=0)
    edge = smooth((depth-.1)/1.5) * (1.-smooth((depth-2.6)/1.9))
    edge *= .8*smooth((x-38.)/10.)*smooth((169.-x)/8.)
    steel_color = weapon[:,:,:3]
    steel_color[:] = np.rint(steel_color+(np.array([223,219,202])-steel_color)*edge[:,:,None]).astype('uint8')
    sheet.paste(Image.fromarray(weapon),(128,CELL[1]*4))
    for i,head in enumerate(head_turns(source)):
        sheet.paste(head,(320+i*HEAD_CELL[0],CELL[1]*4))
    sheet.save(ART/'rider_strokes.png',compress_level=7)


if __name__ == '__main__':
    bake()
