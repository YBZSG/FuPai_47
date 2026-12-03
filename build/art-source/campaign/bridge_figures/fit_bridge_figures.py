"""Fit deformation bones and cloth guides to the retained surface of both bridge figures."""
from pathlib import Path
import json
import sys
import numpy as np
from scipy.sparse import coo_matrix
from reduce_figures import PARTS

def ease(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

def fit(role,work):
    src=np.load(work/(role+"-low.npz"))
    v,f,parts=src["xyz"],src["faces"],src["parts"]
    throw=role=="thrower"
    scale=1.50 if throw else 1.46
    center=-.001 if throw else .0045
    def engine(p):
        p=np.array(p,dtype=float)
        return ((p-np.array([center,0.,0.]))*[-scale,scale,-scale]).tolist()
    bones={}
    def add(name,head,tail,parent):
        bones[name]={"head":engine(head),"tail":engine(tail),"parent":parent}
    hips=(center,.593,0.)
    chest=(center,.787,.001)
    neck=(center,.951,.009)
    head=(center,.985,.017)
    def mid(y,z=0.):return (center,y,z)
    add("Root",mid(0.),mid(.07),None)
    add("Hips",hips,mid(.67),"Root")
    add("Spine",mid(.67),chest,"Hips")
    add("Chest",chest,neck,"Spine")
    add("Neck",neck,head,"Chest")
    add("Head",head,mid(1.085,.013),"Neck")
    hand_mesh=np.load(work/(role+"-hands.npz"))
    hand_joints=json.loads((work/(role+"-hand-joints.json")).read_text())
    caps=[]
    def cap(b,a,c,r):
        caps.append([b,engine(a),engine(c),r*scale])
    cap("Hips",mid(.565),mid(.70),.075)
    cap("Chest",mid(.735),mid(.895),.081)
    cap("Head",mid(1.005,.012),mid(1.054,.009),.043)
    for side,sgn in (("L",1),("R",-1)):
        suf="."+side
        def pt(x,y,z):return (center+sgn*x,y,z)
        arm=pt(.115 if throw else .117,.923,-.010)
        elbow,wrist=hand_joints["Forearm"+suf]
        knuckle=hand_joints["Hand"+suf][1]
        thigh=pt(.060,.594,.006);knee=pt(.087,.335,.025);ankle=pt(.114 if throw else .107,.059,-.024)
        toe=pt(.126,.031,.054); tip=pt(.129,.027,.092)
        add("UpperArm"+suf,arm,elbow,"Chest")
        add("Forearm"+suf,elbow,wrist,"UpperArm"+suf)
        add("ElbowFold"+suf,elbow,np.array(elbow)*.67+np.array(wrist)*.33,"UpperArm"+suf)
        add("ForearmTwist"+suf,(np.array(elbow)+wrist)*.5,wrist,"Forearm"+suf)
        add("Hand"+suf,wrist,knuckle,"Forearm"+suf)
        add("Thigh"+suf,thigh,knee,"Hips")
        add("Shin"+suf,knee,ankle,"Thigh"+suf)
        add("KneeVolume"+suf,knee,pt(.093,.310,.022),"Thigh"+suf)
        add("Foot"+suf,ankle,toe,"Shin"+suf)
        add("Toe"+suf,toe,tip,"Foot"+suf)
        cap("Thigh"+suf,thigh,knee,.054)
        cap("UpperArm"+suf,arm,elbow,.043)
        cap("Forearm"+suf,elbow,wrist,.030)
        for digit in ("Thumb","Index","Middle","Ring","Little"):
            parent="Hand"+suf
            for link in (1,2,3):
                name=digit+str(link)+suf
                add(name,*hand_joints[name],parent)
                parent=name

    # Cages follow the same cut as the garment. The centroids of their free rows
    # drive secondary bones, so the dense game surface never runs a vertex cloth solve.
    patches=[];pattern={"hem_vents":[],"flows":[],"front_pleats":[],"points":[],"links":[],"controls":[],"capsules":caps}
    forder=[]
    def patch(name,rows,anchors,pins,limits,contacts,kind):
        rows=np.array(rows);nr,nc,_=rows.shape;base=len(pattern["points"]);faces=[]
        for r in range(nr):
            for c in range(nc):
                pos=rows[r,c]; glob=base+r*nc+c
                weights=anchors(r,c)
                pattern["points"].append([engine(pos),weights,pins[r],limits[r]*scale,contacts,.23 if kind=="ribbon" else .16])
                if c>0:pattern["links"].append([glob-1,glob,.92])
                if r>0:pattern["links"].append([glob-nc,glob,.92])
                if r>0 and c>0:
                    pattern["links"].append([glob-nc-1,glob,.68])
                    faces.append([(r-1)*nc+c-1,(r-1)*nc+c,r*nc+c,r*nc+c-1])
        controls=[]
        for c in range(nc):
            ids=[base+(nr-1)*nc+c]
            pos=rows[-1,c]
            name_b=name+str(c+1)
            weights=anchors(nr-1,c); parent=max(weights,key=weights.get)
            add(name_b,pos,pos+np.array([0.,-.018,0.]),parent)
            pattern["controls"].append([name_b,ids,.74]);controls.append(name_b)
        patches.append({"name":name,"kind":kind,"points":list(range(base,base+nr*nc)),"faces":faces,"controls":controls})
        return controls
    labels=PARTS[role]
    x,y,z=v.T;ax=abs(x-center)
    # Place guides on the garment surface rather than on an ideal cylinder.
    def section_at(yh,ang,idx):
        angle=np.arctan2((x-center)/.135,z/.093)
        delta=np.arctan2(np.sin(angle-ang),np.cos(angle-ang))
        score=((y-yh)/.027)**2+(delta/.25)**2
        pick=idx[np.argmin(score[idx])]
        return v[pick].astype(float)
    hem_idx=np.unique(f[parts==(3 if throw else 13)])
    for side,sgn in (("L",1),("R",-1)):
        for front in (True,False):
            ang=np.array([.23,.74,1.31])*sgn
            if not front:ang=np.pi-ang
            levels=[.66,.608,.537 if not throw else .524]
            rows=[[section_at(h,t,hem_idx) for t in ang] for h in levels]
            anchor=lambda r,c: {"Hips":1.} if r==0 else {"Hips":.83-.29*r,"Thigh."+side:.17+.29*r}
            nm=("ApronFront" if front else "ApronBack")+side
            ids=patch(nm,rows,anchor,[1.,.82,.53],[0.,.010,.024],[0,3 if side=="L" else 6],"hem")
            for c,b in enumerate(ids):forder.append((b,ang[c],side))
    cuff={}
    for side,sgn in (("L",1),("R",-1)):
        suffix="."+side
        start=np.array([center+sgn*(.159 if throw else .171),.783,-.012])
        bottom=np.array([center+sgn*(.177 if throw else .181),.742,-.011])
        rows=[[(1.-r)*start+r*bottom+np.array([sgn*.014,0.,zz]) for zz in [-.031,.032]] for r in [0.,.5,1.]]
        ids=patch("Cuff"+side,rows,lambda r,c:{"UpperArm"+suffix:.46,"Forearm"+suffix:.54},
                  [1.,.91,.74],[0.,.004,.008],[4 if side=="L" else 7],"cuff")
        cuff[side]=ids
    tails=[]
    if throw:
        tie_paths=np.array(json.loads((work/"thrower-ties.json").read_text()))
        for i,path in enumerate(tie_paths):
            rows=[[point+np.array([0,dy,0]) for dy in [-.004,.004]] for point in path[[0,3,-1]]]
            tails.append(patch("HeadTie"+str(i),rows,lambda r,c:{"Head":1.},[1.,.62,.25],[0.,.014,.039],[2],"ribbon"))
    else:
        rows=[[[-.110+d,h,.078+dz] for d,dz in ((-.015,0.),(.011,.016))] for h in [.669,.623,.581]]
        cord=patch("BeltCord",rows,lambda r,c:{"Hips":1.},[1.,.78,.48],[0.,.006,.014],[0],"cord")
    # Area-weight the common seam once. Both exported pieces use the same four
    # bone indices and weights for every vertex on that cut, including cuffs.
    key=list(bones);index={n:i for i,n in enumerate(key)}
    total=np.zeros((len(v),len(key)),np.float64)
    area=np.linalg.norm(np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]),axis=1)
    for k,label in enumerate(labels):
        ff=f[parts==k];ids=np.unique(ff);cnt=np.bincount(ff.ravel(),weights=np.repeat(area[parts==k],3),minlength=len(v))[ids]
        xx,yy,zz=v[ids].T;ab=abs(xx-center)
        wt=np.zeros((len(ids),len(key)))
        def put(name,weight):wt[:,index[name]]+=weight
        if label in ("Face","Hair","Headband","HairTie"):
            neckpart=(1-ease(.951,.985,yy))*(label=="Face")
            put("Neck",neckpart);put("Head",1-neckpart)
            if label=="Headband" and throw:
                dist=np.linalg.norm(v[ids,None,None,:]-tie_paths[None,:,:,:],axis=-1)
                nearest=dist.min(axis=2).argmin(axis=1)
                distance=np.linalg.norm(v[ids]-tie_paths[nearest,0],axis=1)
                tail=ease(.013,.105,distance)*(1-ease(.012,.025,dist.min(axis=(1,2))))
                wt*=1-tail[:,None]
                for i,tip in enumerate(tails):
                    for b in tip:put(b,.5*tail*(nearest==i))
        elif label.startswith(("Arm_","Sleeve_","Cuff_")):
            side=label[-1];suf="."+side
            hand=1-ease(.591,.622,yy);fore=(1-ease(.727,.777,yy))*(1-hand)
            shoulder=(1-hand-fore)*ease(.066,.144,ab);torso=1-hand-fore-shoulder
            put("Chest",torso);put("UpperArm"+suf,shoulder);put("Forearm"+suf,fore);put("Hand"+suf,hand)
            if label.startswith("Arm_"):
                # The connected anatomical mesh receives the original joint weights below.
                wt[:]=0.;put("Forearm"+suf,1.)
            else:
                loose=.27*(1-ease(.748,.798,yy))*ease(.12,.17,ab)
                wt*=1-loose[:,None];front=ease(-.03,.026,zz)
                put(cuff[side][0],loose*(1-front));put(cuff[side][1],loose*front)
        elif label in ["Trousers","Wrap_R","Wrap_L","Shoe_R","Shoe_L"]:
            pel=ease(.518,.636,yy) if label=="Trousers" else np.zeros(len(ids))
            put("Hips",pel)
            for side,left in (("L",True),("R",False)):
                s="."+side
                half=ease(-.012,.012,xx-center);amount=(1-pel)*(half if left else 1-half)
                if label.startswith("Shoe"):
                    shin=ease(.060,.095,yy);ball=ease(.04,.072,zz)
                    put("Shin"+s,amount*shin);put("Foot"+s,amount*(1-shin)*(1-ball));put("Toe"+s,amount*(1-shin)*ball)
                else:
                    foot=(1-ease(.045,.081,yy));shin=(1-ease(.312,.363,yy))*(1-foot)
                    upper=1-foot-shin;fold=.65*np.minimum(shin,upper)
                    put("Foot"+s,amount*foot);put("Shin"+s,amount*(shin-.5*fold));put("Thigh"+s,amount*(upper-.5*fold));put("KneeVolume"+s,amount*fold)
        else:
            if label.startswith("PouchCord") or label in ("WaistRope","Sash"):
                put("Hips",1.)
                if label=="WaistRope":
                    loose=.55*(1-ease(.585,.657,yy));wt*=1-loose[:,None]
                    for b in cord:put(b,.5*loose)
            else:
                spine=ease(.665,.771,yy);ch=ease(.749,.846,yy)
                arm=ease(.073,.148,ab)*ease(.808,.885,yy)*(1-ease(.945,1.,yy))
                put("Hips",1-spine);put("Spine",spine*(1-ch)*(1-arm));put("Chest",spine*ch*(1-arm))
                for side,left in (("L",True),("R",False)):put("UpperArm."+side,spine*arm*((xx>=center)==left))
                loose=.89*(1-ease(.527 if not throw else .510,.659,yy))
                if label in ("CrossedJacket","JacketHem"):
                    wt*=1-loose[:,None]
                    phi=np.arctan2((xx-center)/.135,zz/.093)
                    blend=np.stack([np.exp(9*np.cos(phi-ang)) for _,ang,_ in forder],axis=1)
                    blend/=blend.sum(axis=1,keepdims=True)
                    for h,(b,_,_) in enumerate(forder):put(b,loose*blend[:,h])
        total[ids]+=wt*cnt[:,None]
    total=np.maximum(total,0.)
    total/=total.sum(axis=1,keepdims=True)
    # Smooth weights over two rings, retaining separate fingers and stiff shoe tips.
    edges=np.concatenate((f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]));edges=np.concatenate((edges,edges[:,::-1]))
    graph=coo_matrix((np.ones(len(edges)),edges.T),shape=(len(v),len(v))).tocsr()
    count=np.array(graph.sum(axis=1)).ravel()
    for _ in range(2):total=.78*total+.22*(graph@total)/count[:,None]
    for i,side in enumerate(("L","R")):
        ids=hand_mesh["ids"][i]
        total[ids]=0.
        cols=[index[str(b)] for b in hand_mesh["names"][i]]
        total[np.ix_(ids,cols)]=hand_mesh["weights"][i]
        elbow,wrist=np.asarray(hand_joints["Forearm."+side])
        axis=wrist-elbow
        reach=(v[ids]-elbow)@axis/(axis@axis)
        twist=total[ids,index["Forearm."+side]]*ease(.28,.94,reach)
        total[ids,index["Forearm."+side]]-=twist
        total[ids,index["ForearmTwist."+side]]=twist
        # Keep the return, the hidden skin attachment and the visible forearm concentric
        # through the elbow bend. The free fabric farther up still uses the cuff guides.
        cuff_ids=hand_mesh["cuff_ids"]
        is_side=(v[cuff_ids,0]>center) if side=="L" else (v[cuff_ids,0]<center)
        seams=cuff_ids[is_side]
        fabrics=[i for i,name in enumerate(labels) if name in ("Sleeve_"+side,"Cuff_"+side)]
        outside=np.unique(f[np.isin(parts,fabrics)&(src["surface"]==0)])
        axis=(elbow-wrist)/np.linalg.norm(elbow-wrist)
        height=(v[outside]-elbow)@axis
        regional=1.-ease(.052,.096,height)
        bend=1.-ease(-.032,.052,height)
        ids=np.r_[outside,seams]
        fore=np.r_[bend,hand_mesh["forearm"][is_side]]
        coverage=np.r_[regional,np.ones(len(seams))]
        target=np.zeros((len(ids),len(key)))
        target[:,index["UpperArm."+side]]=np.maximum(0.,1.-2*fore)
        target[:,index["ElbowFold."+side]]=1.-np.abs(2*fore-1.)
        target[:,index["Forearm."+side]]=np.maximum(0.,2*fore-1.)
        total[ids]=total[ids]*(1.-coverage[:,None])+target*coverage[:,None]
    total/=total.sum(axis=1,keepdims=True)
    ii=np.argsort(-total,axis=1)[:,:4];ww=np.take_along_axis(total,ii,axis=1)
    ww[ww<.003]=0.;ww/=ww.sum(axis=1,keepdims=True)
    assert np.isfinite(ww).all() and np.max(abs(ww.sum(axis=1)-1.))<1e-6
    guides={"bones":bones,"patches":patches,"scale":scale,"center":center,"role":role}
    (work/(role+"-rig.json")).write_text(json.dumps(guides,separators=(",",":")))
    (work/(role+"-cloth.json")).write_text(json.dumps(pattern,separators=(",",":")))
    np.savez(work/(role+"-skin.npz"),indices=ii,weights=ww)
    print(role,len(bones),"bones",len(pattern["points"]),"particles",len(patches),"patches")
if __name__=="__main__":fit(sys.argv[1],Path(sys.argv[2]))

