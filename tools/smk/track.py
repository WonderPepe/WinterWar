from smklib import *
import cv2
# link picture: two real links, seen from outside and from inside -> one 512x256 tile (u 0-.5 outside, .5-1 inside)
bpy.ops.wm.read_factory_settings(use_empty=True)
L=[(T(V),F) for n,V,F in load() if n.startswith('zveno')]
L=[(V,F) for V,F in L if V[:,0].mean()>0 and V[:,2].mean()<.06 and abs(V[:,1].mean())<.9]
L.sort(key=lambda q:q[0][:,1].mean());ys=[q[0][:,1].mean() for q in L];print(len(L),np.diff(ys).round(4)[:4],'z',L[0][0][:,2].min(),L[0][0][:,2].max())
bod=L[4][0];print('link y',bod[:,1].min()-ys[4],bod[:,1].max()-ys[4],'x',bod[:,0].min(),bod[:,0].max())
p=ys[5]-ys[4];y0=ys[3]+p/2;y1=y0+2*p
em={}
def m_(name,node):
    m=bpy.data.materials.new(name);m.use_nodes=True;return m
base=mat('b',(.5,.5,.5),1.0)
for V,F in L:
    o=mesh_obj('l',V,F,base);weld(o,2e-5);smooth_=None
    for q in o.data.polygons:q.use_smooth=False
sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=64;sc.cycles.use_denoising=True;sc.view_settings.view_transform='Raw';sc.render.film_transparent=True
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1)
cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);bpy.context.collection.objects.link(co);sc.camera=co;cam.type='ORTHO'
x0,x1=1.044,1.682;W=x1-x0;H=y1-y0
sc.render.resolution_x=512;sc.render.resolution_y=512;sc.render.pixel_aspect_x=W/512/(H/512) if W>H else 1;sc.render.pixel_aspect_y=1
cam.ortho_scale=W;cam.clip_start=.001
sc.render.pixel_aspect_x=1;sc.render.pixel_aspect_y=1;sc.render.resolution_x=640;sc.render.resolution_y=int(round(640*H/W))
sc.render.image_settings.file_format='PNG'
vl=bpy.context.view_layer;vl.use_pass_z=True
for k,(zc,rot) in dict(out=(-1,(math.pi,0,0)),inn=(1.,(0,0,0))).items():
    co.location=((x0+x1)/2,(y0+y1)/2,zc);co.rotation_euler=rot;sc.render.filepath=WORK+'/trk_%s.png'%k;bpy.ops.render.render(write_still=True)
print('pitch',p,'H',H)
