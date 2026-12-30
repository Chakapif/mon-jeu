# blender -b -P outils/gare/fabriquer.py -- assets/gare : la gare de pierre et de vieux bois (quai, abri, lanterne, caisses, tonneaux)
# À côté du script, pas dans le dépôt : tex/ (pierre, bois et leurs reliefs) et objets/ (caisse_1, tonneau, seau, lanterne_bois), voir assets/gare/SOURCES.md.
# Matières et objets : Poly Haven (CC0). Repère de Blender : x vers l'est, y vers le nord, zéro au milieu du quai, au sol.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from pieces import *
# --- le quai
X,Y=LONG/2,LARGE/2; bord=.55
for a,b in (((-X,-Y),(X,-Y)),((X,Y),(-X,Y)),((-X,Y),(-X,-Y)),((X,-Y),(X,Y))): mur('quai',a,b,-1.,HAUT-.17)
for c,l,ax in ((-Y+bord/2-.06,LONG+.12,0),(Y-bord/2+.06,LONG+.12,0),(-X+bord/2-.06,LARGE-2*bord+.12,1),(X-bord/2+.02,LARGE-2*bord+.12,1)):
    p=-l/2
    for e in coupe(l,.75,1.35):
        m=p+e/2; p+=e; t=(e-.018,bord,.19) if ax==0 else (bord,e-.018,.19)
        pave('quai',(m,c,HAUT-.095+R.normal(0,.004)) if ax==0 else (c,m,HAUT-.095+R.normal(0,.004)),t,Euler(R.normal(0,.004,3)),biseau=.028,bosse=.008)
y0=-Y+bord-.05; fin=Y-bord+.05
for e in coupe(fin-y0,.62,.95):
    x0=-X+bord-.05; f=X-bord+.0
    for l in coupe(f-x0,.7,1.4): pave('quai',(x0+l/2,y0+e/2,HAUT-.07+R.normal(0,.007)),(l-.022,e-.022,.13),Euler(R.normal(0,.005,3)),biseau=.022,bosse=.009); x0+=l
    y0+=e
P=piece('quai'); P['v'].append(np.array([[-X,-Y,HAUT-.09],[X,-Y,HAUT-.09],[X,Y,HAUT-.09],[-X,Y,HAUT-.09]])); P['f'].append([P['n']+k for k in range(4)]); P['u'].append(np.array([[.30,.99],[.31,.99],[.31,.985],[.30,.985]])); P['m'].append('pierre'); P['n']+=4
for i in range(MARCHES):
    z=HAUT*(i+1)/(MARCHES+1); xc=X+PAS*(MARCHES-i-.5); p=-Y
    for e in coupe(LARGE,.85,1.5): pave('quai',(xc-.02,p+e/2,z-.1),(PAS+.06,e-.016,.2),Euler(R.normal(0,.005,3)),biseau=.03,bosse=.009); p+=e
    for s in(-1,1): mur('quai',*(((xc-PAS/2,-Y+.02),(xc+PAS/2,-Y+.02)) if s<0 else ((xc+PAS/2,Y-.02),(xc-PAS/2,Y-.02))),-1.,z-.1)
mur('quai',(X+PAS*MARCHES,-Y),(X+PAS*MARCHES,Y),-1.,.05)
# --- l'abri, ouvert vers la voie (sud) ; zéro : le milieu, sur le quai
LA,PR,HF,HA=6.2,2.5,2.95,2.25; penche=lambda e=.012:Euler(R.normal(0,e,3))
for x in(-LA/2,0,LA/2):
    pave('abri',(x,-PR/2,HF/2),(.2,.2,HF),penche(),'bois',.03,.008); pave('abri',(x,PR/2,HA/2),(.18,.18,HA),penche(),'bois',.03,.008); pave('abri',(x,-PR/2,.09),(.36,.36,.2),None,'pierre',.03,.01)
    for s in(-1,1):
        if abs(x+s*.4)<LA/2: pave('abri',(x+s*.36,-PR/2,HF-.42),(.09,.1,1.0),Euler((0,s*.78,0)),'bois',.015,.004)
pave('abri',(0,-PR/2,HF+.09),(LA+.7,.2,.22),penche(.003),'bois',.03,.006); pave('abri',(0,PR/2,HA+.08),(LA+.6,.18,.2),penche(.003),'bois',.03,.006)
a=math.atan2(HF-HA,PR); lp=PR/math.cos(a)+1.15
for x in np.linspace(-LA/2-.15,LA/2+.15,8): pave('abri',(x,-.1,(HF+HA)/2+.27),(.1,lp-.15,.14),Euler((-a+R.normal(0,.006),0,R.normal(0,.01))),'bois',.015,.004)
x=-LA/2-.45
while x<LA/2+.42:
    e=R.uniform(.19,.29); l=lp+R.uniform(-.12,.1); pave('abri',(x+e/2,-.1+R.normal(0,.03),(HF+HA)/2+.365+R.normal(0,.008)),(e+.015,l,.034),Euler((-a+R.normal(0,.004),R.normal(0,.03),R.normal(0,.008))),'bois',.008,.004)
    if R.random()<.8: pave('abri',(x+R.uniform(-.02,.04),-.1+R.normal(0,.04),(HF+HA)/2+.405+R.normal(0,.006)),(R.uniform(.12,.18),l+R.uniform(-.3,.05),.028),Euler((-a+R.normal(0,.004),R.normal(0,.03),R.normal(0,.01))),'bois',.007,.004)
    x+=e
