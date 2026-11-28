"""Blender source for the rigged river sails, watch flags and lantern knots."""
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector


folder = Path(__file__).resolve().parent
target = folder.parents[2] / "assets/world/campaign"
if not bpy.app.background:
    raise RuntimeError("Run this asset bake in a background Blender process.")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "江岸风物"


class Prop:
    def __init__(self, name):
        self.name = name
        self.points, self.faces, self.colors, self.weights = [], [], [], []

    def surface(self, rings, color, weight=lambda p: 0., wrap=False):
        first = len(self.points)
        width = len(rings[0])
        for ring in rings:
            for p in ring:
                self.points.append(p)
                self.colors.append(tuple(bytes.fromhex(color)))
                self.weights.append(weight(p))
        for row in range(len(rings) - 1):
            for col in range(width if wrap else width - 1):
                a = first + row * width + col
                b = first + row * width + (col + 1) % width
                self.faces.append((a, b, b + width, a + width))

    def spar(self, start, end, radius, tip, color, weight=lambda p: 0.):
        a, b = Vector(start), Vector(end)
        axis = (b-a).normalized()
        right = axis.cross(Vector((0, 1, 0)) if abs(axis.y)<.9 else Vector((1, 0, 0))).normalized()
        up = axis.cross(right)
        ring = [right*cos(tau*i/8)+up*sin(tau*i/8) for i in range(8)]
        first = len(self.points)
        self.surface([[tuple(p+r*v) for v in ring] for p,r in [(a,radius),(b,tip)]], color, weight, True)
        self.faces.extend([tuple(range(first+7,first-1,-1)), tuple(range(first+8,first+16))])

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        assert not mesh.validate() and all(face.area>1e-9 for face in mesh.polygons)
        obj = bpy.data.objects.new("SM_"+self.name,mesh)
        scene.collection.objects.link(obj)
        dye = mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="POINT")
        for i,rgb in enumerate(self.colors):
            dye.data[i].color_srgb = (*[k/255 for k in rgb],1.)
        uv = mesh.uv_layers.new(name="Wind")
        for loop in mesh.loops:
            uv.data[loop.index].uv=(self.weights[loop.vertex_index],.5)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active=obj
        bpy.ops.export_scene.gltf(filepath=str(target/(self.name+".glb")),export_format="GLB",
            use_selection=True, export_all_vertex_colors=True, export_vertex_color="ACTIVE", export_materials="NONE")
        print(self.name,len(mesh.vertices),len(mesh.polygons))
        return obj


sail = Prop("river_sail")
sail.spar((0,0,-.08),(.08,0,3.56),.057,.033,"594736")
def sail_point(u,v):
    return (.055+.07*v+u*(1.84-.70*v), .04+.22*sin(pi*u)*(.55+.45*sin(pi*v)),
            .78+2.42*v+u*(.16+.22*v)-.075*sin(pi*u))

def canvas_weight(p):
    return min(1.,max(0.,(p[0]-.13)/1.78))

for j in range(5):
    sail.surface([[sail_point(i/12,(j+k/4)/5) for i in range(13)] for k in range(5)],
                 ["d7bd92","e9d6b0","ddc59f","f0dfbd","dccda9"][j],canvas_weight)
for j in range(6):
    for i in range(8):
        a,b = sail_point(i/8,j/5),sail_point((i+1)/8,j/5)
        sail.spar((a[0],a[1]-.012,a[2]),(b[0],b[1]-.012,b[2]),.011,.010,"816343",canvas_weight)
sail.spar((.08,0,3.56),(-.68,0,.02),.007,.007,"6e6555")
sail.finish()

flag = Prop("watch_pennant")
flag.spar((0,0,-.14),(0,0,2.45),.046,.024,"594838")
flag.spar((0,0,2.40),(0,0,2.59),.037,.003,"b6975f")
def pennant_point(u,v):
    return (.02+u*(1.48-.38*(1.-abs(2*v-1.))**1.3), .145*sin(1.7*pi*u)*u,
            2.32-.67*v-.23*u+.09*sin(pi*u))
for low,high,color in [(0.,.09,"d6b57c"),(.09,.84,"914936"),(.84,.90,"b88151"),(.90,1.,"663e36")]:
    flag.surface([[pennant_point(i/16,low+(high-low)*j/3) for i in range(17)] for j in range(4)],
                 color,lambda p:min(1.,p[0]/1.42))
flag.finish()

knot = Prop("lantern_fringe")
knot.spar((0,0,.035),(0,0,-.11),.018,.012,"b39567")
for i in range(12):
    a=i*tau/12
    knot.spar((.018*cos(a),.018*sin(a),-.10),(.042*cos(a),.042*sin(a),-.31-.04*cos(2*a)),
              .012,.003,"975039" if i%3 else "cf955d",lambda p:min(1.,max(0.,(-p[2]-.10)*4.)))
knot.finish()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(folder/"江岸风物.blend"))
