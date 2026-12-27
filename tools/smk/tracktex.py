import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
import cv2,numpy as np
o,i=[cv2.imread(WORK+f'/trk_{k}.png',-1).astype('f')/255 for k in('out','inn')]
def link(a):  # one link of the two, 256x128, y up = towards the nose for a belt laid on the ground
    h=a.shape[0];a=a[h//4:h//4+h//2];return cv2.resize(a,(256,128),interpolation=cv2.INTER_AREA)
rng=np.random.default_rng(3)
def col(a,seed):
    g=a[...,0]/max(a[...,0].max(),1e-3);al=a[...,3:];ed=np.clip((g-cv2.GaussianBlur(g,(0,0),4))*6,-.5,1)
    n=cv2.GaussianBlur(np.random.default_rng(seed).random(g.shape).astype('f'),(0,0),3);n=(n-n.mean())/n.std()*.05
    v=.20*(.35+.65*g**2.2)*(1+n)+ed*.10
    c=np.stack([v*.92,v*.98,v*1.05],-1);return c*al
t=np.hstack([col(link(o),1),col(link(i)[::-1],2)]);cv2.imwrite(WORK+'/smk_track.png',(np.clip(t,0,1)*255).astype('u1'))
