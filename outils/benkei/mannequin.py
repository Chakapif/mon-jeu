#!/usr/bin/env python3
# mannequin.py : fabrique des gestes sur un corps debout, face à +Z, à partir de quelques poses clés (mains, pieds, bassin, buste). Sans Blender.
# Une pose clé : bassin=(x,y,z) écart depuis le repos ; tour=degrés du bassin ; dos, torse, tete=directions (gauche, haut, devant) ; vrille=degrés de torsion du buste ;
#   main_r / main_l=point de prise dans le monde ; axe_r / axe_l=direction du manche (vers la tête de l'arme) ; doigts_* ; coude_*=vers où part le coude ; pied_r / pied_l=(x,y,z) écart de la cheville, lacet_*=degrés.
import sys,os; sys.path[:0]=[os.path.dirname(os.path.abspath(__file__)),os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]; import numpy as np
from au_sol import Pose,acc; from transposer import vers,axe,quat,repos,U,chercher,CLES
un=lambda a:np.asarray(a,float)/np.linalg.norm(a)
def base(a,f): a=un(a); f=np.asarray(f,float); f=f-(f@a)*a; f=un(f) if np.linalg.norm(f)>1e-6 else un(np.cross(a,[.3,.5,.8])); return np.stack([a,f,np.cross(a,f)],1)
class Corps:
    def __init__(s,j,B,mains):  # mains : {'l': (axe des phalanges, sens des doigts, centre de la prise depuis le poignet), 'r': …}, au repos et dans le monde
        s.j,s.B=j,B; s.N=j['nodes']; s.par={c:i for i,n in enumerate(s.N) for c in n.get('children',[])}; os_=sorted({x for k in j['skins'] for x in k['joints']}); s.C={k:chercher(s.N,k,os_) for k in CLES}; s.R=repos(j,B); s.mains=mains; s.ordre=[]
        def d(i): s.ordre.append(i) if i in set(os_) else None; [d(c) for c in s.N[i].get('children',[])]
        d(s.C['hips']); s.loc={i:np.linalg.inv(s.R[s.par[i]])@s.R[i] for i in s.ordre}; s.T=lambda k:s.R[s.C[k]][:3,3]
    def deux(s,O,G,a,b,c,haut):  # épaule-coude-poignet ou hanche-genou-cheville
        l1,l2=np.linalg.norm(s.T(b)-s.T(a)),np.linalg.norm(s.T(c)-s.T(b)); v=G-O; d=np.clip(np.linalg.norm(v),abs(l1-l2)*1.05,(l1+l2)*.992); v=un(v); x=(l1*l1-l2*l2+d*d)/(2*d); h=np.sqrt(max(l1*l1-x*x,0)); p=un(haut-(haut@v)*v); return un(v*x+p*h),un(v*(d-x)-p*h)
    def poser(s,g):
        C,X,D=s.C,{},{}; I3=np.eye(3); up=np.array([0,1.,0]); Y=lambda a:axe(up,np.radians(a)); K=lambda d:vers(up,un(d)); D[C['hips']]=K(g.get('hanches',(0,1,0)))@Y(g.get('tour',0)); D[C['spine']]=K(g['dos'])@Y(g.get('tour',0)+g.get('vrille',0)*.4); D[C['chest']]=K(g['torse'])@Y(g.get('tour',0)+g.get('vrille',0)); D[C['head']]=K(g['tete'])@Y(g.get('regard',0))
        inv={v:k for k,v in C.items() if v is not None}
        for i in s.ordre:
            if i==C['hips']: m=s.R[i].copy(); m[:3,3]+=np.asarray(g['bassin'],float)
            else: m=X[s.par[i]]@s.loc[i]
            q=inv.get(i,''); c=q[-1:] ; sg=1 if c=='l' else -1
            if q.startswith('upperarm.'):
                a0,f0,o=s.mains[c]; Dh=base(g['axe_'+c],g['doigts_'+c])@base(a0,f0).T; G=np.asarray(g['main_'+c],float)-Dh@o; u1,u2=s.deux(m[:3,3],G,q,'lowerarm.'+c,'hand.'+c,np.asarray(g.get('coude_'+c,(sg*.6,-1,-.4)),float)); Dc=D[C['chest']]; D[i]=vers(Dc@(s.T('lowerarm.'+c)-s.T(q)),u1)@Dc; D[C['lowerarm.'+c]]=vers(D[i]@(s.T('hand.'+c)-s.T('lowerarm.'+c)),u2)@D[i]; D[C['hand.'+c]]=Dh
            if q.startswith('upperleg.'):
                y=g.get('lacet_'+c,8*sg); G=s.T('foot.'+c)+np.asarray(g.get('pied_'+c,(0,0,0)),float); u1,u2=s.deux(m[:3,3],G,q,'lowerleg.'+c,'foot.'+c,Y(y)@np.array([0,.05,1.])); Dc=Y(y*.6+g.get('tour',0)*.4); D[i]=vers(Dc@(s.T('lowerleg.'+c)-s.T(q)),u1)@Dc; D[C['lowerleg.'+c]]=vers(D[i]@(s.T('foot.'+c)-s.T('lowerleg.'+c)),u2)@D[i]; D[C['foot.'+c]]=Y(y)@axe([1,0,0],np.radians(g.get('pointe_'+c,0)))
            if i in D: m=m.copy(); m[:3,:3]=D[i]@U(s.R[i])*np.linalg.norm(m[:3,:3],axis=0)
            X[i]=m
        return X
    def local(s,X): W=s.R; return {i:np.linalg.inv(X[s.par[i]] if s.par[i] in X else W[s.par[i]])@X[i] for i in s.ordre}
    def aj(s,A,ty,mm=False):
        A=np.ascontiguousarray(A,'<f4'); B,j=s.B,s.j; B.extend(b'\0'*(-len(B)%4)); j['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=A.nbytes)); B.extend(A.tobytes()); a=dict(bufferView=len(j['bufferViews'])-1,componentType=5126,count=len(A),type=ty); mm and a.update(min=[float(A.min())],max=[float(A.max())]); j['accessors'].append(a); return len(j['accessors'])-1
    def geste(s,nom,cles,depuis=None,entree=.14,sortie=.22,vers_=None):  # cles : [(temps, {réglages}, douceur)] ; un réglage absent garde sa valeur ; depuis : geste dont la première image sert de départ et d'arrivée
        L=[]; e={}
        for t,g,*w in cles: e={**e,**g}; L.append((t,dict(e),w[0] if w else 'doux'))
        D_=L[-1][0]; n=int(round(D_*30))+1; P0=None
        if depuis: a=next(x for x in s.j['animations'] if x['name']==depuis); M=Pose(s.j,s.B,a).mondes(0.); P0={i:np.linalg.inv(M[s.par[i]])@M[i] for i in s.ordre}
        if vers_: a=next(x for x in s.j['animations'] if x['name']==vers_); M=Pose(s.j,s.B,a).mondes(0.); P1={i:np.linalg.inv(M[s.par[i]])@M[i] for i in s.ordre}
        else: P1=P0
        rots={i:[] for i in s.ordre}; hp=[]
        for z in range(n):
            t=min(z/30,D_); k=max(q for q in range(len(L)-1) if L[q][0]<=t+1e-6) if t>0 else 0; (t0,g0,_),(t1,g1,w)=L[k],L[k+1]; u=np.clip((t-t0)/(t1-t0),0,1); u={'doux':u*u*(3-2*u),'part':u*u,'arrive':1-(1-u)**2,'sec':u**2.6,'droit':u}[w]; g={}
            for q in g1: a,b=np.asarray(g0.get(q,g1[q]),float),np.asarray(g1[q],float); g[q]=a*(1-u)+b*u
            Q=s.local(s.poser(g)); fa=np.clip(1-t/entree,0,1) if P0 else 0; fb=np.clip(1-(D_-t)/sortie,0,1) if P1 else 0
            for i in s.ordre:
                q=quat(U(Q[i])); p=Q[i][:3,3]
                for f,P in ((fa,P0),(fb,P1)):
                    if f>0: f=f*f*(3-2*f); r=quat(U(P[i])); r=-r if r@q<0 else r; q=q*(1-f)+r*f; q/=np.linalg.norm(q); p=p*(1-f)+P[i][:3,3]*f
                rots[i].append(-q if rots[i] and rots[i][-1]@q<0 else q)
                if i==s.C['hips']: hp.append(p)
        s.j['animations']=[x for x in s.j['animations'] if x['name']!=nom]; t=s.aj(np.arange(n)[:,None]/30,'SCALAR',True); a=dict(name=nom,channels=[],samplers=[])
        for i,r in rots.items(): a['samplers'].append(dict(input=t,output=s.aj(np.array(r),'VEC4'),interpolation='LINEAR')); a['channels'].append(dict(sampler=len(a['samplers'])-1,target=dict(node=i,path='rotation')))
        a['samplers'].append(dict(input=t,output=s.aj(np.array(hp),'VEC3'),interpolation='LINEAR')); a['channels'].append(dict(sampler=len(a['samplers'])-1,target=dict(node=s.C['hips'],path='translation'))); s.j['animations'].append(a); print('geste',nom,round(D_,2),'s')
