# roles.py role... : monte chaque candidat et prend ses photos (face avec le rôdeur, attaque, visage)
exec(open(ICI+'/monter.py').read())
RO=JEU+'assets/quaternius/rodeur/rodeur.glb'; PETIT=os.environ.get('PETIT')
def U(cx,cy,cz): return (cx/183.1,cy/183.1,(cz+.636)/183.1)
def rodeur(lieu,taille=2.15):
    av=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=RO); N=[o for o in bpy.data.objects if o not in av]; a=next(o for o in N if o.type=='ARMATURE'); bpy.context.view_layer.update(); W=a.matrix_world.copy(); g=G['Idle_A:0']; W3=W.to_3x3()
    from mathutils import Matrix
    def suite(b):
        yield b
        for x in b.children: yield from suite(x)
    for r in [b for b in a.pose.bones if not b.parent]:
        for b in suite(r):
            if b.name in g:
                R=Matrix(g[b.name])@(W@b.bone.matrix_local).to_3x3().normalized(); b.matrix=W.inverted()@(Matrix.Translation((W@b.matrix).translation)@R.to_4x4()); bpy.context.view_layer.update()
    a.scale=[taille/1.825*s for s in a.scale]; a.location=Vector(lieu)
    for o in N:
        if o.name.startswith('Icosphere'): o.hide_render=True
# ---------------------------------------------------------------- le squelette
def rentrer_les_pointes(o,w):
    """L'allègement laisse quelques lames de peau en aiguille : leur pointe rentre vers ses voisines. Doigts, orteils et tête exclus."""
    V=lire(o); o.data.calc_loop_triangles(); T=np.array([t.vertices[:] for t in o.data.loop_triangles]); garde=w[:,[IX[b] for b in OS if b.startswith(('hand','foot','toes','head'))]].sum(1)<.3
    for _ in range(3):
        A=np.zeros(len(V)); S=np.zeros((len(V),3)); n=np.zeros(len(V))
        for i in range(3):
            a,b,c=T[:,i],T[:,(i+1)%3],T[:,(i+2)%3]; u=V[b]-V[a]; q=V[c]-V[a]; k=(u*q).sum(1)/np.maximum(np.linalg.norm(u,axis=1)*np.linalg.norm(q,axis=1),1e-12); np.add.at(A,a,np.degrees(np.arccos(np.clip(k,-1,1)))); np.add.at(S,a,V[b]+V[c]); np.add.at(n,a,2)
        M=S/np.maximum(n,1)[:,None]; d=np.linalg.norm(V-M,axis=1); m=garde&(n>0)&(A<75)&(d>.011); V[m]=V[m]*.25+M[m]*.75; print('POINTES',int(m.sum()),flush=True)
    ecrire(o,V)
def squelette(v=1):
    """Le vieux mort : de vrais os (BodyParts3D, CC-BY 4.0), des tendons secs et une peau déchirée, fondus en un seul corps par corps.py et habiller.py. Trois variantes."""
    f=R_+f'brouillons/corps-{v}.blend'; bpy.ops.wm.open_mainfile(filepath=f); z=np.load(f+'.npz',allow_pickle=True); p=Perso(z['J'].item()); W=z['W'].item(); p.R=z['R'].item()
    for o in [o for o in bpy.data.objects if 'cle' in o]: rentrer_les_pointes(o,np.asarray(W[o['cle']])); p.ajouter(o,W[o['cle']])
    for o in [o for o in bpy.data.objects if 'cle' not in o]: bpy.data.objects.remove(o)
    print('CORPS',v,triangles([q[0] for q in p.M]),'orbites',p.R['orbites'].round(4).tolist(),flush=True); return p
def numeros(o):
    """Un numéro par morceau relié ; les points doublés par une couture comptent pour un seul."""
    o.data.calc_loop_triangles(); F=np.array([t.vertices[:] for t in o.data.loop_triangles]); _,u=np.unique(np.round(lire(o),5),axis=0,return_inverse=True); u=u.ravel(); G=u[F]; p=np.arange(u.max()+1)
    while True:
        m=p[G].min(1); q=p.copy(); [np.minimum.at(q,G[:,c],m) for c in range(3)]; q=q[q]
        if (q==p).all(): return p[u]
        p=q
def reduire(o,t):
    if t<1: alleger(o,t)
def total(L,cible):
    n=triangles(L); [reduire(o,cible/n) for o in L]; print('TOTAL',L[0].name,n,'->',triangles(L),flush=True)
def habits(p,haut=True,bas=True,botte=False,teinte=(1.15,1.0,.85)):
    """Les haillons du guerrier maudit (DM-913), posés sur un autre corps en pose T."""
    L=charger('b2e39de7',repos=True,garder=lambda o:o['orig'] in ('Object_21','Object_28','Object_34','Object_43')); J=p.J
    patiner(L,teinte=teinte,lever=.08,sombre=1.5,rouille=.35,couleur=(.20,.135,.08),rug=(1,.1),graine=9)
    for o in L: reduire(o,.32)
    for o in L:
        V=(lire(o)+[0,-20.5,13.36])/302.2; z=V[:,2]
        V[:,2]=np.interp(z,[0,.26,.505,.786,.86,1],[0,J['lowerleg.l'][2],J['hips'][2]-.03,J['upperarm.l'][2]-.004,J['_cou'][2]+.012,1.0]); V[:,1]+=.004; V[:,0]*=1.03; ecrire(o,V)
        m=np.zeros(len(V),bool)
        if not haut: m|=V[:,2]>.60
        if not bas: m|=(V[:,2]<.50)&(V[:,2]>.24)
        if not botte: m|=z<.285+.035*np.random.default_rng(4).random(len(V))   # sa jambière noire et sa chaussure lisse : l'os nu est dessous, le bas du pantalon est déchiré
        if m.any(): couper(o,m); V=lire(o)
        def regle(P,W): W[:,[IX['hand.l'],IX['hand.r'],IX['head']]]=0; W[(np.abs(P[:,0])<.085)&(P[:,2]>.6)]*=np.array([0 if b.startswith(('upperarm','lowerarm')) else 1 for b in OS])
        p.ajouter(o,poids(V,J,interdit=regle))
    return L
def tenir(p,k,main,prise,echelle,R,cible=480,**pat):
    L=charger(k,souder=True); total(L,cible); patiner(L,**pat) if pat else None; V=np.concatenate([lire(o) for o in L]); lo=V.min(0); h=np.ptp(V[:,2]); c=(V.min(0)+V.max(0))/2; q=np.ptp(V,axis=0)
    for o in L: ecrire(o,((lire(o)-[c[0] if prise[0] is None else lo[0]+prise[0]*q[0],c[1] if prise[1] is None else lo[1]+prise[1]*q[1],lo[2]+prise[2]*h])*(echelle/h))@np.asarray(R).T+p.J['prise.'+main]); o['arme']=1; o['piece']='Arme'; p.rigide(o,'hand.'+main)
    return L
def casque(p,k,bas,larg,z,y=0,tour=0,garder=None,cible=850,**pat):
    """bas : hauteur des yeux dans le casque (0 à 1) ; larg : sa largeur, en part du corps ; z : hauteur des yeux du corps."""
    L=charger(k,garder,souder=True); total(L,cible); patiner(L,**pat) if pat else None; V=np.concatenate([lire(o) for o in L]); lo,hi=V.min(0),V.max(0); q=larg/(hi[0]-lo[0]); c=(lo+hi)/2; R=rot((0,0,1),tour); Jh=p.J['head']
    for o in L: ecrire(o,((lire(o)-[c[0],c[1],lo[2]+bas*(hi[2]-lo[2])])*q)@R.T+[0,y,z]); p.rigide(o,'head')
    return L
