#!/usr/bin/env python3
"""Vagues : le joueur type (butin, boutique, quêtes) et ce que chaque vague lui prend.
Usage : simu_vagues.py <dossier du jeu>. Lit butin, prix, objets et vagues dans les données ;
refait en court les règles de butin.gd et marchand.gd (à reprendre si elles changent).
Combat calé sur une vague 15 qui dure 27 s et retire 70 % de la vie."""
import json,random,sys,os,statistics as st
W=os.path.join(sys.argv[1] if len(sys.argv)>1 else '.','scripts/bdd/data/')
J=lambda f:json.load(open(W+f))
ob={o['id']:o for o in J('objets.json')}
for o in J('essai/objets.json'): ob.setdefault(o['id'],{}).update(o)
but={**J('butin.json'),**J('essai/butin.json')}
mar={**J('marchand.json'),**J('essai/marchand.json')}
RAR={r['id']:r for r in J('raretes.json')}; RL=list(RAR)
M=lambda r:RAR[r]['multiplicateur']
fac=lambda n:1+.1*(n-1)
SORTES={}
for o in ob.values():
    if o.get('emplacement'): SORTES.setdefault(o['emplacement'],[]).append(o['id'])
PLACES={s:(2 if s in('anneau','bijou') else 1) for s in SORTES}
stat=lambda i,r,n:tuple(round(ob[i].get(c,0)*M(r)*fac(n)) for c in('degats','armure','pv_max','mana_max'))
def force(p):
    d,a,v,m=stat(*p); return d if ob[p[0]]['emplacement']=='arme' else a+v+m
class Heros:
    def __init__(s): s.n=1;s.sac={k:[] for k in SORTES};s.sac['arme']=[('arc','commun',1)];s.or_=0;s.tues=0;s.q=0
    def porte(s,k): return sorted(s.sac[k],key=force)[-PLACES[k]:]
    def mieux(s,k):
        p=s.porte(k); return 0 if len(p)<PLACES[k] else force(p[0])
    def donne(s,p):
        k=ob[p[0]]['emplacement']; s.sac[k].append(p); s.sac[k].sort(key=force)
        while len(s.sac[k])>PLACES[k]:
            v=s.sac[k].pop(0); s.or_+=int(ob[v[0]]['valeur']*M(v[1])*mar['multiplicateur_rachat'])
    def armure(s): return min(sum(stat(*p)[1] for k in SORTES for p in s.porte(k))/fac(s.n)*.002,.7)
    def pv(s): return 1000*fac(s.n)+sum(stat(*p)[2] for k in SORTES for p in s.porte(k))
    def F(s):  # par rapport au niveau : 2 = tout légendaire
        return 1+sum(stat(*p)[0] for p in s.porte('arme'))/30/fac(s.n)
def choisir(R,l,p='poids'):
    return R.choices(l,[x[p] for x in l])[0]
def fouille(h,R):
    c=choisir(R,but['categories'])['categorie']
    if c=='potion': return
    if c=='pieces': h.or_+=R.randint(30,120); return
    i=choisir(R,but['armes' if c=='arme' else 'armures'])['objet']
    k=ob[i]['emplacement']
    if k!='arme' and h.mieux(k)>0:
        vides=[l for l in but['armures'] if h.mieux(ob[l['objet']]['emplacement'])==0]
        if vides: i=choisir(R,vides)['objet'];k=ob[i]['emplacement']
    r=R.choices(RL,[RAR[x]['chance'] for x in RL])[0]
    for x in RL[RL.index(r):]:
        if force((i,x,h.n))<=h.mieux(k): continue
        if x=='legendaire' and R.random()>=but['chance_de_monter_en_legendaire']: break
        r=x;break
    h.donne((i,r,h.n))
def valeur(h,p):
    """Ce qu'une pièce rapporte : armure et vie d'abord, l'arme au même poids."""
    k=ob[p[0]]['emplacement'];q=h.porte(k); a=stat(*p);b=stat(*q[0]) if len(q)>=PLACES[k] else (0,0,0,0)
    f=fac(h.n)
    return (a[0]-b[0])/30/f*1.0+(a[1]-b[1])*.002/f*1.5+(a[2]-b[2])/1000/f
def boutique(h,R):
    parts=mar['raretes_par_reputation'][min(h.q,10)]
    etal=[(i,R.choices(list(parts),list(parts.values()))[0],h.n) for k in SORTES for i in SORTES[k]]
    prix=lambda p:round(ob[p[0]]['valeur']*M(p[1])*(1+.02*(h.n-1)))
    while True:
        l=[(valeur(h,p)/prix(p),p) for p in etal if prix(p)<=h.or_ and valeur(h,p)>.002]
        if not l:return
        p=max(l)[1]; h.or_-=prix(p); etal.remove(p); h.donne(p)
