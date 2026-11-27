import bpy,math
from pathlib import Path
from mathutils import Vector
out=Path(__file__).resolve().parent
root=out.parents[3]
s=bpy.context.scene
s.render.engine='BLENDER_WORKBENCH'
sh=s.display.shading;sh.color_type='VERTEX';sh.light='STUDIO';sh.show_shadows=False;sh.show_cavity=True;sh.cavity_type='WORLD';sh.cavity_ridge_factor=1.1;sh.cavity_valley_factor=1
sh.background_type='WORLD';s.world=bpy.data.worlds.new('Paper');s.world.color=(.58,.55,.44)
s.view_settings.view_transform='Standard';s.view_settings.exposure=.65
def actor(path,where):
    before=set(s.objects)
    bpy.ops.import_scene.gltf(filepath=str(root/'assets/world'/path)); new=set(s.objects)-before
    for o in new:
        if o.parent is None:o.location+=Vector(where)
actor('creek_traveler_astra.glb',(-1.06,23.4,.19))
bpy.ops.mesh.primitive_plane_add(size=350,location=(0,30,-.09))
o=bpy.context.object;m=o.data;m.color_attributes.new(name='Water',type='BYTE_COLOR',domain='CORNER')
for c in m.color_attributes.active_color.data:c.color_srgb=(.61,.71,.65,1)
bpy.ops.object.camera_add();cam=bpy.context.object;s.camera=cam
s.render.resolution_x=1000;s.render.resolution_y=560;s.render.resolution_percentage=100
for name,loc,target,lens in [('crossing',(1.35,17.1,2.8),(-.35,29,1.38),35),('bank_detail',(-2.0,17.9,3.15),(-7.0,26.8,1.20),32),('pavilion',(-1.5,60.5,4),(-8.25,75,2.35),40)]:
    cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens
    s.render.filepath=str(out/(name+'.png'));bpy.ops.render.render(write_still=True)
