# écrit un .glb simple : une maille, une ou plusieurs surfaces (positions, normales, uv, couleurs)
import json,struct,numpy as np
def ecrire(chemin,surfaces,nom='maille'):
    B=b'';V=[];A=[];P=[]
    def tamp(a,cible):
        nonlocal B
        B+=b'\0'*(-len(B)%4); V.append(dict(buffer=0,byteOffset=len(B),byteLength=a.nbytes,target=cible)); B+=a.tobytes(); return len(V)-1
    for s in surfaces:
        n=len(s['P']); at={}
        for k,c,t in (('POSITION','P','VEC3'),('NORMAL','N','VEC3'),('TEXCOORD_0','UV','VEC2'),('COLOR_0','C','VEC4')):
            if c not in s: continue
            a=np.asarray(s[c],np.float32); d=dict(bufferView=tamp(a,34962),componentType=5126,count=n,type=t)
            if k=='POSITION': d['min']=a.min(0).tolist(); d['max']=a.max(0).tolist()
            A.append(d); at[k]=len(A)-1
        f=np.asarray(s['F'],np.uint32).ravel(); A.append(dict(bufferView=tamp(f,34963),componentType=5125,count=len(f),type='SCALAR')); P.append(dict(attributes=at,indices=len(A)-1,material=len(P)))
    j=dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name=nom)],meshes=[dict(name=nom,primitives=P)],materials=[dict(name=s.get('nom','m%d'%i)) for i,s in enumerate(surfaces)],accessors=A,bufferViews=V,buffers=[dict(byteLength=len(B))])
    J=json.dumps(j).encode(); J+=b' '*(-len(J)%4); B+=b'\0'*(-len(B)%4)
    open(chemin,'wb').write(struct.pack('<III',0x46546C67,2,28+len(J)+len(B))+struct.pack('<II',len(J),0x4E4F534A)+J+struct.pack('<II',len(B),0x004E4942)+B)
