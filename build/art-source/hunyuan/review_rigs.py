from pathlib import Path
from math import radians, pi, sin, cos
import sys,bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]; root=Path(args[0]); out=Path(args[1]); out.mkdir(exist_ok=True, parents=True)
bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete()
scene=bpy.context.scene
rigs=[]
for i,role in enumerate(("hero","hermit","rider")):
    with bpy.data.libraries.load(str(root/role/"character.blend"),link=False) as (src,dst):
        dst.objects=[name for name in src.objects if name.startswith(role+"_") and name!=role+"_collision"]
        dst.collections=[role+"_collision"]
    for obj in dst.objects:scene.collection.objects.link(obj)
    scene.collection.children.link(dst.collections[0])
    rig=bpy.data.objects[role+"_rig"]
    pivot=bpy.data.objects.new(role+"_turntable",None);scene.collection.objects.link(pivot)
    pivot.location.x=(i-1)*1.24;rig.parent=pivot;rigs.append((rig,pivot))
cam=bpy.data.cameras.new("Review orthographic");ob=bpy.data.objects.new("Review orthographic",cam);scene.collection.objects.link(ob);scene.camera=ob
ob.location=(0,-6,1.15);ob.rotation_euler=(Vector((0,0,.96))-ob.location).to_track_quat("-Z","Y").to_euler()
cam.type="ORTHO";cam.ortho_scale=3.97
scene.render.engine="BLENDER_WORKBENCH";scene.render.resolution_x=1440;scene.render.resolution_y=840;scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG";scene.render.image_settings.color_mode="RGBA";scene.render.film_transparent=True
scene.view_settings.view_transform="Standard"
sh=scene.display.shading;sh.light="STUDIO";sh.color_type="TEXTURE";sh.show_shadows=True;sh.show_cavity=False;sh.show_specular_highlight=False
scene.display.render_aa="5";scene.render.fps=30
def render(name):
    scene.render.filepath=str(out/name);bpy.ops.render.render(write_still=True)
if "angles" in args:
    scene.frame_set(1)
    for name,angle in (("front",0),("right",90),("back",180),("other",270),("quarter",26)):
        for rig,pivot in rigs:pivot.rotation_euler.z=radians(angle)
        render(name+".png")
if "test" in args:
    for rig,pivot in rigs:pivot.rotation_euler.z=radians(-32)
    for frame in (1,9,14,19,24,30,38,44,49):
        scene.frame_set(frame);render(f"pose-{frame:02d}.png")
if "hands" in args or "hands-clay" in args:
    for rig,pivot in rigs:pivot.rotation_euler.z=0
    saved_cam=ob.matrix_world.copy()
    for role,(rig,pivot) in zip(("hero","hermit","rider"),rigs):
        for obj in scene.objects:
            if obj.get("costume_part"): obj.hide_render=not obj.name.startswith(role+"_")
        for frame in (1,19):
            scene.frame_set(frame)
            bpy.context.view_layer.update()
            center=sum((rig.matrix_world@rig.pose.bones[k+".R"].head for k in ("Hand","Index2","Little2")),Vector())/3
            view=Vector((-.97,-.38,.05)).normalized()
            ob.location=center+view*.64
            ob.rotation_euler=(-view).to_track_quat("-Z","Y").to_euler()
            cam.ortho_scale=.35
            scene.render.resolution_x=640;scene.render.resolution_y=600
            if "hands" in args:render(f"{role}-hand-{frame}.png")
            if "hands-clay" in args:
                sh.color_type="SINGLE";sh.light="STUDIO";sh.single_color=(.48,.44,.37)
                sh.show_cavity=True
                render(f"{role}-clay-hand-{frame}.png")
                sh.color_type="TEXTURE";sh.light="STUDIO";sh.show_cavity=False
    for obj in scene.objects:
        if obj.get("costume_part"): obj.hide_render=False
    ob.matrix_world=saved_cam;cam.ortho_scale=3.97
    scene.render.resolution_x=1440;scene.render.resolution_y=840
if "film" in args or "setup" in args:
    scene.render.fps=60
    scene.frame_start=1;scene.frame_end=720
    for rig,pivot in rigs:
        data=rig.animation_data
        action=data.action;slot=data.action_slot
        track=data.nla_tracks.new();track.name="试摆"
        strip=track.strips.new(action.name,512,action)
        strip.action_slot=slot
        strip.scale=2.5;strip.extrapolation="HOLD"
        data.action=None
        for frame,degrees in ((1,0),(28,0),(83,-19),(429,-349),(508,-388),(720,-388)):
            pivot.rotation_euler.z=radians(degrees)
            pivot.keyframe_insert(data_path="rotation_euler",index=2,frame=frame)
    scene.frame_set(1)
    scene.render.film_transparent=False
    sh.background_type="WORLD"
    scene.world.color=tuple(((value/255+.055)/1.055)**2.4 for value in (245,242,233))
    for space in [a.spaces.active for a in bpy.context.screen.areas if a.type=="VIEW_3D"]:
        space.overlay.show_overlays=False;space.region_3d.view_perspective="CAMERA";space.shading.color_type="TEXTURE";space.shading.light="STUDIO";space.shading.background_type="WORLD"
    scene.render.filepath="//frames/"
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"混元三角色.blend"))
    if "film" in args:
        frames=out/"frames";frames.mkdir(exist_ok=True)
        for index in range(720):
            scene.frame_set(index+1)
            render("frames/%04d.png"%index)
