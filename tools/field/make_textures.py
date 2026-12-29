"""F1: the pictures of the battlefield (stones, plants, wire) - drawn by this script, no photo is used.
    pip install numpy opencv-python;  python3 tools/field/make_textures.py
Writes assets/textures/field_stone.png (512, repeats), field_plants.png (1024, four plants: bush, dry grass,
second bush, pine branch) and field_wire.png (512 x 128)."""
import os
import numpy as np, cv2
rng=np.random.default_rng(7)
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','assets','textures','')
def noise(n,beta,seed,lo=1):
    r=np.random.default_rng(seed); f=np.fft.fftfreq(n)*n
    fx,fy=np.meshgrid(f,f); k=np.hypot(fx,fy); k[0,0]=1
    a=k**(-beta/2); a[k<lo]=0
    s=np.fft.ifft2(a*np.exp(2j*np.pi*r.random((n,n)))).real
    return (s-s.mean())/s.std()
# granite (tileable 512): grey, faint warm, dark mica specks, lichen
n=512
g=0.47+0.045*noise(n,2.2,1)+0.03*noise(n,1.0,2,8)
sp=noise(n,0.6,3,30); g-=0.13*np.clip(sp-1.3,0,1); g+=0.08*np.clip(-sp-1.5,0,1)
cr=np.abs(noise(n,2.6,5,2)); g-=0.10*np.exp(-(cr/0.035)**2)
li=np.clip(noise(n,2.0,9,4)-1.0,0,1)
rgb=np.stack([g*1.03,g*1.0,g*0.965],-1)
rgb=rgb*(1-0.35*li[...,None])+np.array([.36,.37,.33])*0.35*li[...,None]
cv2.imwrite(OUT+'field_stone.png',(np.clip(rgb[...,::-1],0,1)*255).astype(np.uint8))
# foliage atlas 1024x1024, 4x supersample cell 512
S=4; C=512
def canvas(): return np.zeros((C*S,C*S,4),np.float32)
def line(im,p,q,w,col):
    m=im[...,3].copy()
    c=tuple(float(x) for x in col)+(1.0,)
    cv2.line(im,(int(p[0]*S),int(p[1]*S)),(int(q[0]*S),int(q[1]*S)),c,max(1,int(w*S)),cv2.LINE_8)
def twig(im,p,ang,L,w,d,col,spread=0.5,droop=0.0):
    k=5; x,y=p
    for i in range(k):
        ang+=rng.normal(0,0.09)+droop
        q=(x+np.cos(ang)*L/k,y-np.sin(ang)*L/k)
        c=np.array(col)*(0.8+0.4*rng.random())
        line(im,(x,y),q,w*(1-0.12*i),c); x,y=q
        if d>0 and i>0 and rng.random()<0.85:
            twig(im,(x,y),ang+rng.choice([-1,1])*rng.uniform(.3,.8)*spread*1.6,L*rng.uniform(.35,.6),w*.6,d-1,col,spread,droop)
bark=(0.17,0.14,0.115)
brush=canvas()
for i in range(15):
    twig(brush,(256+rng.normal(0,34),510),np.pi/2+rng.normal(0,.33),rng.uniform(260,480),4.2,2,np.array(bark)*rng.uniform(.8,1.5))
grass=canvas()
for i in range(190):
    x=256+rng.normal(0,40); L=rng.uniform(110,400); a=np.pi/2+rng.normal(0,.42)-(x-256)/150
    col=np.array([(0.40,0.31,0.19),(0.27,0.21,0.14),(0.20,0.15,0.13)][rng.integers(3)])*rng.uniform(.75,1.2)
    twig(grass,(x,511),a,L,3.2,0,col,droop=0.05*np.sign(256-x)*-1)
    if rng.random()<.35: twig(grass,(x,511),a,L*.7,3.0,1,np.array((0.2,0.15,0.13)),0.4)
def needles(im,x,y,ang,L,n,col):
    for i in range(n):
        t=rng.random(); px=x+np.cos(ang)*L*t; py=y-np.sin(ang)*L*t
        a=ang+rng.choice([-1,1])*rng.uniform(.4,1.1); l=rng.uniform(12,24)
        line(im,(px,py),(px+np.cos(a)*l,py-np.sin(a)*l),2.6,np.array(col)*rng.uniform(.6,1.35))
gr=(0.115,0.155,0.095)
bush2=canvas()
for i in range(9):
    twig(bush2,(256+rng.normal(0,22),510),np.pi/2+rng.normal(0,.42),rng.uniform(230,420),4.6,2,np.array(bark)*rng.uniform(.8,1.4),0.7)
pine=canvas(); 
def pb(x,y,a,L,d):
    q=(x+np.cos(a)*L,y-np.sin(a)*L); line(pine,(x,y),q,3+3*d,np.array(bark)*1.25)
    for i in range(3 if d else 0):
        t=rng.uniform(.35,1); pb(x+np.cos(a)*L*t,y-np.sin(a)*L*t,a+rng.uniform(-.9,.9),L*rng.uniform(.35,.55),d-1)
    if d<2: needles(pine,x+np.cos(a)*L*.45,y-np.sin(a)*L*.45,a,L*.6,75,np.array(gr)*1.05)
for a in (-.05,.25,.55): pb(8,330,a,330,2)
cells=[brush,grass,bush2,pine]
atl=np.zeros((1024,1024,4),np.float32)
for i,c in enumerate(cells):
    s=c.reshape(C,S,C,S,4).mean((1,3)); a=s[...,3:4]
    rgbp=np.where(a>0.01,s[...,:3]/np.maximum(a,.01),0)
    # bleed
    fill=rgbp.copy(); w=(a>0.01).astype(np.float32)
    bl=cv2.GaussianBlur(rgbp*w,(0,0),12)/np.maximum(cv2.GaussianBlur(w[...,0],(0,0),12)[...,None],1e-3)
    fill=np.where(a>0.01,rgbp,bl)
    r,cx=divmod(i,2); atl[r*C:(r+1)*C,cx*C:(cx+1)*C]=np.concatenate([fill,np.clip(a*1.5,0,1)],-1)
cv2.imwrite(OUT+'field_plants.png',(np.clip(atl[...,[2,1,0,3]],0,1)*255).astype(np.uint8))
# wire: 512x128, 4 strands + barbs + diagonals
W=np.zeros((128*4,512*4,4),np.float32)
def l2(p,q,w,c): cv2.line(W,(int(p[0]*4),int(p[1]*4)),(int(q[0]*4),int(q[1]*4)),(c,c*.93,c*.86,1.),w)
for y0,sag in ((10,8),(42,5),(74,9),(106,6)):
    pts=[(x,y0+sag*np.sin(np.pi*x/512)+rng.normal(0,.5)) for x in range(0,513,16)]
    for a,b in zip(pts,pts[1:]): l2(a,b,5,.20)
    for x in range(10,512,26):
        y=y0+sag*np.sin(np.pi*x/512); l2((x-1.5,y-3),(x+1.5,y+3),3,.2)
l2((0,8),(512,112),4,.18); l2((0,112),(512,8),4,.18)
s=W.reshape(128,4,512,4,4).mean((1,3)); s[...,:3]=(.21,.19,.18); s[...,3]=np.clip(s[...,3]*1.6,0,1)
cv2.imwrite(OUT+'field_wire.png',(s[...,[2,1,0,3]]*255).astype(np.uint8))
