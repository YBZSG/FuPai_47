"""Embed the exposed-skin silhouette in standalone GLBs and retain editable fabric colors."""
from pathlib import Path
import os,struct,sys,json,subprocess
import hashlib

ROOT=Path(__file__).resolve().parent
STAGE=ROOT/'work/author_ink_stage'
BLEND='高低模_分件与拓扑.blend'
MODELS=[('高模','高模.glb','云端高模_原稿灰绿.glb'),('低模','低模_分件.glb','低模_原稿灰绿.glb')]

def base_inputs():
    return {
        '高模':(ROOT/'work/author_color_stage/原稿灰绿_高模UV.jpg',STAGE/'高模_裸肤遮罩.png'),
        '低模':(ROOT/'guard_dye_painted.jpg',ROOT/'guard_silhouette.png')
    }

def specular_mask(path,encoded):
    from package_guard_color import read_glb
    doc,payload=read_glb(path)
    payload+=b'\0'*(-len(payload)%4)
    offset=len(payload);payload+=encoded
    view=len(doc['bufferViews'])
    doc['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(encoded)})
    image=len(doc['images']);doc['images'].append({'bufferView':view,'mimeType':'image/png','name':'裸肤无反光'})
    index=len(doc['textures']);doc['textures'].append({'source':image})
    doc.setdefault('extensionsUsed',[])
    if 'KHR_materials_specular' not in doc['extensionsUsed']:doc['extensionsUsed'].append('KHR_materials_specular')
    for mat in doc['materials']:
        mat.setdefault('extensions',{})['KHR_materials_specular']={'specularTexture':{'index':index}}
    doc['buffers'][0]['byteLength']=len(payload)
    js=json.dumps(doc,ensure_ascii=False,separators=(',',':')).encode('utf8');js+=b' '*(-len(js)%4)
    payload+=b'\0'*(-len(payload)%4)
    path.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(js)+len(payload),len(js),0x4E4F534A)+js+struct.pack('<II',len(payload),0x4E4942)+payload)
    reopened,buf=read_glb(path)
    value=reopened['bufferViews'][reopened['images'][image]['bufferView']]
    assert buf[value['byteOffset']:value['byteOffset']+value['byteLength']]==encoded

