"""Fit piecewise capsule envelopes to the actual clothed limb in Godot coordinates."""
import numpy as np

def segment_dist(points,a,b):
    ab=b-a;t=np.clip((points-a)@ab/max(ab@ab,1e-10),0,1)
    return np.linalg.norm(points-a-t[:,None]*ab,axis=1)

def fitted_limb(g,side,upper):
    joint=('Thigh' if upper else 'Shin')+side
    _,p=g.surface(('Gathered breeches ' if upper else 'Wrapped gaiter ')+side,joint)
    # Axial zones follow the actual garment sections. Local centre offsets are
    # measured independently on both sides instead of assuming identical legs.
    segments=[('hip',-.044,-.105,.6,-.145),('thigh',-.175,-.320,-.145,-.347),('knee',-.375,-.454,-.347,-.8)] if upper else [('calf',-.050,-.202,.6,-.246),('ankle',-.286,-.410,-.246,-.8)]
    colliders=[]
    for label,a_y,b_y,top,lower in segments:
        zone=p[(p[:,1]<=top)&(p[:,1]>=lower)]
        def centre(y):
            nearby=p[np.abs(p[:,1]-y)<.033]
            return np.array([.5*(nearby[:,0].max()+nearby[:,0].min()),y,.5*(nearby[:,2].max()+nearby[:,2].min())])
        a=centre(a_y);b=centre(b_y)
        radius=float(segment_dist(zone,a,b).max())+.0025
        colliders.append(dict(name=label+side,a_joint=joint,b_joint=joint,a=np.round(a,6).tolist(),b=np.round(b,6).tolist(),radius=round(radius,6)))
    return colliders

def local_capsules(g,anchor,colliders):
    inv=np.linalg.inv(g.world(g.names[anchor]))
    def loc(n,p):
        return (inv@g.world(g.names[n])@np.r_[p,1])[:3]
    return [(loc(c['a_joint'],c['a']),loc(c['b_joint'],c['b']),c['radius']) for c in colliders]

def outer_shell(points,uv,caps,center,clearance=.013):
    # Move out along the garment's exterior (away from the median pelvis line),
    # not the nearest inward direction between touching thighs.
    p=points.copy();d=p-center
    d[:,1]=0;d/=np.maximum(np.linalg.norm(d,axis=1,keepdims=True),1e-7)
    # The waist hem is sewn in place. Its solid upper edge lies under the sash.
    blend=np.clip((uv[:,1]-.015)/.12,0,1);blend=blend*blend*(3-2*blend)
    for _ in range(8):
        for a,b,r in caps:
            inside=segment_dist(p,a,b)<r+clearance
            if not inside.any():continue
            get=np.flatnonzero(inside)
            start=p[get];direction=d[get]
            lo=np.zeros(len(get));hi=np.full(len(get),.19)
            for step in range(15):
                mid=(lo+hi)*.5
                still=segment_dist(start+mid[:,None]*direction,a,b)<r+clearance
                lo=np.where(still,mid,lo);hi=np.where(still,hi,mid)
            p[get]=start+(hi+.00002)[:,None]*direction
    return points+blend[:,None]*(p-points)
