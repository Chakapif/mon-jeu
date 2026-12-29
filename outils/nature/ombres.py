# ombres.py : pour chaque arbre, une silhouette pleine (tronc et branches en losanges), sans image ni
# transparence : elle ne sert qu'à faire l'ombre.
import os
import sys,pickle,numpy as np
from glb import ecrire
B=os.environ['NATURE_TRAVAIL']+'/'; O=B+'produits/'; R=pickle.load(open(B+'brouillons/maillages.pkl','rb'))
for n in ('sapin_vieux','sapin_fin','pin_vieux','pin_fin','mort_vieux','mort_fin'):
    s=R[n+'_leger']; P=s['P']; F=s['F']; V=[];T=[];k=0;tr=[];br=0
    large=.22 if n.startswith('mort') else .62   # part de la largeur du panneau que les aiguilles remplissent
    while k<len(F):
        a=F[k][0]
        if k+4<=len(F) and np.array_equal(F[k:k+4],[[a,a+2,a+1],[a+1,a+2,a+3],[a+2,a+4,a+3],[a+3,a+4,a+5]]):
            o,m,b=(P[a]+P[a+1])/2,(P[a+2]+P[a+3])/2,(P[a+4]+P[a+5])/2; c=(P[a+3]-P[a+2])/2*large; i=len(V); V+=[o,m-c,m+c,b]; T+=[[i,i+1,i+2],[i+1,i+3,i+2]]; br+=1; k+=4
        elif k+2<=len(F) and np.array_equal(F[k:k+2],[[a,a+2,a+1],[a+1,a+2,a+3]]) and br: k+=2
        else: tr.append(F[k]); k+=1
    u=np.unique(np.array(tr)); d={x:i+len(V) for i,x in enumerate(u)}; V=np.array(V+[P[x] for x in u]); T=np.array(T+[[d[x] for x in f] for f in tr])
    z=np.zeros((len(V),3)); z[:,1]=1; ecrire(O+n+'_ombre.glb',[dict(P=V,N=z,UV=np.zeros((len(V),2)),C=np.ones((len(V),4)),F=T,nom='ombre')],n+'_ombre'); print(n,'branches',br,'tronc',len(tr),'total',len(T),'haut %.2f / %.2f'%(V[:,1].max(),P[:,1].max()))
