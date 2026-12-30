#!/usr/bin/env python3
"""Caractéristiques : le joueur type et les vagues, aujourd'hui et avec le plan.
Usage : simu_caracteristiques.py <dossier du jeu> [chemin de simu_vagues.py].
S'appuie sur simu_vagues.py (butin, boutique, combat) et y ajoute les modèles d'objets."""
import importlib.util,os,random,statistics as st,sys
ICI=os.path.dirname(os.path.abspath(__file__))
SV=sys.argv[2] if len(sys.argv)>2 else os.path.join(ICI,'simu_vagues.py')
sp=importlib.util.spec_from_file_location('sv',SV); sys.argv=[SV,sys.argv[1]]
sv=importlib.util.module_from_spec(sp); sp.loader.exec_module(sv)
ob,but,mar,RAR,RL,SORTES,PLACES,fac=sv.ob,sv.but,sv.mar,sv.RAR,sv.RL,sv.SORTES,sv.PLACES,sv.fac

# --- Le plan ---
PREMIERE=dict(commun=0,peu_commun=6,rare=12,epique=16,legendaire=20)
SUITE=dict(commun=0,peu_commun=0,rare=6,epique=8,legendaire=10)
NB=dict(commun=0,peu_commun=1,rare=2,epique=3,legendaire=4)
POIDS={k:.5 for k in SORTES}; POIDS.update(arme=6,casque=1,epaules=1,torse=1,jambes=1,bouclier=1)
MODELES=dict(force='FECH',agilite='ACEH',intelligence='IEHC',critique='CHEI',hate='HCEI',endurance='EICH')
CLES=list(MODELES)
PAR_100=.06; MAX_C,MAX_H=.35,.25
assert sum(POIDS[k]*PLACES[k] for k in SORTES)==16

def points(p):
    i,r,n,m=p; w=POIDS[ob[i]['emplacement']]*fac(n)
    return {c:(PREMIERE if j==0 else SUITE)[r]*w for j,c in enumerate(MODELES[m][:NB[r]])}
def stats(p):
    """dégâts d'arme, armure, vie, puis les points : la qualité ne multiplie plus que l'armure."""
    i,r,n,m=p;o=ob[i]
    return (o.get('degats',0) or 0)*fac(n),(o.get('armure',0) or 0)*sv.M(r)*fac(n),(o.get('pv_max',0) or 0)*fac(n),points(p)
def bilan(pieces,n,arme_carac):
    """(dégâts d'arme, dégâts des sorts, vie, armure), 1 = un héros nu de ce niveau."""
    f=fac(n);d=a=v=0;t=dict.fromkeys('FAICHE',0)
    for p in pieces:
        x=stats(p);d+=x[0];a+=x[1];v+=x[2]
        for c,q in x[3].items():t[c]+=q
    c=1+min(t['C']/f/100*PAR_100,MAX_C);h=1+min(t['H']/f/100*PAR_100,MAX_H)
    b=lambda k:(1+t[k]/1000/f+d/30/f)*c*h
    return b(arme_carac),b('I'),1+(v+t['E'])/1000/f,min(a/f*.002,.7)
def plein(r,m,n=1,vie=True):
    """16 pièces de même qualité ; bijoux de vie."""
    l=[]
    for k in SORTES:
        i=max(SORTES[k],key=lambda i:(ob[i].get('degats') or 0)+(ob[i].get('armure') or 0)+2*(ob[i].get('pv_max') or 0)*vie)
        l+=[(i,r,n,m)]*PLACES[k]
    return l
if __name__=='__main__':
    print('16 pièces, modèle de l\'arme : dégâts arme, sorts, vie, armure | aujourd\'hui : dégâts, vie')
    for r in RL:
        b=bilan(plein(r,'force'),1,'F');M=sv.M(r)
        print('  %-10s %.2f %.2f %.2f %.2f | %.2f %.2f'%(r,*b,1+M/3,1+.19*M))
    print('légendaire, par modèle, au niveau 1 (arme, sorts, vie) :')
    for m in CLES: print('  %-12s %.2f %.2f %.2f'%(m,*bilan(plein('legendaire',m),1,'F')[:3]))

