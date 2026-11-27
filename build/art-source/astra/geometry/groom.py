"""Author native Blender Hair Curves, apply its shipped clump operator and
bake the clumped guides as scalp-normal tapered strips for the game mesh."""
from math import sin,cos,pi,acos
from pathlib import Path
import bpy
from mathutils import Vector
import creek_cast as art
TAU=2*pi
def generate(cranium,head,master):
    assets=Path(bpy.utils.resource_path('LOCAL'))/'datafiles/assets/nodes/procedural_hair_node_assets.blend'
    with bpy.data.libraries.load(str(assets),link=False) as (src,dst):dst.node_groups=['Clump Hair Curves']
    clump=dst.node_groups[0]
    count,per,npts=44,9,30
    curves=bpy.data.hair_curves.new('Combed guides and clump members')
    curves.add_curves([npts]*(count*per))
    coord=curves.attributes['position'].data
    gi=curves.attributes.new('comb_guide','INT','CURVE');gd=curves.attributes.new('comb_distance','FLOAT','CURVE')
    center=Vector((0,-.005,.131));target=Vector((0,-.51,.86)).normalized()
    cache=[]
    for j in range(count):
        for k in range(per):
            ii=j*per+k;offset=0 if not k else ((k+1)//2)*(-1 if k%2 else 1)
            a=TAU*(j+offset/(per+.22)+.08*sin(3.8*j))/count
            sa=sin(a);r=max(0,sa)
            z0=.120+.047*sa+.024*r*r+.019*abs(cos(a))**6+.008*cos(2*a+.4)+.011*sin(3*a+.72)+.0014*sin(39*a)
            radial=Vector((cos(a),sin(a),0));base=Vector((0,-.005,z0))
            seen,p,n,_=cranium.ray_cast(base+.22*radial,-radial,distance=.43)
            start=(p-center).normalized() if seen else Vector((radial.x,radial.y,(z0-.131)/.09)).normalized()
            delta=acos(max(-1,min(.99999,start.dot(target))))
            gi.data[ii].value=j*per;gd.data[ii].value=abs(offset)*.0018
            strip=[]
            for h in range(npts):
                t=(h/(npts-1))**1.36;e=.966*t
                direction=(start*(sin((1-e)*delta)/sin(delta))+target*(sin(e*delta)/sin(delta))).normalized()
                direction.x+=.095*sin(pi*t)*cos(a+.7)-.047*sin(2*pi*t)*sin(a)
                direction.normalize();ok,q,n,_=cranium.ray_cast(center+direction*.28,-direction,distance=.48)
                if not ok:q=center+direction*.10;n=direction
                lift=.0012+.0032*sin(pi*t)+.00048*abs(offset)+.0007*(1+cos(.9*j+6*t))*sin(pi*t)
                q+=direction*lift;coord[ii*npts+h].vector=q;strip.append(q)
            cache.append(strip)
    obj=bpy.data.objects.new('Editable scalp groom',curves);art.scene.collection.objects.link(obj);obj.parent=head
    group=bpy.data.node_groups.new('Bound clumps for the topknot','GeometryNodeTree')
    group.interface.new_socket(name='Geometry',in_out='INPUT',socket_type='NodeSocketGeometry');group.interface.new_socket(name='Geometry',in_out='OUTPUT',socket_type='NodeSocketGeometry')
    n=group.nodes;links=group.links;source=n.new('NodeGroupInput');out=n.new('NodeGroupOutput');op=n.new('GeometryNodeGroup');op.node_tree=clump
    links.new(source.outputs['Geometry'],op.inputs['Geometry']);links.new(op.outputs['Geometry'],out.inputs['Geometry'])
    for name,value in [('Existing Guide Map',True),('Factor',.37),('Tip Spread',.06),('Preserve Length',False)]:op.inputs[name].default_value=value
    for attr,name,typ in [('comb_guide','Guide Index','INT'),('comb_distance','Guide Distance','FLOAT')]:
        read=n.new('GeometryNodeInputNamedAttribute');read.data_type=typ;read.inputs['Name'].default_value=attr;links.new(read.outputs['Attribute'],op.inputs[name])
    mod=obj.modifiers.new('Clump Hair Curves','NODES');mod.node_group=group
    bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get();ev=obj.evaluated_get(deps);geom=ev.data.attributes['position'].data
    verts=[];faces=[];cols=[]
    for i in range(count*per):
        pts=[]
        for h in range(npts):
            raw=geom[i*npts+h].vector.copy();direction=(raw-center).normalized()
            ok,skin,_,_=cranium.ray_cast(center+direction*.27,-direction,distance=.47)
            t=(h/(npts-1))**1.36
            if ok:raw=skin+direction*(.00001+(.0015+.0020*sin(pi*t)+.00013*(i%per))*min(1,t*16))
            pts.append(raw)
        for h,q in enumerate(pts):
            t=(h/(npts-1))**1.36;tan=(pts[min(npts-1,h+1)]-pts[max(0,h-1)]).normalized();outward=(q-center).normalized();widthdir=tan.cross(outward).normalized()
            width=(.0052+.00065*sin(i*1.61))*(.92-.46*t)*min(1,.011+28*t)
            normal=widthdir.cross(tan).normalized()
            if normal.dot(outward)<0:normal=-normal
            for c in (-1,0,1):verts.append(q+c*width*widthdir+(.00065 if c==0 else -.00011)*min(1,17*t)*normal);cols.append(art.col('30312b' if i%4 else '36382f'))
            if h:
                z=len(verts)-6;faces.extend([(z,z+1,z+4,z+3),(z+1,z+2,z+5,z+4)])
    mesh=bpy.data.meshes.new('Combed topknot ribbons');mesh.from_pydata(verts,[],faces);mesh.update();ob=bpy.data.objects.new('Combed scalp hair',mesh);art.scene.collection.objects.link(ob);ob.parent=head;mesh.materials.append(art.mat)
    for p in mesh.polygons:p.use_smooth=True
    col=mesh.color_attributes.new(name='Ink',type='BYTE_COLOR',domain='POINT');mesh.color_attributes.active_color=col
    for i,v in enumerate(col.data):v.color_srgb=cols[i]
    # The source curves stay editable in the blend datablocks, disconnected
    # from the export collection to avoid outputting geometry twice.
    obj.use_fake_user=True;art.scene.collection.objects.unlink(obj)
