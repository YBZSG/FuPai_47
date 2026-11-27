"""Lower shoulder crowns to the collar-to-deltoid line and tuck the scholar's waist."""
import bpy,sys,math
from mathutils import Vector
from pathlib import Path
out=Path(__file__).resolve().parent
def ease(t):
    t=max(0,min(1,t));return t*t*(3-2*t)
def cut_shoulder(D):
    # Work on the assembled rest-pose surface. The body's saddle and the moving
    # sleeve receive the same collar-to-deltoid guide, so their seam meets in rest.
    affected=[D['Bias-cut bodice']]+[D[p+l] for l in ('L','R') for p in ('Dropped shoulder saddle ','Gathered upper sleeve ')]
    for ob in affected:
        mat=ob.matrix_world.copy();inv=mat.inverted()
        for vert in ob.data.vertices:
            p=mat@vert.co;x=abs(p.x)
            if x<.082 or p.z<1.26:continue
            v=ease((p.z-1.25)/.10)
            top=1.478-.62*(x-.085)
            # Round the crest through a 3 cm transition while lowering the acromion
            # relative to the neck, retaining the upper deltoid on the side view.
            q=max(0,p.z-top+.032)
            dz=(q*q/(q+.018))*.91
            p.z-=v*dz
            p.x-=math.copysign(.011*ease((x-.15)/.11)*ease((p.z-1.27)/.10),p.x)
            vert.co=inv@p
def waist(D):
    for side in ('L','R'):
        trouser=D['Gathered breeches '+side]
        for v in trouser.data.vertices:
            t=ease((v.co.z+.16)/.16)
            v.co.x*=1-.21*t;v.co.y*=1-.20*t
    belt=D['Deep wrapped sash']
    for v in belt.data.vertices:
        p=v.co;a=math.atan2(p.y/.120,p.x/.17)
        low=-.041+.018*math.cos(a+.35)+.006*math.sin(2*a)
        t=1-ease((p.z-low)/.046)
        p.x+=.009*t*math.cos(a);p.y+=.009*t*math.sin(a)
    # Pull the top of all four gores underneath the sash using a single body-
    # centred waist ellipse, independent of the pivot of the front leg.
    for side in ('L','R'):
        for pre in ('Front','Back'):
            ob=D[pre+' riding gore '+side]
            mat=ob.matrix_world.copy();world_to_body=D['Torso'].matrix_world.inverted()
            into=world_to_body@mat;back=into.inverted()
            for key in ob.data.shape_keys.key_blocks:
                for v in key.data:
                    p=into@v.co;a=math.atan2(p.y/.12,p.x/.17)
                    low=-.041+.018*math.cos(a+.35)+.006*math.sin(2*a)
                    t=ease((p.z-low+.030)/.040)
                    r=((p.x/.158)**2+(p.y/.105)**2)**.5
                    if r>1 and t:
                        scale=1+(1/r-1)*t;p.x*=scale;p.y*=scale;v.co=back@p
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out.parent/'polish'/(tag+'.blend')))
    D=bpy.data.objects;bpy.context.view_layer.update()
    cut_shoulder(D)
    if tag=='fan_master':waist(D)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/('creek_'+tag+'_final.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
