#!/usr/bin/env python3
# voir.py modele.glb sortie.jpg vue … ; vue = geste@instant,angle,hauteur visée,rayon[,x,z] : dessine un modèle animé sur le processeur, en deux secondes, sans carte graphique ni file d'attente.
# Pour juger la pose et la forme. La lumière est simple : la vraie, c'est photo-modeles.
import sys,os; sys.path[:0]=[os.path.dirname(os.path.abspath(__file__)),os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]
import numpy as np, au_sol, io; from numba import njit; from PIL import Image
from au_sol import lire,acc,Pose
@njit(cache=True,fastmath=True)
def tracer(P,UV,NN,F,tex,k,Z,I,masque,met):
    H,W=Z.shape; th,tw=tex.shape[:2]; L1=np.array([-.45,.62,.64]); L2=np.array([.75,.25,-.35])
    for t in range(len(F)):
        a,b,c=F[t]; x0,y0=P[a,0],P[a,1]; x1,y1=P[b,0],P[b,1]; x2,y2=P[c,0],P[c,1]; ar=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(ar)<1e-9: continue
        for y in range(max(0,int(min(y0,y1,y2))),min(H-1,int(max(y0,y1,y2))+1)+1):
            for x in range(max(0,int(min(x0,x1,x2))),min(W-1,int(max(x0,x1,x2))+1)+1):
                w1=((x-x0)*(y2-y0)-(x2-x0)*(y-y0))/ar; w2=((x1-x0)*(y-y0)-(x-x0)*(y1-y0))/ar; w0=1-w1-w2
                if w0<-1e-4 or w1<-1e-4 or w2<-1e-4: continue
                z=w0*P[a,2]+w1*P[b,2]+w2*P[c,2]
                if z<=Z[y,x]: continue
                u=w0*UV[a,0]+w1*UV[b,0]+w2*UV[c,0]; v=w0*UV[a,1]+w1*UV[b,1]+w2*UV[c,1]; i=int((v%1)*th)%th; q=int((u%1)*tw)%tw
                if masque and tex[i,q,3]<.5: continue
                n=w0*NN[a]+w1*NN[b]+w2*NN[c]; n=n/(np.sqrt((n*n).sum())+1e-9)
                if ar>0: n=n*1.
                if n[2]<0: n=-n
                s=.30+.18*n[1]+1.05*max(0.,(n*L1).sum())+.45*max(0.,(n*L2).sum()); h=max(0.,n[2]*.62+n[1]*.5-.30*n[0]); sp=met*(h**12*2.2+.35)
                Z[y,x]=z
                for d in range(3): I[y,x,d]=tex[i,q,d]*k[d]*(s+sp*2)+(1-met)*.03*h**20
def charger(f):
    j,B=lire(f); T={}; lin=lambda a:np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
    def tex(i):
        if i not in T:
            v=j['bufferViews'][j['images'][j['textures'][i].get('source',next((e['source'] for e in j['textures'][i].get('extensions',{}).values() if 'source' in e),0))]['bufferView']]; o=v.get('byteOffset',0); im=Image.open(io.BytesIO(bytes(B[o:o+v['byteLength']]))).convert('RGBA'); im.thumbnail((1024,1024)); a=np.asarray(im,'f8')/255; T[i]=np.dstack([lin(a[...,:3]),a[...,3]])
        return T[i]
    L=[]
    for i,n in enumerate(j['nodes']):
        if 'mesh' not in n: continue
        for p in j['meshes'][n['mesh']]['primitives']:
            A=p['attributes']; m=j['materials'][p['material']] if 'material' in p else {}; b=m.get('pbrMetallicRoughness',{}); V=acc(j,B,A['POSITION']).astype(float); bt=b.get('baseColorTexture'); ex=m.get('emissiveTexture')
            L.append(dict(n=i,V=np.c_[V,np.ones(len(V))],F=acc(j,B,p['indices']).reshape(-1,3).astype(np.int64),N=acc(j,B,A['NORMAL']).astype(float) if 'NORMAL' in A else np.tile([0,1.,0],(len(V),1)),UV=acc(j,B,A['TEXCOORD_0']).astype(float) if 'TEXCOORD_0' in A else np.zeros((len(V),2)),tex=tex(bt['index']) if bt else np.ones((1,1,4)),k=np.array(b.get('baseColorFactor',[1,1,1,1])[:3],float),mas=m.get('alphaMode') in('MASK','BLEND'),met=float(b.get('metallicFactor',1)) if not b.get('metallicRoughnessTexture') else .3,skin=n.get('skin'),J=acc(j,B,A['JOINTS_0']).astype(int) if 'JOINTS_0' in A else None,W=acc(j,B,A['WEIGHTS_0']).astype(float) if 'WEIGHTS_0' in A else None,nom=m.get('name')))
    S=[(s['joints'],acc(j,B,s['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)) for s in j.get('skins',[])]; return j,B,L,S
def pose(L,S,M):  # sommets et normales dans le monde
    R=[]
    for q in L:
        if q['skin'] is not None and q['J'] is not None: jo,I=S[q['skin']]; X=np.array([M[x] for x in jo])@I; w=q['W']/np.maximum(q['W'].sum(1,keepdims=True),1e-9); X=np.einsum('nk,nkab->nab',w,X[q['J']])
        else: X=np.repeat(M[q['n']][None],len(q['V']),0)
        R.append((np.einsum('nab,nb->na',X,q['V'])[:,:3],np.einsum('nab,nb->na',X[:,:3,:3],q['N'])))
    return R
def dessiner(L,R,an,cy,ra,cx=0,cz=0,t=700,fond=(.115,.125,.145),expo=2.6):
    Z=np.full((t,t),-1e9); I=np.zeros((t,t,3))+np.array(fond)/expo; a=np.radians(an); D=np.array([[np.cos(a),0,-np.sin(a)],[0,1,0],[np.sin(a),0,np.cos(a)]]); k=t/2/ra
    for q,(V,N) in zip(L,R): p=(V-[cx,cy,cz])@D.T; p=np.c_[t/2+p[:,0]*k,t/2-p[:,1]*k,p[:,2]]; tracer(p,q['UV'],N@D.T,q['F'],q['tex'],q['k'],Z,I,q['mas'],q['met'])
    c=np.clip(I*expo,0,1); return (np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,1e-9)**(1/2.4)-.055)*255).astype('u1')
if __name__=='__main__':
    j,B,L,S=charger(sys.argv[1]); A={a['name']:a for a in j.get('animations',[])}; O=[]
    for v in sys.argv[3:]:
        g,*x=v.split(','); n,_,t=g.partition('@'); x=[float(a) for a in x]; P=Pose(j,B,A[n]) if n in A else Pose(j,B,dict(channels=[],samplers=[])); R=pose(L,S,P.mondes(float(t or 0))); O.append(dessiner(L,R,*x)); X=np.concatenate([r[0] for r in R]); print(v,'boîte',X.min(0).round(2),X.max(0).round(2))
    c=min(4,len(O)); O+=[O[0]*0]*(-len(O)%c); Image.fromarray(np.concatenate([np.concatenate(O[i:i+c],1) for i in range(0,len(O),c)],0)).save(sys.argv[2],quality=90); print(sum(len(q['F']) for q in L),'triangles')
