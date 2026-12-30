#!/usr/bin/env python3
# arsenal.py benkei.glb sortie.glb : forge les armes de Benkei (faites par nous) et les accroche dans son dos, en éventail, tenues par le buste. Une naginata de plus dans la main droite, nœud « naginata_main ».
# Dos : masakari (hache), kumade (râteau), nagigama (faucille), hizuchi (maillet), nokogiri (scie), sasumata (fourche), tetsubo (barre de fer). Chaque arme est un nœud à son nom : le jeu peut la retirer quand il la prend.
import sys,os; A_=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[A_,os.path.dirname(A_),os.path.dirname(A_)+'/orque']; import numpy as np
from glbmat import lire,ecrire,ajoute_img; from transposer import repos,chercher,quat; from fabrique import fbm,liss,srgb; from PIL import Image
j,B=lire(sys.argv[1]); B=bytearray(B); N=j['nodes']; R=repos(j,B); un=lambda a:np.asarray(a,float)/np.linalg.norm(a)
def aj(A,ty,ct=5126,cible=34962,mm=False): A=np.ascontiguousarray(A); B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=A.nbytes,target=cible)); B.extend(A.tobytes()); d=dict(bufferView=len(j['bufferViews'])-1,componentType=ct,count=len(A),type=ty); mm and d.update(min=A.min(0).tolist(),max=A.max(0).tolist()); j['accessors'].append(d); return len(j['accessors'])-1
# --- deux matières : fer rouillé, bois noirci
y,x=np.mgrid[0:256,0:256]/64.; P=np.stack([x,y,x*0],-1); ro=liss(.36,.60,fbm(P,2.3,5,3)); fer=np.array([.125,.120,.112])*(.40+.95*fbm(P*[1,4,1],1.6,4,1))[...,None]*(1-.85*ro[...,None])+np.array([.050,.027,.015])*(.45+1.1*fbm(P,6,3,7))[...,None]*ro[...,None]; ver=liss(.60,.75,fbm(P,.9,4,21))[...,None]*.22; fer=fer*(1-ver)+np.array([.040,.050,.040])*ver
mr=np.stack([ro*0+1,.64+.30*ro,np.clip(.80-.85*ro-ver[...,0],0,1)],-1); bois=np.array([.060,.040,.026])*(.35+1.25*fbm(P*[9,.7,1],1.3,4,5))[...,None]
def mat(nom,c,mr_=None,rug=.85): p=dict(baseColorTexture=dict(index=ajoute_img(j,B,Image.fromarray(srgb(c)),90)),metallicFactor=1. if mr_ is not None else 0.,roughnessFactor=1. if mr_ is not None else rug); mr_ is not None and p.update(metallicRoughnessTexture=dict(index=ajoute_img(j,B,Image.fromarray((mr_*255).astype('u1')),88))); j['materials'].append(dict(name=nom,doubleSided=True,pbrMetallicRoughness=p)); return len(j['materials'])-1
FER,BOIS=mat('fer_vieux',fer,mr),mat('bois_noir',bois)
class Arme:
    def __init__(s): s.p={FER:[],BOIS:[]}
    def quad(s,m,q): q=np.asarray(q,float); s.p[m].append(q)
    def bandes(s,m,X):  # X : (longueur, tour, 3) : une suite de contours
        X=np.asarray(X,float); a,b=X[:-1],X[1:]; s.quad(m,np.stack([a,np.roll(a,-1,1),np.roll(b,-1,1),b],2).reshape(-1,4,3))
        for e in(X[0],X[-1][::-1]): c=e.mean(0); s.quad(m,np.stack([e,np.roll(e,-1,0),np.tile(c,(len(e),1)),np.tile(c,(len(e),1))],1))
    def baton(s,m,C,ray,n=8):
        C=np.asarray(C,float); D=np.gradient(C,axis=0); D/=np.linalg.norm(D,axis=1,keepdims=True); h=un(np.cross(D[0],[.2,.1,1.])); X=[]; t=np.linspace(0,2*np.pi,n,endpoint=False)
        for c,d,q in zip(C,D,np.broadcast_to(ray,len(C))): h=un(h-(h@d)*d); X.append(c+q*(np.cos(t)[:,None]*h+np.sin(t)[:,None]*np.cross(d,h)))
        s.bandes(m,X)
    def lame(s,C,a,b,ep):  # le long de C (dans le plan xy) : a vers le tranchant, b vers le dos, ep l'épaisseur
        C=np.c_[np.asarray(C,float),np.zeros(len(C))]; D=np.gradient(C,axis=0); D/=np.linalg.norm(D,axis=1,keepdims=True); n=np.stack([D[:,1],-D[:,0],D[:,0]*0],1); z=np.array([0,0,1.]); a,b,ep=[np.broadcast_to(np.asarray(v,float),len(C))[:,None] for v in(a,b,ep)]
        s.bandes(FER,np.stack([C+n*a,C+n*a*.55+z*ep*.55,C-n*b+z*ep,C-n*b-z*ep,C+n*a*.55-z*ep*.55],1))
    def noeud(s,nom):
        pr=[]
        for m,L in s.p.items():
            if not L: continue
            Q=np.concatenate(L); nn=np.cross(Q[:,2]-Q[:,0],Q[:,3]-Q[:,1]); nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-12; V=Q.reshape(-1,3); NN=np.repeat(nn,4,0); k=np.arange(len(V)).reshape(-1,4); F=np.concatenate([k[:,[0,1,2]],k[:,[0,2,3]]]); T=np.c_[(V[:,0]+V[:,2])*3.,V[:,1]*1.6]; pr.append(dict(attributes=dict(POSITION=aj(V.astype('<f4'),'VEC3',mm=True),NORMAL=aj(NN.astype('<f4'),'VEC3'),TEXCOORD_0=aj(T.astype('<f4'),'VEC2')),indices=aj(F.astype('<u4').reshape(-1,1),'SCALAR',5125,34963),material=m))
        j['meshes'].append(dict(name=nom,primitives=pr)); N.append(dict(name=nom,mesh=len(j['meshes'])-1)); return len(N)-1
