# muraille.py : pans, tours, coins, arches et porte de la muraille, entièrement calculés (aucun modèle d'origine).
# Leur pierre est une matière du jeu, posée ensuite par muraille.gd.
import os
import numpy as np
from glb import ecrire
O=os.environ['NATURE_TRAVAIL']+'/'+'produits/'; rng=np.random.default_rng(4)
# --- muraille : intérieur vers +z, longueur en x. Couleurs : R creux, G mousse, B coulures (matière du château)
class S:
    def __init__(s): s.P=[];s.N=[];s.UV=[];s.C=[];s.F=[];s.n=0
    def grille(s,f,nu,nv,uv,col,bruit=0.,dehors=(0,0,1)):
        u,v=np.meshgrid(np.linspace(0,1,nu+1),np.linspace(0,1,nv+1)); P=f(u.ravel(),v.ravel()); 
        if bruit: # le même bruit au même endroit du monde : pas de fente entre deux pièces
            q=np.round(P*2).astype(int); h=np.sin(q[:,0]*12.99+q[:,1]*78.2+q[:,2]*37.7)*43758.5; P=P+((h-np.floor(h))[:,None]-.5)*bruit*np.array([.3,.6,1.])
        k=nu+1; F=np.array([[j*k+i,j*k+i+1,(j+1)*k+i] for j in range(nv) for i in range(nu)]+[[j*k+i+1,(j+1)*k+i+1,(j+1)*k+i] for j in range(nv) for i in range(nu)]); 
        n=np.zeros_like(P); fn=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]])
        if fn.sum(0)@np.array(dehors,float)<0: F=F[:,::-1]; fn=-fn
        for a in range(3): np.add.at(n,F[:,a],fn)
        n/=np.linalg.norm(n,axis=1)[:,None]+1e-9; s.P.append(P);s.N.append(n);s.UV.append(uv(P));s.C.append(np.c_[col(P),np.ones(len(P))]);s.F.append(F+s.n);s.n+=len(P)
    def boite(s,c,t,faces='xXzZY',ton=1.,mousse=.1,bruit=.05,nu=1,nv=1,fruit=0.):
        c=np.array(c,float);t=np.array(t,float)/2
        for f in faces:
            a='xyz'.index(f.lower()); sg=1 if f.isupper() else -1; o=[0,1,2]; o.remove(a); iu,iv=(o[0],o[1]) if a!=0 else (2,1)
            if a==1: iu,iv=0,2
            def g(u,v,a=a,sg=sg,iu=iu,iv=iv):
                P=np.zeros((len(u),3)); P[:,iu]=(u*2-1)*t[iu]; P[:,iv]=(v*2-1)*t[iv]; P[:,a]=sg*t[a]
                if fruit: k=1-fruit*(P[:,1:2]+t[1])/(2*t[1]); P[:,[0,2]]*=k
                return P+c
            uvf=(lambda P: np.c_[P[:,0],-P[:,1]]) if a==2 else ((lambda P: np.c_[P[:,2],-P[:,1]]) if a==0 else (lambda P: np.c_[P[:,0],P[:,2]]))
            deh=np.zeros(3); deh[a]=sg
            nn=(nu if a!=1 else 1); s.grille(g,nn,nv if a!=1 else 1,uvf,lambda P,a=a: np.c_[np.full(len(P),ton),np.full(len(P),mousse*(2.2 if a==1 else 1)),np.full(len(P),.25)],bruit,deh)
    def surf(s,nom): return dict(P=np.concatenate(s.P),N=np.concatenate(s.N),UV=np.concatenate(s.UV),C=np.concatenate(s.C),F=np.concatenate(s.F),nom=nom)
HM,EP=15.,5.
def mur(p,m,x0,x1,y0=-1.,contref=True,socle=True):
    L=x1-x0; c=(x0+x1)/2; h=HM-y0; nu=max(1,round(L/2.0))
    p.boite((c,y0+h/2,0),(L,h,EP),'zZ',ton=.95,mousse=.12,bruit=.16,nu=nu,nv=6); p.boite((c,HM-.25,0),(L,.5,EP+.7),'zZYy',ton=1.,mousse=.4,bruit=.05)
    if socle: m.boite((c,.9,0),(L,3.8,EP+1.3),'zZY',ton=1.,mousse=.28,bruit=.25,nu=nu,nv=2)
    n=max(1,round(L/2.0)); q=L/n
    for i in range(n):
        for sz in (-1,1): p.boite((x0+(i+.5)*q,HM+.85+rng.uniform(-.12,.1),sz*(EP/2+.05)),(q*.62,1.7+rng.uniform(0,.2),.7),'xXzZY',ton=rng.uniform(.85,1.05),mousse=.35,bruit=.06)
    if contref and L>8:
        p.boite((c,5.0,EP/2+.55),(1.7,12.,1.9),'xXzZY',ton=.97,mousse=.3,bruit=.12,nv=4,fruit=.22); m.boite((c,.6,EP/2+.95),(2.3,3.2,2.0),'xXzZY',ton=.95,mousse=.35,bruit=.2)
        for y in (6.,10.5): p.boite((c-3.2,y,EP/2+.02),(.24,1.6,.1),'Z',ton=.12,mousse=0,bruit=0); p.boite((c+3.2,y,EP/2+.02),(.24,1.6,.1),'Z',ton=.12,mousse=0,bruit=0)
