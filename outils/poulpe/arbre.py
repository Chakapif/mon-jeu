# arbre.py <id> x y z : soude la numérisation, part de la bouche, trouve les huit bras et leur ligne du milieu
import sys; import os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from points import *; from scipy.sparse import coo_matrix,csr_matrix; from scipy.sparse.csgraph import connected_components,dijkstra; from scipy.spatial import cKDTree
def charger(k):
    g=Glb(B+f'sources/{k}/modele.glb'); j=g.j; vu={}
    def monde(i,M):
        n=j['nodes'][i]; L=np.array(n['matrix']).reshape(4,4).T if 'matrix' in n else np.eye(4); M=M@L
        if 'mesh' in n: vu[n['mesh']]=M
        for c in n.get('children',[]): monde(c,M)
    for i in j['scenes'][0]['nodes']: monde(i,np.eye(4))
    V=[];U=[];F=[];T=[];b=0
    for a,m in enumerate(j['meshes']):
        p=m['primitives'][0]; M=vu[a]; v=g.acc(p['attributes']['POSITION'])@M[:3,:3].T+M[:3,3]; f=g.acc(p['indices']).reshape(-1,3).astype(np.int64); V.append(v);U.append(g.acc(p['attributes']['TEXCOORD_0']));F.append(f+b);T.append(np.full(len(f),p['material']));b+=len(v)
    return np.vstack(V),np.vstack(U),np.vstack(F),np.concatenate(T)
if __name__=='__main__':
    k=sys.argv[1]; V,U,F,T=charger(k); q,i=np.unique(np.round(V,5),axis=0,return_inverse=True); i=i.ravel(); f=i[F]; ok=(f[:,0]!=f[:,1])&(f[:,1]!=f[:,2])&(f[:,0]!=f[:,2]); f=f[ok]; uv=U[F[ok]]; t=T[ok]
    e=np.vstack((f[:,:2],f[:,1:],f[:,::2])); n=len(q); w=np.linalg.norm(q[e[:,0]]-q[e[:,1]],axis=1); G=coo_matrix((w,(e[:,0],e[:,1])),shape=(n,n)).tocsr(); G=G.maximum(G.T)
    c,l=connected_components(G,directed=False); garde=l==np.bincount(l).argmax(); neuf=np.cumsum(garde)-1; q=q[garde]; G=G[garde][:,garde]; ff=garde[f[:,0]]; f=neuf[f[ff]]; uv=uv[ff]; t=t[ff]; n=len(q); print(k,'sommets',n,'triangles',len(f))
    m=np.array(list(map(float,sys.argv[2:5]))); s=cKDTree(q).query(m)[1]; print('bouche',q[s].round(2)); D=dijkstra(G,directed=False,indices=s)
    # sommets les plus loin, un par bras : maxima locaux dans un rayon
    bouts=[]; reste=np.ones(n,bool); zone=q[:,0]<float(sys.argv[5]) if len(sys.argv)>5 else np.ones(n,bool)
    for a in range(0 if len(sys.argv)>6 else 14):
        c=np.where(reste&zone,D,-1); b=int(c.argmax()); 
        if c[b]<=0: break
        d=dijkstra(G,directed=False,indices=b,limit=1.2); loc=np.isfinite(d); reste&=~loc
        if D[b]>=D[loc].max()-1e-6: bouts.append(b)
        # retire tout le bras au-dessus de sa jonction
        h=D[b]; bas=0.
        for y in np.linspace(h,0,160)[1:]:
            z=D>y; cc,ll=connected_components(G[z][:,z],directed=False); idx=np.flatnonzero(z); mien=idx[ll==ll[np.searchsorted(idx,b)]]; p=np.ptp(q[mien][:,:],axis=0)
            if len(mien)>n*.16 or any(x in set(mien) for x in bouts[:-1]): break
            bas=y; membre=mien
        reste[membre]=False; print('bras',len(bouts),'bout',q[b].round(2),'D',round(h,2),'jonction',round(bas,2),'sommets',len(membre)); np.save(B+f'sources/{k}/bras{len(bouts)-1}.npy',membre)
    np.savez(B+f'sources/{k}/arbre.npz',q=q,f=f,uv=uv,t=t,D=D,bouts=bouts)
