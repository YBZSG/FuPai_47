"""灯下折锋：沿同一条等弧长路线搭建夜街、回廊、厅堂与案头。"""
import sys, json
from math import sin, cos, pi
from pathlib import Path
import bpy

P = Path(__file__).resolve().parent
sys.path.insert(0, str(P))
from night_geometry import NightGeometry
import night_geometry
import night_path as path
import build_sets as base

path.save_route()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
g = NightGeometry()
night_geometry.street = -7.75
spans = base.route(3)


def floor_at(s):
    for span in spans:
        if s <= span['bx']:
            u = max(0., (s-span['ax'])/(span['bx']-span['ax']))
            return -(span['ay']*(1-u)+span['by']*u)*.01
    return -7.5


def place_group(s, offset=0):
    """Transform the current local group and its lamps together."""
    x, y, angle = path.at(s, offset)
    for name, values in g.groups.items():
        if name.startswith(g.group+'__'):
            values[0][:] = [(x+vx*cos(angle)-vy*sin(angle), y+vx*sin(angle)+vy*cos(angle), vz) for vx,vy,vz in values[0]]
    for i in range(lamp_start, len(g.lamps)):
        lx, lz, ny, radius = g.lamps[i]
        ly = -ny
        g.lamps[i] = [x+lx*cos(angle)-ly*sin(angle), lz, -(y+lx*sin(angle)+ly*cos(angle)), radius]


def lamp(x,y,z):
    g.lantern(x,y,z)
    g.lamps.append([x,z+.25,-y,5.7])


def pillar(x,y,z,height):
    g.beam('DarkWood',(x,y,z+.18),(x,y,z+height),.14,'3d5154')
    g.box('Stone',(x,y,z+.10),(.46,.46,.20),'7b8983')
    g.box('Wood',(x,y,z+height-.14),(.55,.36,.16),'5c6b61')
    for side in (-1,1):
        g.beam('Wood',(x,y+side*.12,z+height-.43),(x,y+side*.62,z+height-.08),.065,'5c6b61')


# Joined foundations and an exact continuous walking surface, including the low eave ramp.
for segment in range(-10, int(path.distance(120)+18), 10):
    g.group=f'Walk_{segment+10:03d}'
    vs=[]; fs=[]
    for i in range(26):
        s=segment+i*.4
        width=6.5 if s<path.distance(16) else 2.65 if s<path.distance(26) else 4.3
        if path.distance(78)<s<path.distance(96) or s>path.distance(112): width=7.2
        z=floor_at(s)
        for offset in (-width,width):
            x,y,_=path.at(s,offset);vs.append((x,y,z))
        if i and not path.distance(18)<s-.2<path.distance(24):
            fs.append((i*2-2,i*2,i*2+1,i*2-1))
    if fs:g.mesh('Floor',vs,fs,'858b78' if segment<path.distance(26) else '77847a')
    # Foundation sides extend to real ground. They remain visible under the open colonnade.
    lower=[(x,y,-8.10) for x,y,z in vs]
    wall_faces=[];count=len(vs)
    for i in range(1,26):
        if path.distance(18)<segment+(i-.5)*.4<path.distance(24):continue
        for side in (0,1):
            a=(i-1)*2+side;b=i*2+side
            wall_faces.append((a,b,b+count,a+count))
    if wall_faces:g.mesh('Stone',vs+lower,wall_faces,'596e70')

# Quiet city mass and ground at the base of the entire compound.
g.group='CompoundGround'
g.box('Earth',(38,-26,-15.90),(210,220,16.0),'61777b')
for row in range(2):
    for i in range(8):
        s=6+i*7.4
        g.group=f'StreetHouse_{row}_{i}'
        lamp_start=len(g.lamps)
        g.residence(0,0,-2.0+(i%3)*.40,5.5+(i%2)*.8,5.2,i+row*13)
        place_group(s,11.8 if row==0 else -13.8)

