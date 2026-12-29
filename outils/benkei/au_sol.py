#!/usr/bin/env python3
# au_sol.py entree.glb sortie.glb [nom de geste …] : pose le corps au sol pendant une mort (sinon il finit couché dans le vide).
# À chaque image du geste, le point le plus bas du corps est ramené à la hauteur zéro en bougeant le bassin. Sans Blender. Sans nom : tous les gestes « mort… », « Death… », « Lie_… ».
import json,struct,sys,re; import numpy as np
def lire(f): b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return json.loads(b[20:20+n]),bytearray(b[28+n:])
def acc(j,B,i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4',5120:'i1',5122:'<i2'}[a['componentType']]; c={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]; s=np.dtype(t).itemsize*c; o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride') or s
    r=np.lib.stride_tricks.as_strided(np.frombuffer(bytes(B[o:o+(a['count']-1)*st+s]),'u1'),(a['count'],s),(st,1)).copy().view(t).reshape(-1,c); return r/np.iinfo(t).max if a.get('normalized') else r
def rot(q): x,y,z,w=q/np.linalg.norm(q); return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def corps(j,B,n=6000,sans=None):  # sommets, os et poids de tout ce qui a un squelette
    L=[]; noms_par={id(j['nodes'][c]):n.get('name') for n in j['nodes'] for c in n.get('children',[])}
    for nd in j['nodes']:
        if 'mesh' not in nd or 'skin' not in nd: continue
        if sans and re.search(sans,(nd.get('name') or '')+(noms_par.get(id(nd)) or '')): continue
        sk=j['skins'][nd['skin']]; I=acc(j,B,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)
        for p in j['meshes'][nd['mesh']]['primitives']:
            A=p['attributes']; V=acc(j,B,A['POSITION']).astype(float); J=acc(j,B,A['JOINTS_0']).astype(int); W=acc(j,B,A['WEIGHTS_0']).astype(float); k=np.arange(len(V))[::max(1,len(V)//n)]; L.append((sk['joints'],I,np.c_[V[k],np.ones(len(k))],J[k],W[k]/W[k].sum(1,keepdims=True).clip(1e-9)))
    return L or (corps(j,B,n) if sans else L)
class Pose:
    def __init__(s,j,B,a):
        s.j=j; s.par={c:i for i,n in enumerate(j['nodes']) for c in n.get('children',[])}; s.C=[(c['target']['node'],c['target']['path'],acc(j,B,a['samplers'][c['sampler']]['input']).ravel(),acc(j,B,a['samplers'][c['sampler']]['output'])) for c in a['channels'] if c['target']['path'] in('translation','rotation','scale')]
    def mondes(s,t):
        P=[[np.array(n.get('translation',[0,0,0]),float),np.array(n.get('rotation',[0,0,0,1]),float),np.array(n.get('scale',[1,1,1]),float),n.get('matrix')] for n in s.j['nodes']]
        for n,q,T,Y in s.C:
            i=int(np.clip(np.searchsorted(T,t),0,len(T)-1)); b=max(i-1,0); f=0 if i==b or T[i]==T[b] else np.clip((t-T[b])/(T[i]-T[b]),0,1); u,v=Y[b].astype(float),Y[i].astype(float); v=-v if q=='rotation' and u@v<0 else v; P[n][('translation','rotation','scale').index(q)]=u*(1-f)+v*f
        M={}
        def m(i):
            if i not in M:
                t_,r,e,x=P[i]; X=np.eye(4)
                if x: X=np.array(x,float).reshape(4,4).T
                else: X[:3,:3]=rot(r)*e; X[:3,3]=t_
                M[i]=m(s.par[i])@X if i in s.par else X
            return M[i]
        return [m(i) for i in range(len(P))]
def bas(L,M):  # plus bas du corps : 0,3 % des sommets peuvent passer dessous
    b=[]
    for jo,I,V,J,W in L: S=np.array([M[x] for x in jo])@I; b.append(np.einsum('nk,nkd,nd->n',W,S[J][:,:,1,:],V))
    return float(np.percentile(np.concatenate(b),.3))
def chair(j,L,os_):  # garde les sommets tenus par les vrais os du corps : une cape ou un tabard qui pend ne soulève plus le mort
    R=[]
    for jo,I,V,J,W in L: k=np.isin(np.array(jo)[J[np.arange(len(J)),W.argmax(1)]],list(os_)); R.append((jo,I,V[k],J[k],W[k])) if k.any() else None
    return R if sum(len(r[2]) for r in R)>300 else L
def poser(e,s,noms=(),os_=None,sans=r'(?i)cloak|cape|hood|drape|tabard|cloth'):
    j,B=lire(e); L=corps(j,B,sans=sans); L=chair(j,L,os_) if os_ else L; fait=0
    for a in j.get('animations',[]):
        if (a['name'] not in noms) if noms else not re.match(r'(?i)(mort_?(\d.*|)$|mort_death|death|lie_|chute|desarconne)',a['name']): continue
        P=Pose(j,B,a); T=[(n,k) for n,q,k,_ in P.C if q=='translation' and len(k)>2]
        if not T: print('  pas de bassin mobile dans',a['name']); continue
        prof=lambda n: 1+prof(P.par[n]) if n in P.par else 0
        h,t=min(T,key=lambda x:prof(x[0])); c=next(c for c in a['channels'] if c['target']=={'node':h,'path':'translation'} or (c['target'].get('node')==h and c['target']['path']=='translation')); sa=a['samplers'][c['sampler']]; A=j['accessors'][sa['output']]; Y=acc(j,B,sa['output']).astype(float); b=np.array([bas(L,P.mondes(x)) for x in t]); M=P.mondes(t[0]); X=np.linalg.inv(M[P.par[h]][:3,:3]) if h in P.par else np.eye(3); ref=b[0]
        d=-(b-0); Y+=(X@np.array([0,1,0]))[None]*d[:,None]; r=Pose(j,B,dict(channels=[],samplers=[])).mondes(0)[h][:3,3]; e_=(M[h][:3,3]-r)*[1,0,1]; e_*=not a['name'].lower().startswith('lie_'); Y-=(X@e_)[None]; print('  départ décalé de',np.round(np.linalg.norm(e_),2),'corrigé') if np.linalg.norm(e_)>.03 else None; v=j['bufferViews'][A['bufferView']]; o=v.get('byteOffset',0)+A.get('byteOffset',0); assert A['componentType']==5126 and not v.get('byteStride'); z=Y.astype('<f4').tobytes(); B[o:o+len(z)]=z; A.pop('min',0); A.pop('max',0)
        P=Pose(j,B,a); n=np.array([bas(L,P.mondes(x)) for x in t]); print(f"  {a['name']} : bassin {j['nodes'][h].get('name')}, bas du corps avant {b[0]:.2f} au début, {b[-1]:.2f} à la fin ; après {n[0]:.2f} et {n[-1]:.2f}, écart le plus grand {np.abs(n).max():.3f}"); fait+=1
    t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); B+=b'\0'*(-len(B)%4); open(s,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(B))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(B),b'BIN\0')+bytes(B)); return fait
if __name__=='__main__': print(sys.argv[2],poser(sys.argv[1],sys.argv[2],sys.argv[3:]),'geste(s) posé(s) au sol')