Y=lambda *a:[(0,v,0) for v in a]; L=lambda a,b,n:np.linspace(a,b,n)
def manche(a,bas,haut,r=.016): a.baton(BOIS,Y(*L(bas,haut,7)),r*np.array([1.05,1,1.03,.98,1.02,1,1.04])); a.baton(FER,Y(bas-.05,bas,bas+.05),[r*.6,r*1.35,r*1.25]); return a
def naginata(bas=-.55,h=.95): a=manche(Arme(),bas,h); a.baton(FER,Y(h-.12,h-.06,h+.02,h+.03),[.021,.024,.024,.018]); t=L(0,1,12); a.lame(np.c_[-.07*t**2.4,h+.02+.62*t],.030*(1+.5*np.sin(np.pi*t*.9))*(1-t**7)+.001,.012*(1-t**5)+.001,.0065*(1-t**4)+.0005); return a
def masakari():
    a=manche(Arme(),-.55,.80,.019); t=L(0,1,9); a.lame(np.c_[.02+.21*t,.70+0*t-.03*t],.055+.115*t**1.7,.055+.10*t**1.7,.018*(1-t)**.8+.001); a.baton(FER,[(-.09,.70,0),(-.04,.70,0),(.03,.70,0)],[.030,.034,.034],4); return a
def kumade():
    a=manche(Arme(),-.55,.85); a.baton(FER,Y(.72,.80,.88),[.023,.026,.020])
    for s in(-1.5,-.5,.5,1.5): t=L(0,1,9); a.baton(FER,np.c_[s*.075*np.clip(t*2,0,1)**.7,.84+.17*np.sin(t*2.6),.17*(1-np.cos(t*2.6))*.55],.010*(1-t**4)+.001,5)
    return a
def nagigama(): a=manche(Arme(),-.55,.86); a.baton(FER,Y(.74,.80,.88),[.022,.026,.021]); t=L(0,1,13); an=t*1.9; a.lame(np.c_[.02+.36*np.sin(an)*.95,.85+.17*(1-np.cos(an))*.55-.18*t**3],.034*(1-t**5)+.001,.014*(1-t**4)+.001,.007*(1-t)+.0008); return a
def hizuchi():
    a=manche(Arme(),-.55,.78,.020); a.baton(BOIS,[(v,.80,0) for v in L(-.17,.17,6)],[.088,.094,.090,.090,.094,.088],10)
    for v in(-.14,.14): a.baton(FER,[(v-.022,.80,0),(v+.022,.80,0)],.101,10)
    a.baton(FER,Y(.88,.93),[.026,.012],6); return a
