"""Project the three approved costume views onto a lighter copy of a Hunyuan mesh."""
import argparse
from pathlib import Path

import cv2
import pymeshlab
from numba import njit
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.interpolate import PchipInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from skimage.measure import marching_cubes
import trimesh
import xatlas


@njit(cache=True)
def raster(xy, faces, size, depth):
    """Rasterize a depth image and store the owning triangle and its barycentrics."""
    owner = np.full((size, size), -1, np.int32)
    bary = np.zeros((size, size, 2), np.float32)
    zbuffer = np.full((size, size), -1e5, np.float32)
    for i in range(len(faces)):
        a, b, c = faces[i]
        ax, ay = xy[a]
        bx, by = xy[b]
        cx, cy = xy[c]
        d = (by-cy)*(ax-cx) + (cx-bx)*(ay-cy)
        if abs(d) < 1e-7:
            continue
        for y in range(max(0, int(np.ceil(min(ay, by, cy)))), min(size-1, int(np.floor(max(ay, by, cy)))) + 1):
            for x in range(max(0, int(np.ceil(min(ax, bx, cx)))), min(size-1, int(np.floor(max(ax, bx, cx)))) + 1):
                wa = ((by-cy)*(x-cx)+(cx-bx)*(y-cy))/d
                wb = ((cy-ay)*(x-cx)+(ax-cx)*(y-cy))/d
                wc = 1-wa-wb
                if min(wa, wb, wc) < -1e-5:
                    continue
                z = wa*depth[a] + wb*depth[b] + wc*depth[c]
                if z >= zbuffer[y, x]:
                    owner[y, x] = i
                    zbuffer[y, x] = z
                    bary[y, x, 0], bary[y, x, 1] = wa, wb
    return owner, bary, zbuffer


def row_landmarks(mask):
    # Foreground quantiles follow the gap between the elbows and waist.
    quantiles = [0, .08, .23, .38, .5, .62, .77, .92, 1]
    rows = np.flatnonzero(np.any(mask, axis=1))
    values = np.array([np.quantile(np.flatnonzero(mask[y]), quantiles) for y in rows])
    samples = np.arange(mask.shape[0])
    return nd.gaussian_filter1d(np.stack([np.interp(samples,rows,col) for col in values.T], axis=1), 3, axis=0)


