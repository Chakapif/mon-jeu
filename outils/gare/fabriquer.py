# blender -b -P outils/gare/fabriquer.py -- assets/gare : la gare de pierre et de vieux bois de la carte d'essai (quai, abri, lanterne, caisses, tonneaux)
# À côté du script, pas dans le dépôt : tex/ (pierre, bois et leurs reliefs) et objets/ (caisse_1, tonneau, seau, lanterne_bois), voir assets/gare/SOURCES.md.
# Matières et objets : Poly Haven (CC0). Repère de Blender : x vers l'est, y vers le nord, zéro au milieu du quai, au sol.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from commun import *; import matiere as mt
D=os.path.abspath(sys.argv[sys.argv.index('--')+1]); os.makedirs(D,exist_ok=True); vider(); R=np.random.default_rng(11); col=bpy.context.scene.collection
LONG,LARGE,HAUT,MARCHES,PAS=14.,7.4,1.2,5,.5
def image(f,couleur=True):
    i=bpy.data.images.load(f'{ICI}/tex/{f}.jpg'); i.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; return i
def mat(nom,coul,relief=None,rug=.9,metal=0.,force=1.,lueur=None):
    m=bpy.data.materials.new(nom); m.use_nodes=True; t=m.node_tree; b=t.nodes['Principled BSDF']; b.inputs['Roughness'].default_value=rug; b.inputs['Metallic'].default_value=metal
    x=t.nodes.new('ShaderNodeTexImage'); x.image=coul; t.links.new(x.outputs[0],b.inputs['Base Color'])
    if relief: y=t.nodes.new('ShaderNodeTexImage'); y.image=relief; n=t.nodes.new('ShaderNodeNormalMap'); n.inputs['Strength'].default_value=force; t.links.new(y.outputs[0],n.inputs['Color']); t.links.new(n.outputs[0],b.inputs['Normal'])
    if lueur: t.links.new(x.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=lueur
    return m
PIERRE=mat('pierre',image('pierre'),image('pierre_relief',False),.92); BOIS=mat('bois',image('bois'),image('bois_relief',False),.88)
h=512; g=mt.bruit(h,h,(9,31,120,260),5); r_=np.clip((mt.bruit(h,h,(5,17,60,200),8)-.55)/.2,0,1)[...,None]; FER_=(.13+.09*g)[...,None]*np.array([1.,1.,1.04])*(1-r_)+(.16+.12*g)[...,None]*np.array([1.5,.85,.55])*r_
FER=mat('fer',mt.ecrire(FER_,'fer'),None,.62,.55)
y,x_=np.mgrid[0:64,0:64]/63.; f_=(.35*np.exp(-((x_-.5)/.55)**2-((y-.4)/.6)**2)+.65*np.exp(-((x_-.5)/.16)**2-((y-.34)/.24)**2))[...,None]; LUEUR=mat('lueur',mt.ecrire(.04+f_*np.array([1.,.58,.20]),'lueur'),None,.5,0,None,4.)
# les pierres du mur, lues dans l'image (500 px de côté, y vers le bas)
PIERRES=[(8,58,125,122),(148,56,272,102),(398,62,494,112),(52,140,118,198),(137,122,213,194),(232,124,328,194),(122,206,250,254),(266,206,368,254),(382,212,494,254),(36,270,150,318),(162,268,264,322),(280,268,404,318),(122,340,204,400),(222,342,318,402),(336,332,464,398),(56,412,154,472),(170,408,254,470),(270,412,370,478)]
PLANCHES=[(31,77),(84,131),(139,187),(194,245),(251,303),(310,359),(365,413),(419,466)]
M={}   # chaque pièce : listes de sommets, faces, repères d'image, matière
def piece(nom): return M.setdefault(nom,dict(v=[],f=[],u=[],m=[],n=0))
def pave(nom,centre,taille,rot=None,m='pierre',biseau=.02,bosse=.006,uv=None):
    # un bloc aux arêtes usées : 24 sommets (3 par coin), sans dessous superflu
    P=piece(nom); s=np.array(taille)/2; b=min(biseau,*(s*.45)); V=[];F=[]
    for sx in(-1,1):
        for sy in(-1,1):
            for sz in(-1,1):
                q=np.array([sx,sy,sz])*s; j=R.normal(0,bosse,3)
                for k in range(3): e=np.array([sx,sy,sz])*b; e[k]=0; V.append(q-e+j)
    V=np.array(V); i=lambda a,c,d,k:((a>0)*4+(c>0)*2+(d>0))*3+k
    F+=[[i(-1,-1,c,2),i(1,-1,c,2),i(1,1,c,2),i(-1,1,c,2)][::1 if c>0 else -1] for c in(-1,1)]
    F+=[[i(-1,c,-1,1),i(1,c,-1,1),i(1,c,1,1),i(-1,c,1,1)][::1 if c<0 else -1] for c in(-1,1)]
    F+=[[i(c,-1,-1,0),i(c,1,-1,0),i(c,1,1,0),i(c,-1,1,0)][::1 if c>0 else -1] for c in(-1,1)]
    for a in(-1,1):
        for c in(-1,1):
            F.append([i(a,c,-1,0),i(a,c,1,0),i(a,c,1,1),i(a,c,-1,1)]); F.append([i(-1,a,c,1),i(1,a,c,1),i(1,a,c,2),i(-1,a,c,2)]); F.append([i(a,-1,c,0),i(a,1,c,0),i(a,1,c,2),i(a,-1,c,2)])
            for d in(-1,1): F.append([i(a,c,d,0),i(a,c,d,1),i(a,c,d,2)])
    c0=V.mean(0)
    for k,f in enumerate(F):
        n=np.cross(V[f[1]]-V[f[0]],V[f[2]]-V[f[0]])
        if n@(V[f].mean(0)-c0)<0: F[k]=f[::-1]
    # repère d'image : une seule pierre, ou une seule planche, par bloc
    if m=='bois':
        a=int(np.argmax(taille)); o=[k for k in range(3) if k!=a]; p0,p1=PLANCHES[R.integers(len(PLANCHES))]; d=R.random(); e=1/2.2
        def carte(v,n): z=o[0] if abs(n[o[0]])<abs(n[o[1]]) else o[1]; t=np.clip(v[:,z]/taille[z]+.5,0,1); return np.stack([d+v[:,a]*e,1-(p0+(p1-p0)*t)/500],1)
    elif m=='fer':
        d=R.random(2)
        def carte(v,n): a=int(np.argmax(abs(n))); o=[k for k in range(3) if k!=a]; return d+v[:,o]/.5
    else:
        x0,y0,x1,y1=PIERRES[R.integers(len(PIERRES))]; g=R.random()<.5
        def carte(v,n):
            a=int(np.argmax(abs(n))); o=[k for k in range(3) if k!=a]; t=np.clip(v[:,o]/np.array(taille)[o]+.5,0,1)
            if taille[o[1]]>taille[o[0]]: t=t[:,::-1]
            if g: t=1-t
            return np.stack([(x0+(x1-x0)*t[:,0])/500,1-(y0+(y1-y0)*t[:,1])/500],1)
    U=[]
    for f in F: U.append(carte(V[f],np.cross(V[f[1]]-V[f[0]],V[f[2]]-V[f[0]])))
    W=V@np.array(Matrix.Identity(3) if rot is None else rot.to_matrix()).T+np.array(centre)
    P['v'].append(W); P['f']+=[[k+P['n'] for k in f] for f in F]; P['u']+=U; P['m']+=[m]*len(F); P['n']+=len(W)
def mur(nom,a,b,z0,z1,tuile=3.):
    # un pan de maçonnerie, à l'échelle du château
    P=piece(nom); a,b=np.array(a),np.array(b); l=np.linalg.norm(b-a); d=R.random()
    P['v'].append(np.array([[*a,z0],[*b,z0],[*b,z1],[*a,z1]])); P['f'].append([P['n']+k for k in range(4)]); P['u'].append(np.array([[0,z0],[l,z0],[l,z1],[0,z1]])/tuile+[d,0]); P['m'].append('pierre'); P['n']+=4
from mathutils import Euler
def coupe(l,mini,maxi):
    # l découpé en morceaux de longueurs inégales
    r=[]
    while sum(r)<l: r.append(R.uniform(mini,maxi))
    r=np.array(r); return r*l/r.sum()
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
def tube(nom,pts,ray,n=10,m='fer'):
    P=piece(nom); pts=np.array(pts,float); T=np.gradient(pts,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; ref=np.array([0,1.,0]) if abs(T[:,1]).max()<.9 else np.array([1.,0,0]); V=[]; L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]
    ray=np.broadcast_to(ray,len(pts))
    for p,t,r in zip(pts,T,ray): a_=np.cross(t,ref); a_/=np.linalg.norm(a_); b_=np.cross(t,a_); V+=[p+r*(math.cos(k)*a_+math.sin(k)*b_) for k in np.arange(n)*2*math.pi/n]
    F=[];U=[]
    for i in range(len(pts)-1):
        for k in range(n): q=(k+1)%n; F.append([i*n+k,i*n+q,(i+1)*n+q,(i+1)*n+k]); U.append(np.array([[k/n,L[i]*1.5],[(k+1)/n,L[i]*1.5],[(k+1)/n,L[i+1]*1.5],[k/n,L[i+1]*1.5]]))
    for e in(0,len(pts)-1): F.append([e*n+k for k in range(n)][::1 if e else -1]); U.append(np.full((n,2),.5))
    P['v'].append(np.array(V)); P['f']+=[[k+P['n'] for k in f] for f in F]; P['u']+=U; P['m']+=[m]*len(F); P['n']+=len(V)
pave('lanterne',(0,0,.11),(.42,.42,.24),None,'pierre',.035,.01)
tube('lanterne',[(0,0,.2),(0,0,.34),(0,0,.36),(0,0,1.5),(0,0,1.53),(0,0,1.57),(0,0,1.6),(0,0,3.0),(0,0,3.04),(0,0,3.12),(0,0,3.24)],[.075,.07,.045,.042,.058,.058,.04,.034,.05,.04,.004],12)
u=np.linspace(0,1,16); tube('lanterne',np.stack([.03+u*.62,0*u,2.86+.10*np.sin(u*math.pi*.5)],1),.017,8); u=np.linspace(0,1,18); tube('lanterne',np.stack([.03+.40*u,0*u,2.42+.50*u**1.6],1),.013,8)
s_=np.linspace(0,1,26); th=s_*4.4*math.pi/2; rr=.11*(1-s_)+.018; tube('lanterne',np.stack([.33+rr*np.cos(th+2.2)-.02,0*th,2.70+rr*np.sin(th+2.2)],1),.009,8)
tube('lanterne',[(.65,0,2.97),(.65,0,2.90),(.65,0,2.84)],.008,6)
MATS=dict(pierre=PIERRE,bois=BOIS,fer=FER,lueur=LUEUR)
def objet(nom):
    P=M[nom]; me=bpy.data.meshes.new(nom); me.from_pydata(np.concatenate(P['v']).tolist(),[],P['f']); ms=sorted(set(P['m'])); [me.materials.append(MATS[k]) for k in ms]; me.polygons.foreach_set('material_index',np.array([ms.index(k) for k in P['m']],np.int32)); me.uv_layers.new(name='UVMap').data.foreach_set('uv',np.concatenate(P['u']).astype(np.float32).ravel()); me.validate(); me.update(); o=bpy.data.objects.new(nom,me); col.objects.link(o)
    choisir([o]); bpy.context.view_layer.objects.active=o; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40)); return o
