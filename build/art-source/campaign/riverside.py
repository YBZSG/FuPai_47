"""Rooted river trees and the work yards along the Zhejiang waterfront."""
import math
import random
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from build_sets import Geometry

TAU=2*math.pi


def wood(g, points, radii, ink, kind='Bark'):
    pts=[Vector(p) for p in points]
    vertices=[]; faces=[]; sides=8
    for i,p in enumerate(pts):
        tangent=(pts[min(len(pts)-1,i+1)]-pts[max(0,i-1)]).normalized()
        normal=tangent.cross(Vector((0,1,0)) if abs(tangent.y)<.9 else Vector((1,0,0))).normalized()
        cross=tangent.cross(normal)
        for j in range(sides):
            a=TAU*j/sides
            vertices.append(tuple(p+radii[i]*(normal*math.cos(a)+cross*math.sin(a))))
            if i:
                k=(i-1)*sides+j; l=(i-1)*sides+(j+1)%sides
                faces.append((k,l,l+sides,k+sides))
    faces.extend([tuple(reversed(range(sides))),tuple(range(len(vertices)-sides,len(vertices)))])
    g.mesh(kind,vertices,faces,ink)


def river_tree(g,x,y,z,seed,species='willow',size=1.):
    kinds=('Bark','WillowSpray','BroadSpray','PineSpray')
    group=g.group+'__'
    begin={kind:len(g.groups[group+kind][0]) if group+kind in g.groups else 0 for kind in kinds}
    rng=random.Random(seed)
    pine=species=='pine'; willow=species=='willow'
    h=size*rng.uniform(4.5,6.6)
    sign=rng.choice((-1,1)); lean=sign*rng.uniform(.11,.22)*h
    base=Vector((x,y,z-.11))
    spine=[base,base+Vector((-.12*lean,0,.21*h)),base+Vector((lean*.22,.09,.44*h)),
           base+Vector((lean*.79,-.08,.64*h)),base+Vector((lean,.12,.87*h))]
    bark='514e3c' if willow else '494d43'
    wood(g,spine,[h*r for r in (.051,.041,.032,.020,.006)],bark)
    for j in range(4):
        a=TAU*j/4+rng.uniform(-.28,.28); radial=Vector((math.cos(a),math.sin(a),0))
        wood(g,[spine[0]+Vector((0,0,.07*h)),base+radial*.073*h+Vector((0,0,.026*h)),base+radial*.15*h],
             [h*.032,h*.017,h*.003],bark)
    kind='PineSpray' if pine else 'WillowSpray' if willow else 'BroadSpray'

    def leaf_cluster(center,reach,axis):
        # The two hanging sprays and their inclined upper surface keep a painted
        # silhouette in both the low bridge shot and the high landing shot.
        for spread,tilt in ((-.71,.23),(.83,.49),(.08,1.44)):
            angle=math.atan2(axis.y,axis.x)+spread
            radial=Vector((math.cos(angle),math.sin(angle),0.))
            width=Vector((-radial.y,radial.x,0.))*reach*(.91 if willow else .83)*rng.uniform(.86,1.08)
            top=center-radial*tilt*.27*reach+Vector((0,0,(.14 if willow else .12)*h))
            bottom=center+radial*tilt*reach-Vector((0,0,(.25 if willow else .15)*h*(1.-tilt*.43)))
            g.mesh(kind,[tuple(bottom-width),tuple(bottom+width),tuple(top+width),tuple(top-width)],
                   [(0,1,2,3)],'788365')

    for i in range(7):
        t=i/7; a=2.40*i+rng.uniform(-.26,.26)
        branch_at=1.6+t*2.2; segment=int(branch_at)
        fork=spine[segment].lerp(spine[segment+1],branch_at-segment)
        axis=Vector((math.cos(a),math.sin(a),0)); perp=Vector((-axis.y,axis.x,0))
        reach=h*(.36-.17*t)*rng.uniform(.86,1.25)
        elbow=fork+axis*reach*.49+Vector((0,0,h*(.035 if pine else .092)))
        end=fork+axis*reach+Vector((0,0,h*(.09 if pine else .18)))
        wood(g,[fork,elbow,end],[.023*h,.014*h,.003*h],bark)
        for k in range(2):
            lobe=end+perp*(k-.5)*reach*.63+axis*(.14 if k==0 else -.08)*reach
            lobe.z+=h*(.045 if k==1 else .006)
            wood(g,[elbow,end.lerp(lobe,.72)+Vector((0,0,.035*h)),lobe],[.010*h,.005*h,.0015*h],bark)
            leaf_cluster(lobe,reach,axis)
    leaf_cluster(spine[-1]+Vector((0,0,.04*h)),h*.21,Vector((sign,0.,0.)))
    g.groves.append((seed,{group+k:(begin[k],len(g.groups[group+k][0])) for k in kinds if group+k in g.groups and len(g.groups[group+k][0])>begin[k]}))