def project_view(mesh, image_path, across, camera, mirrored):
    image = np.array(Image.open(image_path).convert("RGBA"))
    if mirrored:
        image = image[:, ::-1].copy()
    rgb, mask = image[:, :, :3], image[:, :, 3] > 128
    ys = np.flatnonzero(mask.any(axis=1))
    v = np.asarray(mesh.vertices)
    h = np.ptp(v[:,1])
    px, py = v @ across, -v[:,1]
    scale = (ys[-1]-ys[0])/h
    xx = (px-(px.min()+px.max())/2)*scale + 511.5
    yy = (py-py.min())*scale + ys[0]
    screen = np.column_stack((xx, yy)).astype(np.float32)
    distance = (v @ camera).astype(np.float32)
    faces = np.ascontiguousarray(mesh.faces, dtype=np.int32)
    owner, _, z = raster(screen, faces, 1024, distance)
    source = row_landmarks(owner >= 0)
    target = row_landmarks(mask)
    # Keep the excellent uniform alignment of these orthographic boards. A
    # bounded correction follows differences between the inferred and drawn body.
    xi = np.clip(np.rint(xx).astype(int),0,1023)
    yi = np.clip(np.rint(yy).astype(int),0,1023)
    # Follow the change in silhouette without bending the ink strokes through
    # every gap in a fold, separated finger or floating ribbon.
    span = nd.gaussian_filter1d((target[:,7]-target[:,1])/np.maximum(3,source[:,7]-source[:,1]),8)
    shift = nd.gaussian_filter1d(target[:,4]-source[:,4],7)
    affine = source[yi,4] + shift[yi] + (xx-source[yi,4])*np.clip(span[yi],.82,1.20)
    adjusted = affine.copy()
    lower_legs=np.clip((.36-(v[:,1]-v[:,1].min())/h)/.08,0,1) if image_path.parent.name!="hermit" else np.zeros(len(v))
    for y in np.unique(yi):
        ids = yi == y
        detailed = np.interp(xx[ids], source[y], target[y])
        adjusted[ids] += np.clip(detailed-affine[ids],-12,12)*.5
        adjusted[ids] += lower_legs[ids]*(detailed-adjusted[ids])
    depth = nd.maximum_filter(z, size=3)[yi,xi]
    visible = np.exp(-np.maximum(depth-distance-.005*h,0)/(.010*h))
    direction = np.maximum(mesh.metadata["paint_normals"] @ camera,0)
    weights = (.04+direction)**3 * (.002+.998*visible)
    low_visible=np.exp(-np.maximum(depth-distance-.012*h,0)/(.022*h))
    old_weights=(.035+np.maximum(mesh.vertex_normals@camera,0))**2.5*(.012+.988*low_visible)
    weights+=lower_legs*(old_weights-weights)
    if mirrored:
        weights *= .40
    nearest = nd.distance_transform_edt(~mask, return_distances=False, return_indices=True)
    extended = rgb[tuple(nearest)]
    hand_mask = np.zeros(mask.shape,np.uint8)
    role = image_path.parent.name
    if image_path.stem == "right":
        outline = {
            "hero": [(547,484),(574,479),(589,502),(598,539),(588,543),(583,562),(567,567),(550,551),(544,529)],
            "hermit": [(556,464),(578,455),(592,466),(607,514),(601,526),(596,548),(576,552),(555,537),(552,509)],
            "rider": [(523,474),(558,467),(573,492),(578,526),(568,533),(556,556),(537,559),(523,545),(517,522)],
        }[role]
        cv2.fillPoly(hand_mask,[np.array(outline,dtype=np.int32)],255)
        if mirrored:
            hand_mask=hand_mask[:,::-1].copy()
    else:
        cols=np.arange(1024)
        center=(target[:,0]+target[:,-1])*.5
        lateral=np.abs(cols[None,:]-center[:,None])/np.maximum(1,(target[:,-1]-target[:,0])[:,None])
        hand_mask[mask & (lateral>.37) & (np.arange(1024)[:,None] > {"hero":479,"hermit":452,"rider":467}[role]) & (np.arange(1024)[:,None] < 571)]=255
    is_ink=(hand_mask>0) & mask & (rgb.max(axis=2)<92) & ((rgb.max(axis=2)-rgb.min(axis=2))<22)
    near_skin=nd.distance_transform_edt(~is_ink,return_distances=False,return_indices=True)
    skin=extended[tuple(near_skin)]
    occluder=cv2.dilate(is_ink.astype(np.uint8),np.ones((7,7),np.uint8))>0
    clean=mask & ~occluder
    near_cloth=nd.distance_transform_edt(~clean,return_distances=False,return_indices=True)
    cloth=rgb[tuple(near_cloth)]
    cloth=cv2.inpaint(cloth,(mask & occluder).astype(np.uint8)*255,6,cv2.INPAINT_TELEA)
    return np.column_stack((adjusted,yy)).astype(np.float32), weights.astype(np.float32), cloth, hand_mask, skin


