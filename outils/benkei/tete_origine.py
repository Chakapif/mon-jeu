#!/usr/bin/env python3
# tete_origine.py modele.glb tete.npz : retrouve la place de la tête d'origine (avant allégement) dans notre modèle, par l'image (mêmes UV).
import sys,os; A_=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[A_,os.path.dirname(A_)]; import numpy as np
from glbmat import lire; from au_sol import acc; from transposer import repos; from scipy.spatial import cKDTree; from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
def corps(f):
    j,B=lire(f); N=j['nodes']; i=max((k for k,n in enumerate(N) if 'skin' in n),key=lambda k:sum(j['accessors'][p['indices']]['count'] for p in j['meshes'][N[k]['mesh']]['primitives'])); p=j['meshes'][N[i]['mesh']]['primitives'][0]; sk=j['skins'][N[i]['skin']]; H=repos(j,B)[sk['joints'][0]]@acc(j,B,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)[0]
    A={k:acc(j,B,v).astype(float) for k,v in p['attributes'].items()}; F=acc(j,B,p['indices']).reshape(-1,3).astype(int); X=(np.c_[A['POSITION'],np.ones(len(A['POSITION']))]@H.T)[:,:3]; return j,B,p,sk,H,A,F,X
def similitude(a,b):  # b ~ s R a + t
    ma,mb=a.mean(0),b.mean(0); U,D,V=np.linalg.svd((b-mb).T@(a-ma)); S=np.diag([1,1,np.sign(np.linalg.det(U@V))]); R=U@S@V; s=np.trace(np.diag(D)@S)/((a-ma)**2).sum(); return s,R,mb-s*R@ma
def ilots(F,n): return cc(coo_matrix((np.ones(len(F)*2),(F[:,[0,1]].ravel(),F[:,[1,2]].ravel())),shape=(n,n)),directed=False)[1]
def souder(P,F,tol=1e-6): u=np.unique((P/tol).round(),axis=0,return_inverse=True)[1].ravel(); return u,u[F]
if __name__=='__main__':
    j,B,p,sk,H,A,F,X=corps(sys.argv[1]); z=np.load(sys.argv[2]); P,U,G=z['P'].astype(float),z['U'].astype(float),z['F'].astype(int); print('origine',len(G),'triangles ; boîte',z['boite'].round(3).tolist()); T=A['TEXCOORD_0']; haut=np.nonzero(X[:,1]>1.80)[0]; d,k=cKDTree(U).query(T[haut]); ok=d<1e-5; print('mêmes UV',ok.sum(),'sur',len(haut)); a,b=P[k[ok]],X[haut[ok]]
    g=np.ones(len(a),bool)
    for _ in range(12): s,R,t=similitude(a[g],b[g]); e=np.linalg.norm(s*a@R.T+t-b,axis=1); g=e<max(np.median(e)*3,1e-5)
    print('échelle',s,'écart médian',np.median(e),'à 90 %',np.percentile(e,90),'gardés',g.sum()); print('R',R.round(4).tolist())
    Q=s*P@R.T+t; w,GW=souder(Q,G,1e-5); c=ilots(GW,w.max()+1)
    for i in np.argsort(-np.bincount(c[GW[:,0]]))[:12]:
        m=c[GW[:,0]]==i; q=Q[np.unique(G[m])]; m.any() and print('îlot',i,m.sum(),q.min(0).round(3),q.max(0).round(3))
    E=np.sort(np.concatenate([GW[:,[0,1]],GW[:,[1,2]],GW[:,[2,0]]]),1); _,n=np.unique(E,axis=0,return_counts=True); print('bords ouverts',(n==1).sum(),'sur',len(n))
