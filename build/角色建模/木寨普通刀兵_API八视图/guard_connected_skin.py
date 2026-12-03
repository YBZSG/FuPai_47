"""Fit a Y-up garment skin to the actual sleeve/torso junctions of a new sculpt."""
import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import spsolve
from guard_arm_surface import arm_connections

def fit_connected_sleeves(rest, posed_rest, faces, weights, bone_names, source_joints, bind_joints):
    def ramp(low, high, value):
        t = np.clip((value - low) / (high - low), 0., 1.)
        return t*t*(3.-2.*t)
    arms = arm_connections(rest, faces, source_joints['shoulder'], source_joints['elbow'], source_joints['wrist'])
    centre_x = .5 * (bind_joints["shoulder"]["R"][0] + bind_joints["shoulder"]["L"][0])
    width = abs(bind_joints['shoulder']['R'][0] - bind_joints['shoulder']['L'][0])*.5
    torso_index = bone_names.index('Torso')
    out = weights.copy()
    nr, nc, conduct = [], [], []
    volume = np.zeros(len(rest))
    for i in range(3):
        centre, a, b = faces[:, i], faces[:, (i+1)%3], faces[:, (i+2)%3]
        va, vb = posed_rest[a] - posed_rest[centre], posed_rest[b] - posed_rest[centre]
        area2 = np.linalg.norm(np.cross(va, vb), axis=1)
        np.add.at(volume, centre, area2/6.)
        c = np.einsum('ij,ij->i', va, vb)/(2.*np.maximum(area2, 1.e-12))
        nr.extend((a,b)); nc.extend((b,a)); conduct.extend((c,c))
    adj = coo_matrix((np.concatenate(conduct), (np.concatenate(nr), np.concatenate(nc))),
                     shape=(len(rest),len(rest))).tocsr()
    adj.data = adj.data.clip(.02, 10.)
    lap = diags(np.asarray(adj.sum(axis=1)).ravel()) - adj
    for tag, sign in [('L', -1), ('R', 1)]:
        chain = [bone_names.index(piece+tag) for piece in ('Shoulder','SleeveCap','Elbow','Wrist')]
        other = [i for i in range(weights.shape[1]) if i not in chain]
        src_sh, src_el = (np.asarray(source_joints[n][tag]) for n in ('shoulder','elbow'))
        dst_sh, dst_el = (np.asarray(bind_joints[n][tag]) for n in ('shoulder','elbow'))
        length = np.linalg.norm(dst_sh - dst_el)
        height = (rest[:,1]-src_el[1]) / (src_sh[1]-src_el[1])
        lateral = (posed_rest[:,0] - centre_x) * sign / width
        arm0 = weights[:, chain].sum(axis=1)
        access = ramp(-.40,-.11,height)*(1.-ramp(.73,1.07,height))
        access *= ramp(.38,.74,lateral) * (1.-ramp(1.05,1.40,lateral)*ramp(.72,.98,arm0))
        access *= 1.-ramp(1.65,2.1,lateral)
        # A separate sleeve or cuff below its true armpit cannot be attached to
        # the opposite trunk across empty space. Keep the distal branch on the arm.
        arm_goal = arm0.copy()
        branch = arms[tag]['arm_vertices']
        bottom = arms[tag]['height'] - .40*(src_sh[1]-src_el[1])
        anchored = branch[rest[branch,1] < bottom]
        arm_goal[anchored] = 1.
        access[anchored] = 0.
        variable = (access>.005)&(volume>0)
        tether = volume[variable] / (1.45*length*access[variable])**2
        op = lap[variable][:,variable] + diags(tether)
        rhs = tether*arm_goal[variable] - lap[variable][:,~variable]@arm_goal[~variable]
        arm = arm_goal.copy()
        arm[variable] = spsolve(op.tocsc(), rhs).clip(0.,1.)
        changed = np.flatnonzero(abs(arm - arm0)>1.e-7)
        rr = np.ix_(changed, other)
        cc = np.ix_(changed, chain)
        torso = weights[rr].sum(axis=1)
        out[rr] = weights[rr] * np.divide(1.-arm[changed],torso,out=np.zeros_like(torso),where=torso>1.e-9)[:,None]
        prev = weights[cc].sum(axis=1)
        out[cc] = weights[cc] * np.divide(arm[changed],prev,out=np.zeros_like(prev),where=prev>1.e-9)[:,None]
        unbound = changed[torso<=1.e-9]
        out[unbound,torso_index] = 1.-arm[unbound]
        bound = changed[prev<=1.e-9]
        elbow = 1.-ramp(-.22,.32,height[bound])
        cap = .48*ramp(.42,.90,height[bound])
        out[bound,chain[0]] = arm[bound]*(1.-elbow)*(1.-cap)
        out[bound,chain[1]] = arm[bound]*(1.-elbow)*cap
        out[bound,chain[2]] = arm[bound]*elbow
    return out,arms


