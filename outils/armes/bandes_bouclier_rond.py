"""Bouclier rond : cinq bandes de fer égales, à bouts droits et rivetés, à la place des huit du modèle.

À relancer après « fabriquer.py bouclier_rond », qui repart du modèle de la banque :

    python3 outils/armes/bandes_bouclier_rond.py [dossier]      (assets/armes_heros sans dossier)

Une bande fine du modèle est copiée cinq fois autour de la bosse. Les traces des anciennes,
cuites dans les trois images du bois, sont rebouchées : le bois et le dragon continuent dessous.
Demande numpy, scipy et Pillow.
"""
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image
from PIL import ImageDraw
from scipy.ndimage import binary_dilation,binary_erosion,binary_opening,uniform_filter


def lire(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; g=json.loads(b[20:20+n]); B=b[28+n:]
    def acc(i):
        a=g['accessors'][i]; v=g['bufferViews'][a['bufferView']]; k={'VEC3':3,'VEC2':2,'SCALAR':1}[a['type']]
        t={5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]
        return np.frombuffer(B,t,a['count']*k,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,k)
    p=g['meshes'][0]['primitives'][0]; A=p['attributes']
    return g,B,acc(A['POSITION']),acc(A['NORMAL']),acc(A['TEXCOORD_0']),acc(p['indices']).reshape(-1,3).astype(int)
def morceaux(P,F):
    _,s=np.unique(np.round(P,5),axis=0,return_inverse=True); s=s.ravel(); r=np.arange(s.max()+1)
    def f(x):
        while r[x]!=x: r[x]=r[r[x]]; x=r[x]
        return x
    for t in s[F]:
        a,b,c=map(f,t); r[b]=a; r[f(c)]=a
    return np.array([f(x) for x in s[F[:,0]]])

os.chdir(sys.argv[1] if len(sys.argv)>1 else os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/armes_heros')))
g,B,P,N,U,F=lire('bouclier_rond.glb'); P,N,U=P.copy(),N.copy(),U.copy(); m=morceaux(P,F)
R=lambda q:np.hypot(q[...,0],q[...,1])
C={k:P[np.unique(F[m==k])].mean(0) for k in set(m)}; T={k:(m==k).sum() for k in set(m)}
larges=[k for k in T if T[k]==88]; fines=[k for k in T if T[k]==62]
clous=lambda lo,hi,z:[k for k in T if 120<T[k]<170 and lo<R(C[k])<hi and C[k][2]>z]
cl_l=clous(.30,.32,.06); cl_f=clous(.26,.28,.06)+clous(.40,.415,.047)
if (len(larges),len(fines),len(cl_l),len(cl_f))!=(4,4,4,8): raise SystemExit('bandes déjà refaites, ou un autre modèle : rien à faire')
# bois de face : plan -> image
uc=U[F].mean(1); f=F[(np.hypot(uc[:,0]-.345,uc[:,1]-.34)<.33)&(uc[:,1]<.68)&(N[F].mean(1)[:,2]>.5)]; v=np.unique(f)
M=np.linalg.lstsq(np.c_[P[v,:2],np.ones(len(v))],U[v],rcond=None); M=M[0]
j,i=np.mgrid[0:1024,0:1024]; uv=np.stack([(i+.5)/1024,(j+.5)/1024],-1); xy=(uv-M[2])@np.linalg.inv(M[:2]); rr=np.hypot(xy[...,0],xy[...,1]); e=.001
def local(a): c,s=np.cos(a),np.sin(a); return xy[...,0]*c+xy[...,1]*s, -xy[...,0]*s+xy[...,1]*c
ang=lambda k:np.arctan2(C[k][1],C[k][0])
def empreinte(P,ks):
    """Ce que les morceaux couvrent du bois, dans son image."""
    w=Image.new('L',(4096,4096)); d=ImageDraw.Draw(w)
    for t in F[np.isin(m,ks)]: d.polygon([tuple(p) for p in (np.c_[P[t,:2],np.ones(3)]@M)*4096],fill=255)
    return np.asarray(w.resize((1024,1024),Image.BOX))>100
D8=np.ones((3,3),bool)
bord=lambda q,n:binary_dilation(q,D8,n-1)&~binary_erosion(q,D8,n-1)
imgs=[np.asarray(Image.open(f'bouclier_rond_Image_{n}.jpg').convert('RGB')).astype(float) for n in (0,1,2)]
def boucher(I,q,travers=False,bois=None):
    """Remplit les traits depuis leurs bords, dans le sens du fil du bois (ou en travers), et leur rend le grain d'à côté."""
    I=I.copy(); y,x=np.nonzero(q); I[q]=I[binary_dilation(q,D8,4)&~q].mean(0); a,b=(1,6) if travers else (5,1)
    for _ in range(700): I[y,x]=(a*I[y-1,x]+a*I[y+1,x]+b*I[y,x-1]+b*I[y,x+1])/(2*a+2*b)
    if not travers:
        grain=np.clip(I-uniform_filter(I,(9,5,0)),-7,7); d=np.where(q[np.minimum(y+31,1023),x],-37,31)
        I[y,x]+=grain[np.clip(y+d,0,1023),x]*.8; return I
    doux=uniform_filter(I,(41,9,0)); grain=np.clip(I-uniform_filter(I,(5,13,0)),-16,16)
    w=np.clip(bois,0,1)[y,x][:,None]  # hors du dragon, le grain d'une planche voisine ; dans le dragon, un peu
    I[y,x]=I[y,x]*(1-w)+doux[y,x]*w+grain[y,x+np.where(x<352,-38,38)]*(.25+.75*w)
    return I
def ecrire(nom,P,N,U,F,I):
    h=json.loads(json.dumps(g)); G=bytearray(); bv=[]
    def mettre(b,cible=None):
        while len(G)%4: G.append(0)
        d={'buffer':0,'byteOffset':len(G),'byteLength':len(b)}; 
        if cible: d['target']=cible
        bv.append(d); G.extend(b); return len(bv)-1
    u,inv=np.unique(F,return_inverse=True); F=inv.reshape(-1,3); P,N,U=P[u],N[u],U[u]
    ac=[]
    for x,t in((P,'VEC3'),(N,'VEC3'),(U,'VEC2')):
        d={'bufferView':mettre(x.astype('<f4').tobytes(),34962),'componentType':5126,'count':len(x),'type':t}
        if t=='VEC3' and not ac: d['min'],d['max']=x.min(0).astype(float).tolist(),x.max(0).astype(float).tolist()
        ac.append(d)
    ac.append({'bufferView':mettre(F.astype('<u2').tobytes(),34963),'componentType':5123,'count':F.size,'type':'SCALAR'})
    p=h['meshes'][0]['primitives'][0]; p['attributes']={'POSITION':0,'NORMAL':1,'TEXCOORD_0':2}; p['indices']=3
    for im in h['images']:
        n=int(im['name'][-1]); im['bufferView']=mettre(I[n])
        open(f'{nom}_Image_{n}.jpg','wb').write(I[n])
    while len(G)%4: G.append(0)
    h['accessors'],h['bufferViews'],h['buffers']=ac,bv,[{'byteLength':len(G)}]
    J=json.dumps(h,separators=(',',':')).encode(); J+=b' '*(-len(J)%4)
    open(nom+'.glb','wb').write(struct.pack('<4sII',b'glTF',2,28+len(J)+len(G))+struct.pack('<I4s',len(J),b'JSON')+J+struct.pack('<I4s',len(G),b'BIN\0')+G); print(nom,len(F),'faces',len(P),'points',P.min(0).round(4),P.max(0).round(4))
def images(q,qt=None):
    out=[]
    for n,I in enumerate(imgs):
        I=boucher(I,q)
        if qt is not None:
            I=boucher(I,qt,True,(.262-rr)/.02)
            if n==1: z=binary_dilation(empreinte(P,larges),D8,11)&(I[...,0]>165)&(rr>.118); I[...,0][z]=np.maximum(I[...,0][z],253)
        b=io.BytesIO(); Image.fromarray(np.clip(I,0,255).round().astype('uint8')).save(b,'JPEG',quality=95,subsampling=0); out.append(b.getvalue())
    return out
# --- b : cinq bandes fines, égales, chacune avec ses deux clous
ref=min(fines,key=lambda k:abs(ang(k)-np.pi/4)); a0=ang(ref); mes=[k for k in cl_f if abs(ang(k)-a0)<.3]; assert len(mes)==2
bande=np.isin(m,[ref]+mes); garde=~np.isin(m,larges+fines+cl_l+cl_f)
PP,NN,UU,FF=[P],[N],[U],[F[garde]]; n=len(P)
for q in range(5):
    t=np.pi/2+q*2*np.pi/5-np.pi/4; c,s=np.cos(t),np.sin(t); r=np.array([[c,s,0],[-s,c,0],[0,0,1]])
    PP.append(P@r); NN.append(N@r); UU.append(U); FF.append(F[bande]+n); n+=len(P)
tout=empreinte(P,larges+fines); debout=[k for k in larges if abs(np.cos(ang(k)))>.9]; couches=[k for k in larges if k not in debout]
traits=np.zeros_like(tout)
for k in fines: traits|=bord(empreinte(P,[k]),4)
for k in couches: traits|=bord(empreinte(P,[k]),5)|(empreinte(P,[k])&(rr<.150))
for k in cl_f+[k for k in cl_l if abs(np.cos(ang(k)))<.5]: traits|=binary_dilation(empreinte(P,[k]),D8,3)
taches=binary_dilation(binary_opening((imgs[1][...,0]<170)&binary_dilation(tout,D8,2),D8,1),D8,2)
droits=np.zeros_like(tout)
for k in debout: droits|=bord(empreinte(P,[k]),3)
for k in [k for k in cl_l if abs(np.cos(ang(k)))>.5]: droits|=binary_dilation(empreinte(P,[k]),D8,2)
zone=binary_dilation(empreinte(P,debout),D8,4)
droits=(droits|(taches&zone))&(rr<.462); mx=(traits|(taches&~zone))&(rr<.462)&~droits
ecrire('bouclier_rond',np.concatenate(PP),np.concatenate(NN),np.concatenate(UU),np.concatenate(FF),images(mx,droits))
