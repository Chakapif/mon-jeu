# corps.py [finesse en mm] [variante] : un vieux mort-vivant à partir d'un vrai squelette (BodyParts3D, CC-BY 4.0) :
# les os, des tendons secs là où étaient les muscles, une peau tendue et déchirée par-dessus, le tout fondu en un seul maillage.
import os,sys; ICI=os.path.dirname(os.path.abspath(sys.argv[0])); JEU=os.path.abspath(ICI+'/../..')+'/'; ATELIER=os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'),'')
import sys,os,time,re,functools; print=functools.partial(print,flush=True); N_=ATELIER+'neuf/'; sys.path.insert(0,ICI)
from lire_os import *; from champ import *
v=float(sys.argv[1]) if len(sys.argv)>1 else 2.; VAR=int(sys.argv[2]) if len(sys.argv)>2 else 1; g=np.random.default_rng(40+VAR); t0=time.time(); dire=lambda *a:print(round(time.time()-t0),'s',*a,flush=True)
NOM=noms(); TOUT=N_+'tout.npz'
if not os.path.exists(TOUT):
    a={}
    for k in NOM: x=obj(k); a[k+'v'],a[k+'t']=x
    np.savez(TOUT,**a)
Z_=np.load(TOUT); B={k:[NOM[k],Z_[k+'v'],Z_[k+'t']] for k in NOM}; dire(len(B),'morceaux')
def q(motif,cote=None): return [k for k,b in B.items() if re.search(motif,b[0]) and (cote is None or re.search(rf'\b{cote}\b',b[0]))]
def P_(motif,cote=None): return np.concatenate([B[k][1] for k in q(motif,cote)])
def rot(a,d): a=np.asarray(a,float); a/=np.linalg.norm(a); t=np.radians(d); K=np.array([[0,-a[2],a[1]],[a[2],0,-a[0]],[-a[1],a[0],0]]); return np.eye(3)+np.sin(t)*K+(1-np.cos(t))*K@K
CHAIR=r'muscle|sternocleido|splenius|trapezius|biceps|triceps|brachio|brachialis|flexor|palmaris|extensor|gastroc|soleus|tibialis|fibularis|rectus|vastus|semi|gracilis|sartorius|psoas|iliacus|masseter|temporalis|deltoid|scalenus|sternohyoid|pectoralis|serratus|latissimus|gluteus|adductor|longissimus|levator|longus colli|intercostal|tendon|pronator|^skin$'
MUSCLES=[k for k,b in B.items() if re.search(CHAIR,b[0])]; YEUX=q('^oeil'); DISQUES=q('^disque|costal cartilage'); OSS=[k for k in B if k not in MUSCLES+YEUX+DISQUES]; dire(len(OSS),'os',len(DISQUES),'disques et cartilages',len(MUSCLES),'muscles')
# ---------------------------------------------------------------- articulations, mesurées sur les os
J={}; mil=float(np.mean([P_('femur','left')[:,0].mean(),P_('femur','right')[:,0].mean()]))
def boule(V,sens,part=.10):
    """centre de la tête ronde d'un os : la sphère qui passe au mieux par le bout le plus loin dans « sens »"""
    h=V@np.asarray(sens,float); W=V[h>h.max()-part*np.ptp(V[:,2])]; A=np.c_[2*W,np.ones(len(W))]; s=np.linalg.lstsq(A,(W**2).sum(1),rcond=None)[0]; return s[:3]
for c,x,m in (('left',1,'l'),('right',-1,'r')):
    H=P_('humerus',c); J['upperarm.'+m]=boule(H,(-x*.8,0,.6),.06); J['lowerarm.'+m]=H[H[:,2]<H[:,2].min()+14].mean(0); C=P_('scaphoid|lunate|capitate',c); J['hand.'+m]=C.mean(0)+[0,0,8]; J['_doigts.'+m]=P_('distal phalanx of \\w+ (index|middle|ring) finger',c).mean(0)
    F=P_('femur',c); J['upperleg.'+m]=boule(F,(-x*.8,0,.6),.05); J['lowerleg.'+m]=F[F[:,2]<F[:,2].min()+25].mean(0); T=P_('talus',c); J['foot.'+m]=T[T[:,2]>T[:,2].max()-12].mean(0); M=P_('metatarsal',c); a=M[M[:,1]<M[:,1].min()+25].mean(0); J['toes.'+m]=a; J['_bout.'+m]=P_('distal phalanx of .* toe',c).mean(0)
