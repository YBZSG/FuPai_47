import bpy
from mathutils import Vector
from math import radians
from pathlib import Path
out=Path(__file__).resolve().parent
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out/(tag+'.blend')))
    scene=bpy.context.scene;D=bpy.data.objects
    for side,sign in [('L',-1),('R',1)]:
        D['Shoulder'+side].rotation_euler.y=radians(-sign*14)
        D['Elbow'+side].rotation_euler.x=radians((75 if side=='L' else 36) if tag=='fan_master' else (27 if side=='L' else 52))
        D['Thigh'+side].rotation_euler.y=radians(-sign*6)
    if tag=='traveler':D['SheathedGrip'].hide_render=True
    if tag=='fan_master':D['PaperFan'].data.shape_keys.key_blocks['Closed'].value=0
    cam=bpy.data.cameras.new('Review');o=bpy.data.objects.new('Review',cam);scene.collection.objects.link(o);scene.camera=o
    cam.type='ORTHO'
    scene.render.engine='BLENDER_WORKBENCH';sh=scene.display.shading
    sh.show_specular_highlight=False;sh.light='STUDIO';sh.color_type='VERTEX';sh.show_shadows=False;sh.show_cavity=True;sh.cavity_type='WORLD';sh.cavity_ridge_factor=.55;sh.cavity_valley_factor=.7;sh.background_type='WORLD';scene.world=bpy.data.worlds.new('paper');scene.world.color=(.66,.63,.55)
    scene.view_settings.view_transform='Standard'
    scene.render.resolution_x=520;scene.render.resolution_y=650;scene.render.resolution_percentage=100
    for label,offset,center,scale in [('front',(-2,5,.85),(0,0,.90),2.08),('back',(2,-4,.8),(0,0,.90),2.08),('face',(-2,4,.50),(0,0,1.47),.78)]:
        target=Vector(center);o.location=target+Vector(offset);o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler();cam.ortho_scale=scale
        scene.render.filepath=str(out/(tag+'_'+label+'.png'));bpy.ops.render.render(write_still=True)
