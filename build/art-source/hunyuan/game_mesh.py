"""Blender background pass. Keep the editable source intact and fit the grip before simplification."""
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix

sys.path.insert(0,str(Path(__file__).resolve().parent))
from costume_patterns import pose_fingers

role, destination = sys.argv[sys.argv.index("--") + 1:]
rig = bpy.data.objects[role + "_rig"]
parts = [o for o in rig.children if o.get("costume_part")]
rig.animation_data_clear()
for bone in rig.pose.bones:
    bone.matrix_basis = Matrix.Identity(4)
for side in ("R","L"):
    grip = (.88 if role=="hermit" else 1.) if side=="R" else (.90 if role=="rider" else .28)
    pose_fingers(rig,side,grip)

bpy.context.view_layer.update()
for piece in parts:
    bpy.context.view_layer.objects.active = piece
    for modifier in list(piece.modifiers):
        if modifier.type == "CLOTH": piece.modifiers.remove(modifier)
        elif modifier.type == "ARMATURE": bpy.ops.object.modifier_apply(modifier=modifier.name)
    group = piece.vertex_groups.get("Stitch")
    if group: piece.vertex_groups.remove(group)
bpy.ops.object.select_all(action="DESELECT")
for piece in parts: piece.select_set(True)
body = next(piece for piece in parts if piece["costume_part"]=="Tunic")
bpy.context.view_layer.objects.active=body
bpy.ops.object.join()
bm=bmesh.new();bm.from_mesh(body.data)
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001)
bm.to_mesh(body.data);bm.free()
for bone in rig.pose.bones:
    bone.matrix_basis = Matrix.Identity(4)
reduce = body.modifiers.new("Game silhouette", "DECIMATE")
reduce.ratio = min(1.,17920/sum(len(f.vertices)-2 for f in body.data.polygons))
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
