import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
GAME=os.environ.get('GAME_DIR',os.getcwd())
import bpy,bmesh,pickle,numpy as np,math
from mathutils import Vector,Matrix
S=58.0
def T(P):  # blender metres: x right, +y = nose, z up, ground = 0
    return np.stack([-(P[:,0]-0.0175)*S,(P[:,2]+0.0542)*S,(P[:,1]+0.0028)*S],1)
def load(): return pickle.load(open(WORK+'/parts.pkl','rb'))
def mesh_obj(name,V,F,mat=None):
    m=bpy.data.meshes.new(name);V=np.asarray(V,'f');F=np.asarray(F,'i')
    m.vertices.add(len(V));m.vertices.foreach_set('co',V.ravel());m.loops.add(F.size);m.loops.foreach_set('vertex_index',F.ravel())
    m.polygons.add(len(F));m.polygons.foreach_set('loop_start',np.arange(0,F.size,3,dtype='i'));m.update()
    o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o)
    if mat:m.materials.append(mat)
    return o
def weld(o,d=1e-4):
    b=bmesh.new();b.from_mesh(o.data);bmesh.ops.remove_doubles(b,verts=b.verts,dist=d);bmesh.ops.dissolve_degenerate(b,edges=b.edges,dist=d);b.to_mesh(o.data);b.free()
def active(o):
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def decimate(o,tris):
    active(o);n=len(o.data.polygons);
    if n<=tris:return
    m=o.modifiers.new('d','DECIMATE');m.ratio=tris/n;m.use_collapse_triangulate=True;bpy.ops.object.modifier_apply(modifier='d')
def planar(o,deg):
    active(o);m=o.modifiers.new('p','DECIMATE');m.decimate_type='DISSOLVE';m.angle_limit=math.radians(deg);bpy.ops.object.modifier_apply(modifier='p')
def ntris(o):return sum(len(p.vertices)-2 for p in o.data.polygons)
def mat(name,c,rough=.7):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=rough;return m
def scene(res=(1100,650),samples=24):
    sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=samples;sc.cycles.use_denoising=True;sc.view_settings.view_transform='Standard'
    w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.75,.8,.9,1);w.node_tree.nodes['Background'].inputs[1].default_value=.8
    l=bpy.data.lights.new('s','SUN');l.energy=2.5;lo=bpy.data.objects.new('s',l);lo.rotation_euler=(-.7,-.3,-.5);bpy.context.collection.objects.link(lo)
    cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);bpy.context.collection.objects.link(co);sc.camera=co
    sc.render.resolution_x,sc.render.resolution_y=res
def shot(path,pos,tgt,ortho=None):
    sc=bpy.context.scene;co=sc.camera;cam=co.data;co.location=pos;co.rotation_euler=(Vector(tgt)-Vector(pos)).to_track_quat('-Z','Y').to_euler()
    if ortho:cam.type='ORTHO';cam.ortho_scale=ortho
    else:cam.type='PERSP';cam.lens=50
    sc.render.filepath=path;bpy.ops.render.render(write_still=True)
