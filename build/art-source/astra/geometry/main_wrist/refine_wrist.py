from pathlib import Path
import sys, json, math
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

out = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(out.parent/'saberhold'/'traveler.blend'))
hand = bpy.data.objects['Anatomical hand R']
cuff = bpy.data.objects['Wrapped bracer R']
tree = BVHTree.FromPolygons([v.co for v in hand.data.vertices], [list(p.vertices) for p in hand.data.polygons])
n = 42
rows = len(cuff.data.vertices)//n
for row in range(rows):
    ring = cuff.data.vertices[row*n:(row+1)*n]
    center = sum((v.co for v in ring), Vector())/n
    outer = row < rows//2
    for i, v in enumerate(ring):
        a = math.tau*i/n
        direction = Vector((math.cos(a), math.sin(a), 0))
        hit, normal, face, distance = tree.ray_cast(center, direction, .15)
        assert hit is not None, (row, i, tuple(center))
        ripple = .0018*(.5+.5*math.cos(math.tau*center.z/.035+.7*math.sin(a)))**4 if outer else 0
        v.co = hit+direction*((.0030 if outer else .0012)+ripple)
cuff.data.update()

# Keep skin beneath the cuff opening; remove the covered forearm above it.
bm = bmesh.new()
bm.from_mesh(hand.data)
covered = [f for f in bm.faces if all(v.co.z>.030 for v in f.verts)]
removed = len(covered)
bmesh.ops.delete(bm, geom=covered, context='FACES')
bm.to_mesh(hand.data)
bm.free()
hand.data.update()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'traveler.blend'), compress=True)
(out/'modification.json').write_text(json.dumps({'covered_faces_removed':removed,'cuff_inner_clearance_mm':1.2,'cuff_base_outer_clearance_mm':3.0}, indent=2))

sys.path.insert(0, 'C:/Users/21293/.codex/skills/blender-asset-qa/scripts')
import qa_check
result = qa_check.run(objects=[hand.name,cuff.name], profile='game', uv=False, eps=.0002, tol=.003)
(out/'topology.json').write_text(json.dumps(result,indent=2))
print('WRIST_QA', json.dumps(result), flush=True)

scene=bpy.context.scene
keep={'Anatomical hand R','Dao','Braided sword handle','Grip lacing','Dao guard','Dao pommel','Wrapped bracer R'}
for ob in bpy.data.objects:
    if ob.type=='MESH': ob.hide_render=ob.name not in keep
scene.render.engine='CYCLES'
scene.cycles.samples=24
scene.cycles.use_denoising=True
clay=bpy.data.materials.new('Wrist review clay')
clay.use_nodes=True
bsdf=next(n for n in clay.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
bsdf.inputs['Base Color'].default_value=(.36,.36,.36,1)
bsdf.inputs['Roughness'].default_value=.82
scene.view_layers[0].material_override=clay
world=bpy.data.worlds.new('Wrist review world')
scene.world=world
world.use_nodes=True
background=next(n for n in world.node_tree.nodes if n.type=='BACKGROUND')
background.inputs['Color'].default_value=(.32,.32,.32,1)
background.inputs['Strength'].default_value=.31
scene.view_settings.view_transform='AgX'
scene.render.resolution_x=720
scene.render.resolution_y=870
scene.render.resolution_percentage=100
wr=bpy.data.objects['WristR']
target=wr.matrix_world@Vector((.005,0,-.055))
for name, offset, energy, size in [('Key',(2.2,1.3,.9),160,1.1),('Fill',(-1.8,-.7,.5),45,1.8),('Rim',(.4,1.0,-1.8),110,1.0)]:
    data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.shape='DISK';data.size=size
    lamp=bpy.data.objects.new(name,data);scene.collection.objects.link(lamp)
    lamp.location=target+wr.matrix_world.to_3x3()@Vector(offset)
    lamp.rotation_euler=(target-lamp.location).to_track_quat('-Z','Y').to_euler()
camera_data=bpy.data.cameras.new('Wrist review camera')
camera=bpy.data.objects.new('Wrist review camera',camera_data)
scene.collection.objects.link(camera);scene.camera=camera
camera_data.type='ORTHO';camera_data.ortho_scale=.275
for name, offset in [('palmar',(1.8,-1.6,-.12)),('front',(2.5,.63,-.5)),('side',(.55,-2.2,.85)),('dorsal',(-2.8,.61,.11))]:
    camera.location=target+wr.matrix_world.to_3x3()@Vector(offset)
    camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(out/('grip_'+name+'.png'))
    bpy.ops.render.render(write_still=True)
for ob in [hand,cuff]:
    wire=ob.modifiers.new('Topology review only','WIREFRAME')
    wire.thickness=.00022
    wire.use_replace=True
camera.location=target+wr.matrix_world.to_3x3()@Vector((1.8,-1.6,-.12))
camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
scene.render.filepath=str(out/'grip_topology.png')
bpy.ops.render.render(write_still=True)
