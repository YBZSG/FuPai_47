"""Fit the supplied, retopologized scholar to the creek encounter's existing fan rig."""
import argparse
import copy
import json
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

from game_figures import GameGLB, array, read_glb, smooth, transforms


def surface_graph(points, faces):
    edges = np.unique(np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1), axis=0)
    length = np.linalg.norm(points[edges[:, 1]] - points[edges[:, 0]], axis=1)
    return coo_matrix((length, edges.T), shape=(len(points), len(points))).tocsr()


def sleeve_attachment(points, faces, parts):
    x, y, _ = points.T
    upper = faces[parts == 8]
    ids = np.unique(upper)
    graph = surface_graph(points, upper)
    # The waist and the inside of a sleeve can touch in the scan. Distance
    # travels along the outer jacket only, so a skirt fold cannot select a wrist.
    waist_seam = np.intersect1d(ids, np.unique(faces[parts == 4]))
    chest = np.union1d(waist_seam, ids[((abs(x[ids]) < .061) & (y[ids] > .64)) | (y[ids] > .825)])
    arm = ids[(y[ids] < .628) | ((abs(x[ids]) > .145) & (y[ids] < .757))]
    to_arm = dijkstra(graph, directed=False, indices=arm, min_only=True)[ids]
    to_chest = dijkstra(graph, directed=False, indices=chest, min_only=True)[ids]
    influence = np.zeros(len(points))
    influence[ids] = smooth(.09, .91, to_chest / (to_arm + to_chest))
    return influence


def curl_fan_hand(points, wrist, scale, fan_origin, fan_axis):
    """Curve the four fingers of the supplied right hand around the fan ribs."""
    x,y,z = points.T
    local = (points - [.1986,.5663,-.0638])*scale
    output = local.copy()
    # Measured cross sections of the four native digits, from index to little.
    tips = np.array([.465,.459,.468,.476])
    centers_z = np.array([-.096,-.083,-.071,-.059])
    centers_x = np.array([.224,.227,.226,.221])
    knuckle_y = .513
    finger = np.abs(z[:,None]-centers_z).argmin(1)
    thumb = (x<.210)&(z<-.086)
    for i in range(4):
        ids = (finger==i)&(~thumb)&(y<knuckle_y+.003)
        h = y[ids]
        t = np.clip((knuckle_y-h)/(knuckle_y-tips[i]),0.,1.)
        cx = centers_x[i]+.002*np.sin(np.pi*t)-.009*t*t
        cz = centers_z[i]-.001*t
        rest = (np.stack([cx,h,cz],axis=1)-[.1986,.5663,-.0638])*scale
        knuckle = (np.array([centers_x[i],knuckle_y,centers_z[i]])-[.1986,.5663,-.0638])*scale
        axle = fan_origin+fan_axis*np.dot(knuckle-fan_origin,fan_axis)
        radius = knuckle-axle
        direction = 1. if np.cross(fan_axis,radius)[1]<0 else -1.
        turn = direction*np.array([2.38,2.53,2.43,2.18])[i]*t
        rot = Rotation.from_rotvec(fan_axis[None,:]*turn[:,None])
        target = axle+rot.apply(radius)+rot.apply(local[ids]-rest)
        blend = smooth(0.,.17,t)[:,None]
        output[ids] += blend*(target-local[ids])
    thumb_fold = smooth(.0,.034,.532-y[thumb])
    output[thumb] += thumb_fold[:,None]*np.array([.018,-.002,.009])
    return output+wrist