# --- Le joueur type avec des modèles ---
class Heros(sv.Heros):
    """sac : (id, qualité, niveau, modèle). Le meilleur d'un emplacement est celui qui le sert le mieux."""
    mix=.75
    def __init__(s):
        super().__init__(); s.sac['arme']=[('arc','commun',1,'agilite')]
    def pieces(s): return [p for k in SORTES for p in s.sac[k]]
    def b(s,pieces=None): return bilan(s.pieces() if pieces is None else pieces,s.n,'A')
    def note(s,b): return (b[0]*.55+b[1]*.45)*b[2]/(1-b[3])   # dégâts x résistance
    def cote(s,p): return sv.M(p[1])*fac(p[2])
    def mieux(s,k):
        q=s.sac[k]; return 0 if len(q)<PLACES[k] else min(s.cote(p) for p in q)
    def gain(s,p):
        k=ob[p[0]]['emplacement'];avant=s.note(s.b())
        if len(s.sac[k])<PLACES[k]: return s.note(s.b(s.pieces()+[p]))/avant-1,None
        g=[]
        for v in s.sac[k]:
            l=s.pieces();l.remove(v);g.append((s.note(s.b(l+[p]))/avant-1,v))
        return max(g,key=lambda x:x[0])
    def donne(s,p):
        k=ob[p[0]]['emplacement'];g,v=s.gain(p)
        if g<=0: v=p
        else:
            s.sac[k].append(p)
            if v: s.sac[k].remove(v)
        if v: s.or_+=int(ob[v[0]]['valeur']*sv.M(v[1])*mar['multiplicateur_rachat'])
        return g>0
def modele(h,R,i,mix=None):
    """Le mélange : le plus souvent la caractéristique de l'arme en main, sinon au hasard."""
    arme=ob[i]['emplacement']=='arme'
    sien={'arc':'agilite','arbalete':'agilite','dague':'agilite','baton':'intelligence'}.get(i,'force') if arme else 'agilite'
    if R.random()<(h.mix if mix is None else mix): return sien
    return R.choice([sien,'critique','hate']) if arme else R.choice(CLES)
def ameliorations(h,x): return [i for k in SORTES for i in SORTES[k] if sv.M(x)*fac(h.n)>h.mieux(k)+1e-9 and (k!='arme' or i in('arc','arbalete'))]
def fouille(h,R):
    """butin.gd avec #337, la force remplacée par la cote (qualité x niveau)."""
    c=sv.choisir(R,but['categories'])['categorie']
    if c=='potion': return
    if c=='pieces': h.or_+=R.randint(30,120); return
    i=sv.choisir(R,but['armes' if c=='arme' else 'armures'])['objet'];k=ob[i]['emplacement']
    r=R.choices(RL,[RAR[x]['chance'] for x in RL])[0]
    vides=[l for l in but['armures'] if h.mieux(ob[l['objet']]['emplacement'])==0]
    if k!='arme' and h.mieux(k)>0 and vides: i=sv.choisir(R,vides)['objet']
    else:
        for p in (['legendaire'] if r=='legendaire' else ['epique','legendaire']):
            if sv.M(p)*fac(h.n)>h.mieux(k)+1e-9: break
            l=ameliorations(h,p)
            if l:
                a={}
                for j in l: a[ob[j]['emplacement']]=h.mieux(ob[j]['emplacement'])
                s=min(a.values())+.03*3*fac(h.n);q=R.choice([x for x in a if a[x]<=s])
                i=R.choice([j for j in l if ob[j]['emplacement']==q]);break
    k=ob[i]['emplacement']
    for x in RL[RL.index(r):]:
        if sv.M(x)*fac(h.n)<=h.mieux(k)+1e-9: continue
        if x=='legendaire' and r!='legendaire' and R.random()>=but['chance_de_monter_en_legendaire']: break
        r=x;break
    if k=='arme' and i not in('arc','arbalete'): h.or_+=int(ob[i]['valeur']*sv.M(r)*mar['multiplicateur_rachat']);return
    h.trouve[0]+=1; h.trouve[1]+=h.donne((i,r,h.n,modele(h,R,i)))
def boutique(h,R):
    parts=mar['raretes_par_reputation'][min(h.q,10)]
    etal=[]
    for k in SORTES:
        for i in SORTES[k]:
            if k!='arme' or i in('arc','arbalete'): etal.append((i,R.choices(list(parts),list(parts.values()))[0],h.n,modele(h,R,i)))
    prix=lambda p:round(ob[p[0]]['valeur']*sv.M(p[1])*(1+.02*(h.n-1)))
    while True:
        l=[(h.gain(p)[0]/prix(p),p) for p in etal if prix(p)<=h.or_ and h.gain(p)[0]>.003]
        if not l:return
        p=max(l)[1]; h.or_-=prix(p); etal.remove(p); h.donne(p)
