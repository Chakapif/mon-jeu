# bras.py : prend le bras le plus net du grand poulpe (7fb48f6c), le déroule tout droit. +Z : le long ; -Y : les ventouses
from arbre import *; from scipy.ndimage import gaussian_filter1d as lisse
def bras_droit(d0=2.35,d1=5.9):
    z=np.load(B+'sources/7fb48f6c/arbre.npz'); q,f,D,uv,t=z['q'],z['f'],z['D'],z['uv'],z['t']; n=len(q); e=np.vstack((f[:,:2],f[:,1:],f[:,::2])); G=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); G=((G+G.T)>0).astype(float)
    b=(D>=d0)&(D<d1); c,l=connected_components(G[b][:,b],directed=False); idx=np.flatnonzero(b); s=idx[np.linalg.norm(q[idx]-[-1.8,-.8,1.2],axis=1).argmin()]; m=idx[l==l[np.searchsorted(idx,s)]]
    pas=.1; T=np.arange(d0,d1+1e-6,pas); P=np.array([q[m[(D[m]>=a-.12)&(D[m]<a+.12)]].mean(0) for a in T]); P=lisse(P,2.5,axis=0,mode='nearest'); L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]; tg=np.gradient(P,axis=0); tg/=np.linalg.norm(tg,axis=1,keepdims=True)
    Sf=np.linspace(0,L[-1],800); Pf=np.array([np.interp(Sf,L,P[:,i]) for i in range(3)]).T; Tf=np.array([np.interp(Sf,L,tg[:,i]) for i in range(3)]).T; Tf/=np.linalg.norm(Tf,axis=1,keepdims=True)
    i=cKDTree(Pf).query(q[m])[1]; a=((q[m]-Pf[i])*Tf[i]).sum(1); S=Sf[i]+a; R=q[m]-Pf[i]-a[:,None]*Tf[i]
    # côté des ventouses : là où la peau est la plus bosselée (écart à la peau lissée)
    W=G[m][:,m]; W=W.multiply(1/np.maximum(W.sum(1),1)).tocsr(); x=q[m].copy()
    for _ in range(60): x=W@x
    rug=np.linalg.norm(q[m]-x,axis=1); O=np.zeros((800,3)); r=np.linalg.norm(R,axis=1,keepdims=True)+1e-9
    for k in range(800):
        g=np.abs(i-k)<45; w=rug[g]-np.median(rug[g]); O[k]=(R[g]/r[g]*np.clip(w,0,None)[:,None]).sum(0)/(np.clip(w,0,None).sum()+1e-9)
    print('netteté du côté',np.linalg.norm(O,axis=1)[::100].round(2)); O=lisse(O,30,axis=0,mode='nearest'); O-=(O*Tf).sum(1)[:,None]*Tf; O/=np.linalg.norm(O,axis=1,keepdims=True); X=np.cross(O,Tf)
    v=np.stack((-(R*X[i]).sum(1),-(R*O[i]).sum(1),S),1); neuf=np.full(n,-1); neuf[m]=np.arange(len(m)); k=(neuf[f]>=0).all(1); F=neuf[f[k]]
    vol=np.einsum('ij,ij->i',v[F[:,0]],np.cross(v[F[:,1]],v[F[:,2]])).sum(); F,U=(F[:,::-1],uv[k][:,::-1]) if vol<0 else (F,uv[k])
    zs=np.linspace(.1,L[-1]-.1,30); C=np.array([v[np.abs(v[:,2]-a)<.09][:,:2].mean(0) for a in zs]); C=lisse(C,2,axis=0,mode='nearest'); v[:,0]-=np.interp(v[:,2],zs,C[:,0]); v[:,1]-=np.interp(v[:,2],zs,C[:,1]); ray=lisse(np.array([np.sqrt((v[np.abs(v[:,2]-a)<.09][:,:2]**2).sum(1)).mean() for a in zs]),2,mode='nearest'); print('longueur',L[-1].round(2),'rayons',ray[::3].round(3)); return v,F,U,t[k],L[-1],zs,ray
if __name__=='__main__':
    v,F,U,t,L,zs,ray=bras_droit(); np.savez(B+'sources/bras_droit.npz',v=v,f=F,uv=U,t=t,L=L,zs=zs,ray=ray)
    if 'image' in sys.argv:
        N=np.zeros_like(v); fn=np.cross(v[F[:,1]]-v[F[:,0]],v[F[:,2]]-v[F[:,0]]); [np.add.at(N,F[:,i],fn) for i in range(3)]; N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9
        im=[np.asarray(Image.open(B+f'sources/7fb48f6c/im{i}.jpeg').convert('RGB')).astype(float) for i in range(3)]; C=np.zeros((len(v),3))
        for a in range(3): u=U[:,a]; C[F[:,a]]=np.array([im[x][min(int(y[1]%1*1024),1023),min(int(y[0]%1*1024),1023)] for x,y in zip(t,u)])
        p=Image.new('RGB',(1500,1000))
        for n,(d,h) in enumerate((((0,-1,0),(1,0,0)),((0,1,0),(1,0,0)),((1,0,0),(0,1,0)))): r=vue(v,C,N,d,h,T=1500); p.paste(r.crop((0,590,1500,920)),(0,n*333))
        p.save(B+'rendus/bras.jpg',quality=90)
