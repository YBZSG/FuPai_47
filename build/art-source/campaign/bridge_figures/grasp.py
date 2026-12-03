"""Fit each finger pad around the bridge stone or the bamboo carrying pole."""
from pathlib import Path
import json
import sys
import numpy as np
from scipy.spatial import cKDTree, ConvexHull
from scipy.spatial.transform import Rotation
from scipy.optimize import least_squares
from reduce_figures import accessor, load_glb

def unit(v):
    return v/np.linalg.norm(v)

def swing(a,b):
    a=unit(a); b=unit(b); axis=np.cross(a,b); length=np.linalg.norm(axis)
    return Rotation.identity() if length<1e-10 else Rotation.from_rotvec(axis*(np.arctan2(length,a@b)/length))

def grasp(role,work):
    rig=json.loads((work/(role+"-rig.json")).read_text())
    bones=rig["bones"]
    low=np.load(work/(role+"-low.npz")); skin=np.load(work/(role+"-skin.npz"))
    vertices=(low["xyz"]-[rig["center"],0,0])*[-rig["scale"],rig["scale"],-rig["scale"]]
    body_weights=np.zeros((len(vertices),len(bones)))
    np.add.at(body_weights,(np.arange(len(vertices))[:,None],skin["indices"]),skin["weights"])
    sphere=role=="thrower"; radius=.036 if sphere else .023
    if sphere:
        asset=Path(__file__).resolve().parents[4]/"assets/world/bridge_figures/StoneHeld.glb"
        glb,raw=load_glb(asset)
        primitive=glb["meshes"][0]["primitives"][0]
        stone=ConvexHull(.72*accessor(glb,raw,primitive["attributes"]["POSITION"])).equations
    data={}
    for side in ("L","R"):
        suffix="."+side
        def joint(key,at="head"):
            return np.asarray(bones[key+suffix][at])
        wrist=joint("Hand")
        knuckles=np.array([joint(name+"1") for name in ("Index","Middle","Ring","Little")])
        distal=unit(knuckles.mean(0)-wrist)
        across=unit(knuckles[0]-knuckles[-1]-(knuckles[0]-knuckles[-1])@distal*distal)
        inward=unit(np.cross(distal,across))*(1 if side=="L" else -1)
        center=knuckles.mean(0)+inward*(radius+(.018 if sphere else .0234))-distal*(.004 if sphere else .022)
        slant=np.radians(27.)
        shaft=across if sphere else across*np.cos(slant)-distal*np.sin(slant)
        plane=unit(distal-shaft*(shaft@distal))
        poses={}
        pads=[]; normals=[]
        for digit in ("Index","Middle","Ring","Little","Thumb"):
            chain=[joint(digit+str(k)) for k in (1,2,3)]+[joint(digit+"3","tail")]
            start=chain[0].copy(); parent=Rotation.identity()
            base_z=(start-center)@shaft
            # Across the pole the knuckles are staggered. Keep each finger in
            # its own band as it closes, including when the grip is diagonal.
            spread=(.028,.009,-.011,-.029) if sphere else (.002,-.019,-.038,-.053)
            pad_z=dict(zip(("Index","Middle","Ring","Little"),spread)).get(digit,0.)
            axial_targets=np.linspace(base_z,pad_z,4)[1:]
            if digit=="Thumb" and not sphere:
                axial_targets=np.array([.050,.066,.083])
            guide=[]
            for link,(a,b) in enumerate(zip(chain,chain[1:]),1):
                length=np.linalg.norm(b-a)
                if digit=="Thumb":
                    # Approach from the side of the index web, in opposition to
                    # the four tips. Do not fold the thumb around their hinge axis.
                    if sphere:
                        vec=((-1.0,-.36,.49),(-.78,.19,.74),(-.37,.51,.78))[link-1]
                        target=center+unit(vec[0]*distal+vec[1]*inward+vec[2]*across)*(radius+.008)
                    else:
                        # The shoulder bears the load. Rest the thumb lengthwise on
                        # the near facet, leaving its web visible above the four fingers.
                        vec=((-1.,-.72),(-.48,-1.),(.30,-1.))[link-1]
                        target=center+unit(vec[0]*plane+vec[1]*inward)*(radius+.010)+shaft*axial_targets[link-1]
                    toward=unit(target-start)
                else:
                    z=(start-center)@shaft
                    dz=axial_targets[link-1]-z
                    local=center+shaft*z
                    radial=start-local; span=np.linalg.norm(radial)
                    angle=np.arctan2(radial@inward,radial@plane)
                    reach=radius+(.010,.010,.006)[link-1]
                    r=np.sqrt(max(.012**2,reach**2-(z+dz)**2)) if sphere else reach
                    cosine=(span*span+r*r-length*length+dz*dz)/(2*span*r)
                    next_angle=angle+np.arccos(np.clip(cosine,-.995,1.))
                    target=local+dz*shaft+r*(plane*np.cos(next_angle)+inward*np.sin(next_angle))
                    toward=unit(target-start)
                world=swing(parent.apply(b-a),toward)*parent
                poses[digit+str(link)]=(parent.inv()*world).as_quat().tolist()
                start+=length*toward
                guide.append(start.copy())
                parent=world
            # Fit the pads, not just the bone centreline. The base thumb joint
            # is especially thick and otherwise cuts through the near side of the pole.
            columns=[list(bones).index(digit+str(i)+suffix) for i in (1,2,3)]
            mass=body_weights[:,columns]
            selected=mass.sum(axis=1)>.32
            web_edges=None
            if not sphere and digit=="Thumb":
                # The thumb web has long faces shared with the palm. Both
                # endpoints can clear a bamboo facet while the edge clips it.
                web=low["faces"][selected[low["faces"]].any(axis=1)]
                selected[np.unique(web)]=True
                edges=np.concatenate((web[:,[0,1]],web[:,[1,2]],web[:,[2,0]]))
                web_edges=np.searchsorted(np.flatnonzero(selected),np.unique(np.sort(edges,axis=1),axis=0))
            v=vertices[selected]; weights=mass[selected]
            other=v*(1.-weights.sum(1))[:,None]
            initial=Rotation.from_quat([poses[digit+str(i)] for i in (1,2,3)])
            hinged=not sphere and digit!="Thumb"
            flex_axis=unit(np.cross(chain[1]-chain[0],inward))
            stretch=unit(chain[1]-chain[0])
            def turns(change):
                if not hinged:
                    return initial*Rotation.from_rotvec(change.reshape(3,3))
                flex=Rotation.from_rotvec(change[:3,None]*flex_axis)
                mcp=Rotation.from_rotvec(inward*change[3])*Rotation.from_rotvec(stretch*change[4])*flex[0]
                return Rotation.concatenate([mcp,flex[1],flex[2]])
            fingers=cKDTree(np.concatenate(pads)) if pads else None
            finger_normals=np.concatenate(normals) if normals else None
            distal_skin=weights.sum(1)>.59
            # The diagonal thumb pad spans two facets as the pole rocks on the shoulder.
            clearance=.00155 if not sphere and digit=="Thumb" else .0007
            def posed(change):
                relative=turns(change)
                rot=Rotation.identity();origin=chain[0].copy();out=other.copy()
                positions=[]
                for i in range(3):
                    rot=rot*relative[i]
                    out+=weights[:,i,None]*(origin+rot.apply(v-chain[i]))
                    origin+=rot.apply(chain[i+1]-chain[i])
                    positions.append(origin.copy())
                return out,np.asarray(positions)
            def residual(change):
                out,positions=posed(change)
                offsets=out-center
                if sphere:
                    signed=(offsets@stone[:,:3].T+stone[:,3]).max(axis=1)
                else:
                    offsets-=np.outer(offsets@shaft,shaft)
                    # The bamboo has eight flats between its round corners.
                    signed=np.linalg.norm(offsets,axis=1)-radius*(1.+np.cos(np.pi/8.))*.5
                distal_pad=signed[weights[:,2]>.52].min()
                error=np.r_[np.minimum(0.,signed-clearance)*2.4,(distal_pad-clearance)*2.]
                if web_edges is not None:
                    start=offsets[web_edges[:,0]]
                    edge=offsets[web_edges[:,1]]-start
                    along=np.clip(-(start*edge).sum(1)/np.maximum((edge*edge).sum(1),1e-14),0.,1.)
                    radial_distance=np.linalg.norm(start+along[:,None]*edge,axis=1)
                    error=np.r_[error,np.minimum(radial_distance-radius-.0015,0.)*4.]
                if hinged:
                    # PIP and DIP only flex. A short pinky follows the ring
                    # finger over the pole instead of hooking up from below it.
                    wrap=(positions[-1]-center)@inward
                    error=np.r_[error,min(wrap-.004,0.)*1.5,(change[2]-.64*change[1])*.010,
                                (change[:3]-preferred[:3])*.004,change[3:]*.015]
                else:
                    error=np.r_[error,change*.004]
                if not hinged and (digit!="Thumb" or not sphere):
                    lateral=(positions-center)@shaft-axial_targets
                    error=np.r_[error,lateral*2.,((positions-guide)*.45).ravel()]
                if fingers is not None:
                    points=out[distal_skin]
                    distance,nearest=fingers.query(points)
                    depth=((points-fingers.data[nearest])*finger_normals[nearest]).sum(1)
                    nearby=np.clip((.022-distance)/.009,0.,1.)
                    error=np.r_[error,3.*nearby*np.minimum(depth-.0025,0.)]
                return error
            if hinged:
                preferred=np.radians([18.,35.,22.,0.,0.])
                lower=np.radians([-14.,-3.,-4.,-9.,-8.])
                upper=np.radians([64.,79.,53.,9.,8.])
                solution=least_squares(residual,preferred,bounds=(lower,upper),max_nfev=120)
            else:
                solution=least_squares(residual,np.zeros(9),bounds=(-.75,.75),max_nfev=75)
            closed=turns(solution.x)
            for i,q in enumerate(closed.as_quat(),1):
                poses[digit+str(i)]=q.tolist()
            # Measure clearance on the skinned fingers. Joint axes alone miss
            # side-to-side contact between the thick proximal phalanges.
            out,_=posed(solution.x)
            faces=low["faces"][np.all(mass.sum(1)[low["faces"]]>.48,axis=1)]
            a,b,c=out[np.searchsorted(np.flatnonzero(selected),faces)].transpose(1,0,2)
            centers=np.concatenate(((a+b+c)/3,(a+b)/2,(b+c)/2,(c+a)/2))
            norm=np.cross(b-a,c-a)
            norm/=np.linalg.norm(norm,axis=1)[:,None]
            pads.append(centers);normals.append(np.tile(norm,(4,1)))
        data[side]={"center":(center-wrist).tolist(),"distal":distal.tolist(),"across":across.tolist(),"shaft":shaft.tolist(),"turns":poses}
    (work/(role+"-grip.json")).write_text(json.dumps(data,separators=(",",":")))

if __name__=="__main__":
    grasp(sys.argv[1],Path(sys.argv[2]))

