# tete_extraite.py original.glb tete.npz : la peau, la capuche et les yeux du modèle d'origine, avant allégement
import sys,json,struct,numpy as np
b=open(sys.argv[1],'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); B=b[28+n:]; print(len(b)>>20,'Mo',[ (x.get('name'),x.get('matrix'),x.get('scale'),x.get('rotation'),x.get('translation')) for x in j['nodes']][:12]); print(j.get('extensionsUsed'),[i.get('mimeType') for i in j.get('images',[])])
T={5121:'u1',5123:'u2',5125:'u4',5126:'f4'}; K={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
def acc(i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t=np.dtype(T[a['componentType']]); c=K[a['type']]; o=v.get('byteOffset',0)+a.get('byteOffset',0); s=v.get('byteStride') or t.itemsize*c
    if s==t.itemsize*c: return np.frombuffer(B,t,a['count']*c,o).reshape(-1,c)
    return np.stack([np.frombuffer(B,t,c,o+k*s) for k in range(a['count'])])
def mat(x):
    if 'matrix' in x: return np.array(x['matrix'],float).reshape(4,4).T
    M=np.eye(4); q=x.get('rotation',[0,0,0,1]); X,Y,Z,W=q; R=np.array([[1-2*(Y*Y+Z*Z),2*(X*Y-Z*W),2*(X*Z+Y*W)],[2*(X*Y+Z*W),1-2*(X*X+Z*Z),2*(Y*Z-X*W)],[2*(X*Z-Y*W),2*(Y*Z+X*W),1-2*(X*X+Y*Y)]]); M[:3,:3]=R*np.array(x.get('scale',[1,1,1])); M[:3,3]=x.get('translation',[0,0,0]); return M
P=[];U=[];F=[];o=0
def va(i,M):
    global o
    x=j['nodes'][i]; M=M@mat(x)
    if 'mesh' in x:
        for p in j['meshes'][x['mesh']]['primitives']:
            v=acc(p['attributes']['POSITION']).astype(float); f=acc(p['indices']).reshape(-1,3).astype(int) if 'indices' in p else np.arange(len(v)).reshape(-1,3); P.append((np.c_[v,np.ones(len(v))]@M.T)[:,:3]); U.append(acc(p['attributes']['TEXCOORD_0'])); F.append(f+o); o+=len(v)
    for c in x.get('children',[]): va(c,M)
for r in j['scenes'][j.get('scene',0)]['nodes']: va(r,np.eye(4))
P,U,F=map(np.concatenate,(P,U,F)); print('tout',len(F),'triangles, boîte',P.min(0),P.max(0)); 
from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
w=np.unique((P/2e-4).round(),axis=0,return_inverse=True)[1].ravel(); G=w[F]; n=w.max()+1; c=cc(coo_matrix((np.ones(len(G)*2),(G[:,[0,1]].ravel(),G[:,[1,2]].ravel())),shape=(n,n)),directed=False)[1]; ct=c[G[:,0]]; y=P[F][:,:,1].max(1)*0.04949472324087586+0.994275404907658; haut=np.full(c.max()+1,-1e9); np.maximum.at(haut,ct,y); k=haut[ct]>2.03
for q in np.unique(ct[k]): v=P[np.unique(F[ct==q])]; print('ilot',q,(ct==q).sum(),v.min(0),v.max(0))
u,r=np.unique(F[k],return_inverse=True); print('tête',k.sum()); np.savez_compressed(sys.argv[2],P=P[u].astype('f4'),U=U[u].astype('f4'),F=r.reshape(-1,3).astype('u4'),boite=np.array([P.min(0),P.max(0)]))
