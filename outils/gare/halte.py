# blender -b -P outils/gare/halte.py -- assets/gare objets : la halte des bûcherons de la carte d'essai (quai de planches, halle de chaume, grumes, panneau)
# La halle est un vrai bâtiment relevé en photo (« Museum Village Düppel - House 12 », City Museum Berlin, CC-BY 4.0), dont on coupe le sol.
# Planches du ponton et écorce : Poly Haven (CC0). objets/, pas au dépôt : duppel_12.glb, ponton_pieces.glb, ecorce-cedre_couleur.jpg et _relief.jpg. Même repère que fabriquer.py : x vers l'est, y vers le nord, zéro au milieu du quai, au sol.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from pieces import *
OBJ=os.path.abspath(sys.argv[sys.argv.index('--')+2])
def matiere_jpg(nom,rug=.95):
    c=bpy.data.images.load(f'{OBJ}/{nom}_couleur.jpg'); n=bpy.data.images.load(f'{OBJ}/{nom}_relief.jpg'); n.colorspace_settings.name='Non-Color'
    for i in(c,n): i.scale(512,512)
    return mat(nom,c,n,rug)
y,x=np.mgrid[0:256,0:256]/127.5-1; d=np.hypot(x,y); an=np.arctan2(y,x); b=mt.bruit(256,256,(5,17,60),21)
cernes=.5+.5*np.sin((d+.05*b+.02*np.sin(3*an))*70); fentes=np.clip(1-abs(np.sin(an*3.5+b*2))*14*d,0,1)*(d<.8); MATS['bout']=mat('bout',mt.ecrire(((.30+.10*cernes+.10*b)*(1-.6*fentes)*np.where(d>.9,.45,1.))[...,None]*np.array([1.,.80,.58]),'bout'),None,.9)
MATS['chaux']=mat('chaux',mt.ecrire((.42+.30*mt.bruit(256,256,(7,31,90),33))[...,None]*np.array([1.,.96,.86]),'chaux'),None,.95)
MATS['ecorce']=matiere_jpg('ecorce-cedre')
def rondin(nom,a,b,ray,fut=.92,n=12,m='ecorce'):   # un tronc de a à b, un peu tordu, aux deux bouts sciés
    a,b=np.array(a,float),np.array(b,float); L=np.linalg.norm(b-a); k=max(3,int(L/.7)+2); t=np.linspace(0,1,k)[:,None]; pts=a+(b-a)*t; pts[1:-1]+=R.normal(0,ray*.07,(k-2,3)); r=ray*np.linspace(1,fut,k)*(1+R.normal(0,.025,k)); tube(nom,pts,r,n,m)
    P=M[nom]
    for e,(c,q) in enumerate(((a,r[0]),(b,r[-1]))):   # le bois scié, posé sur le bout du tube
        i=len(P['f'])-2+e; P['m'][i]='bout'; g=np.arange(n)*2*math.pi/n; P['u'][i]=np.stack([.5+.49*np.cos(g),.5+.49*np.sin(g)],1)[::1 if e else -1]
