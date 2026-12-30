# legers.py [dossier] : la version vue de loin des gros rochers, à côté d'eux (<nom>_leger.glb). Demande gltfpack (meshoptimizer),
# donné par la variable GLTFPACK. Les morceaux du rocher complet ne sont pas soudés : le simplifier ouvrirait des fentes. On l'enveloppe
# donc d'une peau fermée, on simplifie la peau, puis on y reporte l'image et les normales du rocher, au point le plus proche.
import json, os, struct, subprocess, sys, tempfile
import numpy as np
from glb import ecrire
D=sys.argv[1] if len(sys.argv)>1 else os.environ['NATURE_TRAVAIL']+'/jeu'; TRIANGLES=150
def lire(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); d=b[28+n:]; a=j['meshes'][0]['primitives'][0]; r={}
    for nom,i in list(a['attributes'].items())+[('F',a['indices'])]:
        x=j['accessors'][i]; v=j['bufferViews'][x['bufferView']]; k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[x['type']]; t=np.dtype({5126:'<f4',5123:'<u2',5125:'<u4'}[x['componentType']]); r[nom]=np.ndarray((x['count'],k),t,d,v.get('byteOffset',0)+x.get('byteOffset',0),(v.get('byteStride',t.itemsize*k),t.itemsize)).astype(np.float64 if x['componentType']==5126 else np.int64)
    r['F']=r['F'].reshape(-1,3); return r
def boule(tours):
    g=(1+5**.5)/2; P=[(-1,g,0),(1,g,0),(-1,-g,0),(1,-g,0),(0,-1,g),(0,1,g),(0,-1,-g),(0,1,-g),(g,0,-1),(g,0,1),(-g,0,-1),(-g,0,1)]
    F=[(0,11,5),(0,5,1),(0,1,7),(0,7,10),(0,10,11),(1,5,9),(5,11,4),(11,10,2),(10,7,6),(7,1,8),(3,9,4),(3,4,2),(3,2,6),(3,6,8),(3,8,9),(4,9,5),(2,4,11),(6,2,10),(8,6,7),(9,8,1)]
    for _ in range(tours):
        m={}; G=[]
        def mi(a,b):
            k=(min(a,b),max(a,b))
            if k not in m: m[k]=len(P); P.append(tuple((np.array(P[a])+P[b])/2))
            return m[k]
        for a,b,c in F: x,y,z=mi(a,b),mi(b,c),mi(c,a); G+=[(a,x,z),(b,y,x),(c,z,y),(x,y,z)]
        F=G
    P=np.array(P); return P/np.linalg.norm(P,axis=1)[:,None],np.array(F)
def proche(p,A,B,C): # le point le plus proche de p sur chaque triangle : poids des coins, distance
    ab,ac,ap=B-A,C-A,p-A; d00,d01,d11,d20,d21=(ab*ab).sum(1),(ab*ac).sum(1),(ac*ac).sum(1),(ap*ab).sum(1),(ap*ac).sum(1); q=np.maximum(d00*d11-d01*d01,1e-12); v,w=(d11*d20-d01*d21)/q,(d00*d21-d01*d20)/q; essais=[np.c_[1-v-w,v,w]]
    for i,j in ((0,1),(1,2),(2,0)):
        X,Y=(A,B,C)[i],(A,B,C)[j]; t=np.clip(((p-X)*(Y-X)).sum(1)/np.maximum(((Y-X)**2).sum(1),1e-12),0,1); e=np.zeros((len(A),3)); e[:,i],e[:,j]=1-t,t; essais.append(e)
    best=np.full(len(A),1e9); W=np.zeros((len(A),3))
    for k,e in enumerate(essais):
        d=np.linalg.norm(e[:,:1]*A+e[:,1:2]*B+e[:,2:]*C-p,axis=1); d[(e.min(1)<-1e-9)]=1e9; m=d<best; best[m]=d[m]; W[m]=e[m]
    return W,best
def plaques(P,F): # les morceaux de l'image : triangles qui partagent un point
    r=np.arange(len(P))
    while True:
        m=r[F].min(1); n=r.copy(); np.minimum.at(n,F.ravel(),np.repeat(m,3))
        if (n==r).all(): return r[F[:,0]]
        r=n
for nom in ('bloc_a','bloc_b','bloc_c','menhir_a','menhir_b','menhir_c'):
    o=lire(f'{D}/{nom}.glb'); P,N,U,F=o['POSITION'],o['NORMAL'],o['TEXCOORD_0'],o['F']; A,B,C=P[F[:,0]],P[F[:,1]],P[F[:,2]]; mi,de=(P.max(0)+P.min(0))/2,(P.max(0)-P.min(0))/2; R,G=boule(3); S=[]
    for r in R*de: # le point le plus loin du centre dans cette direction
        h=np.cross(r,C-A); a=((B-A)*h).sum(1); a[abs(a)<1e-12]=1e-12; s=mi-A; u=(s*h).sum(1)/a; q=np.cross(s,B-A); v=(q*r).sum(1)/a; t=(q*(C-A)).sum(1)/a; ok=(u>=-1e-3)&(v>=-1e-3)&(u+v<=1.001)&(t>0); S.append(t[ok].max() if ok.any() else np.nan)
    S=np.array(S); trous=np.isnan(S); S[trous]=np.nanmedian(S); 
    for i in np.where(trous)[0]: S[i]=S[[k for k in np.argsort(-(R@R[i])) if not trous[k]][:4]].mean()
    with tempfile.TemporaryDirectory() as t:
        ecrire(t+'/peau.glb',[dict(P=mi+R*de*S[:,None],F=G)],nom); subprocess.run([os.environ.get('GLTFPACK','gltfpack'),'-i',t+'/peau.glb','-o',t+'/x.glb','-noq','-km','-si',str(TRIANGLES/len(G)),'-se','1'],check=True,stdout=subprocess.DEVNULL); x=lire(t+'/x.glb')
    Q,T=x['POSITION'],x['F']; pl=plaques(P,F); NQ=[]
    for p in Q: W,d=proche(p,A,B,C); k=d.argmin(); n=W[k]@N[F[k]]; NQ.append(n/np.linalg.norm(n))
    NQ=np.array(NQ); nP,nN,nU=[],[],[]
    for f in T:
        W,d=proche(Q[f].mean(0),A,B,C); s=np.where(pl==pl[d.argmin()])[0]
        for k in f: W,d=proche(Q[k],A[s],B[s],C[s]); b=d.argmin(); nP.append(Q[k]); nN.append(NQ[k]); nU.append(W[b]@U[F[s[b]]])
    ecrire(f'{D}/{nom}_leger.glb',[dict(P=nP,N=nN,UV=nU,F=np.arange(len(nP)).reshape(-1,3),nom=nom+'_leger')],nom+'_leger')
    print(nom,len(F),'->',len(T),'triangles ; rayons perdus',int(trous.sum()),'; boîte',(2*de).round(2),'->',(Q.max(0)-Q.min(0)).round(2))
