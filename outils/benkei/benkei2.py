#!/usr/bin/env python3
# benkei2.py entree.glb sortie.glb [essai.glb] : ferme les poings de Benkei autour d'un manche, pose deux repères « prise_r » et « prise_l » (axe Y = vers la tête de l'arme), et ajoute ecrase, ramasse, lance. essai.glb : la même chose avec un manche d'essai en main.
import sys,copy; from mannequin import *; from glbmat import lire,ecrire
E,S=sys.argv[1:3]; j,B=lire(E); B=bytearray(B); N=j['nodes']; p=j['meshes'][0]['primitives'][0]; at=p['attributes']; R=repos(j,B); sk=j['skins'][0]; jo=sk['joints']; I=acc(j,B,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float); H=R[jo[0]]@I[0]; Hi=np.linalg.inv(H); nm={n.get('name'):i for i,n in enumerate(N)}
V=acc(j,B,at['POSITION']).astype(float); X=(np.c_[V,np.ones(len(V))]@H.T)[:,:3]; J=acc(j,B,at['JOINTS_0']).astype(int); W=acc(j,B,at['WEIGHTS_0']).astype(float); W/=W.sum(1,keepdims=True); F=acc(j,B,p['indices']).reshape(-1,3).astype(int); NN=acc(j,B,at['NORMAL']).astype(float); l=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1)); mains={}; touche=np.zeros(len(X),bool)
AN=[(0,.045,68),(.045,.078,88),(.078,.120,58)]; us=np.linspace(-.02,.14,641); th=sum(np.radians(a)*l(u0-.007,u0+.007,us) for (u0,_,a) in AN); du=us[1]-us[0]; cx=np.cumsum(np.cos(th))*du; cy=np.cumsum(np.sin(th))*du; k0=np.argmin(np.abs(us)); cx-=cx[k0]; cy-=cy[k0]; S0=.068; RM=.026
for c,sg in (('l',1),('r',-1)):
    k=[N[x]['name'] for x in jo].index('hand.'+c); h=(W*(J==k)).sum(1)>.5; w=R[nm['hand.'+c]][:3,3]; f=un([sg*.86,-.51,0]); a=np.array([0,0,1.]); q=np.array([-sg*.51,-.86,0]); L=(X[h]-w)@np.stack([f,a,q],1); s,z,d=L[:,0].copy(),L[:,1].copy(),L[:,2].copy()
    pouce=l(.026,.044,z)*l(.008,.017,d)*l(.092,.084,s)*l(.022,.040,s); doigt=(pouce<.35)&(s>S0-.02); u=s-S0; un_=np.interp(u,us,cx); vn=np.interp(u,us,cy); tn=np.interp(u,us,th); d0=-.004; e=d-d0; s2=S0+un_-np.sin(tn)*e; d2=d0+vn+np.cos(tn)*e; ser=1-.16*l(0,.05,u); z2=(z-.022)*ser+.022; s[doigt]=s2[doigt]; d[doigt]=d2[doigt]; z[doigt]=z2[doigt]
    b=np.array([.022,.050,.010]); Q=vers(np.array([.049,.004,.026]),np.array([.034,-.026,.050])); P_=np.c_[L[:,0],L[:,1],L[:,2]]; T_=(P_-b)@Q.T+b; m=pouce>=.35; w_=l(.2,.7,pouce)[:,None]; Pp=P_*(1-w_)+T_*w_; s[m],z[m],d[m]=Pp[m].T
    X[h]=w+np.c_[s,z,d]@np.stack([f,a,q],1).T; touche|=h; mains[c]=(a,f,f*(S0-.004)+a*.018+q*.026)