def tordre(p,c,deg):
    e,h=p.J['lowerarm.'+c],p.J['hand.'+c]; x=1 if c=='l' else -1; f=lambda V,q:(lambda t,y,z:np.stack([V[:,0],h[1]+y*np.cos(t)-z*np.sin(t),h[2]+y*np.sin(t)+z*np.cos(t)],1))((lambda u:u*u*(3-2*u))(np.clip((V[:,0]-e[0])*x/abs(h[0]-e[0]),0,1))*q*math.radians(deg),V[:,1]-h[1],V[:,2]-h[2])
    for m in p.M: m[1]=f(m[1],m[2][:,IX['lowerarm.'+c]]+m[2][:,IX['hand.'+c]])
    p.J['prise.'+c]=f(p.J['prise.'+c][None],np.ones(1))[0]
def ecu(p,k,diam):
    """Bouclier rond tenu par le poing gauche : trouve seul son axe et sa face (la bosse), puis le met dans la main."""
    L=charger(k,souder=True); total(L,620); patiner(L,gris=.35,sombre=1.0,rouille=.35,couleur=(.12,.08,.05)); V=np.concatenate([lire(o) for o in L]); lo,hi=V.min(0),V.max(0); c=(lo+hi)/2; e=hi-lo; a=int(e.argmin()); q=np.linalg.norm(np.delete(V-c,a,1),axis=1); bord=np.median(V[q>.85*q.max(),a]); centre=V[q<.25*q.max(),a]; s=1 if centre.max()-bord>bord-centre.min() else -1; f=np.zeros(3); f[a]=s; R=aligner(f,(0,-1,0)); c[a]=bord; print('ECU',k,e.round(2),'axe',a,'sens',s,'avant',round(float(centre.max()-bord),3),'arriere',round(float(bord-centre.min()),3),flush=True)
    A=np.asarray(SENS_ECU)
    for o in L: ecrire(o,(((lire(o)-c)*(diam/e.max()))@R.T-[0,.022,0])@A.T+p.J['prise.l']); o['arme']=1; o['piece']='Bouclier'; p.rigide(o,'hand.l')
SENS_ECU=rot((0,1,0),-52)@rot((1,0,0),90)@rot((0,0,1),90)
AV=rot((1,0,0),90)      # arme debout -> pointe vers l'avant dans la main tendue
VIEUX=dict(rouille=.45,sombre=.75,rug=(.9,.22),metal=(.75,0))
def mains(p,r=.009,vide='',plat=.75,serre=False):
    R=r if isinstance(r,dict) else {'l':r,'r':r}
    for c in 'lr':
        r=R[c]
        P=p.main(c); L=P[:,0].max(); b=P[(P[:,0]>.45*L)&(P[:,0]<.6*L)]; z=float(b[:,2].min())-.001; x=1 if c=='l' else -1; h=p.J['hand.'+c]
        for m in p.M:
            k=(m[2][:,IX['hand.'+c]]>.5)&((m[1][:,0]-h[0])*x>.42*L); m[1][k,2]=h[2]+z+(m[1][k,2]-h[2]-z)*(1. if c in vide else plat)
        p.fermer(c,(.52 if c in vide else .42)*L,.062 if c in vide else r,z=z,pouce=float(np.percentile(b[:,1],12))-.006,serre=serre and c not in vide)
def yeux(p,x,z,coul,r=.0045,force=9,recul=.006,o_=None):
    m=matiere('yeux',coul,.5,0,coul,force); P=np.concatenate([q[1] for q in p.M if q[0]==o_])
    for s in (-1,1):
        d=np.hypot(P[:,0]-s*x,P[:,2]-z)<.007; y=np.median(P[d,1][P[d,1]<np.percentile(P[d,1],40)]) if d.sum()>3 else P[:,1].min()+.02; o=boule((s*x,y+recul,z),r,m,(1.3,.7,.9)); p.rigide(o,'head')
BLEU=(.04,.26,1.)
def lueur():
    """Le halo : un dégradé bleu, transparent sur les bords."""
    if 'halo' in bpy.data.materials: return bpy.data.materials['halo']
    n=64; y,x=np.mgrid[0:n,0:n]/(n-1)*2-1; d=np.hypot(x,y); a=np.clip(1-d,0,1)**1.6*.55; im=bpy.data.images.new('halo',n,n,alpha=True); im.pixels.foreach_set(np.dstack([np.full((n,n),.10),np.full((n,n),.42),np.full((n,n),1.),a]).astype('f4').ravel()); im.update(); im.pack()
    m=matiere('halo',(0,0,0),1.); N=m.node_tree.nodes; K=m.node_tree.links; b=next(q for q in N if q.type=='BSDF_PRINCIPLED'); t=N.new('ShaderNodeTexImage'); t.image=im; K.new(t.outputs[0],b.inputs['Emission Color']); K.new(t.outputs[1],b.inputs['Alpha']); b.inputs['Emission Strength'].default_value=1.4; b.inputs['Specular IOR Level'].default_value=0; m.surface_render_method='BLENDED'; m.use_backface_culling=True; return m
def orbites(p,r=.0021,recul=.0035,large=.0125):
    """Une petite lueur bleue tout au fond de chaque orbite, et son léger halo : pas de fumée."""
    m=matiere('yeux',BLEU,.5,0,BLEU,1.05)
    for c in p.R['orbites']:
        o=boule(tuple(c+[0,recul,0]),r,m,(1.15,.8,.9)); p.rigide(o,'head'); y=c[1]+.0005; q=.0145 if large is None else large
        h=maille('halo',[(c[0]-q,y,c[2]-q),(c[0]+q,y,c[2]-q),(c[0]+q,y,c[2]+q),(c[0]-q,y,c[2]+q)],[(0,1,2,3)],[(0,0),(1,0),(1,1),(0,1)],lueur()); p.rigide(h,'head')
def sans_corde(p,arc):
    """Retire la corde rigide du modèle : renvoie l'arc sans elle, et les deux bouts où elle s'attache."""
    B=[]; R=[]
    for o in arc:
        p.M=[m for m in p.M if m[0]!=o]
        for q in ilots(o):
            v=lire(q); e=np.ptp(v,axis=0)
            if e[2]>.6 and e[0]<.03: B=[v[v[:,2]>v[:,2].max()-.01].mean(0),v[v[:,2]<v[:,2].min()+.01].mean(0)]; bpy.data.objects.remove(q)
            else: q['arme']=1; q['piece']='Arc'; p.rigide(q,'hand.l'); R.append(q)
    print('ARC sans corde',len(R),'morceaux, bouts',[b.round(3).tolist() for b in B],flush=True); return R,B
