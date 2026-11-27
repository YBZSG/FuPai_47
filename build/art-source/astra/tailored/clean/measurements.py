from pathlib import Path
import bpy,json
from mathutils import Vector
out=Path(__file__).resolve().parent
result={}
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out/(tag+'.blend')))
    D=bpy.data.objects;face=D['Carved face and jaw'];hair=D['Swept hairline'];head=D['Head']
    bounds=lambda ob:[ob.matrix_world@v.co for v in ob.data.vertices]
    skull=max(p.z for p in bounds(hair));sole=min(p.z for p in bounds(D['Soft boot L']))
    # The sculpted face contains lower neck vertices. Use the forward projection
    # of the chin's mandibular section rather than counting the neck in head height.
    jaw=head.matrix_world@Vector((0,.094,.032))
    shoulder=abs(D['ShoulderL'].matrix_world.translation.x-D['ShoulderR'].matrix_world.translation.x)
    result[tag]={'sole_z':sole,'skull_crown_z':skull,'chin_z':jaw.z,'bareheaded_stature_m':skull-sole,'chin_to_crown_m':skull-jaw.z,'heads_tall':(skull-sole)/(skull-jaw.z),'shoulder_pivot_width':shoulder,'face_width':max(v.x for v in bounds(face))-min(v.x for v in bounds(face)),'leg_pivot_z':D['ThighL'].matrix_world.translation.z,'knee_pivot_z':D['ShinL'].matrix_world.translation.z,'wrist_pivot_z':D['WristR'].matrix_world.translation.z}
(out/'measurements.json').write_text(json.dumps(result,indent=2))
