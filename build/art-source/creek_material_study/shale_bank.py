"""Chapter 1 Blender slate library. Preview only: no contact stone or route edits."""
import math,random,bpy
from pathlib import Path
from mathutils import Vector
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
def clay(name,color,roughness):
 m=bpy.data.materials.new(name);m.use_nodes=True
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*color,1)
 bs.inputs['Roughness'].default_value=roughness
 return m
stone=clay('溪岸板岩 | 矿物墨色',(.205,.238,.218),.88)
mig=stone.node_tree
bs=mig.nodes.get('Principled BSDF')
n=mig.nodes.new('ShaderNodeTexImage')
n.image=bpy.data.images.load(str(ROOT/'assets/art/campaign/normals/creek_shale.png'))
n.image.colorspace_settings.name='Non-Color';n.image.pack();n.label='板岩纹层（数据贴图）'
n.interpolation='Linear'
bump=mig.nodes.new('ShaderNodeNormalMap');bump.inputs['Strength'].default_value=.38;bump.label='近景纹层 · 真实起伏为主'
mig.links.new(n.outputs[0],bump.inputs['Color']);mig.links.new(bump.outputs[0],bs.inputs['Normal'])
wet=clay('溪岸板岩 | 水底湿边',(.102,.155,.142),.78)
for m in (wet,):
 nt=m.node_tree;img=nt.nodes.new('ShaderNodeTexImage');img.image=n.image;b=nt.nodes.new('ShaderNodeNormalMap')
 b.inputs['Strength'].default_value=.23
 nt.links.new(img.outputs[0],b.inputs['Color'])
 nt.links.new(b.outputs[0],nt.nodes.get('Principled BSDF').inputs['Normal'])
def slab(name,pos,shape,seed):
 rng=random.Random(seed);vs=[];fs=[];sides=13
 footprint=[]
 for i in range(sides):
  a=i*2*math.pi/sides;rr=rng.uniform(.77,1.04)
  footprint.append((shape[0]*math.cos(a)*rr,shape[1]*math.sin(a)*rr))
 levels=(0.,.12,.32,.55,.71,.91,1)
 for j,z in enumerate(levels):
  for i,(x,y) in enumerate(footprint):
   r=[.78,1.0,.96,.93,.94,.84,.76][j]
   vs.append((x*r+.105*z,y*r-.13*z,(z+.04*math.sin(i*1.3)*z)*shape[2]))
   if j:
    k=len(vs)-1;t=(j-1)*sides+(i+1)%sides
    fs.append((k-sides,t,t+sides,k))
 fs.append(tuple(reversed(range(sides))))
 fs.append(tuple(range(sides*6,sides*7)))
 m=bpy.data.meshes.new(name);m.from_pydata(vs,[],fs);m.update()
 o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o)
 o.location=pos;m.materials.append(stone);m.materials.append(wet)
 uv=m.uv_layers.new(name='岩层展开')
 for p in m.polygons:
  p.material_index=int(p.center.z<.22)
  axis=max(range(3),key=lambda j:abs(p.normal[j]))
  for i in p.loop_indices:
   v=m.vertices[m.loops[i].vertex_index].co
   uv.data[i].uv=((v.y if axis==0 else v.x)*.58,(v.y if axis==2 else v.z)*.74)
 bevel=o.modifiers.new('受水磨圆的小折面','BEVEL');bevel.width=.025;bevel.segments=2
 return o
for i,(x,y,z,a,b,c) in enumerate([(-2.2,0,-.08,1.8,1.10,.52),(.9,1.1,-.19,2.2,1.36,.74),
(-.8,-1.7,-.13,1.30,.77,.48),(2.6,-.7,-.15,1.05,.64,.38),(1.9,-2.7,-.15,.7,.42,.26)]):
 slab(f'竹溪试锋 · 岩层样段 {i+1}',(x,y,z),(a,b,c),253640+i)
floor=clay('浅湾底色',(.20,.29,.275),.88)
bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,-.035));bpy.context.object.data.materials.append(floor)
def aim(o,where):o.rotation_euler=(Vector(where)-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.light_add(type='AREA',location=(-6,-4,8));o=bpy.context.object;aim(o,(0,0,0));o.data.energy=970;o.data.shape='DISK';o.data.size=5.
bpy.ops.object.camera_add(location=(5.7,-9,5.2));cam=bpy.context.object;aim(cam,(0,0,.10))
sc=bpy.context.scene;sc.camera=cam;sc.name='竹溪试锋 · 板岩肌理样本（不替换战斗踩石）'
sc.world=bpy.data.worlds.new('竹溪天空');sc.world.use_nodes=True
sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.56,.66,.74,1)
sc.world.node_tree.nodes.get('Background').inputs[1].default_value=.40
cam.data.lens=47
sc.render.engine='CYCLES';sc.cycles.samples=16;sc.cycles.use_denoising=True
sc.render.resolution_x=960;sc.render.resolution_y=560;sc.render.resolution_percentage=100
sc.render.filepath=str(ROOT.parent/'evidence'/'creek-material-blender.png')
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'竹溪_板岩与水线法线样本.blend'),compress=True)
bpy.ops.render.render(write_still=True)
