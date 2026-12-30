#!/usr/bin/env python3
# tete_posee.py modele.glb tete.npz sortie.glb : remplace la tête allégée (visage, capuche, yeux) par celle du modèle d'origine : même place, même image, sans déchirure. Sous 1,70 m, la peau est cachée par l'armure et reste la nôtre (poings fermés).
import sys; from tete_origine import *; from scipy.spatial import cKDTree; from glbmat import ecrire; from elaguer import elaguer
j,B,p,sk,H,A,F,X=corps(sys.argv[1]); B=bytearray(B); z=np.load(sys.argv[2]); P,U,G=z['P'].astype(float),z['U'].astype(float),z['F'].astype(int); T=A['TEXCOORD_0']
d,k=cKDTree(U).query(T); ok=(d<1e-5)&(X[:,1]>1.80); s,R,t=similitude(P[k[ok]],X[ok])
for _ in range(12): e=np.linalg.norm(s*P[k[ok]]@R.T+t-X[ok],axis=1); g=e<max(np.median(e)*3,1e-5); s,R,t=similitude(P[k[ok]][g],X[ok][g])
Q=s*P@R.T+t; w,GW=souder(Q,G,1e-5); c=ilots(GW,w.max()+1); ct=c[GW[:,0]]; haut=np.full(c.max()+1,-1e9); np.maximum.at(haut,ct,Q[G][:,:,1].max(1)); G=G[(haut[ct]>2.03)&(Q[G][:,:,1]>1.70).all(1)]; u,r=np.unique(G,return_inverse=True); Q,U,G=Q[u],U[u],r.reshape(-1,3)
# les triangles à retirer : ceux dont les trois points sont des points de cette tête
d,k=cKDTree(np.c_[Q,U]).query(np.c_[X,T]); tete=d<2e-5; ote=(tete[F]&(X[F][:,:,1]>1.70)).all(1); print('retirés',ote.sum(),'posés',len(G),'; tête allégée de y =',X[F[ote]][:,:,1].min().round(3),'; d\'origine de y =',Q[:,1].min().round(3))
v,i=np.unique(F[ote]),None; V=X[v]; dd,kk=cKDTree(V).query(Q,k=3); poids=1/(dd+1e-6); poids/=poids.sum(1,keepdims=True); nj=len(sk['joints']); W=np.zeros((len(X),nj)); np.add.at(W,(np.repeat(np.arange(len(X)),4),A['JOINTS_0'].astype(int).ravel()),A['WEIGHTS_0'].ravel()); WQ=(W[v][kk]*poids[:,:,None]).sum(1); print('os',[(o,round(float(x),1)) for o,x in enumerate(WQ.sum(0)) if x>1])
# l'original a des esquilles aux narines : seuls les points qui dépassent de leurs voisins sont ramenés
w,GW=souder(Q,G,2e-4); m_=w.max()+1; C=np.zeros((m_,3)); np.add.at(C,w,Q); C/=np.bincount(w)[:,None]; E=np.unique(np.sort(np.concatenate([GW[:,[0,1]],GW[:,[1,2]],GW[:,[2,0]]]),1),axis=0); E=E[E[:,0]!=E[:,1]]; dg=np.bincount(E.ravel(),minlength=m_).clip(1)[:,None]; C0=C.copy()
zone=np.clip(3*(1-np.linalg.norm((C-[0,2.016,.112])/[.040,.024,.034],axis=1)),0,1)
for z in range(40):
    Y=np.zeros_like(C); np.add.at(Y,E[:,0],C[E[:,1]]); np.add.at(Y,E[:,1],C[E[:,0]]); L_=Y/dg-C; C+=(.5*zone*np.clip(np.linalg.norm(L_,axis=1)/.0012-.35,0,1))[:,None]*L_
b_=np.linalg.norm(C-C0,axis=1); print('narines :',(b_>1e-4).sum(),'points ramenés, au plus',(b_.max()*1000).round(1),'mm'); Q=Q+(C-C0)[w]; g_=np.linalg.norm(np.cross(Q[G[:,1]]-Q[G[:,0]],Q[G[:,2]]-Q[G[:,0]]),axis=1)>1e-10; G=G[g_]
w,GW=souder(Q,G,1e-5); fn=np.cross(Q[G[:,1]]-Q[G[:,0]],Q[G[:,2]]-Q[G[:,0]]); S=np.zeros((w.max()+1,3)); [np.add.at(S,GW[:,a],fn) for a in range(3)]; NQ=S[w]; NQ/=np.linalg.norm(NQ,axis=1,keepdims=True)+1e-15; NQ=NQ@H[:3,:3]; NQ/=np.linalg.norm(NQ,axis=1,keepdims=True)+1e-15
o=np.argsort(-WQ,1)[:,:4]; q=np.take_along_axis(WQ,o,1); q/=q.sum(1,keepdims=True); PQ=(np.c_[Q,np.ones(len(Q))]@np.linalg.inv(H).T)[:,:3]; n0=len(X); F=np.r_[F[~ote],G+n0]
N=dict(POSITION=np.r_[A['POSITION'],PQ],NORMAL=np.r_[A['NORMAL'],NQ],TEXCOORD_0=np.r_[T,U],JOINTS_0=np.r_[A['JOINTS_0'].astype(int),o],WEIGHTS_0=np.r_[A['WEIGHTS_0'],q]); u,r=np.unique(F,return_inverse=True); F=r.reshape(-1,3)
def aj(M,ty,ct,cible=34962,mm=False):
    M=np.ascontiguousarray(M); B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=M.nbytes,target=cible)); B.extend(M.tobytes()); q=dict(bufferView=len(j['bufferViews'])-1,componentType=ct,count=len(M),type=ty); mm and q.update(min=M.min(0).tolist(),max=M.max(0).tolist()); j['accessors'].append(q); return len(j['accessors'])-1
p['attributes']={a:aj(M[u].astype('<u2' if a=='JOINTS_0' else '<f4'),dict(POSITION='VEC3',NORMAL='VEC3',TEXCOORD_0='VEC2').get(a,'VEC4'),5123 if a=='JOINTS_0' else 5126,mm=a=='POSITION') for a,M in N.items()}; p['indices']=aj(F.astype('<u4').reshape(-1,1),'SCALAR',5125,34963); print('corps',len(F),'triangles'); j,B=elaguer(j,B); ecrire(sys.argv[3],j,B)
