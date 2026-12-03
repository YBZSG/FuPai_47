"""Turn the projected reference painting into a diffuse-only cloth atlas in Blender."""
import bpy
import numpy as np


# Dyes are sRGB. Each role keeps its own cloth, bindings and metalwork.
DYES = {
    "hero": {"Tunic": (164,156,146), "RobeSkirt": (164,155,145), "Sleeve": (161,152,142),
             "Trousers": (67,68,70), "Sash": (90,72,61), "Scarf": (142,64,51)},
    "hermit": {"Tunic": (165,159,137), "RobeSkirt": (157,153,130), "Sleeve": (165,159,137),
               "Sash": (100,87,66)},
    "rider": {"Tunic": (73,77,89), "RidingCoat": (71,75,92), "Sleeve": (80,83,98),
              "Trousers": (66,68,79), "Sash": (89,68,57), "Cape": (139,65,49)},
}
SWATCHES = {"silk": (164,158,136), "reverse": (135,132,113), "binding": (197,185,157),
            "underrobe": (189,180,153), "outer": (153,149,126), "shoe": (68,65,57),
            "cord": (97,77,52), "jade": (134,159,137), "tie": (63,60,50),
            "traveler": (166,155,142), "trouser": (78,77,79), "selvage": (136,121,108),
            "vermilion": (146,67,48), "sash": (110,99,81), "sashlight": (124,111,91),
            "puttee": (87,76,65), "scarf": (148,59,45), "scarf_reverse": (120,47,38),
            "wristwrap": (83,70,60), "wrap_edge": (100,85,72)}
SWATCH_COLUMNS = 32


def to_linear(c):
    return np.where(c < .04045, c/12.92, ((c+.055)/1.055)**2.4)


def swatch_uv(key, u, v):
    return ((list(SWATCHES).index(key)+.25+.50*u)/SWATCH_COLUMNS, (.23+.54*v)/32)


def bake_dyes(role, image, polygons, uv, labels):
    """Rasterize garment IDs in the original UV islands, including their mip gutters."""
    size = image.size[0]
    colors = np.empty(size*size*4, np.float32)
    image.pixels.foreach_get(colors)
    colors = colors.reshape(size,size,4)
    names, ids = np.unique([k[:-1] if k in ("SleeveR","SleeveL") else k for k in labels],
                           return_inverse=True)
    # Work at half resolution for the ID mask. The reference weave retains full resolution.
    grid = size//2
    triangles = uv[polygons]*grid-.5
    lo = np.clip(np.ceil(triangles.min(axis=1)).astype(int),0,grid-1)
    hi = np.clip(np.floor(triangles.max(axis=1)).astype(int),0,grid-1)
    spans = np.maximum(1,hi-lo+1)
    bucket = np.ceil(np.log2(spans)).astype(int)
    mask = np.zeros((grid,grid),np.uint8)
    for bx,by in np.unique(bucket,axis=0):
        w,h = 2**bx,2**by
        yy,xx = np.mgrid[0:h,0:w]
        selected = np.flatnonzero((bucket==[bx,by]).all(axis=1))
        for group in np.array_split(selected,max(1,int(np.ceil(len(selected)*w*h/180000)))):
            x = lo[group,0,None,None]+xx
            y = lo[group,1,None,None]+yy
            a,b,c = triangles[group].transpose(1,0,2)
            checks = []
            for first,last in ((a,b),(b,c),(c,a)):
                d = last-first
                checks.append(d[:,0,None,None]*(y-first[:,1,None,None])-d[:,1,None,None]*(x-first[:,0,None,None]))
            inside = ((np.minimum.reduce(checks)>=-1.e-5)|(np.maximum.reduce(checks)<=1.e-5))&(x<grid)&(y<grid)
            who,j,i = np.nonzero(inside)
            mask[y[who,j,i],x[who,j,i]]=ids[group[who]]+1
    for _ in range(8):
        grown = np.pad(mask,1,mode="edge")
        mask = np.where(mask,mask,np.maximum.reduce([grown[:-2,1:-1],grown[2:,1:-1],
                                                     grown[1:-1,:-2],grown[1:-1,2:]]))
    mask = mask.repeat(2,axis=0).repeat(2,axis=1)
    luma=colors[:,:,:3]@np.array([.27,.58,.15],np.float32)
    for idx,name in enumerate(names,1):
        if name not in DYES[role] and name not in ("Hat","Boot","Plume","Breastplate","Pauldron","Helmet"): continue
        area = mask==idx
        # Blender's byte image buffer exposes encoded RGB (the imported PNG byte / 255).
        srgb = colors[area,:3]
        luminance = luma[area]
        blur=luma*area
        valid=area.astype(np.float32)
        for axis in (0,1):
            for step in (1,2,4):
                blur=.5*blur+.25*(np.roll(blur,step,axis)+np.roll(blur,-step,axis))
                valid=.5*valid+.25*(np.roll(valid,step,axis)+np.roll(valid,-step,axis))
        yarn=np.clip((luminance-blur[area]/np.maximum(.00001,valid[area])),-.19,.19)
        # Only local weave and hue enter cloth albedo. The game lights the broad folds.
        tint = (srgb-luminance[:,None])
        if name in DYES[role]:
            dye = np.asarray(DYES[role][name])/255
            cloth = dye+.42*yarn[:,None]+.56*(tint-np.median(tint,axis=0))
        else:
            # Keep the thin painted bindings, helmet rivets and basket weave.
            cloth=np.median(luminance)+tint+.79*yarn[:,None]+.28*(luminance-np.median(luminance))[:,None]
        if role=="hero" and name in ("RobeSkirt","Tunic","Sleeve"):
            # Distinguish the vermilion tie and the wrapped leather at the wrist from linen.
            red = np.clip(((srgb[:,0]-srgb[:,1])-.080)/.13,0,1)
            cloth = cloth*(1-red[:,None])+(np.array([.53,.25,.18])+.32*yarn[:,None])*red[:,None]
        colors[area,:3]=np.clip(cloth,0,1)
    strip = size//32
    colors[strip:] = colors[(np.arange(size-strip)*size/(size-strip)).astype(int)].copy()
    for i,value in enumerate(SWATCHES.values()):
        colors[:strip,i*size//SWATCH_COLUMNS:(i+1)*size//SWATCH_COLUMNS,:3]=np.asarray(value)/255
    colors[:,:,3]=1.
    pigment = bpy.data.images.new(role+"_cloth_dyes",width=size,height=size,alpha=False)
    pigment.pixels.foreach_set(colors.ravel())
    pigment.update()
    pigment.pack()
    return pigment