# ---------------------------------------------------------------- petites pièces faites maison : bois, os, cuir
def bricoles(cote=512):
    """Une seule image : vieux bois fendu (0 à .5), os jauni (.5 à .75), cuir (.75 à 1)."""
    if 'bricoles' in bpy.data.materials: return bpy.data.materials['bricoles']
    from PIL import Image as I; g=np.random.default_rng(12); n=cote; fil=np.asarray(I.fromarray((g.random((10,n))*255).astype('u1')).resize((n,n),I.BICUBIC),float)/255; B=bruit(n,n,13); fin=bruit(n,n,14,((60,1),(170,.8)))
    bois=np.array([.40,.34,.28])*(.42+.75*fil[...,None])*(.75+.5*B[...,None]); fente=(fil<.27)[...,None]; bois=np.where(fente,bois*.35,bois)
    os_=np.array([.74,.67,.53])*(.72+.38*B[...,None])*(.88+.2*fin[...,None]); sale=np.clip((bruit(n,n,15)-.52)*4,0,1)[...,None]; os_=os_*(1-.6*sale)+np.array([.24,.17,.10])*.6*sale
    cuir=np.array([.21,.155,.12])*(.5+.9*B[...,None])*(.8+.4*fin[...,None]); a=np.empty((n,n,3)); q=n//4; a[:,:2*q]=bois[:,:2*q]; a[:,2*q:3*q]=os_[:,2*q:3*q]; a[:,3*q:]=cuir[:,3*q:]
    return texture('bricoles',np.clip(a,0,1),.9)
ZONES={'bois':(.01,.49),'os':(.51,.74),'cuir':(.76,.99)}
def tube(C,R,zone,n=8,v=(0,1),bouts=True):
    """Un tuyau le long des points C, de rayons R. Renvoie points, faces, coordonnées d'image."""
    C=np.asarray(C,float); R=np.broadcast_to(np.asarray(R,float),len(C)); T=np.gradient(C,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); u=np.cross(T[0],[1,0,0] if abs(T[0][0])<.8 else [0,1,0]); u/=np.linalg.norm(u); V,F,U=[],[],[]; a0,a1=ZONES[zone]; m=len(C)
    for i in range(m):
        u=u-(u@T[i])*T[i]; u/=np.linalg.norm(u); w=np.cross(T[i],u)
        for k in range(n+1): a=2*math.pi*k/n; V.append(C[i]+R[i]*(math.cos(a)*u+math.sin(a)*w)); U.append((a0+(a1-a0)*k/n,v[0]+(v[1]-v[0])*i/(m-1)))
    q=n+1
    for i in range(m-1):
        for k in range(n): F.append((i*q+k,i*q+k+1,(i+1)*q+k+1,(i+1)*q+k))
    if bouts: F+=[tuple(range(n-1,-1,-1)),tuple((m-1)*q+k for k in range(n))]
    return V,F,U
def assembler(nom,L,m):
    V,F,U=[],[],[]
    for v,f,u in L: k=len(V); V+=list(v); U+=list(u); F+=[tuple(i+k for i in x) for x in f]
    o=maille(nom,V,F,U,m); seul(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-6); bpy.ops.object.mode_set(mode='OBJECT'); return o
def baton(p,bas=.655,haut=1.03):
    """Le bâton du mage : vieux bois tordu, crâne cornu, os croisés et lanières. Debout, Z vers le haut, face vers -Y ; la main droite le tient à « bas » du sol."""
    g=np.random.default_rng(6); z=np.linspace(0,haut,34); ax=lambda t:np.stack([.008*np.sin(6*t+1)+.0035*np.sin(19*t),.007*np.sin(7.3*t+.4)+.003*np.sin(23*t),0*t],1); C=ax(z)-ax(np.array([bas])); C[:,2]=z; R=.0095+.0045*(z/haut)**2+sum(.0045*np.exp(-((z-k)/.013)**2) for k in (.17,.40,.83,.93))
    M=bricoles(); L=[tube(C,R,'bois',9,(0,1))]; S=lambda t:np.array([np.interp(t,z,C[:,i]) for i in range(3)]); rz=lambda t:float(np.interp(t,z,R))
    for a,b in ((bas-.045,bas+.055),(.945,.985)):
        t=np.linspace(a,b,4); L.append(tube([S(x) for x in t],[rz(x)+.0032+.001*(i%2) for i,x in enumerate(t)],'cuir',9,(0,.3)))
    for s in (-1,1):   # os croisés sous le crâne
        d=np.array([math.cos(math.radians(32))*s,0,math.sin(math.radians(32))]); c=S(.965)+[0,-.021-.006*s,0]; t=np.linspace(-1,1,9); L.append(tube([c+d*.088*x for x in t],[.0075+.0075*max(0,abs(x)-.72)/.28 for x in t],'os',7,(0,.6)))
        # cornes de bouc, larges : on les repère de loin
        k=np.array([(.034,.006,1.098),(.066,.016,1.122),(.103,.026,1.158),(.126,.026,1.205),(.124,.012,1.252),(.100,-.012,1.290)]); q=np.linspace(0,1,14); w=np.linspace(0,1,6); K=np.stack([np.interp(q,w,k[:,i]) for i in range(3)],1); K[1:-1]=(K[:-2]+2*K[1:-1]+K[2:])/4; K[:,0]*=s; K[:,2]-=.012; L.append(tube(K,[(.0185*(1-x)**.75+.0015)*(1.07 if i%2 else .95) for i,x in enumerate(q)],'os',8,(0,1)))
    for a,lg in ((-.9,.21),(.2,.27),(1.3,.17),(2.6,.24)):   # lanières de cuir déchirées
        t=np.linspace(0,1,7); d=np.array([math.sin(a),-math.cos(a),0]); e=np.array([d[1],-d[0],0]); o0=S(.955)+d*.017; V,U=[],[]
        for x in t: c=o0+d*(.012*math.sin(3*x)+.010*x)+np.array([0,0,-lg*x]); l=.0105*(1-.55*x)*(1+.25*math.sin(9*x+a)); V+=[c-e*l,c+e*l]; U+=[(.78,x),(.97,x)]
        n=len(V); F=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(6)]; L.append((V+[v-d*.0006 for v in V],F+[tuple(j+n for j in f[::-1]) for f in F],U+U))
    o=assembler('baton',L,M); avant=set(bpy.data.objects); F=R_+'brouillons/corps-2.blend'   # le crâne : celui des squelettes, coupé sous la mâchoire
    with bpy.data.libraries.load(F,link=False) as (a,b): b.objects=[n for n in a.objects if n.startswith('corps')]
    Q=[x for x in bpy.data.objects if x not in avant]; D2=np.load(F+'.npz',allow_pickle=True); W=D2['W'].item(); J2=D2['J'].item()
    for x in Q: bpy.context.scene.collection.objects.link(x); V=lire(x); couper(x,(W[x['cle']][:,IX['head']]<.6)|(V[:,2]<J2['head'][2]-.004)&(V[:,1]>J2['head'][1]-.012)); del x['cle']
    V=np.concatenate([lire(x) for x in Q]); lo,hi=V.min(0),V.max(0); c=(lo+hi)/2; print('CRANE',triangles(Q),lo.round(3),hi.round(3),flush=True); total(Q,620)
    for x in Q: ecrire(x,(lire(x)-[c[0],c[1],lo[2]])*1.12+[S(1.0)[0],S(1.0)[1]-.012,.985])
    B=np.stack([[0,0,-1],[1,0,0],[0,-1,0]],1).astype(float)   # debout -> dans la main droite tendue
    for x in [o]+Q: ecrire(x,(lire(x)-[0,0,bas])@B.T+p.J['prise.r']); x['arme']=1; x['piece']='Baton'; p.rigide(x,'hand.r')
    print('BATON',triangles([o]),'crâne',triangles(Q),flush=True)