def planches(x0,x1,y,haut,ax=0,trous=.04):
    p=x0
    while p<x1-.08:
        e=min(R.uniform(.17,.27),x1-p); z=haut+R.uniform(-.06,.05); c=p+e/2
        if R.random()>trous: pave('abri',(c,y+R.normal(0,.006),z/2+.05) if ax==0 else (y+R.normal(0,.006),c,z/2+.05),(e-.012,.032,z) if ax==0 else (.032,e-.012,z),Euler((0,R.normal(0,.006),0) if ax==0 else (R.normal(0,.006),0,0)),'bois',.007,.003)
        p+=e
planches(-LA/2,LA/2,PR/2+.08,HA-.05); planches(-PR/2+1.0,PR/2,-LA/2-.08,1.95,1); planches(-PR/2+1.0,PR/2,LA/2+.08,1.95,1)
for z in(.55,1.6): pave('abri',(0,PR/2-.02,z),(LA,.07,.13),penche(.003),'bois',.012,.004)
pave('abri',(-.9,PR/2-.38,.47),(3.0,.36,.07),penche(.004),'bois',.015,.005)
for x in(-2.1,-.9,.3): pave('abri',(x,PR/2-.38,.22),(.1,.3,.44),penche(),'bois',.015,.005)
# --- le mât de fer de la lanterne, sa potence et son crochet
pave('lanterne',(0,0,.11),(.42,.42,.24),None,'pierre',.035,.01)
tube('lanterne',[(0,0,.2),(0,0,.34),(0,0,.36),(0,0,1.5),(0,0,1.53),(0,0,1.57),(0,0,1.6),(0,0,3.0),(0,0,3.04),(0,0,3.12),(0,0,3.24)],[.075,.07,.045,.042,.058,.058,.04,.034,.05,.04,.004],12)
u=np.linspace(0,1,16); tube('lanterne',np.stack([.03+u*.62,0*u,2.86+.10*np.sin(u*math.pi*.5)],1),.017,8); u=np.linspace(0,1,18); tube('lanterne',np.stack([.03+.40*u,0*u,2.42+.50*u**1.6],1),.013,8)
s_=np.linspace(0,1,26); th=s_*4.4*math.pi/2; rr=.11*(1-s_)+.018; tube('lanterne',np.stack([.33+rr*np.cos(th+2.2)-.02,0*th,2.70+rr*np.sin(th+2.2)],1),.009,8)
tube('lanterne',[(.65,0,2.97),(.65,0,2.90),(.65,0,2.84)],.008,6)
ecrire('quai',[objet('quai')])
l=charger('lanterne_bois',haut=.56); vieillir(l,.42,.55); p=points(l); e=(p.max(0)-p.min(0))
corps=p[(p[:,2]>e[2]*.15)&(p[:,2]<e[2]*.45)]; demi=float(np.quantile(abs(corps[:,:2]),.985)); print('LANTERNE',np.round(e,3),'demi-corps',round(demi,3))
bas=2.84-.56; V_=((demi*.66,demi*.93),.56*.235); vitres((.65,0,bas+.56*.345),*V_)
# une lanterne pendue sous l'abri, à un chevron
BAS=2.02; vitres((1.35,-.35,BAS+.56*.345),*V_,'abri'); tube('abri',[(1.35,-.35,2.78),(1.35,-.35,2.66),(1.35,-.35,BAS+.55)],.007,6); ecrire('abri',[fondre([objet('abri'),copie(l,(1.35,-.35,BAS))],'abri')])
ecrire('lanterne',[fondre([objet('lanterne'),copie(l,(.65,0,bas))],'lanterne')])
c=charger('caisse_1',long=1.15); s=charger('seau',haut=.55); t=charger('tonneau',haut=1.05); vieillir(c,.62,.45); vieillir(s,.66,.45); vieillir(t,.72,.35,4200)
hc=float(points(c)[:,2].max()); ecrire('caisses',[fondre([copie(c,(-.62,.05,0),4),copie(c,(.62,-.02,0),-7),copie(c,(-.05,.0,hc+.004),13),copie(c,(-.72,-.78,0),82),copie(s,(.42,-.72,0),30)],'caisses')])
rt=float(points(t)[:,0].max()); couche=Matrix.Translation((0,0,rt))@Matrix.Rotation(math.pi/2,4,'X')@Matrix.Translation((0,0,-.52))
ecrire('tonneaux',[fondre([copie(t,(-.45,.12,0),20),copie(t,(.42,.2,0),140),copie(t,(.02,-.62,0),200,couche)],'tonneaux')])
print('FINI')
