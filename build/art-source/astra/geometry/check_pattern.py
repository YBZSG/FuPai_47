import bpy,numpy as np
o=bpy.data.objects['Gathered breeches L'];print('CHECK',[(k.name,k.value,tuple(k.data[0].co)) for k in o.data.shape_keys.key_blocks]);print('BASE',o.data.vertices[0].co[:]);print('RANGE',np.array([v.co for v in o.data.vertices]).min(0),np.array([v.co for v in o.data.vertices]).max(0))
