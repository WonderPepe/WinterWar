import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
GAME=os.environ.get('GAME_DIR',os.getcwd())
from smklib import *
from lowpoly import WHEELS,ROLL,SPR,IDL
import os,shutil,json
OUT=GAME+'/assets/models/vehicles/smk'
bpy.ops.wm.open_mainfile(filepath=WORK+'/low_uv.blend')
L={o.name:o for o in bpy.data.objects}
def tris(o):
    b=bmesh.new();b.from_mesh(o.data);bmesh.ops.triangulate(b,faces=b.faces);b.to_mesh(o.data);b.free()
for o in L.values():tris(o);o.data.materials.clear()
# T8: the turrets' lower edges reach a little over / into what they stand on (no slits of daylight when they turn)
for v in L['turret'].data.vertices:
    if v.co.z<2.285:v.co.z=2.262;v.co.x*=1.022;v.co.y=-.058+(v.co.y+.058)*1.022
for v in L['turret2'].data.vertices:
    if v.co.z<1.68:v.co.z=1.655
# T9: open muzzles (owner: "the two guns do not have shooting hole"): the flat end of each barrel becomes a rim with a
# hole in it. The hole's colour comes from a small black square painted into an unused corner of the picture.
import cv2 as _cv
_g=np.load(WORK+'/bake.npz')['gid'];_free=_cv.erode((_g==0).astype('u1'),np.ones((61,61),'u1'))
_y,_x=np.argwhere(_free>0)[0];_R=_g.shape[0];BLACK_UV=((_x+.5)/_R,(_y+.5)/_R)   # (rows of gid count from the bottom, like v)
for _n,_c in(('albedo',(9,9,9)),('normal',(255,128,128))):
    _p=WORK+'/smk_%s.png'%_n;_i=_cv.imread(_p);_r=_R-1-_y;_i[_r-22:_r+23,_x-22:_x+23]=_c;_cv.imwrite(_p,_i)
def bore(o,cx,cz,r,depth,n):
    b=bmesh.new();b.from_mesh(o.data);uv=b.loops.layers.uv.active;top=max(v.co.y for v in b.verts)
    cap=[f for f in b.faces if all(abs(v.co.y-top)<1e-4 for v in f.verts)];rim=[e for e in {e for f in cap for e in f.edges} if sum(f in cap for f in e.link_faces)==1]
    rv=sorted({v for e in rim for v in e.verts},key=lambda v:math.atan2(v.co.z-cz,v.co.x-cx));m=len(rv)
    old={v:next(l[uv].uv.copy() for f in cap for l in f.loops if l.vert==v) for v in rv};mid=sum(old.values(),Vector((0,0)))/m
    R=sum(math.hypot(v.co.x-cx,v.co.z-cz) for v in rv)/m
    bmesh.ops.delete(b,geom=cap,context='FACES_ONLY')
    inner=[b.verts.new((cx+(v.co.x-cx)*r/R,top,cz+(v.co.z-cz)*r/R)) for v in rv]
    lip=[b.verts.new(v.co) for v in inner];deep=[b.verts.new((v.co.x,top-depth,v.co.z)) for v in inner]
    def face(vs,uvs):
        f=b.faces.new(vs)
        for l,u in zip(f.loops,uvs):l[uv].uv=u
        return f
    # (outside, looking at the muzzle: the rim faces forwards, the wall of the hole faces its middle, the bottom is black)
    K=Vector(BLACK_UV);fs=[]
    for i in range(m):
        j=(i+1)%m;a,c=old[rv[i]],old[rv[j]];ia,ic=mid+(a-mid)*r/R,mid+(c-mid)*r/R
        fs.append((face([rv[i],inner[i],inner[j],rv[j]],[a,ia,ic,c]),Vector((0,1,0))))
        p=(inner[i].co+inner[j].co)/2;fs.append((face([lip[i],deep[i],deep[j],lip[j]],[K]*4),Vector((cx-p.x,0,cz-p.z))))
    fs.append((face(deep,[K]*m),Vector((0,1,0))))
    b.normal_update()
    for f,w in fs:
        f.smooth=False
        if f.normal.dot(w)<0:f.normal_flip()
    b.to_mesh(o.data);b.free()
