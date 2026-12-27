import os
WORK=os.environ.get('SMK_WORK','/tmp/smk')  # scratch folder; WORK/raw = the unzipped tank_smk_ww2.zip
import pickle,numpy as np
S=58.0
parts=pickle.load(open(WORK+'/parts.pkl','rb'))
def T(P):return np.stack([-(P[:,0]-0.0175)*S*-1*-1,(P[:,1]+0.0028)*S,-(P[:,2]+0.0542)*S],1) # godot: x right,y up,-z front (180deg about y)
# track links: centre per link
L=[];
for n,P,F in parts:
    if n.startswith('zveno'):
        Q=T(P);L.append(np.r_[Q.min(0),Q.max(0),Q.mean(0),len(F)])
L=np.array(L);print(len(L))
r=L[L[:,6]>0];l=L[L[:,6]<0];print(len(r),len(l),'x',r[:,0].min(),r[:,3].max(),set(L[:,9]))
# order by nearest neighbour
def order(a):
    c=a[:,[8,7]];i=int(np.argmin(c[:,1]+abs(c[:,0])*.01));o=[i];left=set(range(len(a)))-{i}
    while left:
        p=c[o[-1]];cand=list(left);d=np.linalg.norm(c[cand]-p,axis=1)
        if len(o)==1:d=np.where(c[cand][:,0]<p[0],d,9)
        j=cand[int(np.argmin(d))];o.append(j);left.remove(j)
    return a[o]
o=order(r);c=o[:,[8,7]];d=np.linalg.norm(np.roll(c,-1,0)-c,axis=1);print('pitch',d.min(),d.max(),d.sum())
np.save(WORK+'/belt.npy',c);print(np.round(c[::6],3).tolist())
for k in ['opornui_katok_body1','podderdgiv_katok_body1','podderdgiv_katok_body2','vedushie_koleso_body1','vedushie_koleso_body2','lenivec_body1','upor','balansir_body1',"os'",'krivoship','osnovanie','ochist','vint','opora']:
    for n,P,F in parts:
        if n.startswith(k):
            Q=T(P)
            if Q[:,0].mean()>0:
                a,b=Q.min(0),Q.max(0);print(k,'c',((a+b)/2).round(3),'size',(b-a).round(3))
                if k in('upor','balansir_body1',"os'"):break
def prof(k):
    for n,P,F in parts:
        Q=T(P)
        if n.startswith(k) and Q[:,0].mean()>0:
            a,b=Q.min(0),Q.max(0);cy,cz=(a[1]+b[1])/2,(a[2]+b[2])/2
            r=np.hypot(Q[:,1]-cy,Q[:,2]-cz);xs=np.linspace(a[0],b[0],19)
            print(k,[(round(xs[i],3),round(r[(Q[:,0]>=xs[i]-1e-4)&(Q[:,0]<=xs[i+1]+1e-4)].max(initial=0),3),round(r[(Q[:,0]>=xs[i]-1e-4)&(Q[:,0]<=xs[i+1]+1e-4)].min(initial=9),3)) for i in range(18)]);return
for k in['opornui_katok_body1','podderdgiv_katok_body1','podderdgiv_katok_body2','vedushie_koleso_body1','vedushie_koleso_body2','lenivec_body1']:prof(k)
for k in ['bachnia_45mm_body17','bachnia_76mm_body5','L-11_76mm_body2','20K_45mm_body1','DShK_12.7mm_body1','DShK_12.7mm_body3','DT_7.62mm_body2','DT_7.62mm_body1','korpus_body3','korpus_body9','krulia_right_body8']:
    for n,P,F in parts:
        if n==k:Q=T(P);print(k,Q.min(0).round(3),Q.max(0).round(3))