# normales refaites sur les mains
fn=np.cross(X[F[:,1]]-X[F[:,0]],X[F[:,2]]-X[F[:,0]]); cle={}; g=np.array([cle.setdefault(tuple(v),len(cle)) for v in V.round(5)]); G=np.zeros((len(cle),3)); [np.add.at(G,g[F[:,c]],fn) for c in range(3)]; G/=np.linalg.norm(G,axis=1,keepdims=True)+1e-15; n2=(G[g]@H[:3,:3]); n2/=np.linalg.norm(n2,axis=1,keepdims=True)+1e-15; NN[touche]=n2[touche]
def aj(A,ty,mm=False): A=np.ascontiguousarray(A,'<f4'); B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=A.nbytes,target=34962)); B.extend(A.tobytes()); d=dict(bufferView=len(j['bufferViews'])-1,componentType=5126,count=len(A),type=ty); mm and d.update(min=A.min(0).tolist(),max=A.max(0).tolist()); j['accessors'].append(d); return len(j['accessors'])-1
at['POSITION']=aj((np.c_[X,np.ones(len(X))]@Hi.T)[:,:3],'VEC3',True); at['NORMAL']=aj(NN,'VEC3')
for c in 'lr':  # repères de prise
    a,f,o=mains[c]; i=nm['hand.'+c]; m=np.eye(4); m[:3,1]=a; m[:3,2]=f; m[:3,0]=np.cross(a,f); m[:3,3]=R[i][:3,3]+o; q=np.linalg.inv(R[i])@m; e=np.linalg.norm(q[:3,:3],axis=0); N.append(dict(name='prise_'+c,translation=q[:3,3].tolist(),rotation=quat(q[:3,:3]/e).tolist(),scale=e.tolist())); N[i].setdefault('children',[]).append(len(N)-1)
C=Corps(j,B,mains); v=lambda *a:np.array(a,float)
def deuxm(P,a,L=.34,**k): a=un(a); return dict(main_r=v(*P),axe_r=a,main_l=v(*P)-a*L,axe_l=a,**k)
G0=dict(bassin=(0,-.13,.0),tour=-12,vrille=-6,dos=(0,1,.10),torse=(0,1,.16),tete=(0,1,.05),regard=4,pied_l=(-.05,0,.26),pied_r=(.02,0,-.18),lacet_r=-28,lacet_l=6,pointe_r=0,coude_r=(-.8,-1,-.3),coude_l=(.7,-1,.1),**deuxm((-.12,1.30,.42),(.10,.80,.55)),doigts_r=(.8,0,.6),doigts_l=(-.8,0,.6))
C.geste('ecrase',[(0,G0),(.20,dict(bassin=(0,-.20,-.04))),
 (.60,dict(bassin=(0,-.03,-.10),tour=-18,vrille=-14,dos=(0,1,-.08),torse=(0,1,-.20),tete=(0,1,-.02),pointe_r=0,**deuxm((-.06,2.18,.02),(-.10,.45,-.90)),doigts_r=(.5,.9,.3),doigts_l=(-.5,.9,.3),coude_r=(-1,.2,.4),coude_l=(1,.2,.4)),'arrive'),
 (.74,dict(bassin=(0,-.02,-.12),torse=(0,1,-.24)),'droit'),
 (.90,dict(bassin=(0,-.36,.16),tour=4,vrille=4,dos=(0,1,.55),torse=(0,1,1.05),tete=(0,1,.50),pied_l=(-.05,0,.46),pointe_r=38,**deuxm((-.05,.86,.92),(0,-.52,.86)),doigts_r=(.35,-.75,-.6),doigts_l=(-.35,-.75,-.6),coude_r=(-1,.1,-.3),coude_l=(1,.1,-.3)),'part'),
 (1.02,dict(bassin=(0,-.40,.17),torse=(0,1,1.12)),'arrive'),(1.32,dict(bassin=(0,-.38,.16)),'droit'),(1.80,G0)],depuis='veille')
G1={**G0,'main_l':(.30,1.12,.30),'axe_l':(.2,.3,1),'doigts_l':(-.7,-.6,.2)}
C.geste('ramasse',[(0,G1),
 (.30,dict(bassin=(-.05,-.47,.10),tour=6,vrille=16,dos=(-.10,1,.55),torse=(-.16,1,.80),tete=(-.05,1,.35),regard=-10,pied_l=(-.03,0,.34),pied_r=(-.02,0,-.24),pointe_r=30,main_r=(-.26,.82,.66),axe_r=(.04,-1,.12),doigts_r=(.7,.1,.7),coude_r=(-1,.1,-.6),main_l=(.34,.86,.42),axe_l=(0,.4,1),doigts_l=(-.6,-.8,.1),coude_l=(1,-.2,-.6)),'doux'),
 (.42,dict(bassin=(-.05,-.49,.09)),'droit'),
 (.62,dict(bassin=(-.02,-.10,-.04),tour=-16,vrille=-20,dos=(0,1,.02),torse=(-.04,1,-.06),tete=(0,1,.04),regard=10,pointe_r=0,main_r=(-.44,1.62,.30),axe_r=(-.10,-1,.35),coude_r=(-1,.5,-.5),main_l=(.40,1.10,.28)),'sec'),
 (.80,dict(bassin=(0,-.12,0),main_r=(-.42,1.42,.42),axe_r=(-.35,.35,.95),doigts_r=(.6,.3,.5),coude_r=(-1,-.5,-.3)),'doux'),(1.02,G1)],depuis='veille')