def joueur(R,quete=True,leg=True,shop=(3,5,7,9),part=.8,depart=1,par=1,prem=3,
           quota=10,une_par_vague=False,gain=None,vagues=9):
    """quota : squelettes par quête ; une_par_vague : rendue seulement entre deux vagues ;
    gain(v) : part d'expérience et de butin en plus à la vague v."""
    h=Heros();h.n=depart; out={}; xp=0.0
    for v in range(1,vagues+1):
        if v in shop: boutique(h,R)
        out[v]=dict(n=h.n,arm=h.armure(),F=h.F(),pv=h.pv()/(1000*fac(h.n)),or_=h.or_,q=h.q,
          rar=[max((p[1] for p in h.porte(k)),key=RL.index,default='-') for k in SORTES])
        nb=int(prem+(v-1)*par)
        b=gain(v) if gain else 0.0
        xp+=nb*(1+b); h.tues+=nb; h.n=min(h.n+int(xp),60); xp-=int(xp)
        for _ in range(nb):
            if R.random()<part:
                fouille(h,R)
                if b and R.random()<b: fouille(h,R)
        rendues=0
        while quete and (h.tues//quota>h.q if not une_par_vague else rendues<1 and nb>=quota):
            rendues+=1;h.q+=1;h.n=min(h.n+1,60)
            if leg:
                c=max(((valeur(h,(i,'legendaire',h.n)),i) for k in SORTES for i in SORTES[k]))[1]
                h.donne((c,'legendaire',h.n))
    return out
def combat(v,e,K,c,hv=.1,hd=.05,nb=None,ref=.55,boule=6.8,mono=22.7,touche=1.0,trace=False):
    """Encerclé, sans esquive, au rythme de sorts relevé dans la vague de calage."""
    n=nb if nb is not None else v+2
    lents=[4,5,4]; rap=round(n*.34) if v>=2 else 0; tir=round(n*.2) if v>=3 else 0
    E=[]
    for i in range(n):
        r=i%3==1 and rap>0
        if r: rap-=1
        if i%3==2 and tir>0: tir-=1;E.append([2,1])
        else: E.append([2 if r else lents[i%3],0])
    hv=1+hv*(v-1);hd=1+hd*(v-1)
    E=[[t*K*hv/e['F'],d] for t,d in E]   # vie en dégâts de base
    perdu=0;t=0;dt=.1;prochaine=6.1;coups=0
    while E and t<300:
        t+=dt
        bloque=2.0<=t%7.4<4.0
        for x in E:
            if t>(1.5 if x[1] else 2.5) and not bloque: perdu+=.01*hd/ref*touche*dt*(1-e['arm'])/e['pv']
        if t>=prochaine:
            prochaine+=boule
            z=[x for x in E if not x[1]] or E
            for x in z:x[0]-=135
            coups+=len(z)
        if t>3 and E:
            min(E,key=lambda x:x[0])[0]-=mono*dt
        E=[x for x in E if x[0]>0]
    return t,perdu,(coups+.42*t)/n
LEG=dict(arm=.7,F=2.0,pv=9384/6900,n=60)
if __name__=='__main__':
    V={**J('vagues.json'),**J('essai/vagues.json')}
    N=3000
    def moyen(**k):
        L=[joueur(random.Random(i),prem=V['premiere_vague'],par=V['par_vague'],**k) for i in range(N)]
        return {v:{q:st.mean(x[v][q] for x in L) for q in('n','arm','F','pv','q')} for v in range(1,10)}
    t,p,c=combat(15,LEG,80,None,ref=1); print(f"calage, vague 15 : {t:.0f} s, {p*100:.0f} %, {c:.1f} coups par mort")
    k=V.get('part_du_coup',1.0)
    for nom,b in (('joueur type (butin et boutique)',moyen(quete=False)),('avec les légendaires des quêtes',moyen()),
                  ('butin ramassé à moitié',moyen(quete=False,part=.5)),('tout légendaire',{v:LEG for v in range(1,10)})):
        print('\n'+nom)
        for v in range(1,10):
            e=b[v];nb=int(V['premiere_vague']+(v-1)*V['par_vague'])
            t,p,c=combat(v,e,85,None,hv=V['vie_par_vague'],hd=V['degats_par_vague'],nb=nb)
            print(f"  vague {v} : {nb} ennemis, niveau {e['n']:.0f}, armure {e['arm']*100:.0f} %, dégâts x{e['F']:.2f} | {t:.0f} s, {p*k*100:.0f} % de la vie, {p*k*100/t:.1f} % par s, {c:.1f} coups par mort")