def blender_file(dest):
    import bpy
    bpy.ops.wm.open_mainfile(filepath=str(ROOT/BLEND))
    samples={}
    for label,(base,mask) in base_inputs().items():
        combined=STAGE/(label+'_墨色与原稿配色.png')
        for key,file in [('mask',mask),('baked',combined)]:
            name=label+' · '+('裸肤遮罩' if key=='mask' else '灰绿衣料与纯黑裸肤')
            im=bpy.data.images.get(name)
            if im is None:im=bpy.data.images.load(str(file),check_existing=False);im.name=name
            im.filepath=str(file);im.colorspace_settings.name='Non-Color' if key=='mask' else 'sRGB'
            data=file.read_bytes();im.pack(data=data,data_len=len(data));samples[label,key]=im
    for col in ['01 高模分件','02 低模分件','03 连续拓扑']:
        label='高模' if col.startswith('01') else '低模'
        materials={m for ob in bpy.data.collections[col].objects if ob.type=='MESH' for m in ob.data.materials}
        for mat in materials:
            tree=mat.node_tree
            # The low parts and continuous mesh reference one material.
            if tree.nodes.get('裸肤原稿混合') is not None:
                old=tree.nodes['裸肤原稿混合'].inputs[1].links[0].from_node
                if tree.nodes['墨色成品颜色'].image==samples[label,'baked']:continue
            else:
                p=next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED')
                old=p.inputs['Base Color'].links[0].from_node
            p=next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED')
            old.label='未加墨色的灰绿色原稿';old.location=(-600,180)
            for nm in ['裸肤原稿混合','墨色成品颜色','裸肤遮罩','裸肤消除高光']:
                node=tree.nodes.get(nm)
                if node is not None:tree.nodes.remove(node)
            baked=tree.nodes.new('ShaderNodeTexImage');baked.name='墨色成品颜色';baked.label='灰绿色原稿 + 纯黑裸肤';baked.image=samples[label,'baked'];baked.location=(-600,-130)
            mask=tree.nodes.new('ShaderNodeTexImage');mask.name='裸肤遮罩';mask.image=samples[label,'mask'];mask.location=(-600,-450)
            mix=tree.nodes.new('ShaderNodeMixRGB');mix.name='裸肤原稿混合';mix.label='0 原稿色 · 1 裸肤纯黑';mix.location=(-180,120);mix.inputs[0].default_value=1.
            tree.links.new(old.outputs['Color'],mix.inputs[1]);tree.links.new(baked.outputs['Color'],mix.inputs[2]);tree.links.new(mix.outputs['Color'],p.inputs['Base Color'])
            spec=tree.nodes.new('ShaderNodeMath');spec.name='裸肤消除高光';spec.operation='MULTIPLY_ADD';spec.location=(-190,-251)
            strength=0. if label=='高模' else .5
            tree.links.new(mask.outputs['Color'],spec.inputs[0]);spec.inputs[1].default_value=-strength;spec.inputs[2].default_value=strength
            tree.links.new(spec.outputs[0],p.inputs['Specular IOR Level']);tree.nodes.active=baked
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest),compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest))
    for col in ['01 高模分件','02 低模分件','03 连续拓扑']:
        label='高模' if col.startswith('01') else '低模'
        base,mask=base_inputs()[label]
        digest=lambda x:hashlib.sha256(x).digest()
        stored={}
        for key,file in [('low',base),('mask',mask),('ink',STAGE/(label+'_墨色与原稿配色.png'))]:
            stored[key]=digest(file.read_bytes())
        for obj in bpy.data.collections[col].objects:
            if obj.type!='MESH':continue
            for mat in obj.data.materials:
                tree=mat.node_tree
                p=next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED')
                mix=p.inputs['Base Color'].links[0].from_node
                assert mix.inputs[0].default_value==1.
                assert stored['low']==digest(mix.inputs[1].links[0].from_node.image.packed_file.data)
                assert stored['ink']==digest(mix.inputs[2].links[0].from_node.image.packed_file.data)
                assert stored['mask']==digest(tree.nodes['裸肤遮罩'].image.packed_file.data)
        print('REOPENED_EDITABLE_INK',col,flush=True)

def package():
    from PIL import Image
    import numpy as np
    from io import BytesIO
    from package_guard_color import replace_color
    from transfer_guard_high_texture import transfer
    STAGE.mkdir(parents=True,exist_ok=True)
    transfer(ROOT/'guard_silhouette.png',STAGE/'高模_裸肤遮罩.png')
    for label,source,target in MODELS:
        base,mask=base_inputs()[label]
        coverage=np.asarray(Image.open(mask).convert('L'))
        original=np.asarray(Image.open(base).convert('RGB'))
        rgb=((original.astype('uint16')*(255-coverage[:,:,None])+127)//255).astype('uint8')
        assert not np.any(rgb[coverage==255]) and np.array_equal(rgb[coverage==0],original[coverage==0])
        composed=STAGE/(label+'_墨色与原稿配色.png');Image.fromarray(rgb).save(composed,compress_level=5)
        replace_color(ROOT/source,STAGE/target,composed.read_bytes())
        if label=='低模':
            spec=Image.new('RGBA',(coverage.shape[1],coverage.shape[0]),'white');spec.putalpha(Image.fromarray(255-coverage))
            data=BytesIO();spec.save(data,format='PNG');specular_mask(STAGE/target,data.getvalue())
        print('BLACK_TEXELS',label,int((coverage==255).sum()),'original RGB off mask',flush=True)
    subprocess.run([os.getenv('BLENDER_EXE','D:/blander/blender.exe'),'-b','--python-exit-code','1','--python',str(Path(__file__).resolve()),'--','blend'],check=True)
    for n in [*(name for _,_,name in MODELS),BLEND]:
        (STAGE/n).replace(ROOT/n)
if __name__=='__main__':
    if '--' in sys.argv:blender_file(STAGE/BLEND)
    else:package()