h=(J['upperleg.l']+J['upperleg.r'])/2; L=lambda n:P_(n).mean(0); J['hips']=h+[0,12,18]; J['spine']=L('fourth lumbar vertebra')*[1,1,1]+[0,-12,0]; J['chest']=L('eleventh thoracic vertebra')+[0,-10,0]; J['_cou']=L('seventh cervical vertebra')+[0,-8,0]; J['head']=L('^axis$')+[0,-6,8]; J['_crane']=np.array([mil,J['head'][1],P_('parietal bone')[:,2].max()])
for k in ('hips','spine','chest','_cou','head','_crane'): J[k]=np.array([mil,*J[k][1:]])
for k,p in J.items(): print('  ',k,p.round(1).tolist())
# ---------------------------------------------------------------- à quel os du jeu appartient chaque os
OS=['hips','spine','chest','head']+[f'{a}.{c}' for c in 'lr' for a in ('upperarm','lowerarm','hand','upperleg','lowerleg','foot','toes')]; IX={b:i for i,b in enumerate(OS)}
def attache(n):
    c='.l' if re.search(r'\bleft\b',n) else '.r'; w=np.zeros(len(OS)); r=lambda **k:[w.__setitem__(IX[a.replace('_','.')],x) for a,x in k.items()]
    if re.search('disque',n): return None
    if re.search('cervical|^atlas|^axis',n):
        k={'^atlas':0,'^axis':1,'third':2,'fourth':3,'fifth':4,'sixth':5,'seventh':6}; k=next(x for a,x in k.items() if re.search(a,n)); t=k/6.5; r(head=1-t,chest=t)
    elif re.search('lumbar',n): k={'first':1,'second':2,'third':3,'fourth':4,'fifth':5}; k=next(x for a,x in k.items() if a in n); r(chest=max(0,(3-k)/3),spine=1-max(0,(3-k)/3)-max(0,(k-3)/3),hips=max(0,(k-3)/3))
    elif re.search('thoracic|rib$|costal|sternum|manubrium|xiphoid|clavicle|scapula',n): r(chest=1)
    elif re.search('hip bone|sacrum|coccyx',n): r(hips=1)
    elif 'humerus' in n: w[IX['upperarm'+c]]=1
    elif re.search('radius|ulna',n): w[IX['lowerarm'+c]]=1
    elif re.search('femur',n): w[IX['upperleg'+c]]=1
    elif re.search('tibia|fibula|patella',n): w[IX['lowerleg'+c]]=1
    elif re.search('toe',n): w[IX['toes'+c]]=1
    elif re.search('metatarsal|cuneiform|cuboid|navicular|talus|calcaneus',n): w[IX['foot'+c]]=1
    elif re.search('finger|thumb|metacarpal|scaphoid|lunate|triquetral|pisiform|trapez|capitate|hamate',n): w[IX['hand'+c]]=1
    else: r(head=1)
    return w
ETI=sorted(OSS); POIDS=np.array([attache(B[k][0]) for k in ETI]); print({OS[i]:int(n) for i,n in zip(*np.unique(POIDS.argmax(1),return_counts=True))})
# ---------------------------------------------------------------- bras et jambes écartés, mâchoire de travers
def bouger(ks,R,o,d=(0,0,0)):
    for k in ks: B[k][1]=((B[k][1]-o)@R.T+o+np.asarray(d)).astype('f4')
