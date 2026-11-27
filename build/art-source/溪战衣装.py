"""Tailor the existing creek rigs without changing joint positions or names."""
from pathlib import Path
from math import sin, cos, pi, atan2, exp
import bpy
import bmesh

HERE=Path(__file__).resolve().parent
PROJECT=HERE.parent.parent

for master,source in ((False,'踏溪侠客.blend'),(True,'溪上试扇.blend')):
    bpy.ops.wm.open_mainfile(filepath=str(HERE/source))
    bpy.context.preferences.filepaths.save_version=0
    changes=[]
    for ob in list(bpy.context.scene.objects):
        if ob.type!='MESH': continue
        garment=ob.name.startswith(('CrossedTunic','LooseSleeve','GatheredTrouser','RobePanel'))
        if not garment: continue
        mesh=ob.data
        count=64
        rows=len(mesh.vertices)//count
        # Original rigs use circumferential rows. Keep the fold fixed to the
        # garment grain, converging toward the shoulder/waist attachment.
        for row in range(rows):
            ring=[mesh.vertices[row*count+j] for j in range(count)]
            cx=sum(v.co.x for v in ring)/count;cy=sum(v.co.y for v in ring)/count
            t=row/(rows-1)
            for j,v in enumerate(ring):
                angle=2*pi*j/count
                crease=0.
                for center,strength in ((.4,.10),(2.7,.075),(4.45,.12),(5.55,.065)):
                    d=atan2(sin(angle-center-.30*t),cos(angle-center-.30*t))
                    crease-=strength*exp(-(d/.15)**2)*(1.-.60*t)
                    crease+=strength*.45*exp(-((d-.19)/.12)**2)*(1.-.60*t)
                fit=1.
                depth=1.
                if ob.name.startswith('LooseSleeve'):
                    fit=(.82 if master else .85)+.10*t
                    depth=.88
                elif ob.name.startswith('GatheredTrouser'):
                    fit=.85+.10*t
                elif ob.name.startswith('CrossedTunic'):
                    fit=.96;depth=.92
                elif ob.name.startswith('RobePanel'):
                    depth=.68
                    # A longer diagonal hem reads as cloth rather than a rounded lobe.
                    v.co.z-=.025*(1.-t)**2*cos(angle*2.+.6)
                v.co.x=cx+(v.co.x-cx)*fit*(1.+crease)
                v.co.y=cy+(v.co.y-cy)*fit*depth*(1.+crease)
        if ob.name.startswith(('LooseSleeve','RobePanel')):
            bm=bmesh.new();bm.from_mesh(mesh)
            bmesh.ops.delete(bm,geom=[f for f in bm.faces if len(f.verts)>8],context='FACES_ONLY')
            bm.to_mesh(mesh);bm.free()
            solid=ob.modifiers.new('薄布反折边','SOLIDIFY');solid.thickness=.006;solid.offset=-.5
            bpy.context.view_layer.objects.active=ob
            bpy.ops.object.modifier_apply(modifier=solid.name)
        # Quiet garment colour; the actual folds and ink shader carry the form.
        ink=ob.data.color_attributes.active_color
        if ob.name.startswith('LooseSleeve'):
            for value in ink.data:
                r,g,b,a=value.color_srgb
                grey=(r+g+b)/3
                value.color_srgb=(grey*.95,grey*.985,grey*.94,1.) if master else (grey*.97,grey*.99,grey,1.)
        changes.append((ob.name,len(ob.data.vertices),len(ob.data.polygons)))
    # Reduce the inflated bun while keeping its recognisable black silhouette.
    if master:
        bpy.data.objects['HighKnot'].scale*=.83
        bpy.data.objects['WrappedBun'].scale*=.88
    name='溪上隐士_裁衣' if master else '踏溪侠客_裁衣'
    bpy.context.scene.name=name
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(PROJECT/'assets/world'/('creek_fan_master_act.glb' if master else 'creek_traveler_act.glb')),
        use_active_scene=True,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
        export_materials='NONE',export_animations=False,export_morph=True)
    print('TAILORED',name,changes,flush=True)