# Low roof crossing: the top ridge is exactly the chart's landing height.
roof_spans=[span for span in spans if span['kind']=='roof']
roof_landings=[span['ax'] for span in roof_spans]+[roof_spans[-1]['bx']]
for i,s in enumerate(roof_landings):
    g.group=f'LandingHouse_{i:02d}'
    lamp_start=len(g.lamps)
    center=2.425 if i==0 else -2.425 if i==len(roof_landings)-1 else 0.
    g.residence(center,0,floor_at(s),4.2,5.6,i+2)
    place_group(s)

# Column bays. Wide hall sections use a higher coffered roof and a back wall;
# open galleries keep courtyard trees and water visible between the columns.
start=path.distance(26)
count=int((path.distance(120)+12-start)/4.2)
for i in range(count):
    s=start+(i+.5)*4.2
    hall=path.distance(78)<s<path.distance(96) or s>path.distance(112)
    courtyard=path.distance(43)<s<path.distance(62) or path.distance(97)<s<path.distance(110)
    w=7.0 if hall else 4.0
    h=5.5 if hall else 3.8
    z=floor_at(s)
    g.group=f'InteriorBay_{i:03d}' if hall else f'GalleryBay_{i:03d}'
    lamp_start=len(g.lamps)
    if not courtyard:
        for side in (-1,1):
            pillar(-2.1,side*w,z,h)
            g.beam('Wood',(-2.1,side*w,z+h-.16),(2.1,side*w,z+h-.16),.13,'586961')
            g.beam('Wood',(-2.1,side*w,z+h-.55),(2.1,side*w,z+h-.55),.075,'52625c')
        g.beam('DarkWood',(-2.1,-w,z+h-.1),(-2.1,w,z+h-.1),.16,'485a59')
        g.roof(0,0,z+h,4.22,w*2+1.1,1.05 if hall else .70)
    else:
        for side in (-1,1):
            g.box('Stone',(-2.1,side*w,z+.43),(.20,.26,.86),'657b7d')
            g.box('Stone',(0,side*w,z+.72),(4.2,.19,.12),'82908b')
    if hall:
        # Open and closed bays alternate in unequal groups, framing the courtyard.
        design=i%7
        if design in (0,4):
            g.moon_window(w,z)
        elif design==3:
            for side in (-1,1):
                g.box('Wall',(side*1.82,w,z+2.35),(.54,.25,4.7),'a2ac9b')
                g.beam('DarkWood',(side*1.54,w-.08,z+.15),(side*1.54,w-.08,z+4.05),.065,'435a5b')
            g.box('Wall',(0,w,z+4.4),(3.1,.25,.60),'a2ac9b')
            g.beam('Wood',(-1.56,w-.08,z+4.05),(1.56,w-.08,z+4.05),.09,'657061')
            for zz in (.35,.72):g.beam('Wood',(-1.56,w-.08,z+zz),(1.56,w-.08,z+zz),.04,'566c63')
        else:
            g.box('Wall',(0,w,z+2.35),(4.18,.25,4.7),'a2ac9b')
            if design in (1,5):
                g.window(-.32 if design==1 else .32,w-.16,z+2.25,1.45 if design==1 else 2.15,1.85,True)
            else:
                for xx in (-1.2,0,1.2):
                    g.box('Wood',(xx,w-.16,z+.55),(.95,.10,.85),'5c685c')
                    for k in (-.28,.28):g.beam('DarkWood',(xx+k,w-.23,z+.22),(xx+k,w-.23,z+.86),.015,'354a4d')
        for yy in (-w*.65,0,w*.65):
            g.beam('Wood',(-2.1,yy,z+h+.12),(2.1,yy,z+h+.12),.10,'5a6a60')
    elif not courtyard and i%4!=2:
        for zz in (.45,.85):g.beam('Wood',(-2.1,w,z+zz),(2.1,w,z+zz),.038,'566c63')
        for xx in (-1.5,-.5,.5,1.5):g.beam('DarkWood',(xx,w,z+.20),(xx,w,z+.85),.022,'41585c')
    if i%3==1 and not courtyard:
        lamp(0,w-.55,z+2.65 if not hall else z+3.65)
        g.beam('DarkWood',(0,w-.55,z+3.68 if not hall else z+4.68),(0,w,z+h-.2),.025,'3a4f53')
    # Long planks vary within a narrow value range, without bright grid outlines.
    if hall:
        for k in range(10):
            yy=-w+(k+.5)*2*w/10
            g.box('Floor',(0,yy,z-.021),(4.18,2*w/10-.025,.05),['778270','7f8773','73816e'][(i+k)%3])
    place_group(s)

