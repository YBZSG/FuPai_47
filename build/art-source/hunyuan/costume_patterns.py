"""Sew clothing around the Hunyuan body and its existing Blender rig."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Quaternion, Vector

from garment_dyes import swatch_uv

TAU = math.tau


def ease(a,b,t):
    t = np.clip((t-a)/(b-a),0,1)
    return t*t*(3-2*t)


def dyed_part(rig, pieces, paint, name, verts, faces, weights, dyes):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    role=rig.name.removesuffix("_rig")
    obj = bpy.data.objects.new(role+"_"+name,mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent=rig
    material=paint.copy()
    material.name=role+"_"+name
    mesh.materials.append(material)
    uv=mesh.uv_layers.new(name="UVMap")
    for poly,dye in zip(mesh.polygons,dyes):
        poly.use_smooth=True
        for corner,loop in enumerate(poly.loop_indices):
            uv.data[loop].uv=swatch_uv(dye,*((0,0),(1,0),(1,1),(0,1))[corner])
    for i,vertex_weights in enumerate(weights):
        for bone,w in vertex_weights.items():
            if w<=.00001: continue
            group=obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
            group.add([i],float(w),"REPLACE")
    m=obj.modifiers.new("Deform","ARMATURE")
    m.object=rig
    pieces[name]=obj
    return obj


def ring_faces(rows,cols,closed=True):
    return [(r*cols+i,r*cols+(i+1)%cols,(r+1)*cols+(i+1)%cols,(r+1)*cols+i)
            for r in range(rows-1) for i in range(cols if closed else cols-1)]


def pose_fingers(rig, side, grasp):
    """Curl the four fingers toward their own palm, and oppose the thumb to the index pad."""
    bones=rig.data.bones
    wrist=bones["Hand."+side].head_local
    knuckles=[bones[d+"1."+side].head_local for d in ("Index","Middle","Ring","Little")]
    along=(sum(knuckles,Vector())*.25-wrist).normalized()
    radial=(knuckles[0]-knuckles[-1]).normalized()
    inward=along.cross(radial).normalized()
    if inward.x*(1 if side=="R" else -1)<0: inward=-inward
    curl=along.cross(inward).normalized()
    for digit,factor in (("Index",.94),("Middle",1.),("Ring",1.025),("Little",1.055)):
        for j,angle in enumerate((52.,68.,39.),1):
            pb=rig.pose.bones[f"{digit}{j}.{side}"]
            axis=pb.bone.matrix_local.to_quaternion().inverted()@curl
            pb.rotation_mode="QUATERNION"
            pb.rotation_quaternion=Quaternion(axis,math.radians(angle*factor*grasp))
    # Carry the thumb around the near side of the grip. Its tip lies obliquely
    # over the first finger; bending all three links about world X splays it out.
    pad=knuckles[0]+along*.014+inward*.032
    targets=(pad+radial*.014+inward*.006-along*.027,
             pad+radial*.006+inward*.009, pad-radial*.013)
    parent=Quaternion()
    point=bones["Thumb1."+side].head_local.copy()
    for j,goal in enumerate(targets,1):
        pb=rig.pose.bones[f"Thumb{j}.{side}"]
        bone=pb.bone
        direction=bone.tail_local-bone.head_local
        turn=(parent@direction).rotation_difference((goal-point).normalized())
        orientation=bone.matrix_local.to_quaternion()
        local=orientation.inverted()@parent.inverted()@turn@parent@orientation
        pb.rotation_mode="QUATERNION"
        pb.rotation_quaternion=Quaternion().slerp(local,grasp)
        parent=turn@parent
        point+=parent@direction


def sew_sleeve(rig, obj, side, sign):
    # Keep the scanned shoulder seam. The new hanging sleeve grows from its exact cut edge.
    cut=1.302
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    result=bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                                  dist=.000001,plane_co=(0,0,cut),plane_no=(0,0,1),clear_inner=True)
    edgeverts=[v for v in result["geom_cut"] if isinstance(v,bmesh.types.BMVert) and v.is_valid]
    bmesh.ops.remove_doubles(bm,verts=edgeverts,dist=.00002)
    edgeverts=[v for v in bm.verts if abs(v.co.z-cut)<.00004 and v.is_boundary]
    if len(edgeverts)<8: raise ValueError(f"{obj.name}: sleeve cut has only {len(edgeverts)} points")
    center=np.mean([v.co[:] for v in edgeverts],axis=0)
    def angle(v):
        return math.atan2((v.co.y-center[1])/.085,sign*(v.co.x-center[0])/.09)%TAU
    rim=sorted(edgeverts,key=angle)
    phi=np.array([angle(v) for v in rim])
    # At the cuff the point nearest the wrist stays high. The opposite selvage falls below it.
    co,si=np.cos(phi),np.sin(phi)
    drop=ease(.34,.95,(1-co)*.5)
    wrist=np.array(rig.data.bones["Hand."+side].head_local)
    elbow=np.array(rig.data.bones["Forearm."+side].head_local)
    axis=(wrist-elbow)/np.linalg.norm(wrist-elbow)
    outward=np.array([sign,0.,0.])-axis*(axis[0]*sign)
    outward/=np.linalg.norm(outward)
    depth=np.cross(outward,axis)*sign
    original=np.asarray([v.co[:] for v in rim])
    uvl=bm.loops.layers.uv.active
    deform=bm.verts.layers.deform.active
    groups={b:obj.vertex_groups[b+"."+side].index for b in ("UpperArm","Forearm","Sleeve","Hand")}
    # The last three courses roll around the edge into the hollow reverse of the sleeve.
    courses=[(.07,1.),(.15,1.),(.24,1.),(.34,1.),(.44,1.),(.55,1.),(.66,1.),
             (.76,1.),(.86,1.),(.94,1.),(.977,1.),(.993,1.),(1.,.99),(.997,.91),
             (.972,.86),(.91,.85),(.79,.82)]
    for row,(t,inner) in enumerate(courses):
        shoulder_fade=ease(0,.32,t)
        arm=center*(1-t)+(wrist-axis*.033)*t
        fold=(np.sin(3*phi+1.7*t)+.34*np.cos(5*phi-1.3*t))*.018*math.sin(2.28*t)
        fold+=.023*np.sin(t*math.pi*5.1+1.8*si-.8*co)*math.sin(math.pi*t)
        width_x=(.056+.030*(1-t)+fold)*inner
        width_y=(.059+.030*math.sin(math.pi*t)+fold)*inner
        hang=(.025+.343*t**1.08)*inner
        p=(arm+(width_x*co)[:,None]*outward+(width_y*si)[:,None]*depth
           +(t*drop)[:,None]*np.array([-sign*.035,.092,0.]))
        p[:,2]-=hang*drop
        p=(1-shoulder_fade)*(original+np.array([sign*.016,0,-.25])*t)+shoulder_fade*p
        nxt=[]
        for i,point in enumerate(p):
            v=bm.verts.new(point)
            fabric=float(drop[i]**.88*ease(.13,.84,t)*.95)
            lower=float(ease(.0,.43,t))
            v[deform][groups["UpperArm"]]=(1-lower)*(1-fabric)
            v[deform][groups["Forearm"]]=lower*(1-fabric)
            v[deform][groups["Sleeve"]]=fabric
            nxt.append(v)
        for i in range(len(rim)):
            j=(i+1)%len(rim)
            face=bm.faces.new((rim[i],rim[j],nxt[j],nxt[i]))
            face.smooth=True
            dye="reverse" if row>=14 else ("binding" if row>=10 else "silk")
            for loop,(u,v0) in zip(face.loops,((0,0),(1,0),(1,1),(0,1))):
                loop[uvl].uv=swatch_uv(dye,u,v0)
        rim=nxt
    # Sew the lining back to the actual wrist ring. The previous free-standing
    # tube could cross the moving slit at the wrist during a pronated fan pose.
    lining=np.array([v.co[:] for v in rim])
    hole=wrist-axis*.020+.040*co[:,None]*outward+.037*si[:,None]*depth
    saved=[dict(v[deform]) for v in rim]
    for blend in (.32,.68,.92,1.):
        nxt=[]
        for i,pos in enumerate(lining*(1-blend)+hole*blend-axis*.012*math.sin(math.pi*blend)):
            v=bm.verts.new(pos)
            for idx,w in saved[i].items(): v[deform][idx]=w*(1-blend)
            fore=groups["Forearm"]
            turn=.35*blend**2
            v[deform][fore]=v[deform].get(fore,0.)+blend-turn
            v[deform][groups["Hand"]]=turn
            nxt.append(v)
        for i in range(len(rim)):
            j=(i+1)%len(rim)
            f=bm.faces.new((rim[i],rim[j],nxt[j],nxt[i])); f.smooth=True
            for loop,(u,v0) in zip(f.loops,((0,0),(1,0),(1,1),(0,1))):
                loop[uvl].uv=swatch_uv("reverse",u,v0)
        rim=nxt
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def scholar(rig,pieces,paint):
    for sign,side in ((1,"L"),(-1,"R")):
        sew_sleeve(rig,pieces["Sleeve"+side],side,sign)

    # A closed inner gown fills the front opening of a longer, wrapping outer robe.
    # Both are independent cloth pieces pinned under the sash.
    for outer in (False,True):
        verts=[];weights=[];dyes=[]
        cols=77 if outer else 64
        levels=[0.,.018,.05,.10,.16,.23,.30,.38,.46,.54,.62,.70,.78,.85,.91,.95,.979,.994,1.]
        faces=[tuple(reversed(face)) for face in ring_faces(len(levels),cols,not outer)]
        for r,t in enumerate(levels):
            for i in range(cols):
                u=i/(cols-1 if outer else cols)
                gap=-.34+.94*ease(.12,1.,t)
                phi=(gap+u*(TAU-2*gap)+.37*(1-t)) if outer else TAU*u
                front=math.cos(phi)
                back=max(0.,-front)
                pleats=(math.cos(8*phi+.93*t+.34*math.sin(2*phi))
                        +.35*math.cos(5*phi-1.4*t+.5))
                roll=(.004+.046*t**.83)*pleats*(1 if outer else .62)
                rx=(.132+.081*ease(0,.32,t)+(.149 if outer else .070)*t**2.25)+roll
                ry=(.097+.054*ease(0,.30,t)+(.093 if outer else .023)*t**2)+roll*.71
                if not outer:rx*=.94;ry*=.88
                train=(.218 if outer else .085)*back**2*t**3
                if outer:
                    # The upper leaf crosses in front of the underlap before the side panels open.
                    ry+=.021*(1-ease(.01,.23,u))*max(0.,front)
                bottom=(.063 if outer else .083)-(.055 if outer else .044)*back
                bottom+=(.074+.052*math.sin(phi+.33))*max(0.,front)**4 if outer else .026*max(0.,front)**4
                hem_wave=(.01+.008*math.sin(phi))*math.sin(4*phi+.77)
                x=rx*math.sin(phi)+.024*t*t
                y=.011-ry*front+train
                z=(1.156 if outer else 1.146)*(1-t)+(bottom+hem_wave)*t
                verts.append((x,y,z))
                # Blender hem bones and Godot's sewn grids share the same cardinal quarters.
                sectors=(("Front",0),(".L",1),("Back",2),(".R",3))
                w={}
                mass=float(ease(.01,.33,t))*.98
                w["Hips"]=1-mass
                for tag,k in sectors:
                    distance=abs((phi/(math.pi*.5)-k+2)%4-2)
                    part=mass*max(0,1-distance)
                    lower=float(ease(.38,.66,t))
                    w["Hem"+tag]=part*(1-lower);w["HemTip"+tag]=part*lower
                weights.append(w)
            if r<len(levels)-1:
                for i in range(cols if not outer else cols-1):
                    edge=outer and (i==0 or i==cols-2)
                    dyes.append("binding" if edge or r==len(levels)-2 else ("outer" if outer else "underrobe"))
        dyed_part(rig,pieces,paint,"RobeSkirt" if outer else "RobeLining",verts,faces,weights,dyes)

    # The shoes have a shaped instep and a flat sole under the parted front hem.
    for sign,side in ((1,"L"),(-1,"R")):
        foot=np.array(rig.data.bones["Foot."+side].head_local)
        verts=[]
        for z,scale in ((.003,.88),(.010,.98),(.023,1.),(.039,1.),(.062,.86),(.087,.52),(.104,.22)):
            for a in np.arange(28)*TAU/28:
                front=max(0.,math.cos(a))
                verts.append((foot[0]+math.sin(a)*(.050+.012*front)*scale,
                              foot[1]-.031-math.cos(a)*(.121+.023*front)*scale,
                              z*(1-.40*front)+.010*front**4))
        faces=ring_faces(7,28)
        for row in (0,6):
            ids=[row*28+i for i in range(28)]
            verts.append(np.mean(np.asarray(verts)[ids],axis=0))
            for i in range(28):
                tri=(ids[i],ids[(i+1)%28],len(verts)-1)
                faces.append(tri if row else tuple(reversed(tri)))
        dyed_part(rig,pieces,paint,"Slipper"+side,verts,faces,[{"Foot."+side:1.}]*len(verts),["shoe"]*len(faces))

    # Two narrow silk ends start inside the back of the knot and taper to separate points.
    verts=[];weights=[];faces=[];dyes=[]
    for strand in range(2):
        first=len(verts)
        for j in range(22):
            t=j/21.
            center=np.array([-.015-(.210+.035*strand)*t+.018*math.sin(TAU*t),
                             .061+(.27-.05*strand)*t+.030*math.sin(3.8*t),
                             1.737-(.36-.045*strand)*t+.022*math.sin(6*t+strand)*t])
            width=(.009-.007*t)*(.78 if strand else 1)
            for k in (-1,0,1):
                verts.append(center+[k*width,k*width*.45,.0015*(1-abs(k))])
                follow=float(ease(.10,.58,t));tip=float(ease(.48,.88,t))
                weights.append({"Head":1-follow,"Ribbon":follow*(1-tip),"RibbonTip":follow*tip})
        faces.extend(tuple(first+k for k in face) for face in ring_faces(22,3,False))
        dyes.extend(["tie"]*(21*2))
    dyed_part(rig,pieces,paint,"HairTie",verts,faces,weights,dyes)


def traveler(rig,pieces,paint,height):
    # The scan has several isolated pieces of the old scarf between the two new tails.
    tunic=pieces["Tunic"].data
    bm=bmesh.new();bm.from_mesh(tunic)
    remaining=set(bm.verts)
    panels=[]
    while remaining:
        connected=[remaining.pop()]
        for v in connected:
            for edge in v.link_edges:
                other=edge.other_vert(v)
                if other in remaining:
                    remaining.remove(other)
                    connected.append(other)
        panels.append(connected)
    panels.sort(key=len,reverse=True)
    bmesh.ops.delete(bm,geom=[v for panel in panels[1:] for v in panel],context="VERTS")
    bm.to_mesh(tunic);bm.free();tunic.update()

    # Keep the original upper sleeve folds and sew a fitted wrap to their cut border.
    for sign,side in ((1,"L"),(-1,"R")):
        obj=pieces["Sleeve"+side]
        wrist=np.array(rig.data.bones["Hand."+side].head_local)
        elbow=np.array(rig.data.bones["Forearm."+side].head_local)
        length=np.linalg.norm(wrist-elbow)
        axis=(wrist-elbow)/length
        across=np.cross(axis,[0,1,0]);across/=np.linalg.norm(across)
        depth=np.cross(axis,across)
        cut=elbow+.24*length*axis
        bm=bmesh.new();bm.from_mesh(obj.data)
        result=bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                    dist=.000001,plane_co=cut,plane_no=axis,clear_outer=True)
        rim=[v for v in result["geom_cut"] if isinstance(v,bmesh.types.BMVert) and v.is_valid]
        bmesh.ops.remove_doubles(bm,verts=rim,dist=.00002)
        rim=[v for v in bm.verts if v.is_boundary and abs((np.array(v.co)-cut)@axis)<.00003]
        def polar(v):
            p=np.array(v.co)-cut
            return math.atan2(p@depth,p@across)
        rim.sort(key=polar)
        phi=np.array([polar(v) for v in rim])
        original=np.array([v.co[:] for v in rim])
        uvl=bm.loops.layers.uv.active;skin=bm.verts.layers.deform.active
        group=obj.vertex_groups["Forearm."+side].index
        levels=[(0.025,.063,"traveler"),(.065,.059,"traveler"),(.088,.055,"wrap_edge")]
        for band in range(4):
            start=.09+band*.195
            rad=.052-band*.0046
            levels.extend([(start,rad,"wristwrap"),(start+.125,rad-.002,"wristwrap"),
                           (start+.152,rad+.001,"wrap_edge"),(start+.175,rad-.002,"wristwrap")])
        levels.extend([(.893,.034,"wristwrap"),(.924,.035,"wrap_edge"),(.932,.030,"wristwrap")])
        for t,r,dye in levels:
            along=(.76*length*t+.010*np.cos(phi+.9)*math.sin(math.pi*t))
            ring=cut+along[:,None]*axis+r*(np.cos(phi)[:,None]*across+.92*np.sin(phi)[:,None]*depth)
            mix=float(ease(0,.11,t))
            points=mix*ring+(1-mix)*(original+.76*length*t*axis)
            new=[]
            for p in points:
                v=bm.verts.new(p);v[skin][group]=1.;new.append(v)
            for i in range(len(rim)):
                j=(i+1)%len(rim);f=bm.faces.new((rim[i],rim[j],new[j],new[i]));f.smooth=True
                for loop,(u,v0) in zip(f.loops,((0,0),(1,0),(1,1),(0,1))):loop[uvl].uv=swatch_uv(dye,u,v0)
            rim=new
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(obj.data);bm.free();obj.data.update()

    # A bias-folded neck wrap feeds two flat, tapering ends at the back of the neck.
    verts=[];faces=[];weights=[];dyes=[]
    for j,(v,rx,ry) in enumerate(((0.,.105,.101),(.08,.109,.105),(.20,.105,.100),
                        (.37,.097,.098),(.48,.106,.100),(.59,.101,.096),(.77,.092,.092),
                        (.90,.093,.092),(1.,.083,.084))):
        for a in np.arange(60)*TAU/60:
            low=1.505-.026*max(0.,math.cos(a))+.009*math.sin(2*a+.6)
            z=low+(.082+.015*math.sin(a-.3))*v+.006*math.sin(2*a+3*v)*math.sin(math.pi*v)
            verts.append((rx*math.sin(a),.005-ry*math.cos(a),z))
            weights.append({"Chest":1.})
        if j<8:dyes.extend(["scarf_reverse" if j in (2,5) else "scarf"]*60)
    faces=ring_faces(9,60)
    for strand in range(2):
        first=len(verts)
        for j in range(27):
            t=j/26.
            center=np.array([.039+(.29-.028*strand)*t+.034*t*math.sin(6.1*t+strand),
                   .072+(.38+.035*strand)*t,1.554+(.052-.120*strand)*t+
                   .027*math.sin(7.4*t+strand)*t])
            width=(.024-.006*strand)*(1-.96*t**2.2)
            for u,back in ((-1,0),(-.34,0),(.55,0),(1,0),(1,1),(-1,1)):
                twist=.45+.46*math.sin(6*t+.5*strand)
                verts.append(center+[u*width*twist,back*.0025,u*width*(1-.33*twist)+.004*(1-abs(u))])
                follow=float(ease(.035,.38,t));tip=float(ease(.32,.91,t))
                weights.append({"Chest":1-follow,"Ribbon":follow*(1-tip),"RibbonTip":follow*tip})
        for i,f in enumerate(ring_faces(27,6)):
            faces.append(tuple(first+k for k in f))
            dyes.append("scarf_reverse" if i%6 in (0,3,4) else "scarf")
    dyed_part(rig,pieces,paint,"Scarf",verts,faces,weights,dyes)

    verts=[]; faces=[]; weights=[]
    # The trouser knee shares skin influences with the knee joint. The taper ends inside the gaiter.
    levels=[(.155,.041),(.17,.048),(.181,.060),(.188,.074),(.203,.086),(.217,.093),
            (.235,.089),(.255,.095),(.285,.097),(.311,.096),(.35,.101),(.40,.104),
            (.46,.083),(.505,.075),(.55,.066),(.597,.057),(.622,.050)]
    for sign,side in ((1,"L"),(-1,"R")):
        first=len(verts)
        hip,knee,ankle=[np.array(rig.data.bones[b+"."+side].head_local) for b in ("Thigh","Shin","Foot")]
        for v,radius in levels:
            z=v*height
            center=ankle+(knee-ankle)*np.clip((z-ankle[2])/(knee[2]-ankle[2]),0,1)
            center+=(hip-knee)*np.clip((z-knee[2])/(hip[2]-knee[2]),0,1)
            center[0]-=sign*.037*float(ease(.29,.55,v))
            for a in np.arange(32)*TAU/32:
                calf=1-ease(.28,.46,v)
                fold=(.008*math.cos(5*a+9*v+side.count("L"))+.004*math.sin(3*a-16*v))
                rr=radius*.76+fold*(.55+.45*calf)
                verts.append((center[0]+rr*math.cos(a),center[1]+rr*1.05*math.sin(a),
                              z+.012*calf*math.sin(2*a+v*20)))
                thigh=float(ease(.237,.29,v));seat=float(ease(.485,.60,v))
                weights.append({"Thigh."+side:thigh*(1-seat),"Shin."+side:1-thigh,"Hips":seat})
        faces.extend(tuple(first+k for k in face) for face in ring_faces(len(levels),32))
    dyed_part(rig,pieces,paint,"Trousers",verts,faces,weights,["trouser"]*len(faces))

    # Cut both scanned boot tops on a clean plane and continue their actual edge
    # up through the puttee. The old face-selection border stuck through a separate band.
    boots=pieces["Boot"]
    bm=bmesh.new();bm.from_mesh(boots.data)
    cut_z=.138*height
    bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                           dist=.000001,plane_co=(0,0,cut_z),plane_no=(0,0,1),clear_outer=True)
    cut=[v for v in bm.verts if v.is_boundary and abs(v.co.z-cut_z)<.00002]
    bmesh.ops.remove_doubles(bm,verts=cut,dist=.00001)
    uvl=bm.loops.layers.uv.active;skin=bm.verts.layers.deform.active
    for sign,side in ((1,"L"),(-1,"R")):
        knee,ankle=[np.array(rig.data.bones[b+"."+side].head_local) for b in ("Shin","Foot")]
        rim=[v for v in bm.verts if v.is_boundary and abs(v.co.z-cut_z)<.00002 and sign*v.co.x>0]
        center=np.mean([v.co[:] for v in rim],axis=0)
        rim.sort(key=lambda v: math.atan2(v.co.y-center[1],v.co.x-center[0]))
        phi=np.array([math.atan2(v.co.y-center[1],v.co.x-center[0]) for v in rim])
        edge=np.array([v.co[:] for v in rim])
        bone=boots.vertex_groups["Shin."+side].index
        levels=((.141,.054),(.145,.055),(.151,.058),(.154,.055),(.160,.059),
                (.165,.060),(.168,.057),(.175,.061),(.182,.064),(.185,.060),(.183,.049))
        for row,(fraction,radius) in enumerate(levels):
            z=height*fraction
            c=ankle+(knee-ankle)*((z-ankle[2])/(knee[2]-ankle[2]))
            roll=.007*np.sin(phi+.55)*min(1.,row/3)
            ring=np.column_stack((c[0]+radius*np.cos(phi),c[1]+radius*.97*np.sin(phi),z+roll))
            mix=ease(.138,.154,fraction)
            points=(edge+[0,0,z-cut_z])*(1-mix)+ring*mix
            new=[]
            for point in points:
                v=bm.verts.new(point);v[skin][bone]=1.;new.append(v)
            for i,v in enumerate(rim):
                j=(i+1)%len(rim)
                f=bm.faces.new((v,rim[j],new[j],new[i]));f.smooth=True
                for loop,(u,v0) in zip(f.loops,((0,0),(1,0),(1,1),(0,1))):
                    loop[uvl].uv=swatch_uv("wrap_edge" if row in (3,6,9) else "wristwrap",u,v0)
            rim=new
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(boots.data);bm.free();boots.data.update()
    verts=[];faces=[];weights=[];dyes=[]
    for sign,side in ((1,"L"),(-1,"R")):
        first=len(verts)
        levels=np.linspace(0.,1.,27)
        cols=57
        for t in levels:
            for i in range(cols):
                u=i/(cols-1)
                # The long outer leaf crosses the centre below the sash and
                # falls diagonally across the near thigh. The underlap ends higher.
                opening=(-1.02+.83*float(ease(.39,1.,t)) if sign>0
                         else -.68+1.26*float(ease(.29,.98,t)))
                phi=sign*(opening+(math.pi-opening)*u)+.11*(1-t)
                hem_fraction=.205+(.215 if sign>0 else .265)*(1-u)**2.65+.041*u
                hem_fraction+=.014*math.sin(4.5*u+.7*sign)
                z=height*(.627*(1-t)+t*hem_fraction)
                fall=(.627-z/height)/.422
                pleat=(.029*math.cos(5*phi+2.2*fall)+.015*math.sin(9*phi-2.3*fall))
                radius=(.142+.173*fall**.85)+pleat*(.20+.80*fall)
                x=radius*math.sin(phi)
                ry=.106+.124*fall+.017*math.sin(math.pi*fall)+pleat*(.20+.80*fall)
                if sign>0: ry+=.019*max(0.,math.cos(phi))
                y=.016-ry*math.cos(phi)+.095*fall*fall*max(-math.cos(phi),0.)
                verts.append((x,y,z))
                fabric=float(ease(.03,.49,t))
                tip=float(ease(.43,.78,t))
                f=abs(math.cos(phi))*.60
                dir_tag="Front" if math.cos(phi)>0 else "Back"
                weights.append({"Hips":1-fabric,"Hem."+side:fabric*(1-f)*(1-tip),
                                "HemTip."+side:fabric*(1-f)*tip,"Hem"+dir_tag:fabric*f*(1-tip),
                                "HemTip"+dir_tag:fabric*f*tip})
        for j,quad in enumerate(ring_faces(len(levels),cols,False)):
            faces.append(tuple(first+k for k in (reversed(quad) if sign>0 else quad)))
            row,col=divmod(j,cols-1)
            dyes.append("selvage" if row==len(levels)-2 or col==0 else "traveler")
    dyed_part(rig,pieces,paint,"RobeSkirt",verts,faces,weights,dyes)


def finish_waist(rig,pieces,paint,height,torso,hermit):
    # Take the perimeter directly from the actor's scanned rib cage.
    v=torso[(torso[:,2]>.588*height)&(torso[:,2]<.675*height)]
    y0=np.mean(np.quantile(v[:,1],[.02,.98]))
    angle=np.arctan2(v[:,0],-(v[:,1]-y0))
    radius=np.hypot(v[:,0],v[:,1]-y0)
    cols=72
    perimeter=[]
    for a in np.arange(cols)*TAU/cols:
        distance=np.abs((angle-a+math.pi)%TAU-math.pi)
        ellipse=1/math.hypot(math.sin(a)/(.147 if not hermit else .143),math.cos(a)/(.110 if not hermit else .106))
        perimeter.append(np.clip(np.quantile(radius[np.argsort(distance)[:24]],.93),ellipse-.004,ellipse+.003)+.003)
    perimeter=np.array(perimeter)
    perimeter=(np.roll(perimeter,1)+2*perimeter+np.roll(perimeter,-1))/4
    verts=[];weights=[];dyes=[]
    levels=[(0,.992),(.03,1.016),(.10,1.025),(.18,1.006),(.30,1.037),(.43,1.012),
            (.57,1.035),(.71,1.006),(.82,1.035),(.94,1.018),(1.,.992)]
    for r,(t,thick) in enumerate(levels):
        for i,a in enumerate(np.arange(cols)*TAU/cols):
            slope=(.006 if hermit else .017)*math.sin(a+.3)+.005*math.sin(2*a+2.8*t)*math.sin(math.pi*t)
            z=height*((.607 if hermit else .602)+(.034 if hermit else .051)*t)+slope
            rr=(1.+(thick-1.)*(.40 if hermit else .84))*perimeter[i]
            verts.append((rr*math.sin(a),y0-rr*math.cos(a),z))
            weights.append({"Spine":t,"Hips":1-t})
        if r<len(levels)-1:
            dye=("sashlight" if r in (2,7) else "sash") if hermit else ("vermilion" if r in (3,4) else "tie")
            dyes.extend([dye]*cols)
    dyed_part(rig,pieces,paint,"Sash",verts,ring_faces(len(levels),cols),weights,dyes)
    if not hermit:
        # A narrow cloth tie crosses the sash and trails along the outer leaf.
        verts=[];weights=[];faces=[];dyes=[]
        for strand in (0,1):
            first=len(verts)
            for j in range(25):
                t=j/24.
                a=.69*(1-t)-1.18*t if strand==0 else .69+.10*t
                z=height*((.638-.024*t) if strand==0 else (.633-.128*t))
                fall=max(0.,(.627-z/height)/.422)
                rx=.148+.173*fall**.85
                ry=.116+.124*fall+.017*math.sin(math.pi*fall)
                radius=perimeter[round((a%TAU)*cols/TAU)%cols]+.005
                belly=(rx*math.sin(a),.016-(ry+.019)*math.cos(a))
                belt=(radius*math.sin(a),y0-radius*math.cos(a))
                f=float(ease(.626,.599,z/height)) if strand else 0.
                x,y=np.asarray(belt)*(1-f)+np.asarray(belly)*f
                for u,back in ((-1,0),(0,0),(1,0),(1,1),(-1,1)):
                    verts.append((x+strand*u*.016,y-.004+.0025*back,
                                  z+u*(.008 if strand==0 else .010*t*t)))
                    free=.61*float(ease(.32,1.,t)) if strand else 0.
                    weights.append({"Hips":1.-free,"HemFront":free})
            for i,face in enumerate(ring_faces(25,5)):
                faces.append(tuple(first+k for k in face))
                dyes.append("scarf_reverse" if i%5 in (2,3) else "vermilion")
        dyed_part(rig,pieces,paint,"SashTie",verts,faces,weights,dyes)

    # A folded lapel follows the chest, including the collar stand and the crossing at the sternum.
    def front(x,z):
        distances=(torso[:,0]-x)**2+(torso[:,2]-z)**2
        nearest=np.argpartition(distances,24)[:24]
        return np.quantile(torso[nearest,1],.08)-.005
    verts=[];faces=[];weights=[];dyes=[]
    for branch in (1,-1):
        first=len(verts)
        for j in range(26):
            t=j/25.
            x=height*(.032-.095*t if branch==1 else -.034+.042*t)
            z=height*(.828-(.199 if branch==1 else .083)*t)
            for k,offset in enumerate((-.017,-.013,.011,.017)):
                xx=x+offset
                verts.append((xx,front(xx,z)-(.004 if k in (1,2) else 0.)-(.002 if branch==1 else 0),z))
                tuck=float(ease(.75,1.,t)) if branch==1 else 0.
                weights.append({"Chest":1.-tuck,"Spine":tuck})
        for j,quad in enumerate(ring_faces(26,4,False)):
            faces.append(tuple(first+k for k in reversed(quad)))
            dyes.append("binding" if hermit else ("selvage" if j%3==0 else "traveler"))
    dyed_part(rig,pieces,paint,"Lapel",verts,faces,weights,dyes)
    if hermit:
        # The flat jade bi and its knotted silk tassel hang in front of the over-robe.
        verts=[];weights=[];faces=[];dyes=[]
        y=-.159
        for j,(z,width) in enumerate(((1.166,.008),(1.134,.010),(1.12,.005),(.994,.004),
                                      (.981,.009),(.969,.005),(.901,.005),(.89,.011),
                                      (.874,.008),(.856,.012),(.775,.012),(.749,.007))):
            for a in np.arange(12)*TAU/12:
                verts.append((.024+width*math.cos(a),y-.028*(1.166-z)+width*.64*math.sin(a),z))
                fall=.62*float(ease(1.12,.77,z))
                weights.append({"Hips":1.-fall,"HemFront":fall})
        faces.extend(tuple(reversed(q)) for q in ring_faces(12,12))
        dyes.extend(["cord"]*len(faces))
        first=len(verts)
        for a in np.arange(32)*TAU/32:
            for b in np.arange(8)*TAU/8:
                radius=.023+.007*math.cos(b)
                verts.append((.024+radius*math.cos(a),y-.012+.005*math.sin(b),.946+radius*math.sin(a)))
                fall=.62*float(ease(1.12,.77,.946+radius*math.sin(a)))
                weights.append({"Hips":1.-fall,"HemFront":fall})
        for i in range(32):
            for j in range(8):
                faces.append(tuple(first+(r%32)*8+c%8 for r,c in ((i,j),(i,j+1),(i+1,j+1),(i+1,j))))
                dyes.append("jade")
        dyed_part(rig,pieces,paint,"Pendant",verts,faces,weights,dyes)
