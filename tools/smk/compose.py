import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
import numpy as np,cv2,sys
d=np.load(WORK+'/bake.npz');gid=d['gid'];names=list(d['names']);R=gid.shape[0];m=gid>0
n=d['no']*2-1;ln=d['lown']*2-1;pos=d['pos'];ao=d['ao'][...,0].copy();nt=d['nt'].copy();ID=d['id'];hit=d['hit']>.5
hit&=np.linalg.norm(nt*2-1,axis=-1)>.8
hit&=(nt[...,2]>.45)
miss=m&~hit
nt[miss]=(.5,.5,1);n[miss]=ln[miss];
if 1:  # ao of missed texels: neighbours
    w=(m&hit).astype('f');a=cv2.GaussianBlur(ao*w,(0,0),6);b=cv2.GaussianBlur(w,(0,0),6);ao[miss]=np.where(b[miss]>.02,a[miss]/np.maximum(b[miss],1e-4),.8)
rng=np.random.default_rng(1939)
def noise(p,f,seed):
    r=np.random.default_rng(seed).random((32,32,32),dtype='f');q=p*f;i=np.floor(q).astype(int);t=q-i;t=t*t*(3-2*t);o=0
    for dx in(0,1):
        for dy in(0,1):
            for dz in(0,1):
                w=(t[...,0] if dx else 1-t[...,0])*(t[...,1] if dy else 1-t[...,1])*(t[...,2] if dz else 1-t[...,2]);o=o+w*r[(i[...,0]+dx)%32,(i[...,1]+dy)%32,(i[...,2]+dz)%32]
    return o
P=pos[m]
_q,_=np.linalg.qr(np.random.default_rng(7).normal(size=(3,3)));_q=_q.astype('f')
def fbm(f,s,o):
    a=0;w=0;q=P
    for k in range(o):q=q@_q;a=a+noise(q,f*2.03**k,s+k)*.55**k;w+=.55**k
    return a/w
big=fbm(1.1,1,4);mid=fbm(6,11,5);fine=fbm(40,31,2)
ss=lambda a,b,x:np.clip((x-a)/(b-a),0,1)**2*(3-2*np.clip((x-a)/(b-a),0,1))
A=ao[m];N=n[m];idm=ID[m];g=gid[m];z=P[:,2]
paint=np.array([78,86,56])/255.;steel=np.array([62,62,64])/255.;grille=np.array([26,28,24])/255.
wheel=np.isin(g,[i+1 for i,k in enumerate(names) if k.startswith('w_')])
c=np.ones((len(P),3),'f')*paint
hitm=hit[m]
c[(idm[:,1]>.5)&(idm[:,0]<.5)&hitm]=steel;c[(idm[:,2]>.5)&hitm]=grille
# rear DT, tow hooks etc. have no original: gun metal for the thin barrel
c*= (.80+.40*big)[:,None]*(.93+.14*fine)[:,None]
# faded, slightly yellower patches
c=c*(1-.16*ss(.5,.8,mid)[:,None])+np.array([.44,.42,.30])*.16*ss(.5,.8,mid)[:,None]
# edge wear from the tangent normal (convex detail) - light scuffs on sharp rivet/edge pixels
tn=nt*2-1;k=np.zeros((R,R),'f');dx=cv2.Sobel(tn[...,0].astype('f'),cv2.CV_32F,1,0,ksize=3);dy=cv2.Sobel(tn[...,1].astype('f'),cv2.CV_32F,0,1,ksize=3)
in_=cv2.erode(m.astype('u1'),np.ones((5,5)))>0
cur=np.where(in_,dx-dy,0);wear=ss(.5,1.6,cur[m])*ss(.35,.6,mid)
c=c*(1-.45*wear[:,None])+np.array([.50,.51,.47])*.45*wear[:,None]
# frozen dirt low down, soot is left out
_low=(np.abs(N[:,0])>.85)&(np.abs(P[:,0])<1.03)&(np.abs(P[:,0])>.99)&(z<1.44)
_mid=np.where(_low,.5,mid)
dirt=ss(1.25,.55,z)*(.35+.5*_mid)*np.where(wheel,.9,1);c=c*(1-dirt[:,None]*.6)+np.array([.29,.25,.20])*dirt[:,None]*.6
c*=(.30+.70*np.clip(A,0,1)**1.1)[:,None]
# snow: lies on flat tops, thickest in corners (low AO) and patchy in the open; dusted on wheels
up=ss(.72,.97,N[:,2]);patch=ss(.34,.72,big*.6+mid*.4+(1-A)*.55-.02)
snow=up*(.10+.78*patch)
snow=np.where(wheel,ss(.62,.8,mid)*.55,snow)
snow=np.maximum(snow,ss(.74,.95,mid)*.0)
# packed snow thrown up on the lower hull / rear plate
snow=np.maximum(snow,ss(1.15,.6,z)*np.where(_low,.10+.12*big,ss(.48,.78,mid)*.42))
sc=np.array([.80,.84,.90])*(.72+.28*np.clip(A,0,1))[:,None]*(.94+.1*fine)[:,None]
c=c*(1-snow[:,None])+sc*snow[:,None]
alb=np.zeros((R,R,3),'f');alb[m]=np.clip(c,0,1)
nt[m]=(nt[m]-[.5,.5,1])*(1-.45*snow[:,None])+[.5,.5,1]
def dil(im,m,it=12):
    im=im.copy().astype('f');mm=m.copy()
    for _ in range(it):
        w=cv2.blur(mm.astype('f'),(3,3));b=cv2.blur(im*mm[...,None].astype('f'),(3,3));new=(~mm)&(w>0);im[new]=b[new]/w[new][:,None];mm|=new
    im[~mm]=im[m].mean(0);return im
alb=dil(alb,m);nt=dil(nt,m);
v=nt*2-1;v/=np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-4);nt=v*.5+.5
fl=lambda a:(np.clip(a,0,1)[::-1,:,::-1]*255+.5).astype('u1')
cv2.imwrite(WORK+'/smk_albedo.png',fl(alb));cv2.imwrite(WORK+'/smk_normal.png',fl(nt))
print('ok')