def plant_clear_of_eaves(g,water,other_village=None):
    """Plant only on a dry support with space beyond the full crown and eaves."""
    outside=[]
    if other_village:
        with bpy.data.libraries.load(str(other_village)) as (library,loaded):
            loaded.objects=[n for n in library.objects if n.endswith(('__Roof','__Wall','__Floor','__DyedCloth','__Earth','__Riverbank'))]
        outside=loaded.objects
    architecture=[]; roof_faces=[]; ground=[]; ground_faces=[]
    for ob in list(bpy.context.scene.objects)+outside:
        if ob.type!='MESH': continue
        kind=ob.name.split('__')[-1].split('.')[0]
        if kind not in ('Roof','Wall','Floor','DyedCloth','Earth','Riverbank'):continue
        planar=kind in ('Roof','Wall','Floor','DyedCloth')
        vertices,faces=(architecture,roof_faces) if planar else (ground,ground_faces)
        start=len(vertices)
        for v in ob.data.vertices:
            x,y,z=ob.matrix_world@v.co
            vertices.append((x,y,0.) if planar else (x,y,z))
        ob.data.calc_loop_triangles()
        faces.extend(tuple(start+i for i in tri.vertices) for tri in ob.data.loop_triangles
                     if not planar or abs(tri.normal.z)>.001)
    roofs=BVHTree.FromPolygons(architecture,roof_faces)
    land=BVHTree.FromPolygons(ground,ground_faces)
    removed={}; sites=[]; moved=0; skipped=0; minimum=1000.
    for seed,ranges in g.groves:
        bark=next(n for n in ranges if n.endswith('__Bark'))
        first=ranges[bark][0]; trunks=bpy.data.objects[bark].data.vertices
        root=sum((trunks[i].co for i in range(first,first+8)),Vector())/8
        radius=0.
        for name,(a,b) in ranges.items():
            verts=bpy.data.objects[name].data.vertices
            radius=max(radius,max((verts[i].co.xy-root.xy).length for i in range(a,b)))
        candidates=[(0.,0.)]
        for distance in (2.6,4.6,6.7,9.4,13.,16.):
            for k in range(18):
                a=k*TAU/18+seed*.41
                candidates.append((distance*math.cos(a),distance*math.sin(a)))
        for dx,dy in candidates:
            x=root.x+dx;y=root.y+dy
            gap=roofs.find_nearest((x,y,0.))[3]
            if gap<radius+.80:continue
            if any((x-px)**2+(y-py)**2<(.78*(radius+r))**2 for px,py,r in sites):continue
            point,normal,_,_=land.ray_cast((x,y,root.z+50.),(0,0,-1),52.)
            if point is not None and abs(normal.z)>.65 and point.z>water+.14 and abs(point.z-root.z)<1.55:
                # The trunk has width. A single point at the lip of two terraces
                # can put half of its root flare through the cliff after triangulation.
                flare=(land.ray_cast((x+ox,y+oy,root.z+50.),(0,0,-1),52.)[0]
                       for ox,oy in ((.24,0.),(-.24,0.),(0.,.24),(0.,-.24)))
                if any(p is None or abs(p.z-point.z)>.24 for p in flare): continue
                delta=Vector((dx,dy,point.z-.10-root.z))
                sites.append((x,y,radius));minimum=min(minimum,gap-radius);moved+=int(abs(dx)+abs(dy)>.01)
                for name,(a,b) in ranges.items():
                    verts=bpy.data.objects[name].data.vertices
                    for i in range(a,b): verts[i].co+=delta
                break
        else:
            skipped+=1
            for name,(a,b) in ranges.items(): removed.setdefault(name,[]).extend(range(a,b))
    for name,indices in removed.items():
        mesh=bpy.data.objects[name].data
        bm=bmesh.new();bm.from_mesh(mesh);bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm,geom=[bm.verts[i] for i in indices],context='VERTS')
        bm.to_mesh(mesh);bm.free()
        if not mesh.polygons: bpy.data.objects.remove(bpy.data.objects[name],do_unlink=True)
    for ob in outside:bpy.data.objects.remove(ob,do_unlink=True)
    print('TREE_SITES',len(sites),'planted',moved,'relocated',skipped,'omitted','minimum projected crown-to-eave clearance',round(minimum,3),flush=True)