def tailor(source, template, pattern, out):
    d = np.load(source)
    xyz, f, part = d['xyz'],d['faces'],d['parts']
    uv = d['uv'].copy()

    source_points = xyz * [-1.,1.,-1.] / np.ptp(xyz[:,1])
    arm_at = d['arm']
    # Preserve coincident positions at sewn seams, but give panel contacts separate vertices.
    keys, remap = np.unique(np.c_[f.ravel(), np.repeat(part, 3)], axis=0, return_inverse=True)
    faces = remap.reshape(-1, 3)
    source_id, material = keys.T
    P = source_points[source_id]
    x, y, z = P.T
    A = abs(x)
    sleeve = np.isin(material,[11,12])
    arm_skin = np.isin(material,[16,17,18,19])
    jacket = (material==8) | sleeve
    arm = np.where(material==8,arm_at[source_id],(sleeve | arm_skin).astype(float))
    doc, binary = read_glb(template)
    _, world = transforms(doc)
    nodes = {n["name"]: i for i, n in enumerate(doc["nodes"])}
    M = {name: world[i][:3, 3] for name, i in nodes.items()}
    pattern = json.loads(pattern.read_text(encoding='utf-8'))
    patches = {p["name"]: p for p in pattern["patches"]}
    sy = [0., .060, .265, .525, .794, .855, 1.]
    height = (M["ShoulderR"][1]-M["ThighR"][1])/(sy[4]-sy[3])
    dest_y = [-.038, M["AnkleR"][1]+.025, M["ShinR"][1], M["Pelvis"][1],
              M["ShoulderR"][1], M["Head"][1], M["Head"][1]+.145*height]
    dst = P*height
    dst[:, 1] = np.interp(y, sy, dest_y)
    bones = [doc["nodes"][i]["name"].removeprefix("Cloth") for i in doc["skins"][0]["joints"]]
    bones.extend(['ShoulderFoldL','ShoulderFoldR'])
    W = {key: np.zeros(len(y)) for key in bones}
    upper = smooth(.63, .75, y)
    head = smooth(.803, .865, y)
    head[np.isin(material, [0, 2, 3])] = 1.
    pants = np.isin(material, [20,21])
    legs = pants*(1.-smooth(.46, .57, y))*(1.-.72*(1.-smooth(.014,.063,A))*smooth(.23,.46,y))
    trunk = (1.-arm)*(1.-legs)
    W['Head'] = trunk*head
    W['Torso'] = trunk*(1.-head)*upper
    W['Pelvis'] = trunk*(1.-head)*(1.-upper)
    coord = np.zeros((len(P), 2))
    mass = np.zeros(len(P))
    row_start = {}
    row = 0
    for p in pattern['patches']:
        row_start[p['name']] = row
        row += p['rows']+1

    for side, sign in [('L', -1.), ('R', 1.)]:
        sh, el, wr = [M[k+side] for k in ('Shoulder','Elbow','Wrist')]
        wrist_y, elbow_y, shoulder_y = .5663, .678, .794
        stations = np.array([[sign*.1986,wrist_y,-.0638],[sign*.153,elbow_y,-.010],
                             [sign*.113,shoulder_y,-.004]])
        poses = np.stack((wr,el,sh))
        ay = np.maximum(y, wrist_y)
        axis = np.column_stack([np.interp(ay, stations[:, 1], stations[:, i]) for i in range(3)])
        fitted = np.column_stack([np.interp(ay, stations[:, 1], poses[:, i]) for i in range(3)])
        hand_arm = fitted + (P-axis)*height
        hand_arm[:, 0] += sign*.088*smooth(.014, .32, wrist_y-y)
        # The digitized sleeve ends in two long slivers where it touched the
        # skirt. Turn the excess length into a compact trailing fold.
        tip = np.maximum(.335-y,0.)*sleeve
        hand_arm[:,1] += height*(tip - .062*np.tanh(tip/.062))
        hand_arm[:,2] += .04*smooth(0.,.16,tip)
        fraction = arm*(x*sign > 0)
        dst += fraction[:, None]*(hand_arm - np.column_stack((x*height, np.interp(y,sy,dest_y), z*height)))
        fore = 1.-smooth(elbow_y-.048, elbow_y+.048, y)
        palm = np.where(np.isin(material,[16,17]),1.,arm_skin*(1.-smooth(wrist_y-.008, wrist_y+.018,y)))
        W['Shoulder'+side] = fraction*(1.-fore)
        W['Elbow'+side] = fraction*fore*(1.-palm)
        W['Wrist'+side] = fraction*fore*palm
        lr = smooth(-.05, .05, sign*x)
        shift = M['Ankle'+side][0] - sign*.068*height
        dst[:,0] += legs*lr*shift
        knee = 1.-smooth(.23,.31,y)
        ankle = 1.-smooth(.067,.135,y)
        W['Thigh'+side] = legs*lr*(1.-knee)
        W['Shin'+side] = legs*lr*knee*(1.-ankle)
        W['Ankle'+side] = legs*lr*knee*ankle

        # The sleeve opening lies along the forearm. Each simulated strip hangs
        # from its own point on that opening, including when the fan turns over.
        name = 'Sleeve'+side
        p = patches[name]
        cols, rows = p['cols'], p['rows']
        t = np.linspace(0., 1., rows)
        lip_y = shoulder_y+(wrist_y-shoulder_y)*t
        lip = np.column_stack([np.interp(lip_y, stations[:,1], poses[:,i]) for i in range(3)])
        length = height*(.10+.45*smooth(.03,.59,t))
        drape = np.linspace(0., 1., cols)[None,:,None]
        drop_vector = np.column_stack((sign*.040*t, -length, .045*t))
        grid = lip[:,None,:] + drape*drop_vector[:,None,:]
        p['points'] = np.round((grid-sh).reshape(-1,3),6).tolist()
        p['pin_targets'] = {}
        weights = np.tile(np.linspace(.48,.92,cols),(rows,1))
        weights[:,0] = 0.
        for r, source_y in enumerate(lip_y):
            pin = ('Shoulder' if source_y > elbow_y else 'Elbow')+side
            p['pin_targets'][str(r*cols)] = dict(joint=pin, local=(lip[r]-M[pin]).round(6).tolist())
        p['inv_mass'] = weights.ravel().round(4).tolist()
        p['max_slack'] = .074
        lip_height = np.maximum(y, wrist_y+.098*smooth(-.064,.060,z))
        along = np.clip((shoulder_y-lip_height)/(shoulder_y-wrist_y),0.,1.)
        drop = np.maximum(lip_height-y-(tip-.062*np.tanh(tip/.062)),0.)
        across = np.clip(drop/(.10+.45*smooth(.03,.59,along)),0.,1.)
        ids = sleeve & (x*sign>0)
        mass[ids] = (fraction*smooth(.005,.095,drop))[ids]
        coord[ids] = np.c_[(.5+across*(cols-1))/8., row_start[name]+.5+along*(rows-1)][ids]

    # Four sewn quadrants share the same physical hem ring. Both sides of a
    # seam interpolate exactly the same particles from waist to floor.
    skirt = material==1
    center_z = -.016*height
    theta = np.mod(np.arctan2(dst[:,0], -(dst[:,2]-center_z)),np.pi*2.)
    radius = np.hypot(dst[:,0], dst[:,2]-center_z)
    y_top, y_bottom = np.interp([.626,.006],sy,dest_y)
    depth = np.clip((y_top-dst[:,1])/(y_top-y_bottom),0.,1.)
    quad_names = ['FrontR','BackR','BackL','FrontL']
    rc = patches['FrontR']['rows']
    cc = patches['FrontR']['cols']
    ring_count = 4*(cc-1)
    angles = np.arange(ring_count)*2.*np.pi/ring_count
    levels = np.linspace(0.,1.,rc)
    samples = np.c_[np.cos(theta[skirt])*.2, np.sin(theta[skirt])*.2,depth[skirt]]
    tree = cKDTree(samples)
    query = np.stack(np.broadcast_arrays(np.cos(angles)[None,:]*.2,np.sin(angles)[None,:]*.2,levels[:,None]),axis=-1)
    _, nearest = tree.query(query,k=24)
    rads = np.median(radius[skirt][nearest],axis=-1)
    ring = np.stack(np.broadcast_arrays(rads*np.sin(angles),y_top+levels[:,None]*(y_bottom-y_top),
                                         center_z-rads*np.cos(angles)),axis=-1)
    pattern['seams'] = []
    for index,name in enumerate(quad_names):
        p = patches[name]
        ids = np.arange(index*(cc-1),(index+1)*(cc-1)+1)%ring_count
        grid = ring[:,ids]
        local = grid-M['Pelvis']
        p['points'] = local.reshape(-1,3).round(6).tolist()
        p['pin_targets'] = {str(i):dict(joint='Pelvis', local=point.round(6).tolist()) for i,point in enumerate(local[0])}
        quadrant = (theta >= index*np.pi/2) & (theta < (index+1)*np.pi/2)
        selected = skirt & quadrant
        across = theta/(np.pi/2)-index
        coord[selected] = np.c_[(.5+across*(cc-1))/8.,row_start[name]+.5+depth*(rc-1)][selected]
        mass[selected] = (smooth(.02,.26,depth)*smooth(.04,.13,radius)*.76)[selected]
        pattern['seams'].append(dict(a_patch=name,b_patch=quad_names[(index+1)%4],
                                     pairs=[[j*cc+cc-1,j*cc] for j in range(rc)]))
    # The shader adds a world-space displacement measured from the patch
    # anchor. That part of the skin must follow the very same anchor.
    for key in W:
        W[key] *= 1.-mass
    W['Pelvis'][skirt] += mass[skirt]
    for side,sgn in [('L',-1.),('R',1.)]:
        mask=sleeve&(x*sgn>0)
        W['Shoulder'+side][mask] += mass[mask]
        # Share the rotation through the shoulder socket on the outer fabric.
        socket = jacket * (x*sgn>0)*smooth(.670,.742,y)
        transfer = np.minimum(W['Torso'],W['Shoulder'+side])*socket
        W['Torso'] -= transfer
        W['Shoulder'+side] -= transfer
        W['ShoulderFold'+side] += 2.*transfer
    weights = np.column_stack([W[k] for k in bones])
    assert np.allclose(weights.sum(1),1.) and np.isfinite(dst).all()

    # Preserve the fan morph and control skeleton. The fan is
    # vertex-painted and has no UV chart, so supply its tangent explicitly.
    game = GameGLB()
    for field in ('nodes','scenes','skins','meshes','materials','textures','images'):
        game.doc[field] = copy.deepcopy(doc[field])
    def take_accessor(i):
        a = doc['accessors'][i]
        k = game.accessor(array(doc,binary,i),a['type'],a['componentType'])
        if a.get('normalized'):
            game.doc['accessors'][k]['normalized'] = True
        return k
    skin = game.doc['skins'][0]
    matrices = array(doc,binary,skin['inverseBindMatrices']).reshape(-1,4,4).tolist()
    for side in ('L','R'):
        name = 'ShoulderFold'+side
        sh = M['Shoulder'+side]
        rel = (sh-M['Torso']).tolist()
        game.node(name,nodes['Torso'],translation=rel)
        skin['joints'].append(game.node('Cloth'+name,nodes['TrouserRig'],translation=sh.tolist()))
        inv = np.eye(4)
        inv[3,:3] = -sh
        matrices.append(inv.tolist())
    skin['inverseBindMatrices'] = game.accessor(matrices,'MAT4')
    body_meshes = {doc['nodes'][i]['mesh'] for n,i in nodes.items() if (n.startswith(('InkPart','Soft boot')) or n=='ClosedGripR') and 'mesh' in doc['nodes'][i]}
    for i, mesh in enumerate(game.doc['meshes']):
        if i not in body_meshes:
            for prim in mesh['primitives']:
                original = prim['attributes'].copy()
                prim['indices'] = take_accessor(prim['indices'])
                for attributes in [prim['attributes'],*prim.get('targets',[])]:
                    for k in attributes:
                        attributes[k] = take_accessor(attributes[k])
                if 'TEXCOORD_0' not in original:
                    n = array(doc,binary,original['NORMAL'])
                    axis = np.eye(3)[np.abs(n).argmin(1)]
                    tangent = np.cross(n,axis)
                    tangent /= np.maximum(np.linalg.norm(tangent,axis=1,keepdims=True),1e-12)
                    prim['attributes']['TANGENT'] = game.accessor(np.c_[tangent,np.ones(len(n))],'VEC4')
    right = material==16
    fan_origin = np.array([.016,-.076,.025])
    fan = game.doc['nodes'][nodes['PaperFan']]
    fan['translation'] = fan_origin.tolist()
    fan_axis = Rotation.from_quat(fan['rotation']).apply([0.,0.,-1.])
    dst[right] = curl_fan_hand(P[right],M['WristR'],height,fan_origin,fan_axis)
    normals = np.zeros_like(dst)
    backing = np.zeros_like(dst)
    tri = dst[faces]
    area = np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    surface = d['surface']==0
    for column in faces.T:
        np.add.at(normals,column[surface],area[surface])
        np.add.at(backing,column[~surface],area[~surface])
    interior = np.linalg.norm(normals,axis=1)<1.e-10
    normals[interior] = backing[interior]
    # Both cut edges meet at the same ring in rest and in action. Keep the
    # ink lighting continuous over the top of the assembled shoulder.
    seam = d['seam'][source_id]
    for stitch in np.unique(seam[seam>=0]):
        vertices = seam==stitch
        normals[vertices] = normals[vertices].sum(0)
    normals /= np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1e-12)
    C = np.ones((len(P),4))
    C[:,3] = mass
    uv[:,:,0] += 4.
    x_face,y_face,_ = P[faces].mean(1).T
    group = np.full(len(faces),'InkPartTunic',dtype='U24')
    group[part==1] = 'InkPartRobeSkirt'
    group[part==20] = 'InkPartTrouserR'
    group[part==21] = 'InkPartRobeLining'
    group[np.isin(part,[4,6])] = 'InkPartSash'
    group[part==11] = 'InkPartSleeveL'
    group[part==12] = 'InkPartSleeveR'
    group[part==16] = 'ClosedGripR'
    group[part==17] = 'InkPartFreeHandL'
    group[part==18] = 'InkPartCuffR'
    group[part==19] = 'InkPartCuffL'
    for side,slug in [('L',21),('R',20)]:
        group[(part==slug)&(y_face<.066)] = 'Soft boot '+side
    joints = np.argsort(-weights,axis=1)[:,:4]
    weights = np.take_along_axis(weights,joints,axis=1)
    weights /= weights.sum(1)[:,None]
    sleeve_parent = next(i for i,n in enumerate(doc['nodes']) if nodes['InkPartTunic'] in n.get('children',[]))
    for name in sorted(set(group)):
        sel = group==name
        inds = faces[sel].ravel()
        st = np.ascontiguousarray(uv[sel].reshape(-1,2),dtype='f')
        _,first,ix = np.unique(np.c_[inds,st.view('i4')],axis=0,return_index=True,return_inverse=True)
        vid = inds[first]
        boot = name.startswith('Soft boot')
        rigid = boot or name=='ClosedGripR'
        bind = 'WristR' if name=='ClosedGripR' else 'Ankle'+name[-1]
        p = dst[vid]-M[bind] if rigid else dst[vid]
        attributes = {k:game.accessor(data,kind) for k,data,kind in [
            ('POSITION',p,'VEC3'),('NORMAL',normals[vid],'VEC3'),('TEXCOORD_0',st[first],'VEC2'),
            ('TEXCOORD_1',coord[vid],'VEC2'),('COLOR_0',C[vid],'VEC4')]}
        if not rigid:
            attributes['JOINTS_0'] = game.accessor(joints[vid],'VEC4',5121)
            attributes['WEIGHTS_0'] = game.accessor(weights[vid],'VEC4')
        prim = dict(attributes=attributes,indices=game.accessor(ix,'SCALAR',5123 if len(vid)<65536 else 5125),material=0)
        if name in nodes:
            game.doc['meshes'][doc['nodes'][nodes[name]]['mesh']]['primitives'] = [prim]
        else:
            game.node(name,sleeve_parent,mesh=game.mesh(name,prim),skin=0)
    game.doc['asset']['generator'] = 'Fupai | fitted scholar robe and sleeve linings'
    out.mkdir(parents=True,exist_ok=True)
    game.write(out/'hermit.glb')
    (out/'hermit_cloth.json').write_text(json.dumps(pattern,separators=(',',':')),encoding='utf-8')
    print(f"{len(faces)} body triangles, {np.count_nonzero(d['surface'])} lining triangles")


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for argument in ('source','rig_template','cloth_template','output_directory'):
        parser.add_argument(argument,type=Path)
    args = parser.parse_args()
    tailor(args.source,args.rig_template,args.cloth_template,args.output_directory)
