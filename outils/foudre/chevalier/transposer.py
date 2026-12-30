#!/usr/bin/env python3
# transposer.py corps.glb sortie.glb dossier_des_gestes nom=Fichier/Clip … [ecart=8] [jambe=1.2] [garder=1 : garde aussi les anciens gestes] [zero=1 : le corps flottait debout, ses pieds sont ramenés à la hauteur zéro] : pose nos gestes sur un corps humanoïde, sans Blender ni serveur (numpy, quelques secondes).
# Même calcul que gestes.py. Le corps doit être debout, face à +Z ; ses anciens gestes sont remplacés. Les morts sont posées au sol (au_sol.py).
import sys,os,re,json,struct; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import numpy as np
from au_sol import lire,acc,rot,Pose,poser,corps,chair,bas
M={'hips':r'hips|||pelvis','spine':r'spine|spine1\.001|spine_?01','chest':r'chest|||torso|||spine2|||spine_?03','head':r'head','upperarm.':r'@_arm|upper ?_?arm[._]@|@arm','lowerarm.':r'@_elbow|(fore|lower) ?_?arm[._]@|@forearm','hand.':r'@_wrist|hand[._]@|@hand','upperleg.':r'@_leg|(thigh|upperleg)[._]@|@upleg','lowerleg.':r'@_knee|(lower ?leg|shin|calf)[._]@|@leg','foot.':r'@_ank\w*|foot[._]@|@foot','arme':r'arme|handslot[._]r'}
CLES=['hips','spine','chest','head']+[k+c for k in ('upperarm.','lowerarm.','hand.','upperleg.','lowerleg.','foot.') for c in 'lr']+['arme']
def chercher(N,cle,seuls):
    for m in (M[cle] if cle in M else M[cle[:-1]].replace('@','(?:'+{'l':'l|left','r':'r|right'}[cle[-1]]+')')).split('|||'):
        for i in seuls:
            n=(N[i].get('name') or '').replace('mixamorig:','').lower()
            if re.fullmatch(m,n) or re.fullmatch(m,re.sub(r'(_\d+)$','',n)): return i
def U(m): return m[:3,:3]/np.linalg.norm(m[:3,:3],axis=0)
def vers(a,b):  # rotation la plus courte de a vers b
    a,b=a/np.linalg.norm(a),b/np.linalg.norm(b); v=np.cross(a,b); c=a@b
    if c<-.99999: u=np.cross(a,[1,0,0]) if abs(a[0])<.9 else np.cross(a,[0,1,0]); u/=np.linalg.norm(u); return 2*np.outer(u,u)-np.eye(3)
    K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def axe(u,a): u=np.asarray(u,float)/np.linalg.norm(u); K=np.array([[0,-u[2],u[1]],[u[2],0,-u[0]],[-u[1],u[0],0]]); return np.eye(3)+np.sin(a)*K+(1-np.cos(a))*K@K
def quat(R):
    t=np.trace(R); i=int(np.argmax([R[0,0],R[1,1],R[2,2]]))
    if t>0: s=2*np.sqrt(t+1); q=[(R[2,1]-R[1,2])/s,(R[0,2]-R[2,0])/s,(R[1,0]-R[0,1])/s,s/4]
    else: j,k=(i+1)%3,(i+2)%3; s=2*np.sqrt(max(1+R[i,i]-R[j,j]-R[k,k],1e-12)); q=[0]*4; q[i]=s/4; q[j]=(R[j,i]+R[i,j])/s; q[k]=(R[k,i]+R[i,k])/s; q[3]=(R[k,j]-R[j,k])/s
    q=np.array(q); return q/np.linalg.norm(q)
def repos(j,B):  # matrices de repos dans la scène : celles de la peau si elle existe, sinon les nœuds
    W=Pose(j,B,dict(channels=[],samplers=[])).mondes(0); W=[w.copy() for w in W]
    for sk in j.get('skins',[]):
        if 'inverseBindMatrices' not in sk: continue
        I=acc(j,B,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float); R=[np.linalg.inv(x) for x in I]; A=W[sk['joints'][0]]@np.linalg.inv(R[0])  # la peau et la scène, à un changement de repère près
        if np.abs(A-np.eye(4)).max()<1e-3 or 1:
            for x,r in zip(sk['joints'],R): W[x]=A@r
    return W
