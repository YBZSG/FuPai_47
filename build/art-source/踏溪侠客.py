"""Build the rigged creek traveler. Run in a fresh Blender background process."""
from pathlib import Path
from math import sin, cos, pi
import bpy

folder = Path(__file__).resolve().parent
project = folder.parent.parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "踏溪侠客 · 墨衣朱巾"
bpy.context.preferences.filepaths.save_version = 0

pigment = bpy.data.materials.new("衣墨 · 顶点设色")
pigment.use_nodes = True
nodes = pigment.node_tree.nodes
attribute = nodes.new('ShaderNodeVertexColor')
attribute.layer_name = "Ink"
surface = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')
pigment.node_tree.links.new(attribute.outputs['Color'], surface.inputs['Base Color'])
surface.inputs['Roughness'].default_value = 1

def joint(name, parent=None, location=(0,0,0)):
    ob = bpy.data.objects.new(name,None)
    scene.collection.objects.link(ob)
    ob.parent = parent
    ob.location = location
    return ob

def mesh(name,parent,verts,faces,hues,smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces)
    data.update()
    ob = bpy.data.objects.new(name,data)
    scene.collection.objects.link(ob)
    ob.parent = parent
    data.materials.append(pigment)
    ink = data.color_attributes.new(name="Ink",type="BYTE_COLOR",domain="CORNER")
    data.color_attributes.active_color = ink
    for poly in data.polygons:
        h = hues if isinstance(hues,str) else hues[poly.index]
        srgb = tuple(int(h[i:i+2],16)/255 for i in (0,2,4))+(1,)
        for loop in poly.loop_indices:
            ink.data[loop].color_srgb = srgb
        poly.use_smooth = smooth
    return ob

def shell(name,parent,sections,palette,count=18,shape=None):
    """Rings follow the garment axis; the optional cut shapes the hem in each direction."""
    verts,faces,colors=[],[],[]
    for k,(x,y,z,rx,ry) in enumerate(sections):
        for j in range(count):
            a = 2*pi*j/count
            px,py,pz = x+rx*cos(a),y+ry*sin(a),z
            if shape: px,py,pz = shape(k,a,px,py,pz)
            verts.append((px,py,pz))
        if k == 0: continue
        for j in range(count):
            l=(j+1)%count
            faces.append(((k-1)*count+j,(k-1)*count+l,k*count+l,k*count+j))
            colors.append(palette[k-1] if isinstance(palette,list) else palette)
    faces.extend([tuple(reversed(range(count))),tuple(range(len(verts)-count,len(verts)))])
    colors.extend([colors[0],colors[-1]])
    return mesh(name,parent,verts,faces,colors,True)

root=joint("Traveler")
hips=joint("Pelvis",root,(0,0,.80))
body=joint("Torso",hips,(0,0,.064))
shell("CrossedTunic",body,[(0,-.025,-.075,.213,.14),(0,-.015,.045,.218,.145),
      (0,-.01,.23,.238,.166),(0,.025,.38,.278,.174),(0,.04,.46,.16,.13)],
      ["454542","6c6e69","83847d","909089"])
mesh("CollarBrush",body,[(-.16,.122,.43),(-.098,.17,.44),(.15,.13,.025),(.102,.15,.042)],[(0,1,2,3)],"aba3a0")
# A pair of long, broken shoulder folds also identifies the tunic from the chase camera.
mesh("ShoulderFold",body,[(-.204,-.098,.352),(-.166,-.128,.343),(-.092,-.165,.273),
     (-.060,-.172,.236),(.032,-.169,.146),(-.105,-.164,.251)],[(0,1,2,5),(5,2,3,4)],"a6a69c")
mesh("ShoulderShadow",body,[(.213,-.100,.337),(.177,-.132,.318),(.093,-.170,.241),
     (.071,-.174,.187),(.027,-.169,.121),(.060,-.175,.210)],[(0,1,2,5),(5,2,3,4)],"585b57")
shell("Sash",body,[(0,-.018,-.054,.218,.146),(0,-.014,.041,.226,.149)],"393638")
head=joint("Head",body,(0,.048,.42))
# Under the broad hat a chin, nose and low tied hair keep the black face legible from the side.
shell("InkFace",head,[(0,.105,-.038,.07,.094),(0,.11,.008,.137,.15),
      (0,.065,.092,.178,.208),(0,.047,.199,.196,.213),(0,.035,.322,.179,.187),
      (0,.018,.375,.128,.145)],"242027",22)
shell("Nose",head,[(0,.232,.095,.039,.025),(0,.232,.13,.048,.069),(0,.223,.19,.049,.031)],"242027",12)
shell("HairTie",head,[(0,-.195,.038,.061,.085),(0,-.156,.112,.091,.131),(0,-.134,.18,.081,.119)],"242126",14)
def hat_edge(k,a,x,y,z):
    rim = [1,1,.92,.44,.08,0][k]
    return (x,y,z+rim*(.024*sin(3*a+.8)+.015*cos(5*a)-.019*sin(a)))
shell("StrawHat",head,[(0,-.044,.245,.638,.603),(0,-.045,.263,.664,.623),
      (-.006,-.057,.298,.591,.548),(-.032,-.081,.396,.346,.335),
      (-.047,-.089,.541,.095,.09),(-.05,-.082,.558,.027,.025)],
      ["262625","44443f","383a36","313230","292b28"],44,hat_edge)
shell("ScarfKnot",body,[(0,.016,.367,.145,.148),(0,.027,.423,.171,.161),
      (0,.044,.458,.125,.141)],["9a423c","ac4b3e"],19)