def open_sleeves_and_fingers(smooth, raw, lo, n, role):
    height = raw.extents[1]
    coords = [(np.arange(offset,offset+length)/steps*2.02-1.01)/height
              for offset,length,steps in zip(lo,smooth.shape,n)]
    xs,levels,zs = coords
    levels = levels-raw.bounds[0,1]/height
    if role == "hermit":
        # Follow the edge of the hanging sleeve from its tip to the armpit.
        # The upper sleeve still joins the shoulder and the robe stays closed.
        for j in np.flatnonzero((levels>.277)&(levels<.752)):
            q=levels[j]
            center=np.interp(q,[.277,.304,.335,.40,.48,.58,.68,.752],
                               [.209,.179,.152,.137,.126,.110,.091,.090])
            center=center+.36*(zs-.054)+.006*((zs-.054)/.103)**2
            distance=np.abs(np.abs(xs[:,None]+.001)-center[None,:])
            width=.0046*min(1.,(.752-q)/.019)
            smooth[:,j,:]=np.minimum(smooth[:,j,:],np.clip(.5+(distance-width)/.003,0,1))
    midpoint, lateral, depth0, depth1 = {
        "hero":(-.019,.150,.040,.093),
        "hermit":(-.001,.203,.061,.111),
        "rider":(-.001,.204,.023,.081),
    }[role]
    for j in np.flatnonzero((levels>.398)&(levels<.49)):
        q=levels[j]
        outer=np.abs(xs-midpoint)>lateral
        for fraction,web in ((.23,.478),(.49,.486),(.75,.482)):
            if q>=web:continue
            center=depth0+(depth1-depth0)*fraction+.0025*np.clip((q-.435)/.051,0,1)
            halfwidth=.0017*min(1.,(web-q)/.008)
            kerf=np.clip(.5+(np.abs(zs-center)-halfwidth)/.0026,0,1)
            smooth[outer,j,:]=np.minimum(smooth[outer,j,:],kerf[None,:])


def digit_branches(mesh,role):
    v=mesh.vertices;h=mesh.extents[1];q=(v[:,1]-mesh.bounds[0,1])/h
    edges=mesh.edges_unique
    e=edges[(q[edges]<.47).all(axis=1)].T
    _,labels=connected_components(coo_matrix((np.ones(len(e[0])),e),shape=(len(v),)*2),directed=False)
    center={"hero":-.019,"hermit":-.001,"rider":-.001}[role]
    inner={"hero":.142,"hermit":.182,"rider":.171}[role]
    digits=[]
    for label in np.flatnonzero(np.bincount(labels)>7):
        ids=np.flatnonzero(labels==label)
        if .404<q[ids].min()<.468 and abs(np.median(v[ids,0])/h-center)>inner:
            digits.append(ids)
    if len(digits)!=10:
        raise ValueError(f"{role}: found {len(digits)} distal finger branches on the surface")
    return digits