def transposer(e,s,K,G,ecart=0.,jambe=0.,garder=0,zero=0):
    j,B=lire(e); N=j['nodes']; par={c:i for i,n in enumerate(N) for c in n.get('children',[])}; os_=sorted({x for sk in j['skins'] for x in sk['joints']}); C={k:chercher(N,k,os_) for k in CLES}; print('os',{k:N[v].get('name') if v is not None else None for k,v in C.items()}); q=[k for k,v in C.items() if v is None and k!='spine']
    if q: sys.exit('os introuvables : '+', '.join(q))
    def sous(i,p):
        while i is not None and i!=p: i=par.get(i)
        return i==p
    q=[N[C[a]].get('name') for a,b in [(x+c,y+c) for x,y in (('hand.','lowerarm.'),('foot.','lowerleg.')) for c in 'lr']+[('head','chest')] if not sous(C[a],C[b])]
    if q: sys.exit('os détachés de leur membre : '+', '.join(q))
    R0=repos(j,B); T=lambda k:R0[C[k]][:3,3]; ordre=[]
    def desc(i): ordre.append(i); [desc(c) for c in N[i].get('children',[])]
    [desc(i) for i in range(len(N)) if i not in par]; loc={i:(np.linalg.inv(R0[par[i]])@R0[i] if i in par else R0[i]) for i in ordre}; inv={v:k for k,v in C.items() if v is not None}
    if T('head')[1]-T('hips')[1]<.5*np.linalg.norm(T('head')-T('hips')) or T('upperarm.l')[0]<T('upperarm.r')[0]: sys.exit('le corps n\'est pas debout face à +Z : passe par poser-gestes')
    j['animations']=[x for x in j.get('animations',[]) if garder and x['name'] not in [g.split('=',1)[0] for g in G]]; morts=[]; src={}
    def ajoute(a,t,mm=False):
        while len(B)%4: B.append(0)
        a=np.asarray(a,'<f4'); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=a.nbytes)); B.extend(a.tobytes()); d=dict(bufferView=len(j['bufferViews'])-1,componentType=5126,count=len(a),type=t); mm and d.update(min=[float(a.min())],max=[float(a.max())]); j['accessors'].append(d); return len(j['accessors'])-1
    for g in G:
        nom,f=g.split('=',1); fi,clip=f.split('/',1)
        if fi not in src:
            p=next((x for x in (f'{K}/{fi}.glb',f'{K}/Rig_Medium_{fi}.glb') if os.path.isfile(x)),None)
            if not p: sys.exit('pas de fichier de gestes '+fi)
            sj,sB=lire(p); so=sorted({x for sk in sj.get('skins',[]) for x in sk['joints']}) or range(len(sj['nodes'])); src[fi]=(sj,sB,{k:chercher(sj['nodes'],k,so) for k in CLES},repos(sj,sB))
        sj,sB,S,S0=src[fi]; a=next((x for x in sj['animations'] if x['name']==clip),None)
        if a is None: print('geste introuvable',clip,[x['name'] for x in sj['animations']]); continue
        V=lambda k:S0[S[k]][:3,3]; g1=T('upperarm.l')-T('upperarm.r'); g0=V('upperarm.l')-V('upperarm.r'); Y=axe([0,1,0],np.arctan2(-g1[2],g1[0])-np.arctan2(-g0[2],g0[0])); sol=min(T('foot.l')[1],T('foot.r')[1]); k=(T('hips')[1]-sol)/(V('hips')[1]-V('foot.l')[1]); QA={}
        for c in 'lr':
            for x,y in (('upperarm.','lowerarm.'),('lowerarm.','hand.'),('upperleg.','lowerleg.'),('lowerleg.','foot.')): QA[x+c]=vers(T(y+c)-T(x+c),Y@(V(y+c)-V(x+c)))
            QA['hand.'+c]=QA['lowerarm.'+c]
        def cadre(l,g): l=l/np.linalg.norm(l); g=g-l*(g@l); g/=np.linalg.norm(g); return np.stack([l,g,np.cross(l,g)],1)
        QA['arme']=cadre(Y@U(S0[S['arme']])[:,1],Y@U(S0[S['arme']])[:,0])@cadre(np.array([-.01,-2.98,-.29]),np.array([1.,0,0])).T  # la lame, puis la garde
        P=Pose(sj,sB,a); D_=max(t.max() for _,_,t,_ in P.C); n=int(round(D_*30))+1; al=jambe/1.08 if jambe and ('Running' in clip or 'Walking' in clip) else 1; rots={i:[] for i in inv}; hp=[]; h=C['hips']; face=Y@np.array([0,0,1.])
        for z in range(n):
            Wt=P.mondes(min(z/30,D_)); X={}
            for i in ordre:
                m=X[par[i]]@loc[i] if i in par else loc[i].copy(); q=inv.get(i)
                if q and S.get(q) is not None:
                    D=Y@U(Wt[S[q]])@U(S0[S[q]]).T@Y.T
                    if q[:-1]=='upperarm.' and ecart: D=axe(face,np.radians(ecart)*(1 if q[-1]=='l' else -1))@D
                    e_=np.linalg.norm(m[:3,:3],axis=0); m=m.copy(); m[:3,:3]=(D@QA.get(q,np.eye(3))@U(R0[i]))*e_
                    if q=='hips': m[:3,3]=T('hips')+Y@(Wt[S[q]][:3,3]-V('hips'))*k
                    b=np.linalg.inv(X[par[i]])@m if i in par else m; r=quat(U(b)); rots[i].append(-r if rots[i] and rots[i][-1]@r<0 else r)
                    if q=='hips': hp.append(b[:3,3])
                X[i]=m
        t=ajoute(np.arange(n)[:,None]*al/30,'SCALAR',True); A=dict(name=nom,channels=[],samplers=[])
        for i,r in rots.items():
            if r: A['samplers'].append(dict(input=t,output=ajoute(r,'VEC4'),interpolation='LINEAR')); A['channels'].append(dict(sampler=len(A['samplers'])-1,target=dict(node=i,path='rotation')))
        A['samplers'].append(dict(input=t,output=ajoute(hp,'VEC3'),interpolation='LINEAR')); A['channels'].append(dict(sampler=len(A['samplers'])-1,target=dict(node=h,path='translation'))); j['animations'].append(A); print('geste',nom,'<-',f,round((n-1)*al/30,2),'s, taille ×',round(k,2))
        if re.search(r'(?i)death|mort|lie_',f): morts.append(nom)
    if zero:
        N1=[x for x in j['animations'] if x['name'] in [g.split('=',1)[0] for g in G] and x['name'] not in morts]; P=Pose(j,B,N1[0]); L=chair(j,corps(j,B,sans=r'(?i)cloak|cape|hood|drape|tabard|cloth'),{i for i in C.values() if i is not None}); M=P.mondes(0); b0=bas(L,M); d=np.linalg.inv(M[P.par[C['hips']]][:3,:3])@[0,b0,0] if C['hips'] in P.par else np.array([0,b0,0]); print('pieds ramenés de',round(b0,3),'à zéro')
        for A in N1:
            ac=j['accessors'][A['samplers'][A['channels'][-1]['sampler']]['output']]; o=j['bufferViews'][ac['bufferView']]['byteOffset']; Y_=np.frombuffer(bytes(B[o:o+ac['count']*12]),'<f4').reshape(-1,3)-d; B[o:o+ac['count']*12]=Y_.astype('<f4').tobytes()
    j['buffers'][0]['byteLength']=len(B); t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); B+=b'\0'*(-len(B)%4); j['buffers'][0]['byteLength']=len(B); t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4); open(s,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(B))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(B),b'BIN\0')+bytes(B))
    if morts: poser(s,s,morts,{i for i in C.values() if i is not None})
    print('ÉCRIT',s,round(os.path.getsize(s)/1e6,1),'Mo')
if __name__=='__main__':
    o=dict(a.split('=') for a in sys.argv[4:] if re.match(r'(ecart|jambe|garder|zero)=',a)); transposer(sys.argv[1],sys.argv[2],sys.argv[3],[a for a in sys.argv[4:] if not re.match(r'(ecart|jambe|garder|zero)=',a)],float(o.get('ecart',0)),float(o.get('jambe',0)),int(o.get('garder',0)),int(o.get('zero',0)))
