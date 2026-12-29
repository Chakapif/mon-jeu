# segmenter.py essence indice : range les branches d'un arbre Poly Haven (une par grosse branche)
import os
import sys,numpy as np
from lire import Gltf
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
n,i=sys.argv[1],int(sys.argv[2]); g=Gltf(n); S=os.environ['NATURE_TRAVAIL']+'/'+'brouillons/'
P,U,Nn,F=g.maille(i,'_bark'); 
# soude les sommets doublés (coutures) avant de chercher les morceaux
q,inv=np.unique(np.round(P,4),axis=0,return_inverse=True); f=inv[F]
nc,lab=connected_components(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(q),len(q))),directed=False)
print('morceaux de branche',nc)
tr=g.maille(i,'_trunk')[0]
def axe(y):
    # centre du tronc à la hauteur y
    b=np.clip((np.asarray(y)/0.5).astype(int),0,len(C)-1); return C[b]
C=[]; H=np.arange(0,tr[:,1].max()+.5,.5)
for h in H:
    m=np.abs(tr[:,1]-h)<.4; C.append(np.r_[tr[m][:,[0,2]].mean(0),np.hypot(*(tr[m][:,[0,2]]-tr[m][:,[0,2]].mean(0)).T).mean()] if m.sum()>5 else (C[-1] if C else [0,0,.2]))
C=np.array(C); print('tronc (hauteur, rayon)',[(round(h,1),round(c[2],3)) for h,c in zip(H,C)][::4])
R=[]
for k in range(nc):
    p=q[lab==k]; r=np.hypot(p[:,0]-axe(p[:,1])[:,0],p[:,2]-axe(p[:,1])[:,1]); a=p[r.argmin()]; b=p[r.argmax()]; R.append((k,len(p),*a,*b,r.min(),r.max()))
R=np.array(R); print('attachés au tronc (<0.35)',(R[:,8]<.35).sum(),'longueurs',np.round(np.percentile(R[:,9],[10,50,90]),2))
np.savez(S+f'seg_{n}_{i}.npz',q=q,lab=lab,R=R,C=C,H=H)