def tour(p,m,x,z,t,h):
    p.boite((x,h/2-.5,z),(t,h+1,t),'xXzZ',ton=.95,mousse=.12,bruit=.18,nu=4,nv=8,fruit=.07); m.boite((x,1.2,z),(t+1.5,4.6,t+1.5),'xXzZY',ton=1.,mousse=.28,bruit=.28,nu=4,nv=2,fruit=.06)
    k=t*.93; p.boite((x,h+.2,z),(k+1.6,1.4,k+1.6),'xXzZYy',ton=.95,mousse=.35,bruit=.08)
    for i in range(6): 
        a=(i+.5)/6-.5
        for s in (-1,1): p.boite((x+a*(k+1.2),h-.8,z+s*(k/2+.35)),(.45,1.0,.8),'xXzZy',ton=.7,mousse=0,bruit=0); p.boite((x+s*(k/2+.35),h-.8,z+a*(k+1.2)),(.8,1.0,.45),'xXzZy',ton=.7,mousse=0,bruit=0)
    n=4; w=k+1.6
    for i in range(n):
        a=(i+.5)/n-.5
        for s in (-1,1): p.boite((x+a*w,h+1.8,z+s*(w/2-.4)),(w/n*.6,1.9,.8),'xXzZY',ton=rng.uniform(.85,1.05),mousse=.35,bruit=.06); p.boite((x+s*(w/2-.4),h+1.8,z+a*w),(.8,1.9,w/n*.6),'xXzZY',ton=rng.uniform(.85,1.05),mousse=.35,bruit=.06)
    for y in (7.,13.,h-4): p.boite((x,y,z+t/2*(1-.07*y/h)+.06),(.32,1.9,.1),'Z',ton=.12,mousse=0,bruit=0)
def finir(nom,p,m): s=[p.surf('pierre'),m.surf('moellon')]; ecrire(O+nom+'.glb',s,nom); print(nom,'triangles',sum(len(x['F']) for x in s))
for k in range(2): p,m=S(),S(); mur(p,m,-5,5,contref=k==0); finir('muraille_pan_%s'%'ab'[k],p,m)
p,m=S(),S(); tour(p,m,0,0,9.,22.); finir('muraille_tour',p,m); p,m=S(),S(); tour(p,m,0,0,13.,27.); finir('muraille_coin',p,m)
def porte(nom,larg,haut,total,cintre=True):
    p,m=S(),S(); a=larg/2; T=total/2; mur(p,m,-T,-a,contref=False); mur(p,m,a,T,contref=False)
    n=9; an=np.linspace(np.pi,0,n+1); r=a; y0=haut-r*.55
    for i in range(n): # l'arc, pierre par pierre
        t=(an[i]+an[i+1])/2; p.boite((np.cos(t)*(r+.35),y0+np.sin(t)*(r*.55+.4),0),(1.55,1.35,EP+.9),'xXzZYy',ton=rng.uniform(.82,1.02),mousse=.15,bruit=.07)
    h0=haut+.55; p.boite((0,(h0+HM)/2,0),(larg+.2,HM-h0,EP),'zZy',ton=.95,mousse=.1,bruit=.1,nu=4,nv=2)
    p.boite((0,HM-.25,0),(larg,.5,EP+.7),'zZYy',ton=1.,mousse=.4); k=max(1,round(larg/2))
    for i in range(k):
        for sz in (-1,1): p.boite((-a+(i+.5)*larg/k,HM+.85,sz*(EP/2+.05)),(larg/k*.62,1.8,.7),'xXzZY',ton=.95,mousse=.35)
    for s in (-1,1): p.boite((s*(a-.0),haut/2-.6,0),(.5,haut,EP),'xX',ton=.45,mousse=.05,bruit=.05,nv=4)
    finir(nom,p,m)
porte('muraille_gare',8.5,8.5,20.); porte('muraille_eau',15.,6.5,30.)
# la porte de la gare : deux vantaux de bois cloutés de fer, dans l'arche (8,5 x 8,5 m), un peu en retrait
rng=np.random.default_rng(9)
p=S(); haut=lambda x: 8.5-4.25*.55+np.sqrt(max(0,1-(x/4.25)**2))*4.25*.55
for k in range(14):
    x=-4.25+(k+.5)*8.5/14; h=haut(abs(x)+.3)+.25; p.boite((x,h/2-.2,-.6+rng.uniform(-.03,.03)),(8.5/14-.04,h+.4,.22),'xXzZY',ton=rng.uniform(.72,1.),mousse=0,bruit=.02)
for y in (1.2,3.6,6.0):
    for s in (-1,1): p.boite((s*2.12,y,-.44),(3.9,.32,.12),'xXzZyY',ton=.18,mousse=0,bruit=.02)
for s in (-1,1): p.boite((s*.35,3.0,-.38),(.16,.7,.22),'xXzZyY',ton=.12,mousse=0,bruit=0)
ecrire(O+'muraille_porte.glb',[p.surf('bois')],'muraille_porte'); print('porte triangles',len(np.concatenate(p.F)))
