"""Authoring preview materials. The game uses these data maps with world projection."""
from pathlib import Path
import bpy
ROOT=Path(__file__).resolve().parents[3]
MAPS={'Wood':('wood_fibre',.38),'DarkWood':('wood_fibre',.38),'Wall':('plaster',.32),
      'Stone':('dressed_stone',.38),'Roof':('fired_tile',.46)}
def texture_material(kind, layer='Ink'):
    key=f'FuPai Ink | {kind} | {layer}'
    cached=bpy.data.materials.get(key)
    if cached:return cached
    mat=bpy.data.materials.new(key);mat.use_nodes=True
    nt=mat.node_tree; bs=nt.nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value=.88
    bs.inputs['Specular IOR Level'].default_value=.22
    pigment=nt.nodes.new('ShaderNodeVertexColor');pigment.layer_name=layer
    pigment.label='原场景墨色';pigment.location=(-650,200)
    nt.links.new(pigment.outputs[0],bs.inputs['Base Color'])
    if kind in MAPS:
        name,strength=MAPS[kind]
        path=ROOT/'assets/art/campaign/normals'/f'{name}.png'
        tex=nt.nodes.new('ShaderNodeTexImage');tex.image=bpy.data.images.load(str(path),check_existing=True)
        tex.image.colorspace_settings.name='Non-Color';tex.image.pack()
        tex.image.filepath='//'+path.name
        tex.interpolation='Linear';tex.extension='REPEAT'
        tex.location=(-660,-100)
        norm=nt.nodes.new('ShaderNodeNormalMap');norm.location=(-330,-100);norm.inputs['Strength'].default_value=strength
        nt.links.new(tex.outputs['Color'],norm.inputs['Color']);nt.links.new(norm.outputs[0],bs.inputs['Normal'])
    return mat
def assign(o,kind,layer='Ink'):
    o.data.materials.clear();o.data.materials.append(texture_material(kind,layer))
