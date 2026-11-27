from pathlib import Path
import bpy
out=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(out/'traveler.blend'))
bpy.ops.export_scene.gltf(filepath=str(out/'creek_traveler_form.glb'),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