OUV,LAC=((13,5),(19,-7),(8,3),(16,4))[VAR-1]; MA=[k for k in OSS if re.search('mandible|lower .*tooth',B[k][0])]; M=P_('mandible'); co=M[M[:,2]>M[:,2].max()-10].mean(0); bouger(MA,rot((0,0,1),LAC)@rot((0,1,0),LAC*.6)@rot((1,0,0),OUV),co,(LAC*.5,1.,-2.5))
dents=q('tooth$'); perdues=list(g.choice(dents,7,replace=False)); print('dents perdues',[B[k][0] for k in perdues])
SEG=[(b,a+'.'+c) for c in 'lr' for a,b in (('upperarm',34),('upperleg',7))]
def poids_doux(X,puiss=4):
    """poids d'un point de chair : les os les plus proches, en douceur"""
    if len(X)>20000:
        q_=X[::12]; w=poids_doux(q_,puiss); d,i=cKDTree(q_).query(X,k=3); k=1/(d+.5); return ((k/k.sum(1,keepdims=True))[...,None]*w[i]).sum(1)
    d=np.stack([a.query(X,workers=-1)[0] for a in ARB],1); w=1/(d+3.)**puiss; w[w<w.max(1,keepdims=True)*.02]=0; return w@POIDS/(w.sum(1,keepdims=True))
ARB=[cKDTree(B[k][1][::3]) for k in ETI]; CH=[k for k in MUSCLES if B[k][0]!='skin' and not re.search('longus colli',B[k][0])]+DISQUES; WT=poids_doux(np.concatenate([B[k][1] for k in CH])); u_=np.cumsum([0]+[len(B[k][1]) for k in CH]); WM={k:WT[a:b] for k,a,b in zip(CH,u_,u_[1:])}; dire('chairs reliées')
SUITE={'upperarm':('upperarm','lowerarm','hand'),'upperleg':('upperleg','lowerleg','foot','toes')}
for ang,b in SEG:
    a,c=b.split('.'); s=1 if c=='l' else -1; R=rot((0,1,0),-ang*s); o=J[b].copy(); I=[IX[f'{y}.{c}'] for y in SUITE[a]]
    for k,w in zip(ETI,POIDS):
        if w[I].sum()>.5: B[k][1]=((B[k][1]-o)@R.T+o).astype('f4')
    for k in WM: w=WM[k][:,I].sum(1)[:,None]; X=B[k][1]; B[k][1]=(X*(1-w)+((X-o)@R.T+o)*w).astype('f4')
    for y in SUITE[a]+({'upperarm':('_doigts',),'upperleg':('_bout',)}[a]): J[f'{y}.{c}']=R@(J[f'{y}.{c}']-o)+o
dire('pose écartée')
# ---------------------------------------------------------------- tendons : des brins le long de chaque muscle disparu
def fil(V,n=26):
    c=V.mean(0); a=np.linalg.svd(V-c,full_matrices=False)[2][0]; t=(V-c)@a; e=np.linspace(t.min(),t.max(),n+1); m=[]; la=[]
    for i in range(n):
        k=(t>=e[i])&(t<=e[i+1])
        if k.sum()>3: m.append(V[k].mean(0)); la.append(np.ptp(V[k]-V[k].mean(0),axis=0).max()/2)
    m=np.array(m); la=np.array(la)
    for _ in range(2): m[1:-1]=(m[:-2]+2*m[1:-1]+m[2:])/4
    return m,la,a
CORDES=[(r'sternocleido',2,3.6,.9),(r'splenius capitis',2,3.,.8),(r'descending part of \w+ trapezius',3,2.8,.8),(r'scalenus (medius|anterior)',1,2.8,.7),(r'sternohyoid',1,2.4,.8),(r'longissimus (thoracis|capitis)',2,3.2,.7),(r'levator scap',1,2.8,.7),
 (r'masseter',3,3.,.7),(r'temporalis',4,2.4,.5),(r'biceps brachii',2,3.4,.85),(r'triceps brachii',2,3.4,.8),(r'brachialis',2,3.,.7),(r'deltoid',2,3.,.7),(r'brachioradialis|flexor carpi radialis|palmaris|extensor carpi ulnaris|extensor digitorum$|flexor carpi ulnaris|extensor carpi radialis longus',2,2.5,.85),(r'digitorum profundus',2,2.2,.6),
 (r'pectoralis major',3,2.8,.6),(r'pectoralis minor',2,2.8,.6),(r'psoas',2,4.,.9),(r'gluteus medius|gluteus maximus',3,3.6,.55),(r'rectus femoris|sartorius|gracilis|semitendinosus',2,3.6,.85),(r'biceps femoris|vastus (lateralis|medialis)|semimembranosus',2,3.8,.65),(r'adductor (longus|magnus)',2,3.4,.5),
 (r'gastrocnemius|soleus',2,3.6,.8),(r'tibialis anterior|fibularis longus|extensor digitorum longus',2,3.,.9),(r'calcaneal tendon',3,3.4,1.),(r'serratus anterior',2,2.4,.4)]
