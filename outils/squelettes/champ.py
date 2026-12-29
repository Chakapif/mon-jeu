# champ.py : outils de forme. Un os = un nuage de points avec ses normales ; une forme = un champ de distances (négatif dedans) ; on en tire un seul maillage.
import numpy as np
from scipy.spatial import cKDTree
from scipy import ndimage as nd
def semer(V,T,pas,g):
    """Points répartis sur la surface (environ un tous les « pas »), et leur normale."""
    a,b,c=V[T[:,0]],V[T[:,1]],V[T[:,2]]; n=np.cross(b-a,c-a); s=np.linalg.norm(n,axis=1); n/=np.maximum(s,1e-9)[:,None]; k=np.maximum(1,np.ceil(s/2/(pas*pas))).astype(int); i=np.repeat(np.arange(len(T)),k); u=g.random((len(i),2)); m=u.sum(1)>1; u[m]=1-u[m]
    P=a[i]+u[:,:1]*(b-a)[i]+u[:,1:]*(c-a)[i]; N=np.zeros_like(V); [np.add.at(N,T[:,j],n*s[:,None]) for j in range(3)]; N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9); w=np.stack([1-u.sum(1),u[:,0],u[:,1]],1); Nn=sum(w[:,j:j+1]*N[T[i,j]] for j in range(3)); Nn/=np.maximum(np.linalg.norm(Nn,axis=1,keepdims=True),1e-9)
    return P.astype('f4'),(Nn*.6+n[i]*.4).astype('f4')
class Nuage:
    def __init__(s,P,N,L): s.P,s.N,s.L=P,N,L; s.t=cKDTree(P)
    def champ(s,X,loin,h=1.6,k=6):
        """distance signée (surface lissée), +loin au-delà ; et l'étiquette de l'os le plus proche."""
        d,i=s.t.query(X,k=k,distance_upper_bound=loin,workers=-1); ok=np.isfinite(d[:,0]); f=np.full(len(X),loin,'f4'); l=np.full(len(X),-1,'i2'); d,i=d[ok],i[ok]; x=X[ok]; f0=np.isfinite(d); i=np.where(f0,i,0); w=np.exp(-((d-d[:,:1])/h)**2)*f0; w/=w.sum(1,keepdims=True)
        e=((x[:,None]-s.P[i])*s.N[i]).sum(2); e=(w*e).sum(1); f[ok]=np.where(d[:,0]<2.5*h,e,np.sign(e)*d[:,0]); l[ok]=s.L[i[:,0]]; return f,l
_G={}
def bruit3(X,e,g):
    """Bruit lisse de 0 à 1 ; e : taille des taches (un nombre, ou un par axe) ; g : graine."""
    if g not in _G: r=np.random.default_rng(1000+g).random((32,32,32)).astype('f4'); _G[g]=r
    q=(np.asarray(X,'f4')/np.asarray(e,'f4'))+17.3*g; i=np.floor(q).astype('i4'); t=q-i; t=t*t*(3-2*t); r=0.
    for a in (0,1):
        for b in (0,1):
            for c in (0,1): r=r+_G[g][(i[:,0]+a)&31,(i[:,1]+b)&31,(i[:,2]+c)&31]*(t[:,0] if a else 1-t[:,0])*(t[:,1] if b else 1-t[:,1])*(t[:,2] if c else 1-t[:,2])
    return r
def fbm(X,e,g,n=4,p=.5):
    e=np.asarray(e,'f4'); s=0.; t=0.
    for k in range(n): s=s+p**k*bruit3(X,e/2**k,g+k); t+=p**k
    return s/t
def fermer(f,v,r,creux):
    """Fermeture : la peau tendue qui passe d'un os à l'autre (rayon r), amincie de « creux »."""
    D=f<r; e=nd.distance_transform_edt(D,sampling=v).astype('f4'); return r-e+creux-.5*v+np.where(D,0,f-r)
def filets(f,o,v,garde):
    """Surface du champ f (zéro) : points et carrés, repérés par la case globale (les blocs se recollent tout seuls)."""
    n=np.array(f.shape); s=f<0; c=np.zeros(n-1,'u1')
    for a in (0,1):
        for b in (0,1):
            for d in (0,1): c+=s[a:n[0]-1+a,b:n[1]-1+b,d:n[2]-1+d]
    I=np.argwhere((c>0)&(c<8)); S=np.zeros((len(I),3)); K=np.zeros(len(I)); O=[(a,b,d) for a in (0,1) for b in (0,1) for d in (0,1)]
    for p in O:
        for a in range(3):
            if p[a]: continue
            q=list(p); q[a]=1; A=I+p; B=I+q; fa=f[tuple(A.T)]; fb=f[tuple(B.T)]; m=(fa<0)!=(fb<0); t=np.where(m,fa/np.where(m,fa-fb,1),0); x=np.array(p,float)+t[:,None]*(np.array(q)-p); S[m]+=x[m]; K[m]+=1
    P=((I+S/K[:,None]+o)*v).astype('f4'); num=np.full(n-1,-1,'i4'); num[tuple(I.T)]=np.arange(len(I)); Q=[]
    for a in range(3):
        b,d=(a+1)%3,(a+2)%3; A=[slice(None)]*3; B=[slice(None)]*3; A[a]=slice(0,-1); B[a]=slice(1,None); m=s[tuple(A)]!=s[tuple(B)]; J=np.argwhere(m); J=J[(J[:,b]>0)&(J[:,d]>0)&(J[:,b]<n[b]-1)&(J[:,d]<n[d]-1)&(J[:,2]>=garde[0])&(J[:,2]<garde[1])]; d0=s[tuple(J.T)]; eb=np.eye(3,dtype=int)[b]; ed=np.eye(3,dtype=int)[d]
        q=np.stack([num[tuple((J-x).T)] for x in (eb+ed,ed,0*ed,eb)],1); q[~d0]=q[~d0][:,::-1]; Q.append(q)
    Q=np.concatenate(Q); g=(I+o); cle=((g[:,0].astype('i8')+4096)*8192+g[:,1]+4096)*8192+g[:,2]+4096; return P,Q,cle
def souder(L):
    P=np.concatenate([x[0] for x in L]); K=np.concatenate([x[2] for x in L]); d=np.cumsum([0]+[len(x[0]) for x in L]); Q=np.concatenate([x[1]+k for x,k in zip(L,d)]); u,p,i=np.unique(K,return_index=True,return_inverse=True); Q=i[Q]; P=P[p]; e=np.unique(Q); r=np.full(len(P),-1); r[e]=np.arange(len(e)); return P[e],r[Q],e
