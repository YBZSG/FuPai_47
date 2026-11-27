"""Static costume proportions and the weapon's actual palm contact."""
import json, bpy
from pathlib import Path
from math import sin,cos

def refine(root):
    rig={ob.name.split('__')[1]:ob for ob in root.children_recursive if ob.name.startswith(root.name+'__')}
    anatomy=json.loads((Path(__file__).resolve().parent/'anatomy/parts.json').read_text())
    if root.name=='traveler':
        rig['StrawHat'].scale=(.64,.64,.60)
        rig['StrawHat'].location.z=.08
    rig['BlackFace'].scale=(.92,.92,.86)
    if root.name in ('knife','thrower','pole'):
        rig['HeadBand'].scale=(.72,.78,.42)
        rig['HeadBand'].location=(0,.040,.082)
        rig['HairBun'].scale=(.68,.68,.68)
        rig['HairBun'].location=(0,.008,.025)
    if root.name in ('knife','traveler'):
        short=root.name=='knife'
        vertices=[];faces=[]
        for i in range(25):
            t=i/24
            center=.006+(.038 if short else .065)*t*t
            width=(.065 if short else .066)*(1-t)**(.42 if short else .30)+.001
            thick=(.007 if short else .009)*(1-.85*t)
            y=.125+(.515 if short else .83)*t
            vertices.extend([(center-width*.5,y,0),(center,y,thick),(center+width*.5,y,0),(center,y,-thick)])
        for i in range(24):
            for side in range(4):
                a=i*4+side;b=i*4+(side+1)%4
                faces.append((a,b,b+4,a+4))
        faces.extend([(3,2,1,0),(96,97,98,99)])
        blade=bpy.data.meshes.new('Forged short blade' if short else 'Willow-leaf blade')
        blade.from_pydata(vertices,[],faces);blade.update()
        blade.materials.append(rig['Blade'].data.materials[0])
        ink=blade.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
        blade.color_attributes.active_color=ink
        tones=['b9ccc8','d5ded0','839c9b','a8bcb7'] if short else ['91a6a2','bacdc3','425c5a','758f8b']
        for face in blade.polygons:
            color=tones[face.index%4]
            rgba=tuple(int(color[i:i+2],16)/255 for i in (0,2,4))+(1,)
            for li in face.loop_indices: ink.data[li].color_srgb=rgba
        rig['Blade'].data=blade
    rig['WaistSash'].scale=(1.14,1.17,1.0)
    if root.name in ('knife','traveler','captain','general'):
        rig['SwordGrip'].location.z=-.098
    for side,suffix in [(-1,'L'),(1,'R')]:
        for vertex,(xx,yy,zz) in zip(rig['Hand'+suffix].data.vertices,anatomy['hand']['vertices']):
            if zz<-.068:
                angle=min(2.35 if side>0 else 1.75,(-zz-.068)*23.)
                zz=-.068-.036*sin(angle)
                yy+=.035*(1-cos(angle))
            vertex.co=(xx*side,yy,zz)
    if root.name=='thrower':
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=.055)
        stone=bpy.context.object;stone.name='thrower__StoneHeld'
        stone.parent=rig['WristR'];stone.location=(0,.018,-.098)
        stone.scale=(1.0,.85,.90)
        stone.data.materials.append(rig['BlackFace'].data.materials[0])
        ink=stone.data.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER')
        stone.data.color_attributes.active_color=ink
        for item in ink.data:item.color_srgb=(.43,.46,.41,1.)
