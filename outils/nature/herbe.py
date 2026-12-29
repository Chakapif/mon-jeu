# herbe.py : touffes d'herbe vues de côté (4 par image), fougère, et rochers ramenés à la taille des anciens
import os
import sys,json,struct,numpy as np
from lire import Gltf
from glb import ecrire
from PIL import Image
from scipy.ndimage import distance_transform_edt
B=os.environ['NATURE_TRAVAIL']+'/'; O=B+'produits/'
def img(p,m='RGB'): return np.asarray(Image.open(B+'sources/'+p).convert(m),np.float32)/255
def touffes(nom,plans,graine):
    rng=np.random.default_rng(graine); L=512; SS=2; toile=np.zeros((L,L*4,4),np.float32)
    for c,(larg,liste) in enumerate(plans):   # liste : (essence, modèles, couleur, échelle, nombre)
        N=L*SS; im=np.zeros((N*N,4),np.float32); D=N/1.0; pts=[]
        for ess,mods,coul,ech,nb in liste:
            g=Gltf(ess); al=img(f'{ess}/alpha/Alpha.png','L'); di=img(coul); H=al.shape[0]
            for _ in range(nb):
                P,U,Nn,F=g.maille(int(rng.choice(mods)),''); F=np.asarray(F); a=rng.random()*6.28; e=ech*rng.uniform(.75,1.2); R=np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]]); Q=P@R.T*e; x0=rng.normal(0,larg*.21); Q[:,0]+=Q[:,1]*(x0*.55+rng.normal(0,.12)); Q=Q+[x0,.0,rng.normal(0,.12)]
                k=int(np.clip(260000/len(F),20,3000)); V=Q[F]; W=U[F]
                w=rng.random((len(F),k,2)); m=w.sum(2)>1; w[m]=1-w[m]; w=np.dstack([1-w.sum(2),w]); p=np.einsum('fkv,fvd->fkd',w,V).reshape(-1,3); u=np.einsum('fkv,fvd->fkd',w,W).reshape(-1,2)%1
                ok=al[(u[:,1]*(H-1)).astype(int),(u[:,0]*(H-1)).astype(int)]>.4; p,u=p[ok],u[ok]; s=di.shape[0]; col=di[(u[:,1]*(s-1)).astype(int),(u[:,0]*(s-1)).astype(int)]; h=np.clip(p[:,1]/(.32*ech/1.5+.05),0,1); pts.append((p,col*(.30+.70*h)[:,None]*(.8+.2*np.clip(p[:,2]/.15,-1,1))[:,None]))
        p=np.concatenate([q[0] for q in pts]); col=np.concatenate([q[1] for q in pts]); ix=((p[:,0]+.5)*D).astype(int); iy=(N-1-(p[:,1]+.01)*D/.62).astype(int); ok=(ix>=0)&(ix<N)&(iy>=0)&(iy<N); o=np.argsort(p[ok,2],kind='stable'); fl=(iy[ok]*N+ix[ok])[o]; im[fl,:3]=col[ok][o]; im[fl,3]=1; A=im.reshape(L,SS,L,SS,4); a=A[...,3].mean((1,3)); co=(A[...,:3]*A[...,3:]).sum((1,3))/np.maximum(A[...,3:].sum((1,3)),1e-6); ok=a>.2; i=distance_transform_edt(~ok,return_distances=False,return_indices=True); toile[:,c*L:(c+1)*L,:3]=co[i[0],i[1]]; a=np.clip(a*1.5,0,1); a[:, :3]=0; a[:,-3:]=0; a[:3]=0; toile[:,c*L:(c+1)*L,3]=a
        print(nom,c,'couverture %.2f'%(a>.5).mean())
    Image.fromarray((toile*255).astype(np.uint8)).resize((1024,256),Image.LANCZOS).save(O+nom+'.png')
v1='grass_medium_01/textures/grass_medium_01_diff_2k.jpg'; d1='grass_medium_01/alpha/dry_diff.png'; d2='grass_medium_02/alpha/dry_diff.png'
import glob; v2=[p.split('sources/')[1] for p in glob.glob(B+'sources/grass_medium_02/textures/*diff*')][0]
if 'suite' not in sys.argv: touffes('herbe_a',[(.9,[('grass_medium_01',[3,4,5,8],v1,1.35,14),('grass_medium_02',[2,3],v2,1.2,5)]),(.8,[('grass_medium_02',[3,4],v2,1.25,8),('grass_medium_01',[3,4],v1,1.5,8)]),(1.,[('grass_medium_01',[1,9,10],v1,1.5,7)]),(.7,[('grass_medium_01',[3,4,5],d1,1.6,9),('grass_medium_01',[4],v1,1.5,6)])],5)
if 'suite' not in sys.argv: touffes('herbe_b',[(.9,[('grass_medium_01',[3,4,5],d1,1.55,17),('grass_medium_02',[3,4],d2,1.25,4)]),(.8,[('grass_medium_02',[3,4],d2,1.35,11)]),(1.,[('grass_medium_01',[1,8,9],d1,1.6,8)]),(.7,[('grass_medium_01',[3,4,5],d1,1.75,10),('grass_medium_01',[4],v1,1.5,5)])],9)