CP,CR,CL=[],[],[]; nb=0
for motif,n,r,pb in CORDES:
    for k in [k for k in CH if re.search(motif,B[k][0])]:
        m,la,a=fil(B[k][1])
        if len(m)<5: continue
        for j in range(n):
            if g.random()>pb*.62: continue
            an=g.uniform(0,2*np.pi); u=np.cross(a,[.3,.9,.2]); u/=np.linalg.norm(u); w=np.cross(a,u); d=(np.cos(an)*u+np.sin(an)*w); t=np.linspace(0,1,len(m)); C=m+d*(la*.42*np.sin(np.pi*np.clip(t,.03,.97))**.7)[:,None]*g.uniform(.2,1.); lg=np.linalg.norm(np.diff(C,axis=0),axis=1).sum(); N=max(8,int(lg/1.2)); T=np.linspace(0,1,N); C=np.stack([np.interp(T,t,C[:,i]) for i in range(3)],1); R=r*g.uniform(.65,1.05)*(.62+.5*np.abs(2*T-1)**1.5)*(1+.18*np.sin(T*g.uniform(9,30)+g.uniform(0,6)))
            if g.random()<.22: c=g.uniform(.3,.7); K=T<c if g.random()<.5 else T>c; C,R=C[K],R[K]*np.clip(np.abs(T[K]-c)*8,.15,1)   # rompu
            CP.append(C); CR.append(R); CL+=[k]*len(C); nb+=1
CP=np.concatenate(CP).astype('f4'); CR=np.concatenate(CR).astype('f4'); TC=cKDTree(CP); dire(nb,'brins de tendons')
cr=P_('parietal|occipital|frontal'); CRC=(cr.min(0)+cr.max(0))/2*[1,1,0]+[0,4,cr[:,2].max()-78]; CRR=np.array([np.ptp(cr[:,0])/2-9,np.ptp(cr[:,1])/2-12,68.])   # l'intérieur du crâne, bouché
# ---------------------------------------------------------------- les nuages : os d'un côté, tissus secs (disques, cartilages) de l'autre
SP,SN,SL=[],[],[]
for i,k in enumerate(ETI):
    if k in perdues: continue
    a,b=semer(B[k][1],B[k][2],.8 if re.search('tooth|phalanx|nasal|lacrimal|metacarpal',B[k][0]) else 1.15,g); 
    if re.search('parietal|occipital|frontal|temporal|sphenoid|ethmoid',B[k][0]): u=a-CRC; u/=np.linalg.norm(u,axis=1,keepdims=True); m=((b*u).sum(1)>-.2)|(a[:,2]<CRC[2]-62); a,b=a[m],b[m]   # le dedans du crâne ne compte pas : il est plein
    SP.append(a); SN.append(b); SL.append(np.full(len(a),i,'i2'))