def round_fingertips(mesh,role):
    # Preserve the five native branches of each hand. Round the cut sides and
    # pads with cross-sections measured along each of their own centre lines.
    v=np.asarray(mesh.vertices).copy();h=mesh.extents[1];q=(v[:,1]-mesh.bounds[0,1])/h
    for ids in digit_branches(mesh,role):
        z=q[ids];tip=z.min()
        knots=np.linspace(tip,.47,12);cross=[];radii=[]
        for level in knots:
            local=ids[np.argsort(np.abs(z-level))[:max(12,len(ids)//10)]]
            sample=v[local][:,[0,2]]/h
            low,high=np.quantile(sample,[.035,.965],axis=0)
            cross.append((low+high)/2);radii.append((high-low)/2)
        cross=nd.gaussian_filter1d(cross,1,axis=0,mode="nearest")
        center=PchipInterpolator(knots,cross)(z)
        original=v[ids][:,[0,2]]/h-center
        shaft=np.clip(np.median(radii[6:10],axis=0),[.0037,.0033],[.0073,.0066])
        direction=original/shaft
        direction/=np.maximum(1e-5,np.linalg.norm(direction,axis=1,keepdims=True))
        cap=np.sqrt(1-np.clip(1-(z-tip)/.0065,0,1)**2)
        target=center+direction*shaft*(.86+.14*np.clip((z-tip)/.026,0,1))[:,None]*cap[:,None]
        change=np.clip((.47-z)/.010,0,1)*.88
        v[np.ix_(ids,[0,2])]+=change[:,None]*(target*h-v[ids][:,[0,2]])
    mesh.vertices=v
    edges=mesh.edges_unique
    a=np.r_[edges[:,0],edges[:,1]];b=np.r_[edges[:,1],edges[:,0]]
    avg=coo_matrix((1/np.bincount(a)[a],(a,b)),shape=(len(v),)*2).tocsr()
    side=np.abs(v[:,0]/h-{"hero":-.019,"hermit":-.001,"rider":-.001}[role])
    cut={"hero":.14,"hermit":.187,"rider":.17}[role]
    active=np.clip((side-cut)/.012,0,1)*np.clip((q-.40)/.018,0,1)*np.clip((.52-q)/.027,0,1)
    for i in range(11):
        v+=active[:,None]*.53*(avg@v-v)
    mesh.vertices=v


def clean_geometry(role, raw, field):
    volume = np.load(field, mmap_mode="r")
    # Crop the field while keeping its original coordinates and the full figure.
    bound = 1.01
    n = np.array(volume.shape)
    lo = np.maximum(0,np.floor((raw.bounds[0]/bound+1)*n/2).astype(int)-5)
    hi = np.minimum(n,np.ceil((raw.bounds[1]/bound+1)*n/2).astype(int)+6)
    values = volume[tuple(slice(a,b) for a,b in zip(lo,hi))].astype(np.float32)
    if np.median(volume[0]) >= 0:
        values *= -1
    # Close short discontinuities in thin cloth below the face and hat.
    limit = -.32 if role=="hermit" else -.16
    solid = nd.gaussian_filter(values, .6) > limit
    radius = 3 if role=="hermit" else 2
    z,y,x = np.ogrid[-radius:radius+1,-radius:radius+1,-radius:radius+1]
    ball = z*z+y*y+x*x <= radius*radius
    closed = nd.binary_closing(solid, structure=ball, border_value=0)
    level = np.arange(lo[1],hi[1])/n[1]
    solid[:,(level>.07)&(level<.69),:] |= closed[:,(level>.07)&(level<.69),:]
    labels, _ = nd.label(solid)
    counts = np.bincount(labels.ravel())
    solid = nd.binary_fill_holes(labels == np.argmax(counts[1:])+1)
    smooth = nd.gaussian_filter(solid.astype(np.float32), .85)
    open_sleeves_and_fingers(smooth, raw, lo, n, role)
    verts, faces, _, _ = marching_cubes(smooth, .50173, allow_degenerate=False)
    verts = (verts+lo)/n*(2*bound)-bound
    surface = trimesh.Trimesh(verts, faces, process=False)
    edges = surface.edges_unique.T
    graph = coo_matrix((np.ones(edges.shape[1], np.uint8), edges),shape=(len(surface.vertices),)*2)
    _,labels = connected_components(graph,directed=False)
    main = np.argmax(np.bincount(labels))
    base = surface.submesh([labels[surface.faces[:,0]]==main],append=True,repair=False)
    round_fingertips(base,role)
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(vertex_matrix=np.asarray(base.vertices),face_matrix=np.asarray(base.faces,dtype=np.int32)))
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=64000,qualitythr=.72,
        preservetopology=True,preservenormal=True,optimalplacement=True)
    reduced = ms.current_mesh()
    result = trimesh.Trimesh(reduced.vertex_matrix(),reduced.face_matrix(),process=False)
    if role=="hermit":
        # In the prediction the thin tie that survived the extraction swept
        # across the face in profile. Trace its isolated branch from the knot.
        h=result.extents[1]
        level=(result.vertices[:,1]-result.bounds[0,1])/h
        e=result.edges_unique
        e=e[(level[e]<.901).all(axis=1)].T
        _, groups=connected_components(coo_matrix((np.ones(len(e[0])),e),shape=(len(level),)*2),directed=False)
        for group in np.flatnonzero(np.bincount(groups)>70):
            part=groups==group
            if .70<level[part].min()<.79 and np.median(result.vertices[part,0])<-.12*h:
                shift=np.interp(level[part],[.72,.75,.77,.79,.81,.83,.85,.87,.89,.901],
                                           [.33,.326,.311,.281,.239,.200,.146,.082,.025,0.])
                strand=np.array(result.vertices[part])
                knots=np.linspace(level[part].min(),.901,45)
                for dim in (0,2):
                    centers=np.array([np.median(strand[np.abs(level[part]-q)<.0045,dim]) if
                                        np.any(np.abs(level[part]-q)<.0045) else np.nan for q in knots])
                    good=np.isfinite(centers)
                    spine=np.interp(level[part],knots[good],centers[good])
                    narrow=np.clip((.901-level[part])/.028,0,1)*.55
                    strand[:,dim]+=narrow*(spine-strand[:,dim])
                strand[:,2]-=h*shift
                result.vertices[part]=strand
    if result.volume < 0:
        result.invert()
    if not result.is_watertight or not result.is_winding_consistent:
        raise ValueError(f"{role}: simplified isosurface has an open edge or inconsistent winding")
    return result


def finish(root, output, role, field_dir):
    raw = trimesh.load(output/role/"hunyuan-raw.glb", force="mesh")
    mesh = clean_geometry(role,raw,field_dir/f"{role}.npy")
    print(role,"baking",len(mesh.faces),flush=True)
    edges=mesh.edges_unique
    a=np.r_[edges[:,0],edges[:,1]]; b=np.r_[edges[:,1],edges[:,0]]
    average=coo_matrix((1/np.bincount(a)[a],(a,b)),shape=(len(mesh.vertices),)*2).tocsr()
    normals=np.array(mesh.vertex_normals)
    for step in range(12):
        normals=.45*normals+.55*(average@normals)
    mesh.metadata["paint_normals"]=normals/np.maximum(1e-8,np.linalg.norm(normals,axis=1,keepdims=True))
    xyz = np.eye(3)
    configs = [("front", xyz[0], xyz[2],False), ("right",xyz[2],-xyz[0],False),
               ("back",-xyz[0],-xyz[2],False), ("right",-xyz[2],xyz[0],True)]
    views = [project_view(mesh,root/role/(name+".png"),axis,normal,mirror) for name,axis,normal,mirror in configs]
    atlas = xatlas.Atlas()
    atlas.add_mesh(np.ascontiguousarray(mesh.vertices, dtype=np.float32),np.ascontiguousarray(mesh.faces, dtype=np.uint32))
    chart = xatlas.ChartOptions()
    chart.max_iterations = 1
    pack = xatlas.PackOptions()
    pack.resolution = 2048
    pack.padding = 5
    atlas.generate(chart_options=chart,pack_options=pack)
    vm, faces, uv = atlas[0]
    # Give sub-texel slivers their own padded triangles before baking. Changing
    # the shared vertices of an existing island would also move its neighbours.
    size = 2048
    ab = uv[faces[:,1]].astype(np.float64)-uv[faces[:,0]]
    ac = uv[faces[:,2]].astype(np.float64)-uv[faces[:,0]]
    slivers = np.flatnonzero(np.abs(ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0])*size**2 < .025)
    if len(slivers):
        tile = 14
        columns = size//tile
        reserved = tile * int(np.ceil(len(slivers)/columns))
        uv[:,1] *= (size-reserved)/size
        cells = np.column_stack((np.arange(len(slivers))%columns, np.arange(len(slivers))//columns))
        origin = cells*tile+[0,size-reserved]
        corners = np.asarray([[4.,4.],[10.,4.],[4.,10.]])
        islands = (origin[:,None,:]+corners)/size
        first = len(vm)
        vm = np.concatenate((vm,vm[faces[slivers]].ravel()))
        uv = np.concatenate((uv,islands.reshape(-1,2).astype(np.float32)))
        faces[slivers] = np.arange(first,len(vm)).reshape(-1,3)
    print(role, "separate UV triangles", len(slivers), flush=True)
    xy = uv.copy()
    xy[:,1] = 1-xy[:,1]
    owner,bary,_ = raster(np.ascontiguousarray(xy*size-.5),np.ascontiguousarray(faces,dtype=np.int32),size,np.zeros(len(vm),dtype=np.float32))
    used = owner >= 0
    baked = np.zeros((size,size,3),dtype=np.uint8)
    v=np.asarray(mesh.vertices)
    height=np.ptp(v[:,1])
    waist=v[np.abs((v[:,1].max()-v[:,1])/height-.39)<.015]
    center_x=(np.quantile(waist[:,0],.03)+np.quantile(waist[:,0],.97))/2
    down=(v[:,1].max()-v[:,1])/height
    side=np.abs(v[:,0]-center_x)/height
    cut, start, end = {"hero":(.148,.467,.604),"hermit":(.180,.446,.579),"rider":(.177,.454,.589)}[role]
    on_hand=np.clip((side-cut)/.013,0,1)*np.clip((down-start)/.012,0,1)*np.clip((end-down)/.014,0,1)
    if role=="hermit":
        # The back of the drooping sleeve crosses the same X/Y rectangle as
        # the fingers; exclude it using the measured depth of the palm.
        depth=v[:,2]/height
        q=1-down
        inner=np.interp(q,[.421,.46,.49,.52,.57],[.188,.179,.177,.167,.156])
        on_hand=np.clip((side-inner)/.010,0,1)*np.clip((depth-.047)/.012,0,1)*np.clip((.126-depth)/.012,0,1)
        on_hand*=np.clip((.564+.15*(depth-.084)-q)/.005,0,1)*np.clip((q-.423)/.006,0,1)
    q=1-down
    anchors=q<.47
    on_hand[anchors]=0
    for part in digit_branches(mesh,role):on_hand[part]=1
    band=(q>=.47)&(q<.514)
    hint=on_hand.copy()
    for i in range(65):
        on_hand[band]=(average@on_hand)[band]*.979+hint[band]*.021
    pigment=np.asarray({"hero":(54,52,51),"hermit":(63,56,51),"rider":(52,50,54)}[role])
    normal=np.asarray(mesh.vertex_normals)
    lighting=.72+.37*np.clip(normal@np.array([-.44,.70,.55]),0,1)+.09*(normal[:,1]+1)/2
    ink_rgb=pigment[None,:]*lighting[:,None]
    # Work in strips to bound peak memory on the author's laptop.
    for top in range(0,size,128):
        ids = owner[top:top+128]
        valid = ids>=0
        src = vm[faces[np.maximum(ids,0)]]
        w = bary[top:top+128]
        w = np.dstack((w,1-w.sum(axis=2)))
        accum = np.zeros((ids.shape[0],size,3),dtype=np.float32)
        total = np.zeros(ids.shape,dtype=np.float32)
        actual_hand=(on_hand[src]*w).sum(axis=2).astype(np.float32)
        skin_shade=(ink_rgb[src]*w[:,:,:,None]).sum(axis=2)
        for coords,weights,colors,hand_mask,skin in views:
            grid = (coords[src]*w[:,:,:,None]).sum(axis=2).astype(np.float32)
            contribution = (weights[src]*w).sum(axis=2)
            sample = cv2.remap(colors,grid,None,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
            ink=cv2.remap(hand_mask,grid,None,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE).astype(np.float32)/255
            contribution *= 1-.997*ink*(1-actual_hand)
            restore=actual_hand[:,:,None]
            hand_sample=cv2.remap(skin,grid,None,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
            hand_color=skin_shade+np.clip(hand_sample.astype(np.float32)-pigment,-16,16)*.10
            sample=sample*(1-restore)+hand_color*restore
            accum += sample*contribution[:,:,None]
            total += contribution
        baked[top:top+128][valid] = np.rint(accum[valid]/total[valid,None]).clip(0,255).astype(np.uint8)
    nearest = nd.distance_transform_edt(~used,return_distances=False,return_indices=True)
    texture = Image.fromarray(baked[tuple(nearest)])
    mat = trimesh.visual.material.PBRMaterial(name=role+"_ink",baseColorTexture=texture,metallicFactor=0,roughnessFactor=.98)
    visual = trimesh.visual.texture.TextureVisuals(uv=uv,material=mat)
    asset = trimesh.Trimesh(vertices=mesh.vertices[vm],faces=faces,vertex_normals=mesh.vertex_normals[vm],visual=visual,process=False)
    dest = output/role/"hunyuan-color.glb"
    asset.export(dest)
    print(role,"saved",dest.stat().st_size,flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("roles", nargs="+")
    p.add_argument("--fields", required=True, type=Path)
    a=p.parse_args()
    for role in a.roles:
        finish(a.root,a.output,role,a.fields)