def joueur(R,quete=True,mix=.75,shop=(3,5,7,9),part=.8,quota=10):
    h=Heros();h.mix=mix;h.trouve=[0,0];out={}
    for v in range(1,10):
        if v in shop: boutique(h,R)
        b=h.b(); out[v]=dict(n=h.n,F=b[0],S=b[1],pv=b[2],arm=b[3])
        nb=int(3+(v-1)); h.tues+=nb;h.n=min(h.n+nb,60)
        for _ in range(nb):
            if R.random()<part: fouille(h,R)
        while quete and h.tues//quota>h.q:
            h.q+=1;h.n=min(h.n+1,60)
            c=max((h.gain((i,'legendaire',h.n,modele(h,R,i,1)))[0],i) for k in SORTES for i in SORTES[k] if k!='arme' or i in('arc','arbalete'))[1]
            h.donne((c,'legendaire',h.n,modele(h,R,c,1)))
    out['utile']=h.trouve[1]/max(h.trouve[0],1)
    return out
def combat(v,e,K,nb):
    """simu-vagues.combat, les sorts et l'arme comptés à part (e['S'] et e['F'])."""
    n=nb;lents=[4,5,4];rap=round(n*.34) if v>=2 else 0;tir=round(n*.2) if v>=3 else 0;E=[]
    for i in range(n):
        r=i%3==1 and rap>0
        if r: rap-=1
        if i%3==2 and tir>0: tir-=1;E.append([2,1])
        else: E.append([2 if r else lents[i%3],0])
    V={**sv.J('vagues.json'),**sv.J('essai/vagues.json')}
    hv=1+V['vie_par_vague']*(v-1);hd=1+V['degats_par_vague']*(v-1)
    E=[[t*K*hv,d] for t,d in E];perdu=0;t=0;dt=.1;prochaine=6.1
    while E and t<300:
        t+=dt;bloque=2.0<=t%7.4<4.0
        for x in E:
            if t>(1.5 if x[1] else 2.5) and not bloque: perdu+=.01*hd/.55*dt*(1-e['arm'])/e['pv']
        if t>=prochaine:
            prochaine+=6.8
            for x in ([x for x in E if not x[1]] or E): x[0]-=135*e['S']
        if t>3 and E: min(E,key=lambda x:x[0])[0]-=22.7*e['F']*dt
        E=[x for x in E if x[0]>0]
    return t,perdu*V.get('part_du_coup',1)
if __name__=='__main__':
    N=int(os.environ.get('N','1500'));PC=sv.J('essai/vagues.json').get('part_du_coup',1.0)
    moy=lambda L:{v:{q:st.mean(x[v][q] for x in L) for q in('n','F','S','pv','arm') if q in L[0][v]} for v in range(1,10)}
    leg=lambda b:{v:dict(n=60,F=b[0],S=b[1],pv=b[2],arm=b[3]) for v in range(1,10)}
    K1,K2=60*(1+sv.M('peu_commun')/3),60*bilan(plein('peu_commun','force'),1,'F')[0]
    def ligne(nom,b,K,part=PC):
        s=[]
        for v in(1,3,5,7,9):
            e=dict(b[v]);e.setdefault('S',e['F']);t,p=combat(v,e,K,2+v);s.append('%3.0f %% %2.0f s'%(p*100*part/PC,t))
        e=b[9];print('  %-46s'%nom,' | '.join(s),'| niveau %.0f, arme x%.2f, sorts x%.2f, vie x%.2f, armure %.0f %%'%(e['n'],e['F'],e.get('S',e['F']),e['pv'],e['arm']*100))
    print('Vie perdue et durée, vagues 1, 3, 5, 7, 9 (part_du_coup %.2f, puis 0.27) :'%PC)
    for q,o,nom in((False,10,'butin et boutique'),(True,10,'+ légendaires, quête de 10'),(True,3,'+ légendaires, quête de 3')):
        ligne("aujourd'hui, "+nom,moy([sv.joueur(random.Random(i),quete=q,quota=o) for i in range(N)]),K1)
        b=moy([joueur(random.Random(i),quete=q,quota=o) for i in range(N)]); ligne('plan, '+nom,b,K2); ligne('plan à 0.27, '+nom,b,K2,.27)
    ligne("aujourd'hui, tout légendaire",{v:sv.LEG for v in range(1,10)},K1)
    ligne('plan, tout légendaire',leg(bilan(plein('legendaire','agilite'),1,'A')),K2)
