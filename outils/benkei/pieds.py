#!/usr/bin/env python3
# pieds.py entree.glb sortie.glb os_du_bassin [sauf=chute,mort] : pose les pieds au sol dans chaque geste, image par image, en bougeant seulement la hauteur du bassin.
# En course, un envol de 8 cm au plus : la course de la bibliothèque de gestes montait à près d'un mètre.
import sys,os; sys.path[:0]=[os.path.dirname(os.path.abspath(__file__)),os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]; import numpy as np
from au_sol import Pose,acc
def poser_au_sol(j,B,hi,sauf=(),envol=.08,saut=.40,armes=('lance','epee','manche')):
    N=j['nodes']; par={c:i for i,n in enumerate(N) for c in n.get('children',[])}; hp=par[hi]; L=[]
    for i,n in enumerate(N):
        if 'mesh' not in n or n.get('name') in armes: continue
        for p in j['meshes'][n['mesh']]['primitives']:
            A=p['attributes']; V=acc(j,B,A['POSITION']).astype(float); V=np.c_[V,np.ones(len(V))]
            if 'skin' in n: k=j['skins'][n['skin']]; W=acc(j,B,A['WEIGHTS_0']).astype(float); L.append((V,acc(j,B,A['JOINTS_0']).astype(int),W/np.maximum(W.sum(1,keepdims=True),1e-9),k['joints'],acc(j,B,k['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)))
            else: L.append((V,None,None,i,None))
    def bas(M):
        r=1e9
        for V,J,W,jo,I in L:
            if J is None: y=V@M[jo][1]
            else: X=(np.array([M[x] for x in jo])@I)[:,1]; y=np.einsum('nk,nka,na->n',W,X[J],V)
            r=min(r,y.min())
        return r
    def aj(A): A=np.ascontiguousarray(A,'<f4'); B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=A.nbytes)); B.extend(A.tobytes()); j['accessors'].append(dict(bufferView=len(j['bufferViews'])-1,componentType=5126,count=len(A),type='VEC3')); return len(j['accessors'])-1
    for A in j['animations']:
        c=next((c for c in A['channels'] if c['target']['node']==hi and c['target']['path']=='translation'),None)
        if c is None or A['name'] in sauf: print('  laissé :',A['name']); continue
        sa=A['samplers'][c['sampler']]; T=acc(j,B,sa['input']).astype(float).ravel(); Y=acc(j,B,sa['output']).astype(float); P=Pose(j,B,A); M=[P.mondes(t) for t in T]; b=np.array([bas(m) for m in M]); h=np.where(b<.02,0.,b)
        lim=envol if A['name'].startswith(('course','Running','Walking','marche')) else saut
        if h.max()>lim: print('   ',A['name'],': envol de',h.max().round(2),'ramené à',lim); h*=lim/h.max()
        for m,y,d in zip(M,Y,h-b): y+=np.linalg.inv(m[hp][:3,:3])@np.array([0,d,0])
        A['samplers'].append(dict(sa,output=aj(Y))); c['sampler']=len(A['samplers'])-1; print('  ',A['name'],'le plus bas : de',b.min().round(2),'à',b.max().round(2),'m ; au début',b[0].round(2),', à la fin',b[-1].round(2))
if __name__=='__main__':
    from glbmat import lire,ecrire; j,B=lire(sys.argv[1]); B=bytearray(B); s=next((a[5:].split(',') for a in sys.argv if a.startswith('sauf=')),()); poser_au_sol(j,B,next(i for i,n in enumerate(j['nodes']) if n.get('name')==sys.argv[3]),s); ecrire(sys.argv[2],j,B)
