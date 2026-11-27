from pathlib import Path
import bpy,math
out=Path(__file__).resolve().parent
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out.parent/'final'/(tag+'.blend')))
    D=bpy.data.objects
    # The old saddle sits under the unbroken diagonally cut shirt. Removing both
    # redundant overlays leaves a single shoulder surface in the new cut.
    for l in ('L','R'):bpy.data.objects.remove(D['Dropped shoulder saddle '+l],do_unlink=True)
    if tag=='fan_master':
        for idx,(name,shrink) in enumerate([('Front riding gore L',.003),('Front riding gore R',.008),('Back riding gore L',.013),('Back riding gore R',.018)]):
            ob=D[name];into=D['Torso'].matrix_world.inverted()@ob.matrix_world;back=into.inverted()
            for key in ob.data.shape_keys.key_blocks:
                for v in key.data:
                    p=into@v.co;a=math.atan2(p.y/.12,p.x/.17);low=-.041+.018*math.cos(a+.35)+.006*math.sin(2*a)
                    t=max(0,min(1,(p.z-low+.025)/.033))
                    p.x-=shrink*math.cos(a)*t;p.y-=shrink*math.sin(a)*t;v.co=back@p
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(tag+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/('creek_'+tag+'_clean.glb')),export_apply=True,export_animations=False,export_materials='NONE',export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_morph=True)
