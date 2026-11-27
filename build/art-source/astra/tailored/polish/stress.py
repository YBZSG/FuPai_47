import bpy
from mathutils import Vector,Quaternion
from math import radians,pi
from pathlib import Path
out=Path(__file__).resolve().parent
def angle(ob,x,y=0,z=0):
    # Godot intrinsic YXZ -> Blender axes through glTF's Y-up conversion.
    ob.rotation_mode='QUATERNION';ob.rotation_quaternion=Quaternion((0,0,1),y)@Quaternion((1,0,0),x)@Quaternion((0,1,0),-z)
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out/(tag+'.blend')))
    scene=bpy.context.scene;D=bpy.data.objects
    cam=bpy.data.cameras.new('Stress');o=bpy.data.objects.new('Stress',cam);scene.collection.objects.link(o);scene.camera=o;cam.type='ORTHO';cam.ortho_scale=2.50
    scene.render.engine='BLENDER_WORKBENCH';sh=scene.display.shading;sh.color_type='VERTEX';sh.light='STUDIO';sh.show_specular_highlight=False;sh.show_cavity=True;sh.show_shadows=False;sh.background_type='WORLD';scene.world=bpy.data.worlds.new('paper');scene.world.color=(.68,.64,.57)
    scene.view_settings.view_transform='Standard';scene.render.resolution_x=580;scene.render.resolution_y=600;scene.render.resolution_percentage=100
    if tag=='fan_master':D['PaperFan'].data.shape_keys.key_blocks['Closed'].value=.04
    else:D['SheathedGrip'].hide_render=True
    for pose in ['cut','extreme']:
        extreme=pose=='extreme';angle(D['Torso'],-.27,.48,-.10);angle(D['Head'],.10,-.19,.07)
        for l,s in [('L',-1),('R',1)]:
            lead=(l=='L') if tag=='fan_master' else (l=='R')
            angle(D['Shoulder'+l],(1.65 if extreme else .99) if lead else -.42,-.14,.48*s)
            angle(D['Elbow'+l],(2.35 if extreme else .63) if lead else 1.24,.04*s,.10*s)
            angle(D['Thigh'+l],(1.27 if extreme else .66)+.25*s);angle(D['Shin'+l],(-2.5 if extreme else -1.32)-.16*s)
            angle(D['Ankle'+l],.72);angle(D['Coat'+l],-.80,.15*s,.24*s)
        for l in ('L','R'):
            for label in ('Back','Front'):
                D[label+' riding gore '+l].data.shape_keys.key_blocks['HemLag'].value=1 if extreme else .78
            if tag=='fan_master':
                for label in ('Hanging rectangular sleeve ','Sewn lower sleeve end '):D[label+l].data.shape_keys.key_blocks['GravityFold'].value=(1 if extreme else .45) if l=='L' else .07
        for a,offset in [('near',(-3.8,3.8,1.05)),('side',(4.8,1.6,.72))]:
            target=Vector((0,.06,1));o.location=target+Vector(offset);o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
            scene.render.filepath=str(out/(tag+'_'+pose+'_'+a+'.png'));bpy.ops.render.render(write_still=True)