def corde_et_fleche(p,arc,bouts):
    """L'arc a sa vraie corde, qu'on tire, et une flèche posée dessus. Repère : bras gauche tendu vers +X, arc debout."""
    M=bricoles(); g=p.J['prise.l']; V=np.concatenate([lire(o) for o in arc]); haut,bas=bouts; x=(haut[0]+bas[0])/2; print('ARC',V.min(0).round(3),V.max(0).round(3),'prise',g.round(3),'bouts',haut.round(3),bas.round(3),flush=True)
    m=np.array([x-.002,(haut[1]+bas[1])/2,g[2]]); K=np.stack([haut,haut*.5+m*.5,m+[0,0,.012],m,m-[0,0,.012],bas*.5+m*.5,bas]); c=assembler('corde',[tube(K,.0013,'cuir',5,(0,1))],M); c['arme']=1; c['piece']='Corde'; p.rigide(c,'hand.l'); p.J['corde']=m
    lg=.37; a=m+[0,-.0065,.002]; L=[tube([a+[t*lg,0,0] for t in np.linspace(0,1,4)],.0026,'bois',6,(0,1)),tube([a+[lg-.004,0,0],a+[lg+.002,0,0],a+[lg+.034,0,0]],[.0035,.0062,.0004],'cuir',5,(0,.4))]
    for q in (90,210,330):
        d=np.array([0,math.cos(math.radians(q)),math.sin(math.radians(q))]); v=[a+[.012,0,0],a+[.070,0,0],a+[.060,0,0]+d*.014,a+[.006,0,0]+d*.014]; u=[(.52,.1),(.52,.9),(.73,.9),(.73,.1)]; e=np.cross(d,[1,0,0])*.0004; L.append((v+[w+e for w in v],[(0,1,2,3),(7,6,5,4)],u+u))
    f=assembler('fleche',L,M); f['arme']=1; f['piece']='Fleche'; p.rigide(f,'hand.l'); p.J['fleche']=a
# ---------------------------------------------------------------- les rôles
def guerrier():
    p=squelette(1); mains(p,vide='l'); habits(p); orbites(p); casque(p,'cc2eeb37',.50,.160,.929,y=-.008,**VIEUX); tenir(p,'fdf47dbe','r',(None,None,.14),.52,AV,sombre=.85,rug=(.9,.2)); return p,2.1,'Idle_A:0',('Melee_1H_Attack_Chop:7',25)
def hache():
    p=squelette(2); mains(p,vide='l'); habits(p,haut=False); orbites(p); casque(p,'0ecae4d9',.30,.130,.919,y=-.014,**VIEUX); tenir(p,'cb8b22f3','r',(.775,None,.24),.56,AV,rouille=.45,sombre=.8,rug=(.9,.2),metal=(.8,0)); return p,2.1,'Idle_B:0',('Melee_1H_Attack_Chop:5',-22)
def bouclier():
    p=squelette(3); mains(p); habits(p); orbites(p); casque(p,'297c2536',.50,.144,.930,y=-.008,tour=180,garder=lambda o:o['mat']=='Helmet',**VIEUX); tenir(p,'fdf47dbe','r',(None,None,.14),.5,AV,sombre=.85,rug=(.9,.2)); 
    ecu(p,'2b6ae51f',.42); return p,2.1,'Melee_Blocking:0',('Melee_Block_Attack:8',20)
def briseur():
    p=squelette(1); mains(p); habits(p,haut=False); orbites(p); casque(p,'0ecae4d9',.30,.130,.919,y=-.014,**VIEUX); tenir(p,'cb8b22f3','r',(.775,None,.24),.50,AV,rouille=.45,sombre=.8,rug=(.9,.2),metal=(.8,0))
    ecu(p,'2b6ae51f',.42); return p,2.1,'Melee_Blocking:0',('Melee_Block_Attack:8',20)
def archer():
    p=squelette(2); mains(p); tordre(p,'l',-90); habits(p); orbites(p); arc=tenir(p,'4909c74f','l',(.38,None,.5),.78,rot((0,0,1),180),sombre=.8); corde_et_fleche(p,*sans_corde(p,arc))
    L=charger('c37ece27',souder=True); total(L,620); patiner(L,teinte=(.80,.60,.43),lever=.05,sombre=1.05,rouille=.4,couleur=(.17,.11,.07)); V=np.concatenate([lire(o) for o in L]); c=(V.min(0)+V.max(0))/2; h=np.ptp(V[:,2])
    for o in L: ecrire(o,((lire(o)-c)*(.40/h))@rot((0,1,0),-24).T+[-.02,.085,.74]); o['piece']='Carquois'; p.rigide(o,'chest')
    return p,2.08,'Ranged_Bow_Idle:0',('Ranged_Bow_Aiming_Idle:10',-35)
# ---------------------------------------------------------------- le mort desséché
CENDRE=dict(teinte=(.80,.84,.80),gris=.45,sombre=.78,contraste=1.2,rouille=.35,couleur=(.10,.085,.07),rug=(1,.12),graine=5)
def cadavre(**k):
    o=charger('bb2ebca8',souder=True)[0]; patiner([o],**{**CENDRE,**k}); normer([o]); P=lire(o); y=lambda a,b:ymilieu(P,a,b,.03)
    J=miroir({'hips':(0,-.005,.52),'spine':(0,.02,.60),'chest':(0,.02,.70),'head':(0,.02,.872),'_cou':(0,.03,.83),'_crane':(0,.0,1),'upperarm.l':(.102,y(.13,.80),.815),'lowerarm.l':(.215,y(.215,.71),.71),'hand.l':(.285,y(.283,.605),.603),'_doigts.l':(.31,y(.308,.52),.50),'upperleg.l':(.082,-.02,.495),'lowerleg.l':(.09,y(.09,.295),.295),'foot.l':(.09,y(.09,.06),.05),'toes.l':(.13,-.045,.012),'_bout.l':(.15,-.08,.006)}); return o,J
def lamelles(garder=None,**k):
    """L'armure nordique (nordwar), tournée vers l'avant ; mêmes articulations que son porteur."""
    L=charger('297c2536',garder,souder=True); total(L,10500); patiner(L,**{**dict(rouille=.5,sombre=.72,gris=.2,rug=(.9,.22),metal=(.75,0),graine=3),**k})
    for o in L: ecrire(o,((lire(o)+[0,0,1])/2)@rot((0,0,1),180).T)
    P=np.concatenate([lire(o) for o in L]); y=lambda a,b:ymilieu(P,a,b,.03)
    J=miroir({'hips':(0,0,.52),'spine':(0,0,.58),'chest':(0,.01,.67),'head':(0,.01,.865),'_cou':(0,.01,.82),'_crane':(0,0,1),'upperarm.l':(.108,y(.14,.78),.795),'lowerarm.l':(.178,y(.178,.655),.655),'hand.l':(.207,y(.207,.535),.535),'_doigts.l':(.21,y(.212,.46),.44),'upperleg.l':(.07,0,.48),'lowerleg.l':(.09,y(.09,.255),.255),'foot.l':(.093,y(.093,.08),.055),'toes.l':(.105,-.05,.015),'_bout.l':(.11,-.075,.01)}); return L,J