bore(L['gun'],0,2.715,.038,.35,10);bore(L['gun2'],-.116,1.96,.0235,.30,9)
for o in(L['gun'],L['gun2']):tris(o)
def tex(name,alb,nrm,rough):
    m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;p=nt.nodes['Principled BSDF'];p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=0
    t=nt.nodes.new('ShaderNodeTexImage');t.image=bpy.data.images.load(alb);nt.links.new(t.outputs[0],p.inputs['Base Color'])
    if nrm:
        q=nt.nodes.new('ShaderNodeTexImage');q.image=bpy.data.images.load(nrm);q.image.colorspace_settings.name='Non-Color';k=nt.nodes.new('ShaderNodeNormalMap');nt.links.new(q.outputs[0],k.inputs['Color']);nt.links.new(k.outputs[0],p.inputs['Normal'])
    m.use_backface_culling=True;return m
import cv2
os.makedirs(WORK+'/t1024',exist_ok=True)
for n in('albedo','normal'):cv2.imwrite(WORK+'/t1024/smk_%s.png'%n,cv2.resize(cv2.imread(WORK+'/smk_%s.png'%n),(1024,1024),interpolation=cv2.INTER_AREA))
body=tex('smk_body',WORK+'/t1024/smk_albedo.png',WORK+'/t1024/smk_normal.png',.82);trk=tex('smk_track',WORK+'/smk_track.png',None,.8)
def copy(src,dy,dz,axle,kind):
    o=src.copy();o.data=src.data.copy();bpy.context.collection.objects.link(o)
    for v in o.data.vertices:v.co.y+=dy;v.co.z+=dz
    u=o.data.uv_layers.new(name='axle')
    for d in u.data:d.uv=(axle[0],1-(axle[1]+2*kind)) if kind else (0,1)
    return o
def side(sgn):
    os_=[]
    b0=WHEELS[7]
    for y,z in WHEELS:
        for k in('w_road_out','w_road_in'):os_.append(copy(L[k],y-b0[0],z-b0[1],(y,z),2))
        os_.append(copy(L['w_arm'],y-b0[0],z-b0[1],None,0))
    for y,z in ROLL:os_.append(copy(L['w_roller'],y-ROLL[0][0],z-ROLL[0][1],(y,z),3))
    os_.append(copy(L['w_idler'],0,0,IDL,2));os_.append(copy(L['w_sprocket'],0,0,SPR,1))
    active(os_[0]);[o.select_set(True) for o in os_];bpy.ops.object.join();o=os_[0];o.name='chassis_'+('R' if sgn>0 else 'L')
    if sgn<0:
        b=bmesh.new();b.from_mesh(o.data)
        for v in b.verts:v.co.x*=-1
        bmesh.ops.reverse_faces(b,faces=b.faces);b.to_mesh(o.data);b.free()
    o.data.materials.append(body);return o