# Open gardens are actual spaces between the two covered turns. A lower pond,
# bank and opposite pavilion give the camera three separated depth layers.
for index,t in enumerate((48,56,101,107)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'MoonCourt_{index}'
    lamp_start=len(g.lamps)
    g.box('Stone',(0,8.0,z-.45),(18.5,7.1,.36),'687d7a')
    g.mesh('Water',[(-9,4.6,z-.25),(9,4.6,z-.25),(9,11.4,z-.25),(-9,11.4,z-.25)],[(0,1,2,3)],'789797')
    for yy in (4.5,11.5):
        g.box('Stone',(0,yy,z-.12),(18.5,.32,.22),'82938b')
    for xx in (-9.2,9.2):
        g.box('Stone',(xx,8,z-.12),(.32,7.3,.22),'82938b')
    # Opposite walkway, wall breaks and the pavilion have grounded foundations.
    g.box('Earth',(0,17,-8.15),(21,11,.8),'708478')
    for xx in (-8,8):
        g.box('Wall',(xx,20,z+.86),(5.0,.32,1.72),'a2ac9b')
        g.roof(xx,20,z+1.68,5.2,.7,.20)
    px=-3.5 if index%2==0 else 3.5
    g.box('Stone',(px,17,z+.02),(6.6,4.6,.40),'798b85')
    for xx in (px-2.8,px+2.8):
        for yy in (15.3,18.7):pillar(xx,yy,z+.22,3.45)
    g.roof(px,17,z+3.67,7.1,5.6,1.25)
    g.beam('Wood',(px-2.8,18.7,z+2.8),(px+2.8,18.7,z+2.8),.10,'566c63')
    lamp(px,17,z+2.45)
    g.tree(-px+1.6,14.7,z-.25,508+index,True)
    g.rock((-px,13.6,z-.3),(1.3,.9,.75),605+index,'Stone')
    for xx,yy in ((-7.2,12.7),(6.4,13.5)):
        g.tree(xx,yy,z-.25,630+index*9+int(xx),True)
    place_group(s)

# Each room has a deliberate focal object. Screens have real feet, frames and UVs.
for index,t in enumerate((85.5,116.4)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'PaintedScreen_{index}'
    lamp_start=len(g.lamps)
    width=5.2;bottom=z+.36;top=bottom+2.35;y=5.45
    g.mesh('Mural',[(-width/2,y,bottom),(width/2,y,bottom),(width/2,y,top),(-width/2,y,top)],[(0,1,2,3)],'ffffff')
    for k in range(5):
        x=-width/2+k*width/4
        g.beam('DarkWood',(x,y,z+.1),(x,y,top+.08),.055,'3c5052')
        if k%2==0:g.box('Wood',(x,y,z+.13),(.23,.85,.25),'5b6658')
    for zz in (bottom-.04,top+.05):g.beam('Wood',(-width/2-.08,y,zz),(width/2+.08,y,zz),.065,'5d6c60')
    for x in (-width/2-.6,width/2+.6):
        lamp(x,y-.4,z+2.25)
        g.beam('DarkWood',(x,y-.4,z),(x,y-.4,z+3.3),.05,'435957')
    place_group(s)

# Gateways are built across the route: the player actually crosses their openings.
for i,t in enumerate((15.8,26.2,63.8,78.0,111.7)):
    s=path.distance(t);z=floor_at(s)
    g.group=f'ThresholdGate_{i}'
    lamp_start=len(g.lamps)
    for side in (-1,1):
        pillar(0,side*4.3,z,4.0)
        # A low masonry sill carries three open lattice bays. Keep the garden
        # visible as the lens rounds the gateway instead of showing a blank slab.
        g.box('Stone',(0,side*7.5,z+.32),(.43,6.2,.64),'758789')
        g.box('Wood',(0,side*7.5,z+.69),(.39,6.2,.10),'626356')
        g.box('Wood',(0,side*7.5,z+3.28),(.36,6.2,.17),'4f5b57')
        for bay in range(3):
            y=side*(5.40+2.03*bay)
            for edge in (-.91,.91):
                g.beam('DarkWood',(0,y+edge,z+.72),(0,y+edge,z+3.21),.075,'455957')
            for h in (.92,2.77):
                g.beam('Wood',(0,y-.91,z+h),(0,y+.91,z+h),.045,'637068')
            for offset in (-.53,0,.53):
                g.beam('Wood',(0,y+offset,z+.92),(0,y+offset,z+2.77),.021,'637068')
            for off in (-.52,0,.52):
                g.beam('Wood',(0,y+off-.23,z+2.77),(0,y+off,z+3.15),.022,'637068')
                g.beam('Wood',(0,y+off,z+3.15),(0,y+off+.23,z+2.77),.022,'637068')
        # Two open leaves with recessed kick panels, stiles and a silk window.
        y=side*4.4
        g.box('Wood',(.96,y,z+.48),(1.75,.10,.85),'59625c')
        for xx in (.10,1.82):
            g.beam('DarkWood',(xx,y,z+.04),(xx,y,z+2.83),.066,'43544d')
        for h in (.10,.89,2.48,2.80):
            g.beam('DarkWood',(.10,y,z+h),(1.82,y,z+h),.055,'4c5e55')
        for xx in (.42,.77,1.12,1.47):
            g.beam('Wood',(xx,y,z+.89),(xx,y,z+2.80),.024,'707264')
        for xx in (.28,.64,1.,1.36):
            g.beam('Wood',(xx,y,z+1.42),(xx+.32,y,z+1.79),.023,'707264')
        lamp(-.25,side*4.85,z+2.0)
    g.beam('Wood',(0,-4.3,z+3.5),(0,4.3,z+3.5),.18,'667264')
    g.roof(0,0,z+3.9,2.5,15.5,.85)
    # Thin inset sill, flush with the sole contact surface.
    g.box('Floor',(0,0,z-.025),(.32,8.5,.05),'a5a78e')
    place_group(s)

# Connected gardens: planted rocks, low walls and trees, not floating foliage cards.
for i,t in enumerate((28,32,38,43,49,55,61,68,73,81,88,93,98,104,109,115,119)):
    s=path.distance(t)
    for side in (-1,1):
        g.group=f'Garden_{i}_{side}'
        lamp_start=len(g.lamps)
        g.box('Earth',(0,0,-8.5),(11.0,9.0,1.2),'708478')
        g.rock((-.8,.5,-7.9),(1.8,1.3,1.3),35+i,'Stone')
        g.tree(.9,.7,-7.9,57+i*5+side,True)
        if side>0:
            g.tree(-2.7,2.8,-7.9,97+i*7,True)
            g.tree(3.2,3.5,-7.9,137+i*3,True)
            g.box('Stone',(0,3.6,-7.65),(11.2,.30,.50),'718682')
        for k in range(3):g.rock((-2.8+k*1.7,-2.2,-7.95),(.65,.50,.35),110+k+i,'Stone')
        place_group(s,side*(10.4+(i%3)*.8))

# The last desk carries an untitled, partly unrolled chart, matching the unsettled date.
s=path.distance(118);z=floor_at(s)
g.group='FinalDesk'
lamp_start=len(g.lamps)
g.box('Wood',(0,2.4,z+.87),(3.5,1.35,.14),'6e6c54')
for xx in (-1.45,1.45):
    for yy in (1.9,2.9):g.beam('DarkWood',(xx,yy,z),(xx,yy,z+.82),.07,'3d5051')
g.box('Paper',(0,2.25,z+.95),(2.55,.90,.015),'dbd3ac')
for xx in (-1.3,1.3):g.beam('Paper',(xx,1.75,z+1.0),(xx,2.76,z+1.0),.075,'d4c79f')
for k in range(18):
    x=-1.08+k*.12
    g.beam('DarkWood',(x,2.2+.10*sin(k*.8),z+.96),(x+.12,2.2+.1*sin((k+1)*.8),z+.96),.008,'718578')
lamp(1.6,3.3,z+2.4)
g.beam('DarkWood',(1.6,3.3,z),(1.6,3.3,z+3.45),.045,'40565b')
place_group(s)

# Outer silhouettes encircle the changing viewpoint, while one pagoda stays a landmark.
for i in range(24):
    angle=i*2*pi/24
    x=35+128*cos(angle);y=-23+130*sin(angle)
    g.group=f'FarHill_{i:02d}'
    g.mountain((x,y,-15),(30,25,19+(i%4)*4),i+50)
for i in range(16):
    angle=i*2*pi/16
    x=32+98*cos(angle);y=-20+101*sin(angle)
    g.group=f'FarTown_{i:02d}'
    lamp_start=len(g.lamps)
    g.residence(x,y,-4.8+(i%3),7,7,i+30)
g.group='MoonTower'
for i in range(4):
    z=-8.0+i*2.7;w=8.5-i*1.2
    g.box('Wall',(36,17,z+1.0),(w,w*.8,2.0),'7c918f')
    g.roof(36,17,z+2.0,w+1.3,w*.8+1.2,.8)
    for xx in (-.22,.22):g.window(36+xx*w,17-w*.4-.04,z+1,.70,1.1,i==2)

mat=bpy.data.materials.new('夜城墨色');mat.use_nodes=True
shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Ink'
mat.node_tree.links.new(attr.outputs['Color'],shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value=1
for name,(vs,fs,colors) in g.groups.items():
    if name.startswith('FarTown'):name=name.split('__')[0]+'_'+name.split('__')[1]+'__Distant'
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
    ink=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='CORNER');mesh.color_attributes.active_color=ink
    uv=mesh.uv_layers.new(name='InkUV') if name.endswith(('__Foliage','__Mural')) else None
    for poly,color in zip(mesh.polygons,colors):
        poly.use_smooth=name.startswith('FarHill')
        rgba=tuple(int(color[k:k+2],16)/255 for k in (0,2,4))+(1,)
        for li in poly.loop_indices:
            ink.data[li].color_srgb=rgba
            if uv:
                corners=[(0,0),(1,0),(1,1),(0,1)] if name.endswith('__Mural') else [(0,1),(1,1),(1,0),(0,0)]
                uv.data[li].uv=corners[mesh.loops[li].vertex_index%4]
bpy.context.scene.name='灯下折锋 · 街廊厅堂'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'夜城_街廊厅堂.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(base.PROJECT/'assets/world/campaign/night_feature.glb'),export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,export_materials='NONE',export_animations=False)
(base.PROJECT/'assets/world/campaign/night_lamps.json').write_text(json.dumps(g.lamps),encoding='utf-8')
print('NIGHT_COMPOUND',len(g.groups),'groups',sum(len(v[0]) for v in g.groups.values()),'vertices',len(g.lamps),'lamps')
