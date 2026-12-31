# masque.py <dossier du jeu> : masque.png, un point par mètre de carte : chemins, herbe, usure, distance aux arbres
# masque.py <dossier du jeu> <marche_vers_le_nord.json> : le même avec les « routes » et les « usures » de ce fichier, sous le nom « masque »
import json,os
import sys,numpy as np; from PIL import Image
b=open(sys.argv[1]+'/scenes/terrain_mesh.res','rb').read(); n=201*201
P=np.frombuffer(b,'<f4',n*3,3331).reshape(-1,3).copy(); 
i=b.index(b'attribute_data')+14; 
while int.from_bytes(b[i:i+4],'little')!=n*4: i+=1
C=np.frombuffer(b,'u1',n*4,i+4).reshape(-1,4).copy()
H=P[:,1].reshape(201,201); X=P[:,0].reshape(201,201); Z=P[:,2].reshape(201,201); COUL=C.reshape(201,201,4)

from scipy.ndimage import gaussian_filter, zoom
O=os.environ['NATURE_TRAVAIL']+'/'+'produits/'; rng=np.random.default_rng(4)
liss=lambda a,b,x: (lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def dist(px,pz,L):
    d=np.full(px.shape,1e9)
    for (a,b),(c,e) in zip(L[:-1],L[1:]):
        vx,vz=c-a,e-b; t=np.clip(((px-a)*vx+(pz-b)*vz)/(vx*vx+vz*vz),0,1); d=np.minimum(d,np.hypot(px-a-t*vx,pz-b-t*vz))
    return d
def courbe(L,n=8):
    P=np.array([L[0]]+list(L)+[L[-1]],float); r=[]
    for i in range(1,len(P)-2):
        for t in np.linspace(0,1,n,endpoint=False): a,b,c,d=P[i-1:i+3]; r.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return [tuple(x) for x in r]+[tuple(L[-1])]
LAC=courbe([(57,-10),(53,-14),(53,-31),(57,-36),(67,-37.5),(71,-43),(72,-58),(73,-72),(74,-82)])
NORD=courbe([(93.7,-31),(93.7,-36),(90,-44),(80,-52),(72,-60)]); DEPART=courbe([(0,2),(14,0),(30,-6),(46,-9),(58,-10)]); GARE=courbe([(93.7,31),(93.7,36),(100,38.5),(107,43),(110,50)]); OUEST=courbe([(0,2),(-10,14),(-30,8),(-42,-10)])
CH=[(LAC,1.9),(NORD,1.6),(DEPART,1.9),(GARE,1.6)]
ROUTES=CH+[(OUEST,1.1)]; USURES=[(0,0)]; NOM='masque.png'; RU=15
if len(sys.argv)>2: T=json.load(open(sys.argv[2])); ROUTES=[]; TERRE=[(courbe(r['points']),r['demi_largeur'],r['ornieres']) for r in T['routes']]; USURES=T['usures']; NOM=T['masque']; RU=T['rayon_usure_m']
H2=H.copy().astype(float); m=np.maximum(np.abs(X),np.abs(Z)); riv=H<-.35
b=liss(193,203,m); H2=np.where(riv&(H<0),H2,H2*(1-b)); H2=np.where((m>203)&~riv,np.minimum(H2,.15),H2)
for L,w in CH[:2]:
    d=dist(X,Z,L); k=1-liss(w+1.2,w+14,d); H2=np.where(H2>.12,H2*(1-k)+.12*k,H2)
dH=np.abs(H2-H).max(); i=(np.abs(H2-H)>.3)&(m<190); print('relief changé hors du bord : %d points, au plus %.1f m'%(i.sum(),np.abs(H2-H)[i].max()))
gx,gz=np.gradient(H2,2.5); print('pente max %.0f degrés'%np.degrees(np.arctan(np.hypot(gx,gz)[m<205].max())))
C2=COUL.copy(); hors=(m>192)&~riv&(H2>-.3)&(np.hypot(X-165,Z+215)>45)
# au bord : herbe et terre à la place des montagnes
C2[hors,:3]=np.array([40,95,16]); C2[(m>200)&hors,:3]=np.array([66,64,54])
# masque au mètre : R chemin, G herbe haute possible, B terre nue/usure, A variation large
N=500; gx,gz=np.meshgrid(np.arange(N)-249.5,np.arange(N)-249.5); ch=np.zeros((N,N))
bruit=lambda s,g: (lambda a:(a-a.min())/(a.max()-a.min()))(gaussian_filter(np.random.default_rng(g).random((N,N)),s,mode='wrap'))
b1,b2,b3=bruit(1.2,1),bruit(5,2),bruit(22,3)
for L,w in ROUTES: d=dist(gx,gz,L)+(b1-.5)*3.2+(b2-.5)*2.0; ch=np.maximum(ch,1-liss(w*.75,w+1.0,d))
v=zoom(COUL[...,:3].astype(float),(N/201,N/201,1),order=1)/255; s=v.sum(2)+1e-3; vert=(v[...,1]-v[...,0])/s; he=liss(.08,.2,vert); mm=np.maximum(np.abs(gx),np.abs(gz)); he=np.where(mm>192,liss(0,1.5,198-np.maximum(b2-.3,0)*9-(b1-.3)*2-mm),he) # le tapis finit en bord déchiqueté, pas en ligne droite
h1=zoom(H2,N/201,order=1); he*=np.where((gx>60)&(gz<-70),liss(-.35,.0,h1),1.)
chat=(gx>58)&(gx<122)&(gz>-33)&(gz<33); he*=~chat
# la voie de la gare, sans herbe ; le bord mord dans la plaine, jamais dans la voie
T=json.load(open(sys.argv[1]+'/scripts/bdd/data/essai/gare.json'))['trace']; q=T['quai']; points=[]
for p,s in zip(T['voie'][:-1],T['voie'][1:]):   # Curve3D : une courbe de Bézier par tronçon, tout droit sans poignées
    A,D=np.array(p[:3:2],float),np.array(s[:3:2],float); B=A+(np.array([p[6],p[8]]) if len(p)==9 else 0); C=D+(np.array([s[3],s[5]]) if len(s)==9 else 0)
    points+=[tuple((1-u)**3*A+3*(1-u)**2*u*B+3*(1-u)*u*u*C+u**3*D) for u in np.linspace(0,1,12)]
points=[p for i,p in enumerate(points) if not i or np.hypot(p[0]-points[i-1][0],p[1]-points[i-1][1])>.01]   # deux fois le même point : une division par zéro, et plus une herbe sur la carte
quai=np.maximum(np.maximum(q["x"][0]-3-gx,gx-q["x"][1]-3),np.maximum(q["z"][0]-3-gz,gz-q["z"][1]-3))
voie=np.minimum(dist(gx,gz,points)-5,quai); he*=liss(0,5,voie-np.maximum(0,(b3-.3)*5+(b2-.5)*4+(b1-.5)*2))
# la cour du château : gravier et terre battue, sans une touffe ; le gravier s'use au pied des murs
cour=np.minimum(np.minimum(gx-61,119-gx),np.minimum(gz+29,29-gz)); dedans=liss(-.4,.6,cour); ch=np.maximum(ch,dedans*(.55+.45*liss(.3,.62,b2*.6+b3*.4))*liss(-.2,2.6,cour+(b1-.5)*2))
usure=np.zeros((N,N))
for L,w in ROUTES: usure=np.maximum(usure,1-liss(w,w+4.5,dist(gx,gz,L)+(b2-.5)*5))

for x,z in USURES: usure=np.maximum(usure,1-liss(RU*7/15,RU,np.hypot(gx-x,gz-z)+(b2-.5)*8*RU/15))
usure=np.maximum(usure,liss(.62,.8,b2)*.8); he*=1-np.clip(ch*1.4,0,1); he*=1-.8*usure; he*=.35+.65*liss(.25,.6,b3*.6+b2*.4); he*=1-dedans; usure=np.maximum(usure,dedans*.9)
import re
bois=np.zeros((N,N)); S=sys.argv[1]+'/scenes/'
for f in ('forest_far.tscn','decors_forest.tscn','decors.tscn'):
    for m in re.finditer(r'name="Tree\w*"[^\n]*\n(?:[^\[]*?\n)*?transform = Transform3D\(([^)]*)\)',open(S+f).read()): v=[float(x) for x in m[1].split(',')]; i,j=int(v[11]+250),int(v[9]+250); bois[min(max(i,0),N-1),min(max(j,0),N-1)]+=1
print('arbres lus',bois.sum()); bois=np.clip(gaussian_filter(bois,5)*95,0,1); foret=np.clip(1-bois*.95+(b2-.5)*.5+(b3-.5)*.25,0,1)
assert np.isfinite(he).all()
I=np.dstack([ch,he,usure,foret])
if len(sys.argv)>2: # routes de terre battue, deux points par mètre : ornières de charrette, herbe au milieu et sur les bords
    from scipy.ndimage import map_coordinates
    M=2*N; c=(np.arange(M)+.5)/2-.5; cz,cx=np.meshgrid(c,c,indexing='ij'); I=np.dstack([map_coordinates(I[...,k],[cz,cx],order=1,mode='nearest') for k in range(4)]); fx,fz=cx-249.5,cz-249.5
    def bruit2(s,g): a=gaussian_filter(np.random.default_rng(g).random((M,M)),s,mode='wrap'); return (a-a.min())/(a.max()-a.min())
    n1,n2=bruit2(1.5,11),bruit2(7,12)
    for L,w,orn in TERRE:
        d=dist(fx,fz,L); bord=d+(n1-.5)*1.5+(n2-.5)*1.3; corps=1-liss(w*.65,w+.35,bord)
        touffe=(1-liss(.1,w*.38,d))*liss(.36,.58,n2)*orn; creux=np.exp(-((d-w*.52+(n2-.5)*.3)/.32)**2)*corps*orn
        terre=(corps*(.52+.3*n1)*(1-.7*touffe)+.5*creux).clip(0,1); pres=1-liss(w*.6,w+1.4,bord)
        I[...,0]=np.maximum(I[...,0],terre); I[...,1]=I[...,1]*(1-.9*pres)+.6*corps*touffe; I[...,2]=np.maximum(I[...,2],.5*pres)
Image.fromarray((I*255).clip(0,255).astype('u1')).save(O+NOM)