def chef():
    L,J=lamelles(); p=Perso(J)
    def regle(P,W): W[(np.abs(P[:,0])<.10)&(P[:,2]>.5)]*=np.array([0 if b.startswith(('upperarm','lowerarm','hand')) else 1 for b in OS]); W[P[:,2]<.80,IX['head']]=0
    for o in L:
        V=lire(o)
        if o['mat']=='Helmet': p.rigide(o,'head')
        else: p.ajouter(o,poids(V,J,interdit=regle))
    c,Jc=cadavre(); V=lire(c); couper(c,V[:,2]<.80); V=lire(c); V=(V-[0,.0,.922])*.93+[0,.012,.902]; m=(V[:,2]<.86); V[m,0]*=.8; ecrire(c,V); p.rigide(c,'head')
    p.pose_T(torsion='auto'); mains(p,.010); yeux(p,.0195,.902+p.J['head'][2]-J['head'][2],(.13,.50,1.),r=.0055,force=1.05,o_=c)
    tenir(p,'fdf47dbe','r',(None,None,.14),.60,AV,sombre=.85,rug=(.9,.2)); return p,2.5,'Idle_A:0',('Melee_2H_Attack_Chop:9',20)
def seigneur():
    """Le seigneur au masque de crâne (DJMaesen), avec son propre squelette d'animation relié à celui du jeu."""
    bpy.ops.import_scene.gltf(filepath=R_+'sources/a3f7b442/modele.glb'); bpy.context.scene.frame_set(0); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get(); arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    A=np.array(arm.matrix_world); T={b.name.rsplit('_',1)[0]:A[:3,:3]@np.array(b.head)+A[:3,3] for b in arm.pose.bones}; S=[]
    def vers(n):
        n=n.rsplit('_',1)[0]; c='.l' if n.startswith('L_') else '.r' if n.startswith('R_') else ''; q=n[2:] if c else n
        if 'cloth' in q.lower(): return [('hips',.55),('upperleg'+(c or '.l'),.45 if c else .225)]+([] if c else [('upperleg.r',.225)])
        for a,b in (('arm','upperarm'),('elbow','lowerarm'),('leg','upperleg'),('knee','lowerleg'),('ankle','foot'),('foot','foot'),('toes','toes')):
            if q==a: return [(b+c,1)]
        if q.startswith(('wrist','thumb','point','middle','ring','pink')): return [('hand'+c,1)]
        return [({'spine':'spine','chest':'chest','shoulder':'chest','neck':'chest','head':'head','top':'head'}.get(q,'hips'),1)]
    for o in [o for o in bpy.data.objects if o.type=='MESH' and not o.name.startswith('Icosphere')]:
        W=np.zeros((len(o.data.vertices),len(OS))); N=[vers(g.name) for g in o.vertex_groups]
        for v in o.data.vertices:
            for g in v.groups:
                for b,k in N[g.group]: W[v.index,IX[b]]+=g.weight*k
        if not o.vertex_groups: W[:,IX['head' if 'helm' in o.data.name else 'hips']]=1
        W[W.sum(1)==0,IX['hips']]=1
        me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world); n=bpy.data.objects.new(o.name+'_s',me); n['orig']=nm=o.data.name; print('MORCEAU',o.name,nm,len(me.polygons),flush=True); bpy.context.scene.collection.objects.link(n); S.append([n,W/W.sum(1,keepdims=True)])
    for o in [o for o in bpy.data.objects if o not in [x[0] for x in S]]: bpy.data.objects.remove(o,do_unlink=True)
    L=[x[0] for x in S]; V=np.concatenate([lire(o) for o in L if 'sword' not in o['orig']]); z0=V[:,2].min(); k=1/np.ptp(V[:,2]); f=lambda P:(np.asarray(P)-[0,0,z0])*k
    for o in L: ecrire(o,f(lire(o))); seul(o); bpy.ops.mesh.customdata_custom_splitnormals_clear(); o.data.shade_smooth()
    print('OS SEIGNEUR',{a:f(b).round(3).tolist() for a,b in T.items() if a in ('hips','spine','chest','neck','head','L_arm','L_elbow','L_wrist','L_middle4','L_leg','L_knee','L_ankle','L_toes','R_wrist')},flush=True)
    J={k:f(T[v]) for k,v in {'hips':'hips','spine':'spine','chest':'chest','head':'head','_cou':'neck'}.items()}; J['_crane']=np.array([0,0,1.])
    for c,C in (('l','L_'),('r','R_')):
        for a,b in {'upperarm':'arm','lowerarm':'elbow','hand':'wrist','_doigts':'middle4','upperleg':'leg','lowerleg':'knee','foot':'ankle','toes':'toes'}.items(): J[f'{a}.{c}']=f(T[C+b])
        J['_bout.'+c]=J['toes.'+c]+[0,-.03,0]
    patiner([o for o in L if 'cloth' in o['orig']],lever=.10,teinte=(1.25,.95,.70),sombre=1.25,rouille=.45,couleur=(.12,.075,.045),givre=.36,graine=21,rug=(1,.2),metal=(0,0))
    patiner([o for o in L if 'cloth' not in o['orig']],lever=.17,teinte=(1.05,.98,.92),gris=.3,sombre=1.0,contraste=1.2,rouille=.44,couleur=(.25,.135,.075),givre=.42,cgivre=(.52,.59,.63),graine=22,rug=(.9,.24),metal=(.62,0))
    p=Perso(J); ep=None
    for o,W in S:
        if o['orig'].startswith('sword_'): ep=o; continue
        p.ajouter(o,W)
    hz=J['head'][2]; p.pose_T(torsion=0); mains(p,.010,plat=.62); casq=next(o for o in L if 'helm' in o['orig']); yeux(p,.0185,.924+p.J['head'][2]-hz,(.13,.50,1.),r=.0055,force=1.05,o_=casq)
    # son épée quitte le fourreau : lame vers l'avant dans la main droite
    V=lire(ep); c=V.mean(0); w,E=np.linalg.eigh(np.cov((V-c).T)); a=E[:,2]; g=E[:,1]; t=(V-c)@a; e=np.abs((V-c)@g); garde=t[e>e.max()*.85].mean(); a,t,garde=(a,t,garde) if garde<(t.min()+t.max())/2 else (-a,-t,-garde); long=np.ptp(t); poignee=(t.min()*.45+garde*.55); q=.62/long
    R=np.stack([g,-a,np.cross(g,-a)]); ecrire(ep,((V-c-a*poignee)@R.T)*q+p.J['prise.r']); ep['arme']=1; p.rigide(ep,'hand.r'); print('EPEE long',round(float(long),3),'garde',round(float(garde-t.min()),3),flush=True)
    fourrure(p,cape=True); return p,2.5,'Idle_A:0',('Melee_2H_Attack_Chop:3',12)
