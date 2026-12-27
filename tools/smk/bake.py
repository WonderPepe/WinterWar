import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
GAME=os.environ.get('GAME_DIR',os.getcwd())
import sys,time
from lowpoly import *
import cv2
RES=2048
bpy.ops.wm.read_factory_settings(use_empty=True)
parts={}
raw=load()
for n,V,F in raw:parts.setdefault(n,[]).append((T(V),F))
G=build();LOW={k:join(v,k) for k,v in G.items()}
# ---------- UV
_o=LOW['hull'];_b=bmesh.new();_b.from_mesh(_o.data)
_f=[f for f in _b.faces if abs(f.normal.x)>.9 and f.calc_area()>3]
_g=list(set(_f)|{e for f in _f for e in f.edges}|{v for f in _f for v in f.verts})
bmesh.ops.bisect_plane(_b,geom=_g,plane_co=(0,0,1.43),plane_no=(0,0,1));_b.to_mesh(_o.data);_b.free()
bpy.ops.object.select_all(action='DESELECT')
for o in LOW.values():o.select_set(True);o.data.uv_layers.new(name='UVMap')
bpy.context.view_layer.objects.active=LOW['hull']
bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(48),island_margin=0.0,area_weight=0.6,correct_aspect=True,scale_to_bounds=False)
bpy.ops.uv.select_all(action='SELECT');bpy.ops.uv.average_islands_scale();bpy.ops.object.mode_set(mode='OBJECT')
W={'hull':1.0,'turret':1.25,'turret2':1.2,'gun':1.2,'gun2':1.2,'w_road_out':2.6,'w_road_in':1.0,'w_roller':1.3,'w_idler':1.7,'w_sprocket':1.5,'w_arm':.5}
for k,o in LOW.items():
    b=bmesh.new();b.from_mesh(o.data);uv=b.loops.layers.uv.active
    for f in b.faces:
        s=W[k]
        if k=='hull':
            c=f.calc_center_median()
            if f.normal.z<-.9:s=.22                       # belly, fender undersides
            elif abs(f.normal.x)>.9 and 1.0<abs(c.x)<1.02 and c.z<1.3 and f.calc_area()>1:s=.38
        for l in f.loops:l[uv].uv=l[uv].uv*s
    b.to_mesh(o.data);b.free()
bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.pack_islands(rotate=True,margin=0.0035,shape_method='CONCAVE');bpy.ops.object.mode_set(mode='OBJECT')
ar=0
for o in LOW.values():
    b=bmesh.new();b.from_mesh(o.data);uv=b.loops.layers.uv.active;bmesh.ops.triangulate(b,faces=b.faces)
    for f in b.faces:
        a,c,d=[l[uv].uv for l in f.loops];ar+=abs((c-a).cross(d-a))/2
    b.free()
print('uv use',ar)
# ---------- high-poly
IDS=dict(paint=(1,0,0),steel=(0,1,0),grille=(0,0,1),glass=(1,1,0))
em={}
for k,c in IDS.items():
    m=bpy.data.materials.new('id_'+k);m.use_nodes=True;nt=m.node_tree;nt.nodes.clear();e=nt.nodes.new('ShaderNodeEmission');e.inputs[0].default_value=(*c,1);out=nt.nodes.new('ShaderNodeOutputMaterial');nt.links.new(e.outputs[0],out.inputs[0]);em[k]=m
def hi(names,first=False,near=None):
    r=[]
    for n,l in parts.items():
        if any(n==x or (x.endswith('*') and n.startswith(x[:-1])) for x in names):
            for V,F in l:
                if near is not None:
                    c=(V.min(0)+V.max(0))/2
                    if not(c[0]>0 and np.hypot(c[1]-near[0],c[2]-near[1])<.03):continue
                o=mesh_obj('hi_'+n,V,F,em['grille' if n.startswith('resh') else 'steel' if n.startswith(('DT','DShK')) else 'paint']);weld(o,2e-5);smooth(o,30);r.append(o)
    return r
