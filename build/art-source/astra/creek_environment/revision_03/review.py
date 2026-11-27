import bpy,math
from pathlib import Path
from mathutils import Vector
out=Path(__file__).resolve().parent
root=out.parents[4]
s=bpy.context.scene
s.render.engine='BLENDER_WORKBENCH'
sh=s.display.shading;sh.color_type='VERTEX';sh.light='STUDIO';sh.show_shadows=False;sh.show_cavity=True;sh.cavity_type='WORLD';sh.cavity_ridge_factor=1.1;sh.cavity_valley_factor=1
sh.background_type='WORLD';s.world=bpy.data.worlds.new('Paper');s.world.color=(.58,.55,.44)
s.view_settings.view_transform='Standard';s.view_settings.exposure=.65
# Thin 1.70 m survey staff with 10 cm divisions, kept out of the shore details.
for i in range(17):
    bpy.ops.mesh.primitive_cylinder_add(vertices=8,radius=.018,depth=.10,location=(-1.06,23.4,.19+.05+i*.1))
    m=bpy.context.object.data;m.color_attributes.new(name='Mark',type='BYTE_COLOR',domain='CORNER')
    for c in m.color_attributes.active_color.data:c.color_srgb=((.70,.62,.44,1) if i%2 else (.24,.26,.23,1))
bpy.ops.mesh.primitive_plane_add(size=350,location=(0,30,-.09))
o=bpy.context.object;m=o.data;m.color_attributes.new(name='Water',type='BYTE_COLOR',domain='CORNER')
for c in m.color_attributes.active_color.data:c.color_srgb=(.61,.71,.65,1)
bpy.ops.object.camera_add();cam=bpy.context.object;s.camera=cam
s.render.resolution_x=1000;s.render.resolution_y=560;s.render.resolution_percentage=100
for name,loc,target,lens in [('side',(11,65,2.8),(-16,66,3.1),19),('crossing',(1.35,17.1,2.8),(-.35,29,1.38),35),('bank_detail',(-2.0,17.9,3.15),(-7.0,26.8,1.20),32),('pavilion',(-1.5,60.5,4),(-8.25,75,2.35),40)]:
    cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens
    s.render.filepath=str(out/(name+'.png'));bpy.ops.render.render(write_still=True)