def nokogiri():
    a=manche(Arme(),-.45,.30,.020); t=L(0,1,45); d=.052+.030*t; a.lame(np.c_[.02*t,.28+.66*t],d*(1+.24*(np.arange(45)%2))*(1-t**14*.5),.030+.012*t,.0045); return a
def sasumata():
    a=manche(Arme(),-.55,.86); a.baton(FER,Y(.70,.80,.90),[.022,.026,.020])
    for s in(1,-1): t=L(0,1,12); a.baton(FER,np.c_[s*(.17*np.sin(t*2.0)*1.0),.90+.34*t**1.35-.04*np.sin(np.pi*t),0*t],.014*(1-t**5)+.002,6)
    for v in(.52,.59,.66):
        for k in range(4): w=k*np.pi/2+v*7; a.baton(FER,[(0,v,0),(np.cos(w)*.055,v+.012,np.sin(w)*.055)],[.008,.001],4)
    return a
def tetsubo():
    a=Arme(); a.baton(FER,Y(*L(-.62,.95,10)),[.022,.020,.019,.021,.025,.029,.032,.035,.037,.030],8)
    for v in L(.28,.88,7):
        for k in range(4): w=k*np.pi/2+(v*10%1.57); q=.024+.014*(v-.1); a.baton(FER,[(np.cos(w)*q,v,np.sin(w)*q),(np.cos(w)*(q+.024),v,np.sin(w)*(q+.024))],[.012,.005],6)
    return a
def poser(i,parent,M): q=np.linalg.inv(R[parent])@M; e=np.linalg.norm(q[:3,:3],axis=0); N[i].update(translation=q[:3,3].tolist(),rotation=quat(q[:3,:3]/e).tolist(),scale=e.tolist()); N[parent].setdefault('children',[]).append(i)
os_=sorted({x for k in j['skins'] for x in k['joints']}); buste=chercher(N,'chest',os_); T_=R[buste][:3,3]
from voir import charger,pose  # le dos : la profondeur la plus en arrière du corps entre les omoplates
_,_,Lm,S=charger(sys.argv[1]); X=np.concatenate([r[0] for r in pose(Lm,S,[np.asarray(R[k]) for k in range(len(R))])]); k=(np.abs(X[:,0])<.16)&(np.abs(X[:,1]-1.36)<.16); z0=X[k][:,2].min(); print('buste',N[buste].get('name'),T_.round(2),'dos à z =',z0.round(2))
for k,(f,an,dy,dx) in enumerate(((sasumata,-31,.02,-.03),(nokogiri,33,-.02,.05),(tetsubo,20,.0,.03),(kumade,-20,.06,-.02),(masakari,-9,-.05,-.05),(nagigama,10,.08,.05),(hizuchi,44,-.10,.06))):
    a=np.radians(an); c,s=np.cos(a),np.sin(a); tour=np.radians((k*53)%40-20); M=np.eye(4); Ry=np.array([[np.cos(tour),0,np.sin(tour)],[0,1,0],[-np.sin(tour),0,np.cos(tour)]]); inc=np.radians(-6); Rx=np.array([[1,0,0],[0,np.cos(inc),-np.sin(inc)],[0,np.sin(inc),np.cos(inc)]]); M[:3,:3]=Rx@np.array([[c,-s,0],[s,c,0],[0,0,1.]])@Ry; M[:3,3]=(dx,1.34+dy,z0-.035-.030*k); poser(f().noeud(f.__name__),buste,M)
cor=Arme()  # la corde qui serre le faisceau
for dy in(-.035,0,.035): t=L(0,2*np.pi,21); cor.baton(BOIS,np.c_[.17*np.cos(t),1.33+dy+.03*np.sin(t*2),z0-.12+.135*np.sin(t)],.011,5)
poser(cor.noeud('corde_du_dos'),buste,np.eye(4))
pr=next(i for i,n in enumerate(N) if n.get('name')=='prise_r'); i=naginata(-.75,.85).noeud('naginata_main'); N[pr].setdefault('children',[]).append(i)
print(sum(j['accessors'][p['indices']]['count']//3 for m in j['meshes'] for p in m['primitives']),'triangles'); ecrire(sys.argv[2],j,B)
