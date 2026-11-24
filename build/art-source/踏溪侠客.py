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
    cloth = name.startswith(("CrossedTunic","GatheredTrouser","LooseSleeve","RobePanel","Bootleg"))
    brim = name == "StrawHat"
    if cloth or brim:
        count = 64 if cloth else 96
    steps = 5 if cloth or brim else 1
    verts,faces,colors=[],[],[]
    for row in range((len(sections)-1)*steps+1):
        k=min(row//steps,len(sections)-2)
        f=(row-k*steps)/steps
        t=(k+f)/(len(sections)-1)
        x,y,z,rx,ry=(a+(b-a)*f for a,b in zip(sections[k],sections[k+1]))
        for j in range(count):
            a=2*pi*j/count
            u=a+.34*t+.18*sin(2*a-3*t)
            folds=.52*cos(5*u)+.33*cos(3*u-.77)+.15*sin(8*u+1.2)
            swell=1.+(.078*folds*(1.-.42*t) if cloth else 0.)
            px,py,pz=x+rx*cos(a)*swell,y+ry*sin(a)*swell,z
            if shape:
                first=shape(k,a,px,py,pz);last=shape(k+1,a,px,py,pz)
                px,py,pz=(left+(right-left)*f for left,right in zip(first,last))
            if brim: pz+=.008*(1.-t)**2*(sin(11*a)+.58*sin(17*a+.6))
            verts.append((px,py,pz))
        if row==0: continue
        for j in range(count):
            l=(j+1)%count
            faces.append(((row-1)*count+j,(row-1)*count+l,row*count+l,row*count+j))
            colors.append(palette[k] if isinstance(palette,list) else palette)
    faces.extend([tuple(reversed(range(count))),tuple(range(len(verts)-count,len(verts)))])
    colors.extend([colors[0],colors[-1]])
    ob=mesh(name,parent,verts,faces,colors,True)
    if cloth or brim:
        # The pigment follows the turning fold. Interpolate vertex washes across
        # the curved surface so they remain attached as the sleeve swings.
        data=ob.data; ink=data.color_attributes.active_color
        uv=data.uv_layers.new(name="BrushDirection")
        for face in data.polygons:
            corner_ids=[data.loops[li].vertex_index%count for li in face.loop_indices]
            seam=max(corner_ids)-min(corner_ids)>count//2
            for li in face.loop_indices:
                idx=data.loops[li].vertex_index
                around=(idx%count)/count
                if seam and around<.5: around+=1.
                uv.data[li].uv=(around, .02+.96*(idx//count)/((len(sections)-1)*steps))
        for loop in data.loops:
            idx=loop.vertex_index
            a=(idx%count)*2*pi/count
            t=(idx//count)/((len(sections)-1)*steps)
            u=a+.34*t+.18*sin(2*a-3*t)
            if cloth:
                ridge=.52*cos(5*u)+.33*cos(3*u-.77)+.15*sin(8*u+1.2)
                pool=max(0.,min(1.,(-ridge-.08)*2.40))
                dry=max(0.,min(1.,(ridge-.45)*2.8))
                tone=1.-.19*pool+.045*dry
            else:
                stroke=cos(17*a+.9*sin(3*a)+1.3*t)
                tone=.91+.065*max(0.,stroke)**4+.055*cos(4*a-.5*t)
            r,g,b,_=ink.data[loop.index].color_srgb
            ink.data[loop.index].color_srgb=tuple(min(1.,z*tone) for z in (r,g,b))+(1.,)
    return ob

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
shell("StrawHat",head,[(0,-.044,.245,.638,.603),(0,-.045,.251,.664,.623),
      (-.006,-.057,.298,.591,.548),(-.032,-.081,.405,.346,.335),
      (-.047,-.089,.545,.074,.067),(-.05,-.082,.584,.012,.014)],
      ["222320","2d2f2b","30312d","30312e","292b28"],44,hat_edge)
# A broken eave reads as a brush ending in profile; each bundle joins the brim.
straw=[];straw_faces=[]
for group in range(7):
    for j in range(4):
        a=group*2*pi/7+.043*j+.11*sin(group*3)
        brim_z=.251+.024*sin(3*a+.8)+.015*cos(5*a)-.019*sin(a)
        i=len(straw);length=.041+.044*(.5+.5*sin(7*a+j))
        for r,az,z in [(.91,a-.025,brim_z+.021),(1.,a-.018,brim_z),
                       (1.+length,a-.035,brim_z-.035),(.965,a+.020,brim_z+.008)]:
            straw.append((.66*r*cos(az),-.044+.62*r*sin(az),z))
        straw_faces.append((i,i+1,i+2,i+3))
mesh("DryBrim",head,straw,straw_faces,"242621")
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
        flare=[1.,.68,.25,0.,0.][k]
        trailing=max(0.,-sin(a+.2*side))
        return (x+side*.028*flare,y-.070*flare*trailing,
                z+flare*(.040*sin(a-.65*side)-.115*trailing**2))
    shell("LooseSleeve"+suffix,shoulder,[(side*.043,-.021,-.279,.128,.148),
          (side*.038,-.024,-.23,.152,.159),(side*.027,-.011,-.12,.139,.151),
          (0,.008,-.012,.124,.133),(0,.008,.04,.089,.091)],
          ["444648","737475","808080","878784"],22,sleeve_cut)
    shell("Armguard"+suffix,elbow,[(0,.008,-.214,.046,.058),(0,0,-.115,.065,.069),
          (0,0,0,.077,.082)],["333036","484147"])
    shell("Fist"+suffix,wrist,[(0,.006,-.097,.043,.052),(0,.017,-.052,.062,.073),
          (0,.002,.012,.049,.052)],"29262c",14)
    # The bent thumb breaks the clenched silhouette; the free hand is open.
    shell("Thumb"+suffix,wrist,[(side*.027,.046,-.089,.017,.020),
        (side*.042,.044,-.055,.026,.023),(side*.042,.023,-.017,.024,.029)],"252424",10)
    if side<0:
        for digit in range(3):
            offset=(digit-1)*.019
            shell("Finger%d"%digit,wrist,[(offset,.007,-.184+.012*abs(digit-1),.006,.009),
                (offset,.015,-.149,.012,.014),(offset,.019,-.082,.016,.021)],"252524",9)
    if side>0:
        sword=joint("SwordGrip",wrist,(0,0,-.048))
        mesh("Dao",sword,[(-.019,-.122,.01),(.019,-.122,.01),(.018,.14,.008),(-.018,.14,.008),
             (-.097,.105,0),(.097,.105,0),(.077,.137,-.019),(-.077,.137,-.019),
             (-.024,.129,-.023),(.017,.129,.026),(.023,.75,.102),(.036,1.015,.184),(-.018,.80,.016),
             (.006,.131,.008),(.016,.77,.075)],
             [(0,1,2,3),(4,5,6,7),(8,13,14,12),(13,9,10,14),(12,14,11),(14,10,11)],["4c3931","b79868","626f71","e4e5d7","849794","faf1d2"])
    flap=joint("Coat"+suffix,hips,(side*.077,-.005,.11))
    def hem(k,a,x,y,z):
        factor=[1,.78,.23,0][k]
        tail=max(0.,-sin(a+.4*side))
        return (x+side*.045*factor,y-.135*factor*tail,
                z+factor*(.14*sin(a)+.056*cos(a*3+side)-(.17 if side<0 else .075)*tail*tail))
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
    length=.45 if side<0 else .32
    # Two lengths meet at a shared centreline and taper to a broken-brush tip.
    # The same continuous ribbon can flutter at the trailing joint.
    def ribbon_at(t):
        return (side*(.082*t+.062*t*t),-length*t,.068*sin(pi*t)+.042*t-.072*t*t)
    split=.90
    at=ribbon_at(split)
    tip=joint("RibbonEnd"+suffix,ribbon,at)
    for name,owner,start,end,origin in [("ScarfFold",ribbon,0.,split,(0,0,0)),
                                        ("ScarfFly",tip,split,1.83,at)]:
        verts=[];faces=[]
        for j in range(10):
            t=start+(end-start)*j/9.
            x,y,z=ribbon_at(t)
            width=.047*(1.-(t/1.83)**2)*(1.+.18*sin(5*t))
            for edge in [-1.,1.]:
                verts.append((x-origin[0]+side*width*.47*edge,y-origin[1],
                              z-origin[2]+width*edge))
            if j: faces.append((2*j-2,2*j-1,2*j+1,2*j))
        mesh(name+suffix,owner,verts,faces,"aa463a" if side<0 else "843a32")

for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.shading.color_type='VERTEX'
        area.spaces.active.region_3d.view_distance=4.5
        area.spaces.active.region_3d.view_location=(0,0,1)
bpy.ops.export_scene.gltf(filepath=str(project/"assets/world/creek_traveler.glb"),
        use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,
        export_materials="NONE",export_animations=False)
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'踏溪侠客.blend'),compress=True)
