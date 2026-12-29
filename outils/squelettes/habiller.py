# habiller.py variante [triangles] : du maillage fin au corps du jeu : allège, relie aux os, déplie, peint (os taché et fissuré, peau et tendons bruns), met en pose T, range dans brouillons/corps-<v>.blend
import os,sys; ICI=os.path.dirname(os.path.abspath(sys.argv[0])); JEU=os.path.abspath(ICI+'/../..')+'/'; ATELIER=os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'),'')
exec(open(ICI+'/monter.py').read())
import time; sys.path.insert(0,ICI); from champ import *; from champ import _G
VAR=int(sys.argv[1]); CIBLE=int(sys.argv[2]) if len(sys.argv)>2 else 10000; COTE=1024; t0=time.time(); dire=lambda *a:print(round(time.time()-t0),'s',*a,flush=True)
z=np.load(R_+f'neuf/brut{VAR}.npz',allow_pickle=True); P,T,J,NOMS,W0=z['P'].astype('f8'),z['T'],z['J'].item(),z['NOMS'],z['POIDS']; O=Nuage(z['OSP'],z['OSN'],z['OSL']); ORB,VIS,mil=z['ORB'],z['VIS'],float(z['mil']); lis=lambda x,a,b:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def normales(P,T):
    n=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]); N=np.zeros_like(P); [np.add.at(N,T[:,i],n) for i in range(3)]; return N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)
# les tendons du cou, qui s'écartaient en pointes : ramenés contre la gorge et la nuque (la peau et les tendons seulement, jamais l'os)
def coller_cou(X):
    X=X.astype('f8').copy(); a,b=J['_cou'],J['head']; m=(X[:,2]>a[2]-25)&(X[:,2]<b[2]+22)&(np.abs(X[:,0]-mil)<130); Y=X[m]; d,l=O.champ(Y.astype('f4'),30.); te=np.array([bool(__import__('re').search('mandible|temporal|occipital|sphenoid|maxilla|tooth|zygomatic|parietal',n)) for n in NOMS])
    t=(Y[:,2]-a[2])/(b[2]-a[2]); ax=np.stack([np.full(len(Y),mil),a[1]+(b[1]-a[1])*np.clip(t,-.2,1.2)-2,Y[:,2]],1); e=Y-ax; r=np.linalg.norm(e[:,:2],axis=1); R=np.interp(t,[-.35,.0,.35,.8,1.25],[110.,74.,45.,43.,56.]); loin=lis(d,2.,7.)*(1-(te[l]&(d<9))*1.); k=np.where(r>R,(R+.12*(r-R))/np.maximum(r,1),1.); Y[:,:2]=ax[:,:2]+e[:,:2]*(1+(k-1)*loin)[:,None]; X[m]=Y; return X
P=coller_cou(P); P2_=coller_cou(z['P2']); NH=normales(P,T)
# ---- allègement : la tête et les mains comptent plus que leur taille
C=[(J['head']+[0,-30,40],J['head'][2]-105,None,2.4),(J['hand.l'],None,(J['hand.l'],J['_doigts.l']),1.75),(J['hand.r'],None,(J['hand.r'],J['_doigts.r']),1.75),(J['foot.l'],None,(J['foot.l'],J['_bout.l']),1.15),(J['foot.r'],None,(J['foot.r'],J['_bout.r']),1.15)]
PF,NHF=P,NH; P,T=P2_,z['T2']; G=P.copy(); K=np.ones(len(P))
for c,zt,seg_,k in C:
    if seg_ is None: w=lis(P[:,2],zt,zt+70)
    else: u=seg_[1]-seg_[0]; l=np.linalg.norm(u); t=(P-seg_[0])@(u/l); r=np.linalg.norm(P-seg_[0]-np.outer(t,u/l),axis=1); w=lis(t,-35,5)*(1-lis(r,75,95))
    G+=((P-c)*(k-1))*w[:,None]; K+=(k-1)*w
