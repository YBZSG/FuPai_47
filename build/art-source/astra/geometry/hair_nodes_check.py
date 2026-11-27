import bpy
path='D:/blander/5.1/datafiles/assets/nodes/procedural_hair_node_assets.blend'
with bpy.data.libraries.load(path,link=False) as (src,dst):
 print('ASSET',src.node_groups)
 dst.node_groups=[n for n in src.node_groups if 'Clump Hair Curves'==n]
for g in dst.node_groups:
 print('INTERFACE',[(i.name,i.identifier,getattr(i,'in_out','')) for i in g.interface.items_tree if i.item_type=='SOCKET'])
print('HAIR',dir(bpy.data.hair_curves))