def eaves(g,x,y,z,w,d,rise):
    vs=[]
    for i in range(5):
        u=(i-2)/2
        for j in range(9):
            v=(j-4)/4
            vs.append((x+u*w*.5,y+v*d*.5,z+rise*(1.-abs(v))**1.35+.12*v**4+.13*u**4*v**4))
    g.mesh('Roof',vs,[(i*9+j,i*9+j+1,i*9+j+10,i*9+j+9) for i in range(4) for j in range(8)])
    Geometry.beam(g,'DarkWood',(x-w*.51,y,z+rise),(x+w*.51,y,z+rise),.064)
    for s in (-1,1):
        Geometry.beam(g,'DarkWood',(x-w*.5,y+s*d*.5,z+.13),(x+w*.5,y+s*d*.5,z+.13),.055)


def quay_house(g,x,y,z,w,d,h,shop=False):
    """A complete plastered gable with cut-in shaded shop doors, windows and a tiled coping."""
    Geometry.box(g,'Stone',(x,y,z+.10),(w+.18,d+.16,.24),'939888')
    Geometry.box(g,'Wall',(x,y,z+h*.5+.11),(w,d,h-.05),'d0c4a7')
    rise=.21*d
    roof_w=w+.70; roof_d=d+.76
    # Match the actual sampled surface of eaves(), not a straight triangular
    # gable. Infill touches the underside with a 1 cm overlap so the facade
    # has no daylight strip at a shallow camera angle.
    def eave_level(xx,yy):
        u=(xx/roof_w+.5)*4;v=(yy/roof_d+.5)*8
        i=min(3,int(u));j=min(7,int(v));a=u-i;b=v-j
        def sample(ii,jj):
            x=(ii-2)/2.;y=(jj-4)/4.
            return rise*(1.-abs(y))**1.35+.12*y**4+.13*x**4*y**4
        return z+h+.01 + (1-a)*(sample(i,j)*(1-b)+sample(i,j+1)*b) + a*(sample(i+1,j)*(1-b)+sample(i+1,j+1)*b)
    # Break infill at every roof control column or row so it follows the
    # tiled curve. Start below the wall cap for a genuinely closed join.
    stations_x=sorted(set([-w*.5,w*.5]+[roof_w*(i/4-.5) for i in range(1,4) if abs(roof_w*(i/4-.5))<w*.5]))
    stations_y=sorted(set([-d*.5,d*.5]+[roof_d*(j/8-.5) for j in range(1,8) if abs(roof_d*(j/8-.5))<d*.5]))
    for sign in (-1,1):
        xx=sign*w*.5;yy=sign*d*.5
        for u,v in zip(stations_y,stations_y[1:]):
            vs=[(x+xx,y+u,z+h-.06),(x+xx,y+v,z+h-.06),
                (x+xx,y+v,eave_level(xx,v)),(x+xx,y+u,eave_level(xx,u))]
            g.mesh('Wall',vs,[(0,1,2,3) if sign>0 else (3,2,1,0)],'c7c5a9')
        for u,v in zip(stations_x,stations_x[1:]):
            vs=[(x+u,y+yy,z+h-.06),(x+v,y+yy,z+h-.06),
                (x+v,y+yy,eave_level(v,yy)),(x+u,y+yy,eave_level(u,yy))]
            g.mesh('Wall',vs,[(0,1,2,3) if sign<0 else (3,2,1,0)],'c7c5a9')
        Geometry.box(g,'DarkWood',(x+sign*w*.477,y-d*.5-.028,z+h*.5),(.09,.09,h),'595447')
    eaves(g,x,y,z+h,roof_w,roof_d,rise)
    front=y-d*.5-.041
    Geometry.box(g,'DarkWood',(x,front,z+1.05),(w*.20,.06,2.05),'514c3b')
    for side in (-1,1):
        cx=x+side*w*.31
        Geometry.box(g,'DarkWood',(cx,front,z+1.43),(w*.21,.065,.91),'495148')
        for j in range(4):
            xx=cx+(j-1.5)*w*.040
            Geometry.beam(g,'Wood',(xx,front-.047,z+1.01),(xx,front-.047,z+1.87),.018,'9a9074')
        Geometry.box(g,'Stone',(cx,front-.13,z+.97),(w*.24,.26,.088),'929887')
    if shop: market(g,x,front,z,w*.91,'968463')


