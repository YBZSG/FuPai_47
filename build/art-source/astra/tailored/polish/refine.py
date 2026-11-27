"""Finalize cut tracking, garment layer depth and close-view structural folds."""
import bpy,bmesh,math,sys,json
from pathlib import Path
from math import cos,sin,pi,exp
from mathutils import Vector
out=Path(__file__).resolve().parent
sys.path.insert(0,str(out.parents[1]))
import creek_cast as art
TAU=2*pi
def erase(obj):bpy.data.objects.remove(obj,do_unlink=True)
def stitch(obj):
    bm=bmesh.new();bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.00001);bm.to_mesh(obj.data);bm.free()
def reparent(obj,dest):
    bpy.context.view_layer.update();world=obj.matrix_world.copy();obj.parent=dest;obj.matrix_world=world
def portions(ob,discard):
    bm=bmesh.new();bm.from_mesh(ob.data)
    foes=[f for f in bm.faces if discard(f.calc_center_median())]
    bmesh.ops.delete(bm,geom=foes,context='FACES');bm.to_mesh(ob.data);bm.free()
def wrap(D,master,side):
    name='Leather gaiter '+side;old=D[name];owner=old.parent;erase(old)
    for n in range(4):erase(D['Cross wrap '+side+str(n)])
    rows=[(-.464,.043,.05,.000),(-.40,.045,.054,-.004),(-.30,.050,.060,-.012),(-.20,.063,.071,-.016),(-.11,.067,.074,-.014),(.010,.061,.067,0)]
    def garment(u,v):
        a=TAU*u;z,x,y,cy=art.interp(rows,v)
        k=(z+.46-.019*sin(a-.34))/.070
        band=(.5+.5*cos(TAU*k))**5
        return ((x+.0028*band)*cos(a),cy+(y+.0028*band)*sin(a),z),art.col('4e5a55' if master else '414d50',.76+.28*band)
    art.surface('Wrapped gaiter '+side,owner,42,48,garment,False,0)
    for n in range(3):erase(D['Vambrace binding '+side+str(n)])
    arm=D['Vambrace '+side];wrist=arm.parent
    erase(arm)
    # Only the distal forearm is exposed. Under the outer gathered linen there
    # is no second dark sleeve to break through on high flexion.
    rows=[(-.24,.029,.035),(-.211,.034,.039),(-.17,.037,.043),(-.13,.041,.045),(-.085,.043,.047)]
    def bracer(u,v):
        a=TAU*u;z,w,d=art.interp(rows,v)
        band=(.5+.5*cos((z+.240+.008*cos(a))*TAU/.044))**4
        return ((w+.002*band)*cos(a),(d+.002*band)*sin(a),z),art.col('4e5754',.79+.29*band)
    art.surface('Wrapped bracer '+side,wrist,36,35,bracer)
def face(D,master):
    head=D['Head'];face=D['Carved face and jaw'];hair=D['Swept hairline']
    def hairline(p):
        a=math.atan2(p.y+.009,p.x)
        return .166-(.077*(1-sin(a))*.5+.048*max(0,1-abs(sin(a)))+.007*cos(7*a))
    portions(face,lambda p:p.z>hairline(p)+.005)
    for v in hair.data.vertices:
        if v.co.z<hairline(v.co)+.019:
            v.co.x*=1.065;v.co.y*=1.059
    # Ohrhelix, antihelix and ear bowl are one continuous detached-topology patch,
    # with the back edge sunk into the actual skull volume.
    for s in (-1,1):
        def ear(u,v):
            a=TAU*u;t=.03+.97*v
            ny=.015*cos(a)*t-.003*sin(a)*t
            nz=.027*sin(a)*t
            xx=.081+.011*sin(pi*t)**1.4+.006*exp(-((t-.83)/.13)**2)-.004*(1-t)
            return (s*xx,.001+ny,.112+nz),art.col('434943' if master else '373d3d',.83+.20*exp(-((t-.83)/.16)**2))
        art.surface('Auricle '+str(s),head,24,7,ear,False,.002,s<0)
