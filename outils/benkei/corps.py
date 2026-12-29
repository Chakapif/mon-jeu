# corps.py : un corps à partir du modèle humain CC0 de MakeHuman (copie MPFB2 sur GitHub) et de ses réglages CC0. Unités : décimètres, y vers le haut, visage vers +z.
import numpy as np,gzip,os
S=os.path.expanduser('~/.cache/mon-jeu-tests/habitants/sources/git/mpfb2/src/mpfb/data/')
S_l=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/sources/mpfb/'; S=S_l if os.path.isdir(S_l) else S  # sur le serveur : seulement les fichiers utiles
def base():
    V=[];T=[];F=[];FT=[];J={};g=None
    for l in open(S+'3dobjs/base.obj'):
        if l.startswith('v '): V.append(list(map(float,l.split()[1:4])))
        elif l.startswith('vt '): T.append(list(map(float,l.split()[1:3])))
        elif l.startswith('g '): g=l.split()[1]
        elif l.startswith('f '):
            q=[a.split('/') for a in l.split()[1:]]; v=[int(a[0])-1 for a in q]
            if g=='body': F.append(v); FT.append([int(a[1])-1 for a in q])
            elif g.startswith('joint-'): J.setdefault(g[6:],set()).update(v)
    return np.array(V),np.array(F),np.array(T),np.array(FT),{k:np.array(sorted(v)) for k,v in J.items()}
def cible(n):
    A=[l.split() for l in gzip.open(S+f'targets/{n}.target.gz','rt') if l[:1].isdigit()]; 
    if not A: print('réglage vide',n)
    return np.array([int(a[0]) for a in A],int),np.array([[float(x) for x in a[1:4]] for a in A]).reshape(-1,3)
def modele(V,R):
    V=V.copy()
    for n,w in R.items():
        for m in ((n.replace('@','l'),n.replace('@','r')) if '@' in n else (n,)): i,d=cible(m); np.add.at(V,i,d*w)
    return V
def normales(V,F):
    n=np.cross(V[F[:,2]]-V[F[:,0]],V[F[:,3 if F.shape[1]>3 else 1]]-V[F[:,1 if F.shape[1]>3 else 0]]); N=np.zeros_like(V); [np.add.at(N,F[:,k],n) for k in range(F.shape[1])]; return N/np.linalg.norm(N,axis=1,keepdims=True).clip(1e-9)
def rendu(V,F,C,angle,cadre,T=700,lum=(-.5,.7,.6)):  # tampon de profondeur ; cadre = (x, y, demi-hauteur) en dm
    a=np.radians(angle); R=np.array([[np.cos(a),0,-np.sin(a)],[0,1,0],[np.sin(a),0,np.cos(a)]]); P=V@R.T; N=normales(P,F); k=T/2/cadre[2]; X=T/2+(P[:,0]-cadre[0])*k; Y=T/2-(P[:,1]-cadre[1])*k; Z=P[:,2]; I=np.zeros((T,T,3)); I[:]=(.13,.15,.18); D=np.full((T,T),-1e9); L=np.array(lum)/np.linalg.norm(lum); L2=np.array([.8,.25,-.5]); L2/=np.linalg.norm(L2)
    li=(.16+.95*np.clip(N@L,0,1)+.30*np.clip(N@L2,0,1))[:,None]*C
    Q=np.concatenate([F[:,[0,1,2]],F[:,[0,2,3]]]) if F.shape[1]>3 else F
    for a_,b_,c_ in Q:
        x0,x1=X[[a_,b_,c_]].min(),X[[a_,b_,c_]].max(); y0,y1=Y[[a_,b_,c_]].min(),Y[[a_,b_,c_]].max()
        if x1<0 or y1<0 or x0>=T or y0>=T: continue
        d=(X[b_]-X[a_])*(Y[c_]-Y[a_])-(X[c_]-X[a_])*(Y[b_]-Y[a_])
        if d>=0: continue
        xs=np.arange(max(0,int(x0)),min(T-1,int(x1)+1)+1); ys=np.arange(max(0,int(y0)),min(T-1,int(y1)+1)+1); gx,gy=np.meshgrid(xs,ys)
        u=((gx-X[a_])*(Y[c_]-Y[a_])-(X[c_]-X[a_])*(gy-Y[a_]))/d; v=((X[b_]-X[a_])*(gy-Y[a_])-(gx-X[a_])*(Y[b_]-Y[a_]))/d; m=(u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)
        if not m.any(): continue
        z=Z[a_]+u*(Z[b_]-Z[a_])+v*(Z[c_]-Z[a_]); s=D[ys[0]:ys[-1]+1,xs[0]:xs[-1]+1]; m&=z>s; s[m]=z[m]; I[ys[0]:ys[-1]+1,xs[0]:xs[-1]+1][m]=(li[a_]+u[...,None]*(li[b_]-li[a_])+v[...,None]*(li[c_]-li[a_]))[m]
    return (np.clip(I,0,1)**(1/2.2)*255).astype('u1')