OSN=Nuage(np.concatenate(SP),np.concatenate(SN),np.concatenate(SL)); a=[semer(B[k][1],B[k][2],1.4,g) for k in DISQUES]; DIN=Nuage(np.concatenate([x[0] for x in a]),np.concatenate([x[1] for x in a]),np.zeros(sum(len(x[0]) for x in a),'i2')); dire(len(OSN.P),'points d\'os')
ORB=np.array([P_('^oeil FJ1317|^oeil FJ1289').mean(0),]); ORB=np.array([[abs(ORB[0,0]-mil)*s+mil,ORB[0,1],ORB[0,2]] for s in (1,-1)]); print('orbites',ORB.round(1).tolist())
VIS=np.array([mil,P_('maxilla')[:,1].min(),P_('maxilla')[:,2].mean()])
MAINC=[(J['hand.'+c]+J['_doigts.'+c])/2 for c in 'lr']; PIEDC=[(J['foot.'+c]+J['_bout.'+c])/2 for c in 'lr']
def lisse(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
PEAU={1:-.24,2:-.12,3:-.30,4:.55}[VAR]
def presence(X):
    """où la peau tient encore (plus de zéro) : par plaques, davantage sur le crâne, un côté du visage, la nuque, les flancs et les mains"""
    n=fbm(X,(80,80,105),10*VAR,4)*2-1; n=n*1.9+.45*(bruit3(X,(9,9,16),10*VAR+7)-.5); z=X[:,2]; zc=J['_cou'][2]; s=1 if VAR%2 else -1; dx=(X[:,0]-mil)*s; tete=lisse(z,zc+15,zc+60)
    b=np.full(len(X),PEAU)
    b=b*(1-tete)+tete*(PEAU+.55*lisse(X[:,1],J['head'][1]-25,J['head'][1]+55)+.30*lisse(dx,5,45)-.25*lisse(-dx,5,45)-.55*lisse(-(X[:,1]-VIS[1]),-26,-6))
    tr=lisse(z,J['spine'][2],J['chest'][2])*(1-lisse(z,zc-20,zc+20)); b+=tr*(.05+.30*lisse(dx,20,110)-.22*lisse(-dx,10,90))
    for c in MAINC+PIEDC: b+=.22*np.exp(-(np.linalg.norm(X-c,axis=1)/95)**4)
    return n+b
def bloc(z0,z1,bx):
    """le champ complet d'une tranche"""
    pad=int(np.ceil(50/v)); o=np.array([int(np.floor(bx[0]/v)),int(np.floor(bx[2]/v)),z0-pad]); n=np.array([int(np.ceil(bx[1]/v))-o[0],int(np.ceil(bx[3]/v))-o[1],z1-z0+2*pad]); G=np.indices(n).reshape(3,-1).T; X=((G+o)*v).astype('f4')
    pres=cKDTree(OSN.P[::9]).query(X,distance_upper_bound=34,workers=-1)[0]<33; k=np.nonzero(pres)[0]; Y=X[k]
    d,l=OSN.champ(Y,30.); e,_=DIN.champ(Y,30.); dc,ic=TC.query(Y,distance_upper_bound=20,workers=-1); ok=np.isfinite(dc); co=np.full(len(Y),25.,'f4'); co[ok]=dc[ok]-CR[ic[ok]]
    cer=(np.sqrt((((Y-CRC)/CRR)**2).sum(1))-1)*60; d=np.minimum(d,cer); e=e+1.6*bruit3(Y,(9,9,9),3)+.3
    plein=np.full(n.prod(),40.,'f4'); plein[k]=np.minimum(np.minimum(d,co),e); plein=plein.reshape(n)
    F=[]
    for r,cr_ in ((23.,2.2),(8.5,1.7),(3.2,1.0)):
        f=fermer(plein,v,r,-1.0 if r<5 else -.4); F.append(nd.gaussian_filter(f,1.0*2/v*.55).ravel()[k])
    m=np.max([np.exp(-(np.linalg.norm(Y-c,axis=1)/105)**6) for c in MAINC],0); m=np.maximum(m,np.max([np.exp(-(np.linalg.norm(Y-c,axis=1)/120)**6) for c in PIEDC],0)*.8); fa=lisse(Y[:,2],J['head'][2]-45,J['head'][2]-15)*(1-m); peau=(F[0]*(1-m)+F[2]*m)*(1-fa)+F[1]*fa
    peau+=.8*(fbm(Y,(7,7,26),21,3)-.5)+.45*(bruit3(Y,(3.6,3.6,14),25)-.5)   # plis
    pr=presence(Y); orb=np.min([np.linalg.norm((Y-c)*[1,.75,1.05],axis=1) for c in ORB],0); pr=np.where(orb<27,np.minimum(pr,-.5+0*pr),pr); nez=np.linalg.norm((Y-VIS-[0,2,26])*[1.2,.7,.8],axis=1); pr=np.where(nez<17,-.6,pr)
    peau=peau+np.clip(-pr,0,.55)*30; tis=np.minimum(peau,np.minimum(co,e)); h=np.clip(.5+(tis-d)/(2*1.5),0,1); f=tis*(1-h)+d*h-1.5*h*(1-h)   # os et tissu fondus sur un millimètre et demi
    R=np.full(n.prod(),20.,'f4'); R[k]=f; R=R.reshape(n); fin=filets(R,o,v,(pad,pad+z1-z0))
    # la même forme, sans ses petits trous : c'est elle qu'on allège pour le jeu
    A=[nd.gaussian_filter(fermer(R,v,r,0.),.55).ravel()[k] for r in (5.5,2.6)]; w=np.maximum(m,fa*.8); S_=np.full(n.prod(),20.,'f4'); S_[k]=np.minimum(A[0]*(1-w)+A[1]*w,f+.2); return fin,filets(S_.reshape(n),o,v,(pad,pad+z1-z0))
def bloc2(z0,z1,m):
    """une tranche, coupée en boîtes séparées si les bras et les mains sont loin du corps"""
    X=allp[m]; h=np.unique(np.floor(X[:,0]/20).astype(int)); G=np.split(h,np.nonzero(np.diff(h)>4)[0]+1); R=[]
    for g_ in G: k=(X[:,0]>=g_[0]*20)&(X[:,0]<(g_[-1]+1)*20); Y=X[k]; R.append(bloc(z0,z1,(Y[:,0].min()-34,Y[:,0].max()+34,Y[:,1].min()-34,Y[:,1].max()+34)))
    return R
allp=OSN.P; zmin,zmax=allp[:,2].min()-28,allp[:,2].max()+28; pas=int(150/v); Z=list(range(int(zmin/v)-1,int(zmax/v)+2,pas)); L=[]
for a in Z:
    m=(allp[:,2]>a*v-55)&(allp[:,2]<(a+pas)*v+55); R=bloc2(a,a+pas,m); L+=R; dire('tranche',a*v,len(R),'boîtes',sum(len(x[0][0]) for x in R))
from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
def finir(L,mini):
    """recolle les tranches, et ne garde que les gros morceaux"""
    P,Q,_=souder(L); T=np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]]); E_=np.concatenate([Q[:,[0,1]],Q[:,[1,2]],Q[:,[2,3]],Q[:,[3,0]]]); nc,lab=connected_components(coo_matrix((np.ones(len(E_)),(E_[:,0],E_[:,1])),shape=(len(P),)*2),directed=False); n=np.bincount(lab); m=(n>mini/v/v)[lab]; print('morceaux',nc,sorted(n.tolist())[-6:]); T=T[m[T[:,0]]]; r=np.cumsum(m)-1; P=P[m]; T=r[T]; assert T.min()>=0; dire(len(P),'points',len(T),'triangles','trous et anses :',int(1-(len(P)-len(T)*1.5+len(T))/2)); return P,T
P,T=finir([x[0] for x in L],2600); P2,T2=finir([x[1] for x in L],30000)
np.savez(N_+f'brut{VAR}.npz',P=P,T=T.astype('i4'),P2=P2,T2=T2.astype('i4'),J=np.array(J,dtype=object),OSP=OSN.P,OSN=OSN.N,OSL=OSN.L,CP=CP,CR=CR,ETI=np.array(ETI),NOMS=np.array([B[k][0] for k in ETI]),POIDS=POIDS,ORB=ORB,VIS=VIS,mil=mil,v=v,CRC=CRC,CRR=CRR); dire('fini',P.min(0).round(),P.max(0).round())