def cloth(D,master):
    for s,l in ((-1,'L'),(1,'R')):
        fr=D['Front riding gore '+l]
        reparent(fr,D['Thigh'+l])
        # Set the formerly coincident central overlap behind its partner and ease
        # the layers around the thigh. The fixed hip pivot keeps the upper belt
        # attached during lunges and leaves the rear panel free to swing.
        for vert in fr.data.vertices:
            p=vert.co;t=min(1,max(0,-p.z/(.80 if master else .43)))
            p.y+=(.005*s+.010)*max(0,1-t*2.5)
            p.x+=s*.008*sin(pi*t)
        if master:
            # Sewn end panel meets the visible lower rim on its inward lip.
            end=D['Sewn lower sleeve end '+l]
            for v in end.data.vertices:v.co.z+=.003
    body=D['Bias-cut bodice']
    for vert in body.data.vertices:
        p=vert.co;x,y,z=p;rx=abs(x);front=max(0,min(1,abs(y)/.09))
        if z<.065 or z>.402:continue
        envelope=sin(pi*(z-.065)/.337)**.7*front
        flip=1 if x>0 else -1
        # The lower fold fans out from the side seam at the girdle. Its sharp
        # valley transitions to a broad turning plane across the lower chest.
        endpoints=[(.087+.25*rx+(.10 if x>0 else .17)*rx, .024,.011),(.156+.36*rx+.13*rx*rx,.034,.016),(.239+.27*rx,.043,.014)]
        if y<0:endpoints=[(.110+.39*rx,.039,.014),(.204+.42*rx,.044,.015)]
        delta=0
        for center,w,depth in endpoints:
            d=z-center
            delta+=depth*(.85*exp(-((d-w*.58)/w)**2)-1.0*exp(-((d+w*.52)/(w*.48))**2))
        p.y+=math.copysign(delta*envelope,y)
        p.x+=flip*.16*delta*envelope
        # Harmonise painted values to these actual fold planes. This also reads
        # in the engine's unlit pass, without projectively painted speckles.
        c=body.data.color_attributes.active_color.data[vert.index].color_srgb
        factor=1+delta*envelope*7.5
        body.data.color_attributes.active_color.data[vert.index].color_srgb=tuple(min(1,q*factor) for q in c[:3])+(1,)
    # Belt covers clothing ends. Remove under-edges that cross the top half of
    # the belt when standing upright and keep a dark, coherent folded waistband.
    for side in (-1,1):
        lap=D['Folded lapel '+str(side)]
        portions(lap,lambda p:p.z<.097+.018*cos(math.atan2(p.y,p.x)+.35))
    for l in ('L','R'):
        gore=D['Front riding gore '+l]
        for v in gore.data.vertices:
            if v.co.z>-.085:
                q=max(0,min(1,(v.co.z+.085)/.108))
                v.co.x*=1-.065*q
                v.co.y*=1-.10*q
def fan(D):
    f=D['PaperFan'];mesh=f.data
    # Snap the top of every bamboo rib into the inner paper crease, pinning
    # the paper to the frame in both open and closed shape-key states.
    for key in mesh.shape_keys.key_blocks:
        radius_start=16*101
        for i in range(11):
            base=radius_start+i*6
            p=key.data[i*10].co
            for k in (2,3,4,5):key.data[base+k].co.x=p.x
        for j in range(2):
            b=radius_start+11*6+j*8
            for k in range(8):key.data[b+k].co.x*=.65
def hem_morph(obj,front):
    if obj.modifiers:
        bpy.context.view_layer.objects.active=obj
        for m in list(obj.modifiers):bpy.ops.object.modifier_apply(modifier=m.name)
    obj.shape_key_add(name='Basis')
    key=obj.shape_key_add(name='HemLag');key.value=0
    low=min(p.co.z for p in obj.data.vertices)
    for base,p in zip(obj.data.vertices,key.data):
        x,y,z=base.co;t=max(0,min(1,(-z-.065)/(-low-.065)))
        # The rotation grows from zero at the pinned hip and has a smooth
        # derivative there. At full stroke the hem curls under its own weight.
        pivot=-.080
        a=(-.33 if front else .49)*t**1.28
        if t>0:
            p.co=(x*(1-.065*t*t),y*cos(a)-(z-pivot)*sin(a),pivot+y*sin(a)+(z-pivot)*cos(a))
def sleeve_morph(obj):
    bpy.context.view_layer.objects.active=obj
    for m in list(obj.modifiers):bpy.ops.object.modifier_apply(modifier=m.name)
    obj.shape_key_add(name='Basis');key=obj.shape_key_add(name='GravityFold');key.value=0
    for base,p in zip(obj.data.vertices,key.data):
        x,y,z=base.co
        tail=min(1,max(0,(-y-.035)/.20))
        end=min(1,max(0,(-z-.02)/.25))
        f=tail*tail*end
        p.co=(x*(1-.08*f),y+.026*f,z+.19*f)
def main(master):
    tag='fan_master' if master else 'traveler'
    bpy.ops.wm.open_mainfile(filepath=str(out.parent/(tag+'.blend')))
    D=bpy.data.objects;scene=bpy.context.scene
    art.mat=D['Carved face and jaw'].data.materials[0];art.scene=scene;art.is_master=master
    for l in ('L','R'):wrap(D,master,l)
    face(D,master);cloth(D,master)
    if master:fan(D)
    for l in ('L','R'):
        hem_morph(D['Front riding gore '+l],True)
        hem_morph(D['Back riding gore '+l],False)
        if master:
            sleeve_morph(D['Hanging rectangular sleeve '+l]);sleeve_morph(D['Sewn lower sleeve end '+l])
    for ob in scene.objects:
        if ob.type=='MESH' and ob.name.startswith(('Wrapped gaiter','Wrapped bracer','Auricle')):stitch(ob)
    bpy.context.view_layer.update()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/('creek_'+tag+'_polish.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
for m in (False,True):main(m)