# Scabbard behind the hip, attached to the belt even when the sword arm recoils.
scabbard=joint("ScabbardMount",hips,(-.156,-.07,.105))
scabbard.rotation_euler.x=-.93
shell("Scabbard",scabbard,[(0,0,-.62,.023,.033),(0,0,-.575,.033,.046),(0,0,-.04,.038,.049),(0,0,0,.044,.054)],
      ["373034","363438","8a7464"],12)
shell("SheathedGrip",scabbard,[(0,0,-.025,.04,.05),(0,0,.02,.044,.053),(0,0,.032,.029,.037),(0,0,.21,.025,.032)],["67594b","302c2c","413b38"],12)
for side in (-1,1):
    suffix="L" if side<0 else "R"
    thigh=joint("Thigh"+suffix,hips,(side*.108,0,0))
    shin=joint("Shin"+suffix,thigh,(0,0,-.43))
    ankle=joint("Ankle"+suffix,shin,(0,0,-.40))
    shell("GatheredTrouser"+suffix,thigh,[(0,-.004,-.425,.081,.082),(0,.01,-.33,.118,.126),
          (0,-.014,-.16,.149,.151),(0,-.02,-.015,.139,.145),(0,0,.032,.105,.11)],
          ["29282a","323132","393839","353437"])
    shell("Bootleg"+suffix,shin,[(0,0,-.40,.045,.05),(0,-.005,-.285,.058,.071),
          (0,-.022,-.118,.086,.087),(0,0,.008,.088,.088)],["232223","302e32","37343a"])
    shell("ClothShoe"+suffix,ankle,[(0,.072,-.055,.058,.129),(0,.087,-.028,.068,.152),
          (0,.044,.022,.068,.112),(0,0,.067,.049,.056)],"26242a",16)
    shoulder=joint("Shoulder"+suffix,body,(side*.218,.008,.342))
    elbow=joint("Elbow"+suffix,shoulder,(side*.037,.005,-.248))
    wrist=joint("Wrist"+suffix,elbow,(0,.008,-.207))
    def sleeve_cut(k,a,x,y,z):
        return (x,y,z+([.039,.022,0,0,0][k])*sin(a-.65*side))
    shell("LooseSleeve"+suffix,shoulder,[(side*.043,-.021,-.279,.128,.148),
          (side*.038,-.024,-.23,.152,.159),(side*.027,-.011,-.12,.139,.151),
          (0,.008,-.012,.124,.133),(0,.008,.04,.089,.091)],
          ["444648","737475","808080","878784"],22,sleeve_cut)
    shell("Armguard"+suffix,elbow,[(0,.008,-.214,.046,.058),(0,0,-.115,.065,.069),
          (0,0,0,.077,.082)],["333036","484147"])
    shell("Fist"+suffix,wrist,[(0,.006,-.097,.043,.052),(0,.017,-.052,.062,.073),
          (0,.002,.012,.049,.052)],"29262c",14)
    if side>0:
        sword=joint("SwordGrip",wrist,(0,0,-.048))
        mesh("Dao",sword,[(-.019,-.122,.01),(.019,-.122,.01),(.018,.14,.008),(-.018,.14,.008),
             (-.097,.105,0),(.097,.105,0),(.077,.137,-.019),(-.077,.137,-.019),
             (-.026,.129,-.020),(.023,.129,.015),(.031,.76,.081),(.036,1.015,.184),(-.018,.80,.040)],
             [(0,1,2,3),(4,5,6,7),(8,9,10,12),(12,10,11)],["4c3931","98836b","a5afad","e8e2ca"])
    flap=joint("Coat"+suffix,hips,(side*.077,-.005,.11))
    def hem(k,a,x,y,z):
        factor=[1,.78,.23,0][k]
        return (x,y,z+factor*(.12*sin(a)+.043*cos(a*3+side)))
    shell("RobePanel"+suffix,flap,[(side*.093,-.139,-.352,.096,.157),(side*.077,-.084,-.256,.133,.151),
          (side*.038,-.024,-.147,.125,.144),(side*.035,0,-.008,.108,.131)],
          ["565758","6b6d6d","606263"],23,hem)
    # Broad broken folds run with the skirt instead of outlining its seams.
    mesh("HemBrush"+suffix,flap,[(side*.152,-.119,-.118),(side*.148,-.130,-.112),
         (side*.186,-.163,-.253),(side*.170,-.183,-.326),(side*.164,-.166,-.271)],
         [(0,1,2,4),(4,2,3)],"888782")
    mesh("SleeveBrush"+suffix,shoulder,[(side*.108,-.063,-.052),(side*.116,-.066,-.055),
         (side*.141,-.102,-.174),(side*.139,-.118,-.231),(side*.131,-.115,-.203)],
         [(0,1,2,4),(4,2,3)],"989894")
    ribbon=joint("Ribbon"+suffix,body,(side*.075,-.113,.396))
    length=.39 if side<0 else .255
    mesh("ScarfFold"+suffix,ribbon,[(0,0,-.027),(side*.030,0,.062),
         (side*.153,-length,.084),(side*.017,-length,-.016)],[(0,1,2,3)],"ac493b" if side<0 else "963e35")
    tip=joint("RibbonEnd"+suffix,ribbon,(side*.087,-length,.048))
    mesh("ScarfFly"+suffix,tip,[(-side*.070,0,-.064),(side*.066,0,.036),(side*.127,-.182,.022),
          (side*.146,-.393,-.076),(side*.047,-.205,-.074)],[(0,1,2,4),(4,2,3)],"b95342" if side<0 else "9a4037")

for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.shading.color_type='VERTEX'
        area.spaces.active.region_3d.view_distance=4.5
        area.spaces.active.region_3d.view_location=(0,0,1)
bpy.ops.export_scene.gltf(filepath=str(project/"assets/world/creek_traveler.glb"),
        use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,
        export_materials="NONE",export_animations=False)
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'踏溪侠客.blend'),compress=True)
