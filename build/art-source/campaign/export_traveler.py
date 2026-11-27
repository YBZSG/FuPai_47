from pathlib import Path
import sys,bpy
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from tailor_details import refine
bpy.ops.wm.open_mainfile(filepath=str(HERE/'cloth/run.blend'))
bpy.context.preferences.filepaths.save_version=0
root=bpy.data.objects['traveler']
refine(root)
bpy.context.scene.frame_set(1)
bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
for ob in root.children_recursive:
    simulated=any(mod.type=='CLOTH' for mod in ob.modifiers)
    ob.select_set(not simulated and not ob.name.startswith('collision_') and ob.type not in ('LIGHT','CAMERA'))
bpy.context.view_layer.objects.active=root
bpy.ops.export_scene.gltf(filepath=str(HERE.parents[2]/'assets/world/campaign/traveler.glb'),use_selection=True,
    export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',
    export_animations=False,export_apply=True)
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'cloth/run.blend'),compress=True)
print('TRAVELER_STATIC_EXPORTED')