def belt(sgn):
    c=np.load(WORK+'/belt.npy').copy();c[:,0]*=-1  # (y nose, z)
    # order: ground run must go towards the nose
    i=np.argsort(c[:,1])[:20]
    n=len(c);k=int(i[0]);
    if c[(k+1)%n,0]<c[k,0]:c=c[::-1]
    d=np.linalg.norm(np.roll(c,-1,0)-c,axis=1);s=np.r_[0,np.cumsum(d)];tot=s[-1];cc=np.vstack([c,c[:1]])
    # pick points: Douglas-Peucker on the closed loop
    from shapely.geometry import LineString
    st=int(np.argmin(np.abs(c[:,0])+c[:,1]*3));cc=np.vstack([np.roll(c,-st,0),c[st:st+1]]);s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(cc,axis=0),axis=1))]
    keep=[j for j,p in enumerate(cc) if any(np.allclose(p,q) for q in np.array(LineString(cc).simplify(.006).coords))]
    if keep[-1]!=len(cc)-1:keep.append(len(cc)-1)
    pts=cc[keep];ss=s[keep]
    m=len(pts)-1;tg=np.array([ (pts[(j+1)%m if j<m else 1]-pts[j])/np.linalg.norm(pts[(j+1)%m if j<m else 1]-pts[j]) + (pts[j]-pts[j-1 if j>0 else m-1])/np.linalg.norm(pts[j]-pts[j-1 if j>0 else m-1]) for j in range(m+1)]);tg/=np.linalg.norm(tg,axis=1)[:,None]
    nr=np.stack([-tg[:,1],tg[:,0]],1) # left of travel; ground run to the nose -> up = inside
    print('belt points',m,'length',s[-1],'check inside up',nr[0])
    V=[];F=[];U=[];x0,x1=1.044,1.682
    OUTo,INo=-.046,.030
    # corner: (x,offset); 4 strips with their own vertices (hard edges)
    strips=[((x1,OUTo),(x0,OUTo),.498,.002),((x0,INo),(x1,INo),.502,.998),((x1,INo),(x1,OUTo),.47,.498),((x0,OUTo),(x0,INo),.002,.03)]
    for a,b,ua,ub in strips:
        base=len(V)
        for j in range(m+1):
            for (x,of) in(a,b):p=pts[j]+nr[j]*of;V.append((sgn*x,p[0],p[1]))
        for j in range(m):
            q=[base+2*j,base+2*j+1,base+2*j+3,base+2*j+2]
            v0,v1=ss[j]/s[-1]*118,ss[j+1]/s[-1]*118
            uvq=[(ua,1-v0),(ub,1-v0),(ub,1-v1),(ua,1-v1)]
            if sgn>0:q=q;uvq=uvq
            else:q=q[::-1];uvq=uvq[::-1]
            F.append(q);U+=uvq
    me=bpy.data.meshes.new('track');me.from_pydata(V,[],F);u=me.uv_layers.new(name='UVMap');
    for l,uv in zip(u.data,U):l.uv=uv
    o=bpy.data.objects.new('track_'+('R' if sgn>0 else 'L'),me);bpy.context.collection.objects.link(o)
    for p in me.polygons:p.use_smooth=True
    # outward check: first face of the outside strip must look down on the ground run
    me.update();print(o.name,'normals',[tuple(round(a,2) for a in me.polygons[k*m].normal) for k in range(4)])
    tris(o);me.materials.append(trk);return o
def broken():
    # T7: the left track after the mine - torn at the front: the lower run lies flat on the snow ahead of the wheels, the
    # upper run hangs down in front of the first return roller. Open line, metres (y = nose, z = up, link centres).
    c=np.load(WORK+'/belt.npy').copy();c[:,0]*=-1
    a=np.unwrap(np.arctan2(c[:,1]-.75,c[:,0]));o=np.argsort(np.arctan2(c[:,1]-.75,c[:,0]));c=c[o]  # by angle round the middle
    rear=c[(c[:,0]<-2.9)]
    up=[p for p in c if p[1]>1.0 and -2.9<=p[0]<=2.75];up.sort(key=lambda p:p[0])
    rear=sorted(rear.tolist(),key=lambda p:np.arctan2(p[1]-.75,-(p[0]+2.9)))   # low -> round the sprocket -> high
    ground=[(3.25,.05),(2.9,.046),(0,.046),(-2.8,.046)]
    hang=[(2.95,1.27),(3.10,1.16),(3.19,1.00),(3.23,.80),(3.22,.58),(3.16,.40),(3.05,.27)]
    from shapely.geometry import LineString
    pts=np.array(LineString([*ground,*[tuple(p) for p in rear],*[tuple(p) for p in up],*hang]).simplify(.006).coords)
    d=np.diff(pts,axis=0);s=np.r_[0,np.cumsum(np.linalg.norm(d,axis=1))];m=len(pts)-1
    t=np.vstack([d[:1],d[1:]/np.linalg.norm(d[1:],axis=1)[:,None]+d[:-1]/np.linalg.norm(d[:-1],axis=1)[:,None],d[-1:]]);t/=np.linalg.norm(t,axis=1)[:,None]
    nr=np.stack([t[:,1],-t[:,0]],1)  # ground run goes to the rear here: up = inside
    V=[];F=[];U=[];x0,x1=1.044,1.682
    for (xa,oa),(xb,ob),ua,ub in [((x0,-.046),(x1,-.046),.002,.498),((x1,.03),(x0,.03),.998,.502),((x1,-.046),(x1,.03),.498,.47),((x0,.03),(x0,-.046),.03,.002)]:
        base=len(V)
        for j in range(m+1):
            for x,of in((xa,oa),(xb,ob)):p=pts[j]+nr[j]*of;V.append((-x,p[0],p[1]))
        for j in range(m):
            q=[base+2*j,base+2*j+1,base+2*j+3,base+2*j+2];v0,v1=s[j]/.155,s[j+1]/.155
            F.append(q[::-1]);U+=[(ua,v1),(ub,v1),(ub,v0),(ua,v0)]
    me=bpy.data.meshes.new('b');me.from_pydata(V,[],F);u=me.uv_layers.new(name='UVMap')
    for l,uv in zip(u.data,U):l.uv=uv
    for p in me.polygons:p.use_smooth=True
    me.update();o=bpy.data.objects.new('broken_track_L',me);bpy.context.collection.objects.link(o)
    print('broken: ground normal out',tuple(round(a,2) for a in me.polygons[3].normal),'outer side',tuple(round(a,2) for a in me.polygons[2*m+3].normal),'length',s[-1])
    tris(o);me.materials.append(trk);return o