vider(); me=bpy.data.meshes.new('corps'); me.vertices.add(len(P)); me.vertices.foreach_set('co',(G/1000).ravel()); me.loops.add(len(T)*3); me.loops.foreach_set('vertex_index',T.ravel()); me.polygons.add(len(T)); me.polygons.foreach_set('loop_start',np.arange(len(T))*3); me.update(calc_edges=True); o=bpy.data.objects.new('corps',me); bpy.context.scene.collection.objects.link(o)
alleger(o,40000/len(T)); alleger(o,CIBLE/len(o.data.polygons)); dire('allégé',len(T),'->',len(o.data.polygons))
# dépliage par xatlas (MIT) : la tête et les mains reçoivent plus de matière
import xatlas; me=o.data; me.calc_loop_triangles(); Tb=np.array([t.vertices[:] for t in me.loop_triangles],'u4'); at=xatlas.Atlas(); at.add_mesh((lire(o)*1000).astype('f4'),Tb); c_=xatlas.ChartOptions(); c_.max_cost=6; c_.normal_deviation_weight=.8; c_.normal_seam_weight=.3; k_=xatlas.PackOptions(); k_.resolution=COTE; k_.padding=2; k_.bilinear=True; k_.create_image=False; at.generate(c_,k_); _,ix,uv=at[0]; dire('déplié en',at.chart_count,'cartes, remplie à',round(at.utilization*100),'%')
n_=bpy.data.meshes.new('corps'); n_.vertices.add(len(me.vertices)); n_.vertices.foreach_set('co',lire(o).ravel()); n_.loops.add(len(Tb)*3); n_.loops.foreach_set('vertex_index',Tb.ravel().astype('i4')); n_.polygons.add(len(Tb)); n_.polygons.foreach_set('loop_start',np.arange(len(Tb))*3); n_.uv_layers.new(name='UVMap').data.foreach_set('uv',np.asarray(uv)[np.asarray(ix)].ravel().astype('f4')); n_.update(calc_edges=True); o.data=n_
g_=lire(o)*1000; TG=cKDTree(G); d,i=TG.query(g_,k=6,workers=-1); w=1/(d+.2)**2; w/=w.sum(1,keepdims=True); V=(w[...,None]*(P[i]+(g_[:,None]-G[i])/K[i][...,None])).sum(1); ecrire(o,V/1000); me=o.data
# ---- poids : un point d'os suit son os, un point de chair suit les os voisins
AR=[cKDTree(O.P[O.L==k]) if (O.L==k).any() else None for k in range(len(NOMS))]
def poids_de(X):
    d=np.stack([a.query(X,workers=-1)[0] if a else np.full(len(X),1e3) for a in AR],1); m=d.min(1,keepdims=True); p=np.where(m[:,0]<1.6,9.,3.5)[:,None]; w=1/(np.maximum(d,.8)+1.2)**p; w[w<w.max(1,keepdims=True)*.03]=0; return w@W0/w.sum(1,keepdims=True)
OS_=['hips','spine','chest','head']+[f'{a}.{c}' for c in 'lr' for a in ('upperarm','lowerarm','hand','upperleg','lowerleg','foot','toes')]; W=np.zeros((len(V),len(OS))); w=poids_de(V)
for k,b in enumerate(OS_): W[:,IX[b]]=w[:,k]
F_=np.sort(W,1)[:,-4][:,None]; W[W<F_]=0; W/=W.sum(1,keepdims=True); dire('relié aux os')
# ---- la peinture : chaque point de l'image retrouve sa place sur le maillage fin
me.calc_loop_triangles(); me.shade_smooth(); me.calc_tangents(uvmap=me.uv_layers[0].name); nl=len(me.loops); A=lambda n,k:(lambda a:(me.loops.foreach_get(n,a),a.reshape(-1,k) if k>1 else a)[1])(np.empty(nl*k)); UV=np.empty(nl*2); me.uv_layers[0].data.foreach_get('uv',UV); UV=UV.reshape(-1,2); LN,LT,LS=A('normal',3),A('tangent',3),A('bitangent_sign',1); LT_=np.array([t.loops[:] for t in me.loop_triangles]); LV=np.empty(nl,'i4'); me.loops.foreach_get('vertex_index',LV)
S=COTE; ID=np.full((S,S),-1,'i4'); BA=np.zeros((S,S,3)); U=UV[LT_]*S-.5
for t in range(len(U)):
    a,b,c=U[t]; x0,y0=np.floor(U[t].min(0)).astype(int); x1,y1=np.ceil(U[t].max(0)).astype(int); x0,y0=max(x0,0),max(y0,0); x1,y1=min(x1,S-1),min(y1,S-1); X,Y=np.meshgrid(np.arange(x0,x1+1),np.arange(y0,y1+1)); D=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
    if abs(D)<1e-9: continue
    l0=((b[1]-c[1])*(X-c[0])+(c[0]-b[0])*(Y-c[1]))/D; l1=((c[1]-a[1])*(X-c[0])+(a[0]-c[0])*(Y-c[1]))/D; l2=1-l0-l1; m=(l0>=-.02)&(l1>=-.02)&(l2>=-.02); ID[Y[m],X[m]]=t; BA[Y[m],X[m]]=np.stack([l0,l1,l2],2)[m]