HI={'hull':hi(['korpus*','krulia*','reshotka*','DT*']),'turret':hi(['bachnia_76*']),'gun':hi(['L-11*']),'turret2':hi(['bachnia_45*']),'gun2':hi(['20K*']),
 'w_road_out':hi(['opornui*'],near=WHEELS[7]),'w_roller':hi(['podder*'],near=ROLL[0]),'w_idler':hi(['lenivec*'],near=IDL),'w_sprocket':hi(['vedush*'],near=SPR)}
HI['w_road_in']=HI['w_road_out']
print({k:(len(v),sum(ntris(o) for o in v)) for k,v in HI.items()})
allhi={o for v in HI.values() for o in v}
sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.device='CPU';sc.view_settings.view_transform='Raw'
w=bpy.data.worlds.new('w');sc.world=w;w.light_settings.distance=.55
bk=sc.render.bake;bk.margin=0;bk.use_clear=True
def bakeimg(low,his,typ,samples,name,ns='TANGENT',ext=.05,ray=.17):
    im=bpy.data.images.new(name,RES,RES,alpha=True,float_buffer=True);im.generated_color=(0,0,0,0);im.colorspace_settings.name='Non-Color'
    m=bpy.data.materials.get('low') or bpy.data.materials.new('low');m.use_nodes=True;nt=m.node_tree
    t=nt.nodes.get('bk') or nt.nodes.new('ShaderNodeTexImage');t.name='bk';t.image=im;nt.nodes.active=t;t.select=True
    low.data.materials.clear();low.data.materials.append(m)
    for o in list(allhi)+list(LOW.values()):o.hide_render=True
    for o in his:o.hide_render=False
    low.hide_render=False
    bpy.ops.object.select_all(action='DESELECT')
    for o in his:o.select_set(True)
    low.select_set(True);bpy.context.view_layer.objects.active=low
    sc.cycles.samples=samples
    kw=dict(type=typ,use_selected_to_active=bool(his),cage_extrusion=ext,max_ray_distance=ray,margin=0)
    if typ=='NORMAL':kw['normal_space']=ns
    if his:low.visible_shadow=False
    bpy.ops.object.bake(**kw)
    a=np.empty(RES*RES*4,'f');im.pixels.foreach_get(a);bpy.data.images.remove(im);return a.reshape(RES,RES,4)
P={}
def put(key,a,mask):
    if key not in P:P[key]=np.zeros((RES,RES,3),'f')
    P[key][mask]=a[mask][:,:3]
gid=np.zeros((RES,RES),'u1')
for i,(k,o) in enumerate(LOW.items(),1):
    t=time.time();ln=bakeimg(o,[],'NORMAL',1,'x','OBJECT');m=ln[...,3]>.5
    if not m.any():print('no mask',k,ln[...,3].max())
    gid[m]=i;put('lown',ln,m);pos=bakeimg(o,[],'POSITION',1,'x');put('pos',pos,m)
    if HI.get(k):
        a=bakeimg(o,HI[k],'EMIT',1,'x');put('id',a,m)
        P.setdefault('hit',np.zeros((RES,RES),'f'))[m]=(a[...,:3].sum(-1)>.5)[m]
        put('nt',bakeimg(o,HI[k],'NORMAL',4,'x'),m);put('no',bakeimg(o,HI[k],'NORMAL',1,'x','OBJECT'),m)
        put('ao',bakeimg(o,HI[k],'AO',28,'x'),m)
    else:
        z=np.zeros((RES,RES,4),'f');z[...,:3]=(.5,.5,1);put('nt',z,m);put('no',ln,m);put('ao',bakeimg(o,[],'AO',32,'x'),m)
    print(k,m.sum(),'hit',float(P.get('hit',np.zeros((RES,RES)))[m].mean()),round(time.time()-t,1),flush=True)
np.savez(WORK+'/bake.npz',gid=gid,names=np.array(list(LOW)),**P)
# keep low meshes with their UVs
for o in list(bpy.data.objects):
    if o not in LOW.values():bpy.data.objects.remove(o)
bpy.ops.wm.save_as_mainfile(filepath=WORK+'/low_uv.blend')
