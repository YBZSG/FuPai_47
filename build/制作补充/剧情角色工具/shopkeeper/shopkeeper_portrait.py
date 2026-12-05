"""Register the painted female shopkeeper head to the original collars and actions."""

from pathlib import Path
import argparse

import numpy as np
from PIL import Image, ImageDraw


STILL = "harbour_folk.png"
GESTURE = "road_gestures.png"
ACTION = "portrait_animations/night_shopkeeper_whisper.png"
HEAD = "night_shopkeeper_head.png"

# The nose and crown fix the scale of the new painting. The masks follow the
# existing V of the collar and preserve the raised hand in the whisper.
REST = (
    (201, 94, 8, .160, -.023, 122),
    [(181,0),(331,0),(331,86),(311,86),(295,91),(291,101),(279,108),
     (262,115),(246,122),(239,133),(224,136),(181,136)],
    [],
)
MID_FRAME = (
    (120, 86, 24, .119, -.015, 107),
    [(108,19),(220,19),(220,78),(198,81),(192,91),(181,97),(169,102),
     (153,108),(145,114),(131,117),(108,117)],
    [(99,104),(122,100),(122,106),(125,113),(122,121),(125,121),(121,136),
     (116,147),(111,150),(108,157),(99,156)],
)
END = (
    (139, 101, 33, .116, -.014, 118),
    [(115,27),(227,27),(227,82),(203,88),(198,95),(187,105),(173,114),
     (158,121),(151,129),(140,132),(116,131),(115,112)],
    [(102,85),(122,84),(128,89),(129,95),(134,100),(135,106),(136,111),
     (137,115),(138,118),(140,121),(143,123),(146,126),(147,129),
     (147,133),(146,137),(145,141),(142,147),(105,149)],
)


def place_setting(settings, scale=1, dx=0, dy=0):
    (cx,cy,ty,sx,shear,neck), *outlines = settings
    return ((cx*scale+dx,cy*scale+dy,ty*scale+dy,sx*scale,shear*scale,neck*scale+dy),
            *[[(round(x*scale+dx), round(y*scale+dy)) for x,y in points] for points in outlines])

REST_FRAME = place_setting(REST, scale=512/724)
END_FRAME = place_setting(END, dx=-26,dy=1)


def polygon(size, points, detail=1):
    result = Image.new("L", (size[0]*detail,size[1]*detail))
    ImageDraw.Draw(result).polygon([(x*detail,y*detail) for x,y in points], fill=255)
    if detail > 1:
        result = result.resize(size,Image.Resampling.LANCZOS)
    return np.asarray(result)


def portrait(path):
    with Image.open(path) as asset:
        data = np.array(asset.convert("RGBA"))
    # Keep the painted wrapping and hair. The blank face and neck carry the same
    # matte ink as the established portraits.
    ink = polygon((data.shape[1],data.shape[0]), [
        (282,365),(347,359),(396,363),(421,391),(439,433),(482,478),(509,515),
        (532,577),(583,618),(620,697),(657,753),(708,775),(772,789),(807,827),
        (812,950),(567,973),(309,837),(274,701),
    ]) != 0
    data[ink,:3] = (8,7,5)
    data[data[:,:,3] < 9] = 0
    return Image.fromarray(data)


def register(frame, head, settings):
    (cx,cy,ty,sx,shear,neckline), erase_outline, protect_outline = settings
    sy = (cy-ty)/(645-149)
    # Map the generated crown to the old height and return the nose to the
    # original profile. Keep the small forward lean of each individual frame.
    x0 = cx - 297*sx - 645*shear
    y0 = ty - 149*sy
    # Prefilter large source brush strokes before the final subpixel transform.
    reduction = 2 * max(sx,sy)
    reduced = head.resize((round(head.width*reduction),round(head.height*reduction)),Image.Resampling.LANCZOS)
    u,v = reduced.width/head.width,reduced.height/head.height
    transform = (u/sx,-u*shear/(sx*sy),-u*x0/sx+u*shear*y0/(sx*sy),0,v/sy,-v*y0/sy)
    fitted = np.array(reduced.transform(frame.size,Image.Transform.AFFINE,transform,Image.Resampling.BICUBIC))
    original = np.asarray(frame)
    clear = polygon(frame.size,erase_outline) != 0
    # Land the generated throat against the original neck silhouette. The
    # collar and the raised hand stay in front of the fitted head.
    occupied = original[:,:,3] > 8
    fitted[~clear & occupied] = 0
    rows = np.arange(frame.height)[:,None]
    fitted[(rows >= neckline) & ~occupied] = 0
    base = original.copy()
    base[clear] = 0
    composed = Image.alpha_composite(Image.fromarray(base),Image.fromarray(fitted))
    if protect_outline:
        # Preserve the painted hand itself. A broad hole around the fingers
        # clips the replacement jaw into a sharp notch when the hand is raised.
        hand = original.copy()
        coverage = polygon(frame.size,protect_outline,detail=4)
        hand[:,:,3] = np.where(clear,np.rint(original[:,:,3]*coverage.astype(float)/255),0).astype(np.uint8)
        composed.alpha_composite(Image.fromarray(hand))
    return composed


def build(source, output, head):
    sheets = [
        (STILL, 724, {2:REST}),
        (GESTURE, 512, {2:END}),
        (ACTION, 512, {0:REST_FRAME,1:MID_FRAME,2:END_FRAME}),
    ]
    for rel,side,cells in sheets:
        with Image.open(source/rel) as art:
            atlas = art.convert("RGBA")
        for index, settings in cells.items():
            x,y = index%3*side,index//3*side
            tile = atlas.crop((x,y,x+side,y+side))
            atlas.paste(register(tile,head,settings),(x,y))
        output_path = output/rel
        output_path.parent.mkdir(parents=True,exist_ok=True)
        atlas.save(output_path)


if __name__=="__main__":
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,required=True,help="Directory containing the original story atlases")
    parser.add_argument("--output",type=Path,required=True,help="Directory for the corrected story atlases")
    parser.add_argument("--head",type=Path,default=here/"portrait-sources"/HEAD)
    args = parser.parse_args()
    build(args.source,args.output,portrait(args.head))
