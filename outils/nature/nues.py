# branches nues (sans aiguilles) : pour les arbres morts et les moignons. Même dessin que cuire.py, matière « bark » et « dead_branches »
import os
import sys,json,numpy as np
from lire import Gltf
from PIL import Image
from scipy.spatial import cKDTree
B=os.environ['NATURE_TRAVAIL']+'/'; S=B+'brouillons/'; rng=np.random.default_rng(1); im={}; inf=[]; D=150; SS=2
for n,i,nb in (('fir_tree_01',0,3),('pine_tree_01',0,4)):
    g=Gltf(n); z=np.load(S+f'seg_{n}_{i}.npz'); q,lab,R,C=z['q'],z['lab'],z['R'],z['C']; axe=lambda y: C[np.clip((np.asarray(y)/.5).astype(int),0,len(C)-1)][:,:2]
    P,U,N,F=g.maille(i,'_bark'); t=np.asarray(Image.open(B+f'sources/{n}/textures/{n}_bark_diff_1k.jpg').convert('RGB'),np.float32)/255
    att=np.where((R[:,8]<.35)&(R[:,9]>1.4))[0]; maitre=np.full(len(R),-1); maitre[att]=att
    for _ in range(5):
        ok=np.isin(lab,np.where(maitre>=0)[0]); tr=cKDTree(q[ok]); l2=lab[ok]; re=np.where(maitre<0)[0]
        if not len(re): break
        d,j=tr.query(R[re,2:5]); p=d<.25; maitre[re[p]]=maitre[l2[j[p]]]
    pr=maitre[lab[cKDTree(q).query(P)[1]]][F[:,0]]; sc=sorted(att,key=lambda k:-(pr==k).sum())[:nb*2:2]
    for k in sc:
        f=F[pr==k]; V=P[f]; UV=U[f]; NN=N[f]; ar=np.linalg.norm(np.cross(V[:,1]-V[:,0],V[:,2]-V[:,0]),axis=1); ix=rng.choice(len(f),900000,p=ar/ar.sum()); w=rng.random((len(ix),2)); w[w.sum(1)>1]=1-w[w.sum(1)>1]; w=np.c_[1-w.sum(1),w][:,:,None]
        x=(V[ix]*w).sum(1); u=(UV[ix]*w).sum(1)%1; nn=(NN[ix]*w).sum(1); c=t[(u[:,1]*1023).astype(int),(u[:,0]*1023).astype(int)]; o=R[k,2:5]; b=R[k,5:8]; v=(b-o)*[1,0,1]; e=v/np.linalg.norm(v); sd=np.array([-e[2],0,e[0]]); up=np.array([0,1.,0]); pe=(b-o)[1]/np.linalg.norm(v); ax=(e+pe*up)/np.hypot(1,pe); no=(up-pe*e)/np.hypot(1,pe); X,Y,Z=(x-o)@ax,(x-o)@sd,(x-o)@no; r={}
        for vue,(a1,a2,a3) in dict(plat=(X,Y,Z),cote=(X,Z,-Y)).items():
            L=np.percentile(X,99.8); l=2*max(np.percentile(np.abs(a2),99.7),.12); W,H=int(L*D*SS),int(l*D*SS); xx=(a1*D*SS).astype(int); yy=(H/2-a2*D*SS).astype(int); m=(xx>=0)&(xx<W)&(yy>=0)&(yy<H); oo=np.argsort(a3[m],kind='stable'); fl=(yy[m]*W+xx[m])[oo]; img=np.zeros((H*W,4),np.float32); lu=.72+.28*np.clip(nn[m]@(no if vue=='plat' else sd),-1,1); img[fl,:3]=(c[m]*lu[:,None])[oo]; img[fl,3]=1; A=img.reshape(H,W,4)[:H//SS*SS,:W//SS*SS].reshape(H//SS,SS,W//SS,SS,4); al=A[...,3].mean((1,3)); co=(A[...,:3]*A[...,3:]).sum((1,3))/np.maximum(A[...,3:].sum((1,3)),1e-6); im[f'{len(inf)}_{vue}']=(np.dstack([co,al])*255).astype(np.uint8); r[vue]=[float(L),float(l)]
        inf.append(r)
np.savez_compressed(S+'branches_nues.npz',**im); json.dump(inf,open(S+'branches_nues.json','w')); print(inf)