def market(g,x,y,z,width=3.4,tint='a38762'):
    # A dyed cloth awning, slatted counter and nested winnowing trays.
    for dx in (-width*.49,width*.49):
        for dy,high in ((0,2.88),(-1.80,2.26)):
            g.beam('DarkWood',(x+dx,y+dy,z-.08),(x+dx,y+dy,z+high),.046)
        g.beam('Wood',(x+dx,y,z+2.88),(x+dx,y-1.84,z+2.26),.047)
    for i in range(8):
        a=x-width*.5+width*i/8;b=a+width/8; vs=[]
        for j in range(5):
            u=j/4; h=2.88-.62*u-.19*math.sin(math.pi*u)
            vs.extend(((a,y-1.86*u,z+h),(b,y-1.86*u,z+h)))
        g.mesh('DyedCloth',vs,[(j*2,j*2+1,j*2+3,j*2+2) for j in range(4)],'c8b897' if i in (1,6) else tint)
        g.mesh('DyedCloth',[vs[-2],vs[-1],(b,y-1.875,z+2.10),(a,y-1.875,z+2.09)],[(0,1,2,3)],tint)
    g.box('Wood',(x,y-.76,z+.70),(width*.89,.91,.19),'887257')
    for dx in (-width*.37,width*.37):
        for dy in (-.42,-1.07):
            g.box('DarkWood',(x+dx,y+dy,z+.35),(.10,.10,.70))
    for i in range(4):
        cx=x+(i-1.5)*width*.195;cy=y-.76; n=14; vs=[]
        for rad,ht in ((.22,.80),(.31,.93),(.27,.94),(.17,.85)):
            vs.extend([(cx+rad*math.cos(j*TAU/n),cy+rad*math.sin(j*TAU/n),z+ht) for j in range(n)])
        fs=[(k*n+j,k*n+(j+1)%n,(k+1)*n+(j+1)%n,(k+1)*n+j) for j in range(n) for k in range(3)]
        g.mesh('Wicker',vs,fs,'ad9268')
        g.mesh('Wicker',vs[-n:],[tuple(range(n))],'a7a174' if i%2 else 'a78758')


def mooring(g,x,y,z):
    # The drying sail and the spars belong to the landing; leave the boarding lane open.
    for dx in (-1.4,1.4):
        g.beam('Wood',(x+dx,y,z-.06),(x+dx,y,z+2.4),.059)
    g.beam('DarkWood',(x-1.55,y,z+2.31),(x+1.55,y,z+2.31),.05)
    for i in range(5):
        a=x-1.25+i*.50;b=a+.50; sag=.25*math.sin(math.pi*(i+.5)/5)
        g.mesh('DyedCloth',[(a,y,z+2.26),(b,y,z+2.26),(b,y+.10,z+1.01-sag),(a,y+.11,z+1.02-sag)],
               [(0,1,2,3)],'81958b' if i%3 else 'a6ac93')
    for k in range(3):
        g.beam('Wood',(x+1.70+k*.16,y+.3,z+.03),(x+1.12+k*.16,y+.23,z+2.52-k*.12),.026,'a1926e')