M=ID>=0; ti=ID[M]; ba=BA[M]; mix=lambda a:sum(ba[:,j:j+1]*a[LT_[ti,j]] for j in range(3)); un=lambda n:n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-9); X=mix(V[LV]); N=un(mix(LN)); TA=mix(LT); TA=un(TA-(TA*N).sum(1)[:,None]*N); BI=np.cross(N,TA)*LS[LT_[ti,0]][:,None]; dire('image remplie à',round(M.mean()*100),'%')
P,NH=PF,NHF; TP=cKDTree(P); d,i=TP.query(X+N*.4,k=6,workers=-1); w=np.exp(-((d-d[:,:1])/1.6)**2)*np.clip((NH[i]*N[:,None]).sum(2)+.15,.001,1); w/=w.sum(1,keepdims=True); H=(w[...,None]*P[i]).sum(1); NF=un((w[...,None]*NH[i]).sum(1)); db,la=O.champ(H.astype('f4'),30.); chair=lis(db,.5,1.7); dire('posé sur le fin')
AO=np.zeros(len(H)); poidsao=0
for h_,q_ in ((2.5,1.),(6,1.),(14,1.),(30,.9)):
    d=TP.query(H+NF*h_,workers=-1)[0]; AO+=q_*np.clip(1-d/h_,0,1); poidsao+=q_