def texture(nom,a,rug=.95):
    h,w=a.shape[:2]; im=bpy.data.images.new(nom,w,h,alpha=a.shape[2]==4); im.pixels.foreach_set((a if a.shape[2]==4 else np.concatenate([a,np.ones((h,w,1))],2)).astype('f4').ravel()); im.update(); m=matiere(nom,(1,1,1),rug); t=m.node_tree.nodes.new('ShaderNodeTexImage'); t.image=im; m.node_tree.links.new(t.outputs['Color'],next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Base Color'])
    if a.shape[2]==4: c=m.node_tree.nodes.new('ShaderNodeMath'); c.operation='GREATER_THAN'; c.inputs[1].default_value=.5; m.node_tree.links.new(t.outputs['Alpha'],c.inputs[0]); m.node_tree.links.new(c.outputs[0],next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Alpha'])
    return m
def maille(nom,V,F,U,m):
    me=bpy.data.meshes.new(nom); me.from_pydata([tuple(map(float,v)) for v in V],[],F); u=me.uv_layers.new(name='UV'); u.data.foreach_set('uv',np.array([U[i] for f in F for i in f],float).ravel()); me.materials.append(m); me.shade_smooth(); o=bpy.data.objects.new(nom,me); bpy.context.scene.collection.objects.link(o); return o
def laine(cote=512,graine=7,bas=.30):
    """Laine brune, sale et givrée, au bord effiloché : les déchirures sont dans l'image (transparence), pas dans les triangles."""
    r=np.random.default_rng(graine); B=bruit(cote,cote,graine)[...,None]; tis=r.random((cote,cote,1)); g=np.linspace(0,1,cote)[:,None,None]
    trame=(.86+.14*np.sin(np.arange(cote)*1.9))[None,:,None]*(.86+.14*np.sin(np.arange(cote)*1.7))[:,None,None]; c=np.array([.36,.285,.225])*(.45+1.0*B)*(.78+.44*tis)*trame; f=np.clip((B-.50)*4,0,1)*np.clip(1-g*2.0,0,1); c=c*(1-f*.6)+np.array([.50,.58,.63])*f*.6
    x=np.linspace(0,1,cote); b1=lambda n,q:np.interp(x,np.linspace(0,1,n),np.random.default_rng(graine+n).random(n))*q
    bord=.02+bas*(.55*b1(9,1)+.30*b1(37,1)+.15*b1(190,1)); fente=np.abs(((x*7+b1(14,.5))%1)-.5)<.035; bord=np.where(fente,bord+bas*b1(8,1.1),bord)
    trou=(bruit(cote,cote,graine+3,((9,1),(26,.7),(90,.25)))>.80)&(g[...,0]<.62); a=(g[...,0]>bord[None,:])&~trou; c=c*np.where((g[...,0]-bord[None,:])<.035,.55,1)[...,None]
    return texture('laine',np.concatenate([np.clip(c,0,1),a[...,None]],2))
def cuir(cote=256,graine=9):
    """Vieux cuir brun, craquelé et usé sur les bords."""
    if 'cuir' in bpy.data.materials: return bpy.data.materials['cuir']
    B=bruit(cote,cote,graine)[...,None]; f=bruit(cote,cote,graine+1,((40,1),(120,1)))[...,None]; b=np.abs(np.linspace(-1,1,cote))[:,None,None]
    c=np.array([.23,.155,.11])*(.55+.8*B)*(.75+.5*f)*(1+.35*(b>.86)); return texture('cuir',np.clip(c,0,1),rug=.75)
def gaine(p,bas=.058,haut=.158,bandes=4,n=36):
    """Larges sangles de cuir autour du ventre creux de la brute, des hanches aux côtes : elles épousent le corps et se recouvrent."""
    J=p.J; zh=J['hips'][2]; K=[q for q in p.M if not q[0].get('arme')]; P=np.concatenate([q[1] for q in K]); PW=np.concatenate([q[2] for q in K]); A=np.linspace(0,2*math.pi,n,endpoint=False); S=np.abs(P[:,0])<.24; cy=P[S&(np.abs(P[:,2]-zh)<.05)][:,1].mean()
    D=np.linspace(0,2*math.pi,180,endpoint=False); dirs=np.stack([np.sin(D),-np.cos(D)],1)
    def coque(z):   # le tour du corps à cette hauteur, creux comblés
        q=P[S&(np.abs(P[:,2]-z)<.012)][:,:2]-[0,cy]; h=(q@dirs.T).max(0); c=np.cos(D[None]-A[:,None]); return np.where(c>.2,h[None]/np.maximum(c,.2),9).min(1)
    an=np.arctan2(P[:,0],-(P[:,1]-cy)); R0,R1=coque(zh+bas),coque(zh+haut); h=(haut-bas)/bandes; V,F,U,W=[],[],[],[]; print('GAINE bas',R0.round(3)[::6].tolist(),'haut',R1.round(3)[::6].tolist(),flush=True)
    def suivre(z):
        B=S&(np.abs(P[:,2]-z)<.03); T=[]
        for a in A: w=PW[B&(np.abs((an-a+math.pi)%(2*math.pi)-math.pi)<.35)].sum(0)*np.array([1. if b in('hips','spine','chest') else 0. for b in OS]); w[IX['spine']]+=1e-6; T.append(w/w.sum())
        return np.array(T)
    for i in range(bandes):
        k0=len(V)
        for dz,dq,v in ((-.004,-.010,0),(-.002,.004,.1),(h-.001,.006,.9),(h+.001,-.012,1)):
            z=bas+i*h+dz; t=np.clip((z-bas)/(haut-bas),0,1); q=(1-t)*R0+t*R1-.012*math.sin(math.pi*t)+dq+.0015*(i%2); Wz=suivre(zh+z)
            for j,a in enumerate(A): V.append((math.sin(a)*q[j],cy-math.cos(a)*q[j],zh+z+.004*math.sin(a+2.1*i))); U.append((abs(((6*j/n+.37*i)%2)-1),v)); W.append(Wz[j])
        for k in range(3):
            for j in range(n): F.append((k0+k*n+j,k0+k*n+(j+1)%n,k0+(k+1)*n+(j+1)%n,k0+(k+1)*n+j))
    o=maille('gaine',V,F,U,cuir()); p.ajouter(o,np.array(W)); print('GAINE',triangles([o]),flush=True)
def pagne(p,graine=11,haut=.115):
    """Ceinture de cuir et pagne de laine déchirée, ajustés au corps ; « haut » : au-dessus des hanches, pour couvrir les os du bassin."""
    J=p.J; r=np.random.default_rng(graine); K=[q for q in p.M if not q[0].get('arme')]; P=np.concatenate([q[1] for q in K]); PW=np.concatenate([q[2] for q in K]); zh=J['hips'][2]; n=44; A=np.linspace(0,2*math.pi,n,endpoint=False)
    S=np.abs(P[:,0])<.24; cy=P[S&(np.abs(P[:,2]-zh)<.05)][:,1].mean(); an=np.arctan2(P[:,0],-(P[:,1]-cy)); ra=np.hypot(P[:,0],P[:,1]-cy); lisse=lambda R:np.maximum(R,np.convolve(np.r_[R[-2:],R,R[:2]],np.ones(5)/5,'valid'))
    ecart=lambda a:np.abs((an-a+math.pi)%(2*math.pi)-math.pi)
    def anneau(z,e,o=.26): B=S&(np.abs(P[:,2]-z)<e); return np.array([ra[B&(ecart(a)<o)].max(initial=.05) for a in A])
    def suivre(z):
        B=S&(np.abs(P[:,2]-z)<.03); T=[]
        for a in A:
            w=PW[B&(ecart(a)<.35)].sum(0)*np.array([1. if b in('hips','spine','chest') else 0. for b in OS]); w[IX['hips']]+=1e-6; T.append(w/w.sum())
        return np.array(T)
    R=lisse(anneau(zh,.05,.22))+.018; H=[(zh+haut,lisse(anneau(zh+haut,.012))+.007),(zh+haut-.022,lisse(anneau(zh+haut-.022,.014))+.011),(zh+.062,lisse(anneau(zh+.062,.02))+.013),(zh+.012,R)]; nk=len(H)
    print('PAGNE anneaux',[(round(float(z-zh),3),q.round(3)[::11].tolist()) for z,q in H],flush=True)
    V,F,U,W=[],[],[],[]; nz=12; L=.19+.13*np.abs(np.cos(A))**1.5+r.uniform(-.012,.012,n); PO=[suivre(z) for z,q in H]
    for k in range(nz+nk):
        for i,a in enumerate(A):
            if k<nk: z,q=H[k][0],H[k][1][i]; v=.90+.08*k/(nk-1); w=PO[k][i]
            else:
                t=(k-nk)/(nz-1); z=zh+.020-L[i]*t; q=R[i]-.008+.030*t+.007*math.sin(a*9+2*t)*(.3+t); v=1-.9*t; w=np.zeros(len(OS)); g=np.clip(t*1.1-.1,0,.62); c=np.clip(.5+math.sin(a)*1.2,0,1); w[IX['hips']]=1-g; w[IX['upperleg.l']]=g*c; w[IX['upperleg.r']]=g*(1-c)
            V.append((math.sin(a)*q,cy-math.cos(a)*q,z)); U.append((1-abs(1-2*i/n),v)); W.append(w)
    for k in range(nz+nk-1):
        if k==nk-1: continue
        for i in range(n): F.append((k*n+i,(k+1)*n+i,(k+1)*n+(i+1)%n,k*n+(i+1)%n))
    o=maille('pagne',V,F,U,laine()); p.ajouter(o,np.array(W)); V,F,U=[],[],[]; zc=zh+haut-.022; base=H[1][1]
    for k,(dz,dq,v) in enumerate(((.019,-.004,0),(.016,.007,.12),(-.016,.009,.88),(-.019,-.004,1))):
        for i,a in enumerate(A): V.append((math.sin(a)*(base[i]+dq),cy-math.cos(a)*(base[i]+dq),zc+dz)); U.append((abs((8*i/n)%2-1),v))
    for k in range(3):
        for i in range(n): F.append((k*n+i,(k+1)*n+i,(k+1)*n+(i+1)%n,k*n+(i+1)%n))
    c=maille('ceinture',V,F,U,cuir()); p.ajouter(c,np.concatenate([PO[1]]*4)); print('PAGNE',triangles([o,c]),flush=True)
def poils(cote=256,n=120,graine=4):
    r=np.random.default_rng(graine); a=np.zeros((cote,cote,4),'f4'); a[...,:3]=[.10,.085,.07]; X=np.arange(cote)
    for _ in range(n):
        x=r.uniform(8,cote-8); dx=r.normal(0,16); L=r.uniform(.55,.98)*cote; l=r.uniform(1.6,3.6); t=r.uniform(.6,1.25)
        for y in range(int(L)):
            u=y/L; c=x+dx*u*u; w=l*(1-u)**.6+.4; k=np.abs(X-c)<w; a[y,k,:3]=np.clip((np.array([.10,.085,.07])*(1-u)+np.array([.50,.46,.41])*u)*t,0,1); a[y,k,3]=1
            if u>.8: a[y,k,:3]=a[y,k,:3]*.5+np.array([.62,.70,.76])*.5
    return a
def fourrure(p,cape=False,n=520,graine=3):
    """Pelisse de loup faite maison (petites cartes couvertes de poils, posées en rangs sur les épaules) et cape de laine déchirée."""
    r=np.random.default_rng(graine); J=p.J; zc=J['_cou'][2]; xe=abs(J['upperarm.l'][0]); M=texture('fourrure',poils())
    C=np.concatenate([q[1] for q in p.M if not q[0].get('arme')]); C=C[(C[:,2]>zc-.13)&(C[:,2]<zc+.05)&(np.abs(C[:,0])<xe*1.55)]; V,F,U,Wt=[],[],[],[]
    from mathutils.kdtree import KDTree
    k=KDTree(len(C)); [k.insert(Vector(c),i) for i,c in enumerate(C)]; k.balance()
    for i in range(n):
        d=1-(i/n)*.95+r.normal(0,.04); an=r.uniform(0,2*math.pi); dx,dy=math.sin(an),-math.cos(an)
        if dy<-.6 and d>.75: continue
        q=np.array([dx*(.045+d*(xe*1.38-.045)),.012+dy*(.05+d*.05),zc+.014-.078*max(d,0)**1.7]); s=np.array(k.find(Vector(q))[0]); s[2]=max(s[2],q[2]-.015); q=q*.45+s*.55
        o=np.array([dx*.9,dy*.85,.0]); e=o/np.linalg.norm(o); f=e*(.55+.25*d)+np.array([0,0,-.8-.3*d])+r.normal(0,.16,3); f/=np.linalg.norm(f); L=r.uniform(.050,.075); l=r.uniform(.017,.026); t=np.cross(f,e); t/=np.linalg.norm(t); q=q+e*.008+np.array([0,0,.006]); j=len(V); u=r.choice([0,.5]); g=e*.012
        V+=[q-t*l*.8,q+t*l*.8,q+f*L*.5+g-t*l,q+f*L*.5+g+t*l,q+f*L+g*.9-t*l*1.1,q+f*L+g*.9+t*l*1.1]; U+=[(u,.01),(u+.5,.01),(u,.5),(u+.5,.5),(u,.99),(u+.5,.99)]; F+=[(j,j+1,j+3,j+2),(j+2,j+3,j+5,j+4)]
        w=np.zeros(len(OS)); a=np.clip((abs(q[0])-xe*.95)/(xe*.5),0,.7); w[IX['upperarm.l' if q[0]>0 else 'upperarm.r']]=a; w[IX['chest']]=1-a; Wt+=[w]*6
    o=maille('fourrure',V,F,U,M); p.ajouter(o,np.array(Wt)); print('FOURRURE',triangles([o]),flush=True)
    if not cape: return
    nx,nz=26,30; X=np.linspace(-1,1,nx); Z=np.linspace(0,1,nz); y0=C[:,1].max()+.012; V,U,Wt,F=[],[],[],[]; bas=.72+.26*np.interp(X,np.linspace(-1,1,12),np.random.default_rng(8).random(12)); zb=J['foot.l'][2]+.05
    for a,z in enumerate(Z):
        for i,x in enumerate(X):
            t=z*bas[i]; la=xe*(1.0+.35*t); pli=.013*(.25+t)*math.sin(x*13+1.5*math.sin(3*t))+.008*t*math.sin(x*29+2); V.append((x*la,y0+.05*t**1.2-.05*(abs(x)**2.2)*(1-.5*t)+pli,zc-.02+(zb-zc+.02)*t)); U.append(((x+1)/2,1-t)); w=np.zeros(len(OS)); c=np.clip(1-t*2.2,0,1); w[IX['chest']]=c; w[IX['hips']]=(1-c)*(1-.35*t); g=(1-c)*.35*t; w[IX['upperleg.l']]=g*(1+x)/2; w[IX['upperleg.r']]=g*(1-x)/2; Wt.append(w)
    tr=np.random.default_rng(5)
    for a in range(nz-1):
        for i in range(nx-1):
            F.append((a*nx+i,a*nx+i+1,(a+1)*nx+i+1,(a+1)*nx+i))
    m=laine()
    o=maille('cape',V,F,U,m); p.ajouter(o,np.array(Wt)); print('CAPE',triangles([o]),flush=True)
def mage():
    c,J=cadavre(); L=charger('5bcdf7ef',souder=True); patiner(L,gris=.80,lever=.05,teinte=(.92,.98,.80),sombre=1.0,rouille=.38,couleur=(.16,.125,.085),rug=(1,.1))
    total(L,7500)
    for o in L: ecrire(o,((lire(o)+[0,0,1])/2)*[.95,.95,.905])
    V=lire(c); a=np.abs(V[:,0]); couper(c,(V[:,2]<.845)&(a<.235)); p=Perso(J); p.ajouter(c,poids(lire(c),J))
    def regle(P,W):
        W[(np.abs(P[:,0])>.165)&(P[:,2]>.535)]*=np.array([1 if b.startswith(('upperarm','lowerarm')) else 0 for b in OS]); W[(np.abs(P[:,0])<.09)&(P[:,2]>.55)]*=np.array([0 if b.startswith(('upperarm','lowerarm','hand')) else 1 for b in OS]); W[:,IX['head']]=0; W[(P[:,2]<.58)&~((np.abs(P[:,0])>.165)&(P[:,2]>.535))]*=np.array([0 if b.startswith(('upperarm','lowerarm','hand')) else 1 for b in OS])
    for o in L:   # les deux pans du manteau tombent le long des jambes : le modèle les ouvre en cloche
        V=lire(o); N=numeros(o); pans=np.zeros(len(V),bool)
        for i in np.unique(N):
            q=V[N==i]
            if np.ptp(q[:,1])>.35 and np.ptp(q[:,2])>.3: pans|=N==i
        t=np.clip((.60-V[:,2])/.47,0,1)**.8*pans; print('PANS',int(pans.sum()),'points ; ourlet avant',np.abs(V[pans]).max(0).round(3).tolist() if pans.any() else '',flush=True); V[:,0]*=1-.36*t; V[:,1]*=1-.42*t; ecrire(o,V); W=poids(V,J,p=4,rayon={'hips':.12},interdit=regle); W[pans]*=.78; W[pans,IX['hips']]+=.22; p.ajouter(o,W)
    p.pose_T(torsion='auto'); mains(p,.012,vide='l'); baton(p); yeux(p,.0175,.943+p.J['head'][2]-J['head'][2],(.13,.50,1.),r=.0055,force=1.05,recul=.0035,o_=c); return p,2.25,'Idle_B:0',('Ranged_Magic_Raise:12',20)
def brute():
    c,J=cadavre(); V=lire(c); W=poids(V,J); p=Perso(J)
    # plus massif : bras, jambes et torse épaissis autour des os, tête plus petite
    E={'upperarm':1.95,'lowerarm':2.0,'hand':1.45,'upperleg':1.7,'lowerleg':1.6,'foot':1.35,'toes':1.3,'chest':1.42,'spine':1.4,'hips':1.3,'head':1.0}
    def gonfler(V,W):
        R=np.zeros_like(V)
        for b,i in IX.items():
            n=b.split('.')[0]; s={'hips':'spine','spine':'chest','chest':'_cou','head':'_crane'}.get(n) or {'upperarm':'lowerarm','lowerarm':'hand','hand':'_doigts','upperleg':'lowerleg','lowerleg':'foot','foot':'toes','toes':'_bout'}[n]+b[-2:]; a,d=J[b],J[s]-J[b]; t=((V-a)@d/(d@d))[:,None]; q=a+t*d; R+=W[:,i:i+1]*(q+(V-q)*E[n])
        return R
    V=gonfler(V,W); m=V[:,2]>.0; ecrire(c,V); k=1.32
    for b in list(J):
        if b.startswith(('upperarm','lowerarm','hand','_doigts')): J[b]=J[b]+np.array([.045 if b.endswith('l') else -.045,0,0])
    V=lire(c)+np.clip((np.abs(V[:,0:1])-.06)/.05,0,1)*np.sign(V[:,0:1])*(W[:,[IX[x] for x in ('upperarm.l','upperarm.r','lowerarm.l','lowerarm.r','hand.l','hand.r')]].sum(1,keepdims=True))*np.array([[.045,0,0]]); ecrire(c,V); p.ajouter(c,W)
    p.pose_T(torsion='auto'); mains(p,{'r':(.0205,.0130),'l':(.0170,.0170)},serre=True)
    dz=p.J['head'][2]-J['head'][2]; yeux(p,.021,.922+dz,(.13,.50,1.),r=.0055,force=1.05,o_=c); casque(p,'297c2536',.50,.150,.925+dz,y=.004,tour=180,garder=lambda o:o['mat']=='Helmet',**VIEUX)
    for q in p.M:
        if q[0].data.materials[0].name.startswith('yeux'): q[1][:,1]-=.0055
    tenir(p,'cb8b22f3','r',(.743,None,.30),.80,AV,rouille=.45,sombre=.8,rug=(.9,.2),metal=(.8,0)); gaine(p); pagne(p); fourrure(p,n=430); return p,3.0,'Idle_B:0',('Melee_2H_Attack_Slice:3',12)
def momie():
    """Le mort desséché, nu : presque toute sa peau, ni casque ni haillons, pour ceux qui l'habillent eux-mêmes."""
    p=squelette(4); mains(p,vide='lr'); return p,float(os.environ.get('TAILLE','1.8')),'Idle_A:0',('Melee_1H_Attack_Chop:7',25)
ROLES=dict(momie=momie,briseur=briseur,guerrier=guerrier,hache=hache,bouclier=bouclier,archer=archer,chef=chef,mage=mage,brute=brute,seigneur=seigneur)
import time,traceback
def faire(r):
    t=time.time(); FAITES.clear(); vider(); p,taille,repos,(att,cap)=ROLES[r](); n=triangles([m[0] for m in p.M]); print('ROLE',r,'triangles',n,round(time.time()-t),'s',flush=True)
    decor(); T=(240,300) if PETIT else (360,450); TF=(T[1],T[1]); H=max(2.75,taille*1.14); p.poser(repos,taille,lieu=(.56,0,0),cap={'archer':50}.get(r,0)); rodeur((-.80,0,0))
    if os.environ.get('SANS_PHOTO'): p.poser(att,taille); return
    photo(r+'_face',(0,0,H/2-.12),H*2.5,0,haut=.05,taille=TF); e=p.point([0,-.03,.93+p.J['head'][2]-.872],'head'); photo(r+'_tete',e,2.0 if taille<2.7 else 2.6,{'bouclier':-38,'archer':-10}.get(r,18),haut=.02,taille=T)
    p.poser(att,taille,lieu=(0,0,0)); [setattr(o,'hide_render',True) for o in bpy.data.objects if o.name.startswith(('Rodeur','rodeur'))]; photo(r+'_attaque',(0,0,taille*.56),taille*3.9,cap,haut=.08,taille=T); print('FINI',r,round(time.time()-t),'s',flush=True)
for r in sys.argv[1:]:
    try: faire(r)
    except Exception: print('RATE',r); traceback.print_exc()
if len(sys.argv)>1: print('TOUT FINI',flush=True)
