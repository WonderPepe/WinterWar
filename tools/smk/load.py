import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
GAME=os.environ.get('GAME_DIR',os.getcwd())
import json,numpy as np,pickle
R=WORK+'/raw/'
g=json.load(open(R+'scene.gltf'));buf=open(R+'scene.bin','rb').read()
CT={5126:np.float32,5125:np.uint32,5123:np.uint16}
def acc(i):
    a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];n={'SCALAR':1,'VEC3':3,'VEC4':4,'VEC2':2}[a['type']];dt=CT[a['componentType']]
    off=v.get('byteOffset',0)+a.get('byteOffset',0);st=v.get('byteStride') or n*dt().nbytes
    raw=np.ndarray((a['count'],n),dt,buf,off,(st,dt().nbytes));return raw.copy()
def mat(n):
    if 'matrix' in n: return np.array(n['matrix']).reshape(4,4).T
    m=np.eye(4)
    if 'scale' in n: m[:3,:3]=np.diag(n['scale'])
    if 'rotation' in n:
        x,y,z,w=n['rotation'];Q=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]);m[:3,:3]=Q@m[:3,:3]
    if 'translation' in n: m[:3,3]=n['translation']
    return m
parts=[]
def walk(i,M):
    n=g['nodes'][i];M=M@mat(n)
    if 'mesh' in n:
        for p in g['meshes'][n['mesh']]['primitives']:
            P=acc(p['attributes']['POSITION'])@M[:3,:3].T+M[:3,3]
            F=acc(p['indices']).reshape(-1,3).astype(np.int64)
            if np.linalg.det(M[:3,:3])<0:F=F[:,::-1]
            parts.append((n['name'].replace('_material_0',''),P.astype(np.float64),F))
    for c in n.get('children',[]):walk(c,M)
for r in g['scenes'][0]['nodes']:walk(r,np.eye(4))
pickle.dump(parts,open(WORK+'/parts.pkl','wb'))
A=np.vstack([p[1].min(0) for p in parts]).min(0);B=np.vstack([p[1].max(0) for p in parts]).max(0)
print(A,B,B-A)
from collections import defaultdict
d=defaultdict(list)
for n,P,F in parts:d[n].append((len(F),P.min(0),P.max(0)))
for n,l in sorted(d.items(),key=lambda x:-sum(a[0] for a in x[1])):
    lo=np.min([a[1] for a in l],0);hi=np.max([a[2] for a in l],0)
    print(f"{n:34s} x{len(l):3d} tris {sum(a[0] for a in l):8d}",(lo*1000).round(1),(hi*1000).round(1))
