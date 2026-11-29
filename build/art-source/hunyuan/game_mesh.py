"""Blender background pass. Keep the editable source intact and fit the grip before simplification."""
import sys
from pathlib import Path
from math import radians

import bpy
from mathutils import Matrix, Quaternion, Vector

role, destination = sys.argv[sys.argv.index("--") + 1:]
body = bpy.data.objects[role + "_costume"]
rig = body.parent
rig.animation_data_clear()
for bone in rig.pose.bones:
    bone.matrix_basis = Matrix.Identity(4)
for side, sign in (("R", -1), ("L", 1)):
    grip = 1. if side == "R" or role == "rider" else .27
    if role == "hermit" and side == "R":
        grip = .83
    for digit in ("Index", "Middle", "Ring", "Little", "Thumb"):
        for segment, angle in enumerate((48., 60., 36.), 1):
            bone = rig.pose.bones[f"{digit}{segment}.{side}"]
            axis = Vector((1, 0, 0)) if digit == "Thumb" else Vector((0, 1, 0))
            turn = -angle * .58 if digit == "Thumb" else sign * angle
            local = bone.bone.matrix_local.to_quaternion().inverted() @ axis
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = Quaternion(local, radians(turn * grip))

bpy.context.view_layer.objects.active = body
bpy.context.view_layer.update()
arm = next(mod for mod in body.modifiers if mod.type == "ARMATURE")
bpy.ops.object.modifier_apply(modifier=arm.name)
for bone in rig.pose.bones:
    bone.matrix_basis = Matrix.Identity(4)
reduce = body.modifiers.new("Game silhouette", "DECIMATE")
reduce.ratio = .28
bpy.ops.object.modifier_apply(modifier=reduce.name)
arm = body.modifiers.new("Game bones", "ARMATURE")
arm.object = rig
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
body.select_set(True)
out = Path(destination)
out.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(out / (role + ".glb")), use_selection=True,
                          export_animations=False, export_def_bones=False, export_format="GLB")
print("GAME_MESH", role, len(body.data.polygons))