def ecrire(nom,obs):
    choisir(obs); f=f'{D}/{nom}.glb'; bpy.ops.export_scene.gltf(filepath=f,use_selection=True,export_format='GLB',export_image_format='JPEG',export_image_quality=88,export_animations=False,export_yup=True,export_tangents=False); print('ECRIT',nom,os.path.getsize(f)//1024,'Ko,',sum(len(o.data.loop_triangles) or (o.data.calc_loop_triangles() or len(o.data.loop_triangles)) for o in obs),'triangles',flush=True)
def charger(nom,haut=None,long=None):
    o=ouvrir(f'{ICI}/objets/{nom}.glb',nom); p=points(o); lo,hi=p.min(0),p.max(0); k=(haut/(hi[2]-lo[2])) if haut else (long/(hi-lo)[:2].max() if long else 1.); poser_points(o,(p-[(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]])*k); p=points(o); print('OBJET',nom,np.round(p.max(0)-p.min(0),2),[m.name for m in o.data.materials],flush=True); return o
def vieillir(o,clarte,terne,faces=None):
    # bois neuf et orangé → vieux bois ; l'image du modèle change, comme dans le jeu
    if faces and len(o.data.polygons)>faces: choisir([o]); bpy.context.view_layer.objects.active=o; m=o.modifiers.new('a','DECIMATE'); m.ratio=faces/len(o.data.polygons); bpy.ops.object.modifier_apply(modifier='a')
    for nom,(m,n) in mt.entrees(o).items():
        i=mt.source(n.inputs['Base Color'])
        if not i or not i.image: continue
        a=mt.lire(i.image).copy(); c=a[...,:3]; g=mt.lum(c)[...,None]; b=mt.bruit(*c.shape[:2],(7,29,90),4)[...,None]; a[...,:3]=(g+(c-g)*(1-terne))*np.array([1.,.97,.92])*clarte*(.82+.3*b); i.image=mt.ecrire(a,'vieux-'+nom[:16])
def copie(o,place,cap=0,rot=None):
    q=bpy.data.objects.new(o.name,o.data.copy()); col.objects.link(q); q.data.transform(Matrix.Translation(place)@(Matrix.Rotation(math.radians(cap),4,'Z'))@(rot or Matrix.Identity(4))); return q
def fondre(obs,nom): choisir(obs); bpy.context.view_layer.objects.active=obs[0]; bpy.ops.object.join(); o=bpy.context.view_layer.objects.active; o.name=nom; return o
ecrire('quai',[objet('quai')])
l=charger('lanterne_bois',haut=.56); vieillir(l,.42,.55); p=points(l); e=(p.max(0)-p.min(0))
# des vitres qui luisent, juste devant les vitres noires
def vitres(centre,cote,haut,dans='lanterne'):
    P=piece(dans); z=centre[2]
    for k in range(4):
        c,s=math.cos(k*math.pi/2),math.sin(k*math.pi/2); q=lambda a_,b_,z_:[centre[0]+a_*c-b_*s,centre[1]+a_*s+b_*c,z_]; P['v'].append(np.array([q(-cote[0],-cote[1],z-haut),q(cote[0],-cote[1],z-haut),q(cote[0],-cote[1],z+haut),q(-cote[0],-cote[1],z+haut)])); P['f'].append([P['n']+i for i in range(4)]); P['u'].append(np.array([[.02,.02],[.98,.02],[.98,.98],[.02,.98]])); P['m'].append('lueur'); P['n']+=4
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