AO=np.clip(AO/poidsao,0,1); AO=lis(AO,.10,.72)
# bosse ou creux : la surface moyenne autour est-elle devant ou derrière
d,i=TP.query(H,k=40,workers=-1); cb=((P[i].mean(1)-H)*NF).sum(1)/np.maximum(d[:,-1],.5); bosse=lis(-cb,.05,.32); creux=lis(cb,.02,.25)
# grain : le long de chaque os
AXE=np.zeros((len(NOMS),3,3))
for k in range(len(NOMS)):
    q=O.P[O.L==k]; AXE[k]=np.linalg.svd((q-q.mean(0))[::max(1,len(q)//3000)],full_matrices=False)[2] if len(q)>10 else np.eye(3)
la=np.where(la<0,0,la)
def hauteur(X):
    """petit relief (en mm) : grain et fentes de l'os, rides et fibres de la peau"""
    a=np.einsum('nij,nj->ni',AXE[la],X); L=np.linalg.norm(a,axis=1)*0; gr=fbm(a,(26,2.2,2.2),50,3)-.5; r=np.abs(fbm(a,(60,7,7),60,3)-.5); fente=np.clip(1-r/.018,0,1)*lis(bruit3(X,(30,30,40),64),.45,.62); pi=lis(bruit3(X,(2.6,)*3,70),.70,.9)*lis(bruit3(X,(26,)*3,71),.45,.7); us=fbm(X,(9,)*3,72,3)-.5
    hos=.30*gr-.75*fente-.55*pi+.35*us; ri=np.abs(fbm(X+6*(fbm(X,30,80,2)-.5)[:,None],(5,5,17),81,4)-.5); fi=fbm(X,(1.6,1.6,20),85,2)-.5; hch=1.5*np.clip(ri*3,0,.5)+.55*fi+.5*(fbm(X,(3,)*3,87,3)-.5); return hos*(1-chair)+hch*chair,fente,pi,gr,ri,fi
h0,fente,pi,gr,ri,fi=hauteur(H); e=.35; gr3=np.stack([(hauteur(H+np.eye(3)[j]*e)[0]-h0)/e for j in range(3)],1); NP=un(NF-1.0*(gr3-(gr3*NF).sum(1)[:,None]*NF)); dire('relief')
mel=lambda a,b,t:a*(1-t[:,None])+np.asarray(b)*t[:,None]
tache=lis(fbm(H,(55,55,70),90,4),.42,.68); terre=lis(fbm(H,(17,17,22),95,4),.46,.70); mousse=lis(fbm(H,(38,)*3,99,4),.60,.76)
os_=mel(np.array([[.60,.525,.395]]).repeat(len(H),0),(.445,.345,.225),tache); os_=mel(os_,(.33,.235,.145),terre*.7); os_*=(.86+.30*gr+.14*bruit3(H,(4,)*3,33))[:,None]; os_=mel(os_,(.70,.635,.51),bosse*.55*(1-terre*.6)); os_=mel(os_,(.13,.09,.06),np.clip(fente*.85+pi*.6,0,.9)); os_=mel(os_,(.30,.31,.22),mousse*.30)
bord=lis(db,.3,1.1)*(1-lis(db,1.4,3.2)); ch=mel(np.array([[.335,.235,.160]]).repeat(len(H),0),(.215,.145,.105),lis(fbm(H,(36,36,50),110,4),.38,.66)); ch=mel(ch,(.42,.325,.225),lis(fbm(H,(13,13,30),115,3),.52,.75)*.6+bosse*.35); ch*=(.72+.9*np.clip(ri*2.2,0,.42)+.35*fi)[:,None]; ch=mel(ch,(.14,.09,.065),bord*.55); ch=mel(ch,(.36,.35,.28),mousse*.25)
co=mel(os_,0*ch,chair)*1+ch*chair[:,None]; gris_=co.mean(1,keepdims=True)*np.array([1.03,1.0,.93]); co=co*.72+gris_*.28; co=mel(co,(.085,.068,.054),np.clip(AO*.86+creux*.22,0,.92)); den=np.array([bool(re.search('tooth',n)) for n in NOMS])[la] if (re:=__import__('re')) else None; co=np.where((den&(chair<.3))[:,None],np.array([.56,.47,.31])*(.8+.4*bruit3(H,(3,3,7),44))[:,None]*(1-.75*AO)[:,None],co)
ru=np.clip(.86-.10*bosse-.18*chair*(1-AO)+.10*terre,.55,1); TN=np.stack([(NP*TA).sum(1),(NP*BI).sum(1),(NP*N).sum(1)],1); TN[:,2]=np.maximum(TN[:,2],.15); TN=un(TN)
def image_(vals,fond):
    a=np.empty((S,S,vals.shape[1]),'f4'); a[...]=fond; a[M]=vals; ind=nd.distance_transform_edt(~M,return_distances=False,return_indices=True); return a[tuple(ind)]
IC=image_(np.clip(co,0,1),0); IN=image_(TN*.5+.5,.5); IM=image_(np.stack([1-AO,ru,0*ru],1),1.); dire('peint, couleur moyenne',co.mean(0).round(3),'chair',round(float(chair.mean()),2))
def tex(nom,a,srgb):
    im=bpy.data.images.new(nom,S,S,alpha=False); im.colorspace_settings.name='sRGB' if srgb else 'Non-Color'; b=np.ones((S,S,4),'f4'); b[...,:3]=a; im.pixels.foreach_set(b.ravel()); im.update(); im.pack(); return im
m=bpy.data.materials.new('corps'); m.use_nodes=True; ND=m.node_tree.nodes; LK=m.node_tree.links; b=next(n for n in ND if n.type=='BSDF_PRINCIPLED'); t=[ND.new('ShaderNodeTexImage') for _ in range(3)]; t[0].image=tex(f'corps{VAR}_couleur',IC,True); t[1].image=tex(f'corps{VAR}_matiere',IM,False); t[2].image=tex(f'corps{VAR}_relief',IN,False); LK.new(t[0].outputs[0],b.inputs['Base Color']); s=ND.new('ShaderNodeSeparateColor'); LK.new(t[1].outputs[0],s.inputs[0]); LK.new(s.outputs[1],b.inputs['Roughness']); LK.new(s.outputs[2],b.inputs['Metallic']); q=ND.new('ShaderNodeNormalMap'); LK.new(t[2].outputs[0],q.inputs['Color']); LK.new(q.outputs[0],b.inputs['Normal']); me.materials.clear(); me.materials.append(m)
# ---- à un de haut, centré, en pose T
z0,z1=V[:,2].min(),V[:,2].max(); y0=float(J['hips'][1]); f=lambda X:(np.asarray(X,float)-[mil,y0,z0])/(z1-z0); V1=f(V); ecrire(o,V1); J1={k:f(p) for k,p in J.items()}; p=Perso(J1); p.ajouter(o,W); O1=f(ORB); R1=dict(orbites=O1,visage=f(VIS)); D=np.array([J1['head']]); p.pose_T(torsion='auto'); dz=p.J['head']-J1['head']; R1['orbites']=O1+dz; R1['visage']=R1['visage']+dz
for (o_,V_,W_) in p.M: ecrire(o_,V_)
o['cle']='0'; print('ORBITES',R1['orbites'].round(4).tolist(),'VISAGE',R1['visage'].round(4).tolist()); print({k:x.round(3).tolist() for k,x in p.J.items() if not k.endswith('.r')})
s=R_+f'brouillons/corps-{VAR}.blend'; bpy.ops.wm.save_as_mainfile(filepath=s); np.savez(s+'.npz',J=np.array(p.J,dtype=object),W=np.array({'0':W},dtype=object),R=np.array(R1,dtype=object))
import PIL.Image as PI; PI.fromarray((np.concatenate([IC,IN],1)[::-1]*255).astype('u1')).save(R_+f'neuf/matiere{VAR}.png')
G=json.load(open(R_+'brouillons/gestes.json'))
# ---- photos
for (o_,V_,W_) in p.M: ecrire(o_,V_)
if os.environ.get('PHOTOS'): exec(open(R_+'neuf/photo_corps.py').read())
# un .glb simple, pour les photos de la carte graphique
p.poser('Idle_A:0',2.1); bpy.ops.export_scene.gltf(filepath=R_+f'neuf/corps{VAR}.glb',export_format='GLB',export_image_format='WEBP',use_selection=False); dire('fini')
