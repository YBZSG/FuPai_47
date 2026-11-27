"""夜城：连续街地、屋脊落点、院墙、楼阁。坐标沿用谱面路线。"""
import sys, json, random
from pathlib import Path
from math import sin, cos, pi
import bpy

P = Path(__file__).resolve().parent
sys.path.insert(0, str(P))
from bridge_master import DetailedGeometry
import build_sets as base

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
street = -11.6


from night_geometry import NightGeometry

g=NightGeometry()
route=base.route(3)
landings=[s for s in route if 26500<=s['a']<=45000]

# Ground fills the gaps between the playable roofs; nothing is mounted in fog.
g.group='StreetGround'
g.box('Stone',(132,18,street-.65),(125,100,1.3),'4b6267')
for row in range(5):
    for k in range(42):
        x=87+k*2.25+(1.1 if row%2 else 0)
        y=-5.4+row*1.03
        g.box('Stone',(x,y,street+.015),(2.20,.98,.04),['637679','596e72','6b7c7b'][(k+row)%3])

# Every route landing is a real ridge. Different spans get different houses.
for i,s in enumerate(landings):
    previous=route[route.index(s)-1]
    gap=min(s['bx']-s['ax'],s['ax']-previous['ax'])
    w=min(5.5,gap*.73)
    g.group=f'LandingHouse_{i:02d}'
    g.residence(s['ax'],0.,-s['ay']*.01,w,5.5+(i%3)*.45,i)

# A lit, open courtyard behind the encounter, connected by a side street.
for i,x in enumerate((98,107,118,149,160,172)):
    g.group=f'BackStreet_{i:02d}'
    g.residence(x,13+(i%2)*4,street+5.6+(i%3)*.65,6.2+(i%2),5.5,i+10)
g.group='Courtyard'
g.box('Stone',(135,15,street+.13),(21,15,.26),'6f817f')
for side in (-1,1):
    xx=135+side*9.3
    g.box('Wall',(xx,15,street+1.25),(.42,15,2.5),'8c998d')
    for k in range(6):g.box('DarkWood',(xx,8+k*2.8,street+1.3),(.56,.40,2.6),'536562')
    g.roof(xx,15,street+2.5,.88,15,.25)
g.group='CourtyardHall'
floor=street+.55
g.box('Stone',(135,26,street+.22),(12,8.5,.66),'71817b')
g.box('Wall',(135,29.7,floor+2.05),(11,.35,4.1),'8b9c95')
for xx in (130,132.5,135,137.5,140):
    for yy in (22.5,29.5):
        g.beam('DarkWood',(xx,yy,floor),(xx,yy,floor+4.2),.12,'354f57')
        g.box('Stone',(xx,yy,floor+.08),(.38,.38,.23),'748b85')
    g.window(xx,29.45,floor+2.0,1.7,2.25,xx in (132.5,137.5))
for zz in (floor+3.65,floor+4.1):g.beam('Wood',(129.5,22.5,zz),(140.5,22.5,zz),.12,'5b7069')
g.roof(135,26,floor+4.2,12.4,9.,1.2)
for k in range(5):g.box('Stone',(135,21.9-k*.35,street+.45-k*.09),(4.5,.40,.16),'7e8e85')
for i in (-1,1):
    g.residence(135+i*7.3,18,street+5.9,3.9,7.,22+i)
# Entrance leaves a real view through the gate, not a door decal on a wall.
for side in (-1,1):
    g.box('Wall',(135+side*6.0,7.6,street+1.25),(6.5,.48,2.5),'91a094')
    g.beam('DarkWood',(135+side*2.25,7.6,street),(135+side*2.25,7.6,street+3.7),.16,'364e53')
g.roof(135,7.6,street+3.5,5.8,2.6,.75)
g.beam('Wood',(132.75,7.6,street+3.1),(137.25,7.6,street+3.1),.16,'596a5d')
for xx in (133.1,136.9):g.lantern(xx,7.1,street+2.25)
for i,(xx,yy) in enumerate(((121,21),(147,22),(166,27))):
    g.group=f'CourtyardPine_{i}'
    g.tree(xx,yy,street,83+i,True)
    g.rock((xx,yy,street-.10),(.60,.7,.45),i,'Stone')

# Selectively spaced lanterns, attached to eaves / poles.
for i,x in enumerate((112,124,146,157)):
    g.group=f'StreetLamp_{i}'
    g.beam('DarkWood',(x,5.0,street),(x,5.0,street+3.4),.07,'3b5155')
    g.beam('DarkWood',(x,5.0,street+3.3),(x,4.4,street+3.3),.06,'3b5155')
    g.lantern(x,4.4,street+2.25)
    g.box('Stone',(x,5.0,street+.14),(.40,.40,.28),'71817d')

# Distant blocks are reduced to quiet silhouettes, with one clear tower landmark.
for i in range(12):
    x=76+i*10.6
    g.group=f'FarTown_{i}'
    g.residence(x,42+(i%3)*4,street+4.5+(i%4)*.45,6.5+(i%3)*.75,7,i+30)
    # Merge colors/material category to keep the distant city from competing.
    keys=[key for key in g.groups if key.startswith(g.group+'__')]
    for key in keys:
        vs,fs,cs=g.groups.pop(key)
        name=g.group+'__Distant'
        v,f,c=g.groups[name];off=len(v)
        tone='4d6978' if key.endswith(('__Roof','__DarkWood')) else '8b999b'
        v.extend(vs);f.extend([tuple(k+off for k in face) for face in fs]);c.extend([tone]*len(cs))
g.group='MoonTower'
g.box('Stone',(150,47,street+1.8),(11,10,3.6),'5b7278')
for i in range(4):
    z=street+3.6+i*2.6; w=9-i*1.4
    g.box('Wall',(150,47,z+.9),(w,6-i*.7,1.8),'7c918f')
    for sx in (-1,1):g.beam('DarkWood',(150+sx*w*.42,43.8+i*.35,z),(150+sx*w*.42,43.8+i*.35,z+1.8),.09,'4a626b')
    g.roof(150,47,z+1.8,w+1.5,7.1-i*.7,.85)
    for xx in (150-w*.25,150,150+w*.25):
        g.window(xx,43.97+i*.35,z+.95,.62,.93,i in (1,2))
g.beam('DarkWood',(150,47,street+14.0),(150,47,street+15.3),.07,'5b747b')
for i in range(4):
    g.group=f'CloudHill_{i}'
    g.mountain((85+i*34,86,street-2),(38,18,12+(i%2)*4),i+50)

# Foreground roofs pass below the combat silhouette, supported by full facades.
for i,x in enumerate((98,118,145,166)):
    g.group=f'NearRoof_{i}'
    g.residence(x,-11.5,street+3.3,10.5,7.,40+i)

material=bpy.data.materials.new('夜城墨色');material.use_nodes=True
shader=next(n for n in material.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=material.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
material.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value=1
for name,(vs,fs,colors) in g.groups.items():
    if name.startswith('MoonTower'):vs=[(x+22,y+5,z) for x,y,z in vs]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(material)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='Leaf') if name.endswith('__Foliage') else None
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=name.startswith('CloudHill')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            if uv:uv.data[li].uv=[(0,1),(1,1),(1,0),(0,0)][mesh.loops[li].vertex_index%4]
bpy.context.scene.name='灯下折锋 · 夜城连檐'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'夜城_连檐街巷.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(P/'night_roof_legacy.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
print('NIGHT_FEATURE',len(g.groups),sum(len(v[0]) for v in g.groups.values()))
(P/'night_lamps_legacy.json').write_text(json.dumps(g.lamps[:16]),encoding='utf-8')
