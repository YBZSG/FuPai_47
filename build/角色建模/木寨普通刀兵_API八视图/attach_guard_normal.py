from pathlib import Path
import bpy,sys
path=Path(__file__).resolve().parent/"guard_normal.png"
base=bpy.data.materials["原始配色"]
mat=base.copy()
mat.name="原始4K颜色与2K烘焙法线"
tex=bpy.data.images.load(str(path),check_existing=True)
tex.name="高模烘焙切线法线 2K"
tex.colorspace_settings.name="Non-Color"
tex.pack()
normal=mat.node_tree.nodes.new("ShaderNodeNormalMap")
normal.space="TANGENT"
image=mat.node_tree.nodes.new("ShaderNodeTexImage")
image.label="2K 切线空间法线"
image.image=tex
mat.node_tree.links.new(image.outputs["Color"],normal.inputs["Color"])
bsdf=next(n for n in mat.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
mat.node_tree.links.new(normal.outputs["Normal"],bsdf.inputs["Normal"])
# Leave the actual 4K color node active for solid texture view.
mat.node_tree.nodes.active=next(n for n in mat.node_tree.nodes if n.type=="TEX_IMAGE" and n!=image)
for ob in bpy.data.collections["03 连续拓扑"].objects:
    for index in range(len(ob.data.materials)): ob.data.materials[index]=mat
for ob in bpy.data.collections["02 低模分件"].objects:
    ob.data.materials[0]=mat
    ob.select_set(True)
orig=str(bpy.data.filepath)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=orig,compress=True)
bpy.ops.export_scene.gltf(filepath=str(Path(orig).parent/"低模_分件.glb"),
    export_format="GLB",use_selection=True,export_animations=False,export_tangents=True)