# --- le quai : les planches du ponton, sur des pieux
X,Y=LONG/2,LARGE/2; pont=ouvrir(f'{OBJ}/ponton_pieces.glb','ponton'); 
v=points(pont)
supprimer(pont,~((abs(v[:,2]-2.594)<.30)&(v[:,1]<-.9)&(v[:,1]>-3.5))); v=points(pont); print('PLANCHES',np.round(v.min(0),2),np.round(v.max(0),2),len(pont.data.polygons),flush=True)
c=(v.min(0)+v.max(0))/2; T=v.max(0)-v.min(0); poser_points(pont,(v-[c[0],c[1],v[:,2].max()])*[LONG/6/T[0]*1.01,LARGE/4/T[1]*1.01,1])
choisir([pont]); bpy.context.view_layer.objects.active=pont; q=pont.modifiers.new('a','DECIMATE'); q.ratio=min(1.,520/len(pont.data.polygons)); bpy.ops.object.modifier_apply(modifier='a')
# les marches : deux planches voisines du même ponton, tournées d'un quart et mises à la mesure d'une marche ; quatre paires, pour ne pas voir quatre fois la même
il,nb=ilots(pont); p_=points(pont); tl=[np.ptp(p_[il==k],axis=0).round(2).tolist() for k in range(nb)]; L_=sorted((float(p_[il==k][:,1].mean()),k) for k in range(nb) if tl[k][0]>LONG/6*.6 and tl[k][1]<.6); print('PLANCHES entières',len(L_),'sur',nb,sorted(tl)[-12:],flush=True); PAIRES=[]
for i in np.linspace(0,len(L_)-2,4).astype(int):
    o=copie(pont,(0,0,0)); supprimer(o,~np.isin(il,[L_[i][1],L_[i+1][1]])); tourner(o,math.pi/2); q=points(o); lo,hi=q.min(0),q.max(0); poser_points(o,(q-[(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,hi[2]])*[(PAS+.03)/(hi[0]-lo[0]),1.84/(hi[1]-lo[1]),1]); PAIRES.append(o)
D_=[copie(pont,(-X+LONG/6*(i+.5),-Y+LARGE/4*(j+.5),HAUT+R.normal(0,.008)),180*R.integers(2)) for i in range(6) for j in range(4)]; bpy.data.objects.remove(pont)
for j,y_ in enumerate((-Y+.12,-1.3,1.3,Y-.12)): rondin('quai',(-X-.25,y_,HAUT-.24),(X+.2,y_,HAUT-.24),.13)
for i,x_ in enumerate(np.linspace(-X+.2,X-.2,7)):
    for y_ in(-Y+.02,Y-.05):
        dehors=y_>0 and i<6 or i==0; rondin('quai',(x_,y_-(.0 if y_<0 else 0),-1.),(x_+R.normal(0,.02),y_,HAUT-.12 if not dehors else HAUT+R.uniform(.75,.95)),.14)
    if i<6: pave('quai',(x_+1.1,-Y+.05,HAUT*.45),(2.7,.06,.16),Euler((0,(-1)**i*.42,0)),'bois',.012,.004)
for i in [(k,s) for k in range(MARCHES) for s in(1,-1)]:   # des marches aux deux bouts
    i,s=i; z=HAUT*(i+1)/(MARCHES+1); xc=s*(X+PAS*(MARCHES-i-.5))
    for y_ in np.arange(-Y+.95,Y,1.86): D_.append(copie(PAIRES[R.integers(4)],(xc,y_+R.normal(0,.02),z+R.normal(0,.006)),180*R.integers(2)))
    for y_ in(-Y+.15,0,Y-.15): rondin('quai',(xc,y_,-1.),(xc,y_,z-.08),.09,n=8)
rondin('quai',(-X,Y-.05,HAUT+.68),(X-2.4,Y-.05,HAUT+.68),.055,n=8)   # la rambarde du fond
[bpy.data.objects.remove(o) for o in PAIRES]; ecrire('quai_planches',[fondre([objet('quai')]+D_,'quai_planches')])
# --- la halle de chaume : redressée, le sol du relevé coupé
h=ouvrir(f'{OBJ}/duppel_12.glb','halle'); p=points(h); s_=p[(p[:,2]>3.1)&(p[:,2]<4.6)]   # au-dessus de tout ce qui traîne autour
meilleur=min(np.radians(np.arange(-45,45,.5)),key=lambda t:np.ptp(np.quantile(s_[:,0]*math.sin(t)+s_[:,1]*math.cos(t),[.03,.97]))); tourner(h,meilleur); p=points(h); s_=p[(p[:,2]>3.1)&(p[:,2]<4.6)]; print('HALLE tournée de',round(math.degrees(meilleur),1),np.round(np.quantile(s_,[.01,.99],0),2),flush=True)
c=np.quantile(s_,[.01,.99],0).mean(0); p-=[c[0],c[1],.34]; poser_points(h,p); toit=np.quantile(abs(p[p[:,2]>.5][:,1]),.985); print('LARGE',round(float(toit),2),flush=True)
supprimer(h,(p[:,2]<.0)|(abs(p[:,1])>3.4-.72*np.maximum(p[:,2]-1.1,0))|(p[:,0]<-4.4))   # le sol, et ce qui dépasse du toit
n=len(h.data.polygons); nz=np.empty(n*3,np.float32); h.data.polygons.foreach_get('normal',nz); ce=np.empty(n*3,np.float32); h.data.polygons.foreach_get('center',ce); plat=(abs(nz[2::3])>.55)&(ce[2::3]<.34)   # les lambeaux d'herbe, à plat
import bmesh
b_=bmesh.new(); b_.from_mesh(h.data); b_.faces.ensure_lookup_table(); bmesh.ops.delete(b_,geom=[b_.faces[i] for i in np.nonzero(plat)[0]],context='FACES'); b_.to_mesh(h.data); b_.free()
il,nb=ilots(h); taille=np.bincount(il,minlength=nb); supprimer(h,taille[il]<25); p=points(h); print('COUPÉE',np.round(p.min(0),2),np.round(p.max(0),2),len(h.data.polygons),flush=True)
for z_ in(.4,1.,2.,3.): q_=p[abs(p[:,2]-z_)<.12]; print(' à',z_,'m :',np.round(q_.min(0),2),np.round(q_.max(0),2),flush=True)
poser_points(h,p*.93); ecrire('halle_chaume',[h])
# --- les grumes, empilées et calées ; zéro au sol
z=0; q=.24
for rang,nb in enumerate((5,4,3,1)):
    for k in range(nb): dec=R.normal(0,.12); rr=q*R.uniform(.88,1.06); rondin('grumes',(-2.1+dec,(k-(nb-1)/2)*q*2.04,.12+q+rang*q*1.74),(2.1+dec+R.normal(0,.1),(k-(nb-1)/2)*q*2.04+R.normal(0,.015),.12+q+rang*q*1.74),rr,.90,14)
for x_ in(-1.2,1.2):
    rondin('grumes',(x_,-1.75,.08),(x_,1.75,.08),.08,n=8)
    for s in(-1,1): rondin('grumes',(x_,s*1.42,-.6),(x_+.02,s*1.5,1.0),.07,n=8)
ecrire('grumes',[objet('grumes')])
# --- le panneau : une roue blanchie à la chaux sur des planches, entre deux poteaux ; zéro : le quai
for s in(-1,1): rondin('panneau',(s*.78,0,0),(s*.80,0,2.75),.085,n=10)
for k in range(4): pave('panneau',(R.normal(0,.01),-.02,1.62+k*.235),(1.86,.05,.225),Euler((0,R.normal(0,.006),0)),'bois',.01,.004)
pave('panneau',(0,0,2.72),(2.1,.34,.05),Euler((.22,0,0)),'bois',.012,.004)
g=np.linspace(0,2*math.pi,33); tube('panneau',np.stack([.37*np.cos(g),0*g-.075,1.97+.37*np.sin(g)],1),.034,8,'chaux'); tube('panneau',[(0,-.045,1.97),(0,-.13,1.97)],.075,14,'chaux')
for k in range(8): a_=k*math.pi/4; tube('panneau',[(.05*math.cos(a_),-.07,1.97+.05*math.sin(a_)),(.36*math.cos(a_),-.07,1.97+.36*math.sin(a_))],.021,6,'chaux')
ecrire('panneau',[objet('panneau')])
print('FINI')