def quay_lodge(g,x,y,street,w,d,h,porch):
    # Solid gables and an inset front. Sills, door jambs and ceiling frame a
    # real passage extending from the landing to the wooden inner door.
    front=y-d*.5
    floor=street+.36
    eave=floor+h
    rise=.32*d
    left,right=x-w*.5,x+w*.5
    entry=x-.22*w if porch else x+.16*w
    opening=1.32 if porch else 1.06
    fdepth=1.55 if porch else .46
    dark='584a3e'; trim='785c47'; plaster='cfc8ae'
    g.box('Stone',(x,y,street-.38),(w+.23,d+.22,1.46),'8b9287')
    g.box('Stone',(x,front-fdepth*.5,(street-.38+floor)*.5),(w+.28,fdepth+.12,floor-street+.38),'9e9c86')
    # Two broad risers meet the entire veranda; the paved throat leads back
    # to the street even for the recessed house behind the ferry office.
    for j in (0,1):
        step_y=front-fdepth-.17-.31*j
        top=floor-.12*(j+1)
        g.box('Stone',(entry,step_y,(street-.25+top)/2),(1.86,.36,top-street+.25),'a2a38e')
    bottom=front-fdepth-.61
    lane_y=5.75
    if bottom>lane_y:
        g.box('Stone',(entry,(bottom+lane_y)*.5,street-.19),(1.9,bottom-lane_y+.12,.42),'9c9d87')
    for sign in (-1,1):
        edge=x+sign*(w*.5-.11)
        g.box('Wall',(edge,y,floor+h*.5),(.22,d,h),plaster)
        g.mesh('Wall',[(edge+sign*.111,front,eave),(edge+sign*.111,y+d*.5,eave),
                        (edge+sign*.111,y,eave+rise)],[(0,1,2)],plaster)
        Geometry.beam(g,'DarkWood',(edge+sign*.12,front,eave),(edge+sign*.12,y,eave+rise),.06,dark)
        Geometry.beam(g,'DarkWood',(edge+sign*.12,y,eave+rise),(edge+sign*.12,y+d*.5,eave),.06,dark)
    g.box('Wall',(x,y+d*.5-.10,floor+h*.5),(w,.20,h),plaster)
    bay=x+.18*w if porch else x-.26*w
    win=1.45 if porch else 1.05
    gaps=sorted([(entry-opening/2,entry+opening/2,True),(bay-win/2,bay+win/2,False)])
    cursor=left+.12
    for a,b,door in gaps:
        g.box('Wall',((cursor+a)/2,front+.085,floor+h*.5),(a-cursor,.17,h),plaster)
        low=0. if door else .85
        top=2.02 if door else 1.88
        if low:g.box('Wall',((a+b)/2,front+.085,floor+low*.5),(b-a,.17,low),plaster)
        g.box('Wall',((a+b)/2,front+.085,floor+(top+h)*.5),(b-a,.17,h-top),plaster)
        for px in (a,b):
            g.box('DarkWood',(px,front-.014,floor+(top+low)/2),(.095,.13,top-low+.065),dark)
        g.box('Wood',((a+b)/2,front-.016,floor+top),(b-a+.15,.18,.115),trim)
        if door:
            for px in (a,b):
                g.box('Wood',(px,front+.37,floor+1.02),(.10,.74,2.04),dark)
            g.box('DarkWood',((a+b)/2,front+.78,floor+1.0),(b-a,.09,2.0),'403e34')
            for j in range(5):g.box('Wood',(a+(j+.5)*(b-a)/5,front+.72,floor+.96),((b-a)/5-.014,.055,1.86),trim)
            g.box('Stone',((a+b)/2,front+.33,floor+.016),(b-a,.92,.075),'aba38d')
        else:
            g.box('DarkWood',(bay,front+.19,floor+(top+low)/2),(win,.08,top-low),'41483f')
            for j in range(7):
                px=a+(b-a)*j/6
                g.box('Wood',(px,front+.021,floor+(top+low)/2),(.037,.075,top-low),trim)
            for j in (0,1,2):
                g.box('Wood',(bay,front+.007,floor+low+j*(top-low)/2),(win+.07,.08,.04),trim)
            g.box('Stone',(bay,front-.05,floor+low),(win+.19,.28,.10),'929481')
        cursor=b
    g.box('Wall',((cursor+right-.12)/2,front+.085,floor+h*.5),(right-.12-cursor,.17,h),plaster)
    eaves(g,x,y,eave,w+.92,d+.86,rise+.08)
    g.box('DarkWood',(x,y,eave+rise+.115),(w+.94,.18,.12),'47534d')
    # Give the near roof a tile lip, alternating covers and recessed channels.
    for i in range(int(w/.25)+2):
        px=left-.26+i*.25
        Geometry.beam(g,'Roof',(px,front-.41,eave+.15),(px,front+.45,eave+.44),.047,'697b72')
    if porch:
        v=[(left-.22,front+.025,eave-.20),(right+.22,front+.025,eave-.20),
           (right+.22,front-fdepth-.26,floor+2.21),(left-.22,front-fdepth-.26,floor+2.21)]
        g.mesh('Roof',v,[(0,1,2,3)],'63766e')
        g.box('DarkWood',(x,front-fdepth-.16,floor+2.17),(w+.52,.15,.16),dark)
        for px in (left+.14,entry+opening*.75,right-.14):
            g.box('Stone',(px,front-fdepth+.03,floor+.10),(.30,.30,.20),'979784')
            g.box('Wood',(px,front-fdepth+.03,floor+1.14),(.15,.16,2.10),trim)
            Geometry.beam(g,'DarkWood',(px,front-fdepth+.03,floor+1.89),
                          (px+.30 if px<right-.25 else px-.30,front-fdepth+.03,floor+2.16),.047,dark)
        g.lantern(entry-.87,front-fdepth+.23,floor+1.62)