C.geste('lance',[(0,G1),
 (.42,dict(bassin=(-.03,-.17,-.16),tour=-34,vrille=-34,dos=(-.05,1,-.05),torse=(-.10,1,-.18),tete=(0,1,.02),regard=30,pied_r=(.0,0,-.26),lacet_r=-58,main_r=(-.52,1.92,-.36),axe_r=(.10,.55,-.85),doigts_r=(.45,.85,.35),coude_r=(-1,-.2,.2),main_l=(.16,1.66,.66),axe_l=(-1,.25,.1),doigts_l=(.1,.4,1),coude_l=(.8,-.7,0)),'doux'),
 (.56,dict(bassin=(-.03,-.20,-.18),vrille=-38),'droit'),
 (.72,dict(bassin=(.03,-.14,.16),tour=16,vrille=26,dos=(.03,1,.20),torse=(.06,1,.34),tete=(0,1,.10),regard=-14,pied_l=(-.05,0,.40),pointe_r=36,main_r=(-.16,1.98,.72),axe_r=(.05,.62,.80),doigts_r=(.30,-.7,.65),coude_r=(-1,-.3,-.3),main_l=(.42,1.16,-.02),axe_l=(.2,.2,1),doigts_l=(-.5,-.8,0),coude_l=(.7,-.4,-1)),'part'),
 (.90,dict(bassin=(.04,-.24,.20),tour=24,vrille=34,torse=(.12,1,.70),tete=(0,1,.30),main_r=(.14,1.02,.66),axe_r=(.35,-.55,.75),doigts_r=(.5,-.6,-.5)),'arrive'),(1.30,G1)],depuis='veille')
from pieds import poser_au_sol; poser_au_sol(j,B,nm['hips'] if 'hips' in nm else C.C['hips'])
ecrire(S,j,B)
if len(sys.argv)>3:  # un manche de contrôle, à la prise droite
    n=10; P=[];Fm=[]; prof=[(-.45,.017),(.95,.017),(.95,.07),(1.22,.07),(1.22,.001)]
    for y,r in prof: P+=[(r*np.cos(2*np.pi*k/n),y,r*np.sin(2*np.pi*k/n)) for k in range(n)]
    for a in range(len(prof)-1): Fm+=[[a*n+k,(a+1)*n+k,(a+1)*n+(k+1)%n] for k in range(n)]+[[a*n+k,(a+1)*n+(k+1)%n,a*n+(k+1)%n] for k in range(n)]
    P=np.array(P,float); Nm=P*[1,0,1]; Nm/=np.linalg.norm(Nm,axis=1,keepdims=True); f=np.array(Fm,'<u4').ravel(); B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=f.nbytes)); B.extend(f.tobytes()); j['accessors'].append(dict(bufferView=len(j['bufferViews'])-1,componentType=5125,count=len(f),type='SCALAR')); fi=len(j['accessors'])-1; j['materials'].append(dict(name='manche',doubleSided=True,pbrMetallicRoughness=dict(baseColorFactor=[.05,.03,.02,1],metallicFactor=0))); j['meshes'].append(dict(primitives=[dict(attributes=dict(POSITION=aj(P,'VEC3',True),NORMAL=aj(Nm,'VEC3')),indices=fi,material=len(j['materials'])-1)])); r=next(i for i,x in enumerate(N) if x.get('name')=='prise_r'); N[r]['mesh']=len(j['meshes'])-1; ecrire(sys.argv[3],j,B)