def loose():
    # T7: the piece of track blown off by the mine; lies on the snow by itself (tank.gd puts it on the ground). Origin = its middle.
    L=np.linspace(0,3.1,15);bend=lambda t:np.array([(t-1.55),.046+.30*max(0,(t-2.3)/.8)**2+.10*max(0,(.45-t)/.45)**2,.30*np.sin((t-.4)*1.15)*(t>.4)])
    P=np.array([bend(t) for t in L]);V=[];F=[];U=[]
    for j,p in enumerate(P):
        a=P[min(j+1,len(P)-1)]-P[max(j-1,0)];f=np.array([a[2],a[0],a[1]]);f/=np.linalg.norm(f);r=np.cross(f,[0,0,1]);r/=np.linalg.norm(r);r=r+np.array([0,0,.10*np.sin(j*.9)]);u=np.cross(r,f);u/=np.linalg.norm(u)
        c=np.array([p[2],p[0],p[1]])
        for q in(c-r*.319-u*.04,c+r*.319-u*.04,c+r*.319+u*.04,c-r*.319+u*.04):V.append(tuple(q))
    n=len(P)
    for (a,b,ua,ub) in ((0,1,.002,.498),(1,2,.47,.498),(2,3,.998,.502),(3,0,.03,.002)):
        for j in range(n-1):
            q=[4*j+a,4*j+b,4*j+4+b,4*j+4+a];v0,v1=L[j]/.155,L[j+1]/.155
            F.append(q[::-1]);U+=[(ua,v1),(ub,v1),(ub,v0),(ua,v0)]
    F.append([0,1,2,3]);U+=[(.1,0),(.4,0),(.4,.5),(.1,.5)];F.append([4*n-1,4*n-2,4*n-3,4*n-4]);U+=[(.1,0),(.4,0),(.4,.5),(.1,.5)]
    me=bpy.data.meshes.new('lo');me.from_pydata(V,[],F);u=me.uv_layers.new(name='UVMap')
    for l,uv in zip(u.data,U):l.uv=uv
    me.update();o=bpy.data.objects.new('loose_track_L',me);bpy.context.collection.objects.link(o)
    print('loose: bottom',tuple(round(a,2) for a in me.polygons[5].normal),'top',tuple(round(a,2) for a in me.polygons[2*(n-1)+5].normal),'end',tuple(round(a,2) for a in me.polygons[-2].normal))
    tris(o);me.materials.append(trk);o.location=(-1.55,5.2,0);return o
parts=[side(1),side(-1),belt(1),belt(-1),broken(),loose()]
for k in('hull','turret','gun','turret2','gun2'):
    L[k].data.materials.append(body);parts.append(L[k])
for k in list(L):
    if k.startswith('w_'):bpy.data.objects.remove(L[k])
root=bpy.data.objects.new('smk',None);bpy.context.collection.objects.link(root);root.rotation_euler=(-math.pi/2,0,0)
T_=0
for o in parts:
    o.parent=root
    for a in o.data.color_attributes[:]:o.data.color_attributes.remove(a)
    print(o.name,ntris(o));T_+=ntris(o)
print('TOTAL',T_)
shutil.rmtree(OUT,ignore_errors=True);os.makedirs(OUT)
bpy.ops.export_scene.gltf(filepath=OUT+'/model.gltf',export_format='GLTF_SEPARATE',export_yup=False,export_apply=True,export_tangents=False,export_image_format='AUTO',export_texture_dir='textures',export_animations=False)
print(os.popen('ls -laR '+OUT).read())
