"""Update only the base color of the two authoring GLBs and the editable Blender source."""
from pathlib import Path
import hashlib
import json
import os
import struct
import subprocess
import sys

FOLDER=Path(__file__).resolve().parent
BLEND='高低模_分件与拓扑.blend'
OUTPUTS=(('高模.glb','云端高模_原稿灰绿.glb'),('低模_分件.glb','低模_原稿灰绿.glb'))

def read_glb(path):
    raw=path.read_bytes()
    magic,version,size,header_size,kind=struct.unpack_from('<4sIIII',raw)
    assert (magic,version,size,kind)==(b'glTF',2,len(raw),0x4E4F534A)
    doc=json.loads(raw[20:20+header_size])
    payload_size,payload_kind=struct.unpack_from('<II',raw,20+header_size)
    assert payload_kind==0x004E4942 and len(doc['buffers'])==1
    payload=raw[28+header_size:28+header_size+payload_size]
    return doc,payload[:doc['buffers'][0]['byteLength']]

def color_slot(doc):
    images={doc['textures'][m['pbrMetallicRoughness']['baseColorTexture']['index']]['source'] for m in doc['materials']}
    assert len(images)==1
    return doc['images'][images.pop()]

def view_bytes(view,blob):
    start=view.get('byteOffset',0)
    return blob[start:start+view['byteLength']]

def replace_color(source,stage,raw):
    doc,blob=read_glb(source)
    image=color_slot(doc)
    vi=image['bufferView'];view=doc['bufferViews'][vi]
    start=view.get('byteOffset',0);end=start+view['byteLength']
    old_pad=(-end)%4 if end<len(blob) else 0
    new_pad=(-(start+len(raw)))%4 if end<len(blob) else 0
    delta=len(raw)+new_pad-(end-start+old_pad)
    payload=blob[:start]+raw+b'\0'*new_pad+blob[end+old_pad:]
    for i,other in enumerate(doc['bufferViews']):
        if i==vi:continue
        offset=other.get('byteOffset',0)
        assert offset>=end or offset+other['byteLength']<=start
        if offset>=end:other['byteOffset']=offset+delta
    image['mimeType']='image/png' if raw.startswith(b'\x89PNG') else 'image/jpeg'
    image['name']='原稿灰绿 4K'
    view['byteLength']=len(raw)
    doc['buffers'][0]['byteLength']=len(payload)
    header=json.dumps(doc,ensure_ascii=False,separators=(',',':')).encode('utf-8')
    header+=b' '*((-len(header))%4);payload+=b'\0'*((-len(payload))%4)
    stage.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(header)+len(payload),len(header),0x4E4F534A)+header+struct.pack('<II',len(payload),0x004E4942)+payload)
    result,after=read_glb(stage);before,old=read_glb(source)
    assert view_bytes(result['bufferViews'][vi],after)==raw
    for i,v in enumerate(before['bufferViews']):
        if i!=vi:assert view_bytes(v,old)==view_bytes(result['bufferViews'][i],after)
    for key in before.keys()-{'images','buffers','bufferViews'}:
        assert result[key]==before[key],key
    print('REOPENED_GLB',stage.name,len(result['meshes']),'meshes',len(result['accessors']),'identical accessors',flush=True)

def update_blend(path,low_color,high_color,staged_path):
    import bpy
    bpy.ops.wm.open_mainfile(filepath=str(path))
    packed={}
    samples={}
    for label,color in [('高模',high_color),('低模',low_color)]:
        raw=color.read_bytes()
        image=bpy.data.images.load(str(color),check_existing=False)
        image.colorspace_settings.name='sRGB'
        image.pack()
        assert image.packed_file.data==raw
        samples[label]=image
        packed[label]=raw
    active=[m for m in bpy.data.materials if m.node_tree and any(n.type=='BSDF_PRINCIPLED' and n.inputs['Base Color'].is_linked for n in m.node_tree.nodes)]
    assert len(active)==2
    replaced=set()
    for m in active:
        bsdf=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        node=bsdf.inputs['Base Color'].links[0].from_node
        assert node.type=='TEX_IMAGE'
        label='低模' if bsdf.inputs['Normal'].is_linked else '高模'
        replaced.add(node.image)
        node.image=samples[label];node.label='原稿灰绿色 · '+label+' 4K'
        m.node_tree.nodes.active=node
        m.name='原稿灰绿 '+label+(' 4K 与烘焙法线 2K' if label=='低模' else ' 4K')
    for old in replaced:
        if old.users==0:bpy.data.images.remove(old)
    for label,image in samples.items():image.name='原稿灰绿 '+label+' 4K'
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(staged_path),compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(staged_path))
    for name in ('01 高模分件','02 低模分件','03 连续拓扑'):
        meshes=[ob for ob in bpy.data.collections[name].objects if ob.type=='MESH']
        assert len(meshes)==(1 if name.startswith('03') else 10)
        for ob in meshes:
            for m in ob.data.materials:
                p=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
                col=p.inputs['Base Color'].links[0].from_node.image
                assert col.packed_file.data==packed['高模' if name.startswith('01') else '低模'] and col.colorspace_settings.name=='sRGB'
                if not name.startswith('01'):
                    n=p.inputs['Normal'].links[0].from_node
                    relief=n.inputs['Color'].links[0].from_node.image
                    assert relief.packed_file.data==(FOLDER/'guard_normal.png').read_bytes()
        print('REOPENED_BLEND',name,len(meshes),flush=True)

def stage_files(dye,staging):
    from PIL import Image
    with Image.open(dye) as im:
        assert im.format=='JPEG' and im.size==(4096,4096)
    staging.mkdir(parents=True,exist_ok=True)
    from transfer_guard_high_texture import transfer
    raw=dye.read_bytes()
    high_color=staging/'原稿灰绿_高模UV.jpg'
    transfer(dye,high_color)
    for source,name in OUTPUTS:
        replace_color(FOLDER/source,staging/name,high_color.read_bytes() if source=='高模.glb' else raw)
    blender=os.environ.get('BLENDER_EXE','D:/blander/blender.exe')
    subprocess.run([blender,'-b','--python-exit-code','1','--python',str(Path(__file__).resolve()),'--',str(dye.resolve()),str(high_color.resolve()),str((staging/BLEND).resolve())],check=True)
    print('COLOR_SHA256',hashlib.sha256(raw).hexdigest(),flush=True)

if __name__=='__main__':
    if '--' in sys.argv:
        dye,high_color,staged=map(Path,sys.argv[sys.argv.index('--')+1:])
        update_blend(FOLDER/BLEND,dye,high_color,staged)
    else:
        dye=FOLDER/'guard_dye_painted.jpg'
        staging=FOLDER/'work'/'author_color_stage'
        stage_files(dye,staging)
        for name in [*(n for _,n in OUTPUTS),BLEND]:
            (staging/name).replace(FOLDER/name)

