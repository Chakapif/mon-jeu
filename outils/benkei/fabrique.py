# fabrique.py : habille, peint et écrit en .glb un corps de corps.py. Tout est calculé ici (numpy), sans Blender. Unités : dm dans le calcul, mètres dans le fichier.
from corps import *; import json,struct,io
from PIL import Image
G=np.random.default_rng(5).random((32,32,32)).astype('f4')
def bruit3(P,s=0):
    P=np.asarray(P,'f4')+s*7.31+300; i=np.floor(P).astype('i4'); f=P-i; f=f*f*(3-2*f); i%=32; j=(i+1)%32; a=lambda x,y,z:G[x,y,z]
    x0,y0,z0=i[...,0],i[...,1],i[...,2]; x1,y1,z1=j[...,0],j[...,1],j[...,2]; u,v,w=f[...,0],f[...,1],f[...,2]
    return ((a(x0,y0,z0)*(1-u)+a(x1,y0,z0)*u)*(1-v)+(a(x0,y1,z0)*(1-u)+a(x1,y1,z0)*u)*v)*(1-w)+((a(x0,y0,z1)*(1-u)+a(x1,y0,z1)*u)*(1-v)+(a(x0,y1,z1)*(1-u)+a(x1,y1,z1)*u)*v)*w
def fbm(P,f,o=4,s=0): return sum(bruit3(np.asarray(P)*f*2**k,s+k)*.5**k for k in range(o))/sum(.5**k for k in range(o))
liss=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def voisins(F,n): E=np.unique(np.sort(np.concatenate([F[:,[k,(k+1)%F.shape[1]]] for k in range(F.shape[1])]),1),axis=0); return E
def lisser(X,E,n,k=.5):
    X=X.astype(float).copy(); d=np.bincount(E.ravel(),minlength=len(X)).clip(1).reshape(-1,*[1]*(X.ndim-1))
    for _ in range(n): Y=np.zeros_like(X); np.add.at(Y,E[:,0],X[E[:,1]]); np.add.at(Y,E[:,1],X[E[:,0]]); X=X*(1-k)+Y/d*k
    return X
def creux(V,F,E): N=normales(V,F); return {n:np.einsum('ij,ij->i',lisser(V,E,n)-V,N) for n in (2,12)}  # positif = creux
def carte(T,FT,F,A,R):  # étale des valeurs de sommets dans l'image des UV
    A=np.asarray(A,'f4'); I=np.zeros((R,R,A.shape[1]),'f4'); M=np.zeros((R,R),bool); X=T[:,0]*R-.5; Y=(1-T[:,1])*R-.5
    for q,v in zip(np.concatenate([FT[:,[0,1,2]],FT[:,[0,2,3]]]),np.concatenate([F[:,[0,1,2]],F[:,[0,2,3]]])):
        x,y=X[q],Y[q]; d=(x[1]-x[0])*(y[2]-y[0])-(x[2]-x[0])*(y[1]-y[0])
        if abs(d)<1e-9: continue
        xs=np.arange(max(0,int(x.min())-1),min(R-1,int(x.max())+2)+1); ys=np.arange(max(0,int(y.min())-1),min(R-1,int(y.max())+2)+1)
        if not len(xs) or not len(ys): continue
        gx,gy=np.meshgrid(xs,ys); u=((gx-x[0])*(y[2]-y[0])-(x[2]-x[0])*(gy-y[0]))/d; w=((x[1]-x[0])*(gy-y[0])-(gx-x[0])*(y[1]-y[0]))/d; m=(u>=-.02)&(w>=-.02)&(u+w<=1.02)
        if m.any(): I[ys[0]:ys[-1]+1,xs[0]:xs[-1]+1][m]=(A[v[0]]+u[...,None]*(A[v[1]]-A[v[0]])+w[...,None]*(A[v[2]]-A[v[0]]))[m]; M[ys[0]:ys[-1]+1,xs[0]:xs[-1]+1]|=m
    for _ in range(10):  # déborde un peu, pour que les coutures ne se voient pas
        for ax,s in ((0,1),(0,-1),(1,1),(1,-1)): k=np.roll(M,s,ax)&~M; I[k]=np.roll(I,s,ax)[k]; M|=k
    return I,M
def relief(H,P,M,force=1.):  # carte de relief tangente ; H en dm, P = positions en dm
    d=lambda A,ax:(np.roll(A,-1,ax)-np.roll(A,1,ax))/2
    pas=np.minimum(np.linalg.norm(d(P,1),axis=2),.2).clip(2e-3); gx=np.clip(d(H,1)/pas,-1.5,1.5)*force; gy=np.clip(d(H,0)/np.minimum(np.linalg.norm(d(P,0),axis=2),.2).clip(2e-3),-1.5,1.5)*force
    N=np.stack([-gx,gy,np.ones_like(H)],2); N/=np.linalg.norm(N,axis=2,keepdims=True); N[~M]=(0,0,1); return ((N*.5+.5)*255).round().astype('u1')
srgb=lambda C:(np.where(C<.0031308,C*12.92,1.055*np.clip(C,1e-6,1)**(1/2.4)-.055).clip(0,1)*255).round().astype('u1')
def subdiviser(V,F,T,FT,A):  # chaque quadrilatère en quatre ; A = valeurs par sommet
    def un(X,Q): E=np.sort(np.stack([Q,np.roll(Q,-1,1)],2).reshape(-1,2),1); U,inv=np.unique(E,axis=0,return_inverse=True); n=len(X); m=n+inv.reshape(-1,4); c=n+len(U)+np.arange(len(Q)); mk=lambda Z:np.concatenate([Z,(Z[U[:,0]]+Z[U[:,1]])/2,Z[Q].mean(1)]); return mk,np.concatenate([np.stack([Q[:,k],m[:,k],c,m[:,k-1]],1) for k in range(4)])
    a,F2=un(V,F); b,FT2=un(T,FT); return a(V),F2,b(T),FT2,[a(x) for x in A]
def tasser(F,*A): u=np.unique(F); r=np.full(F.max()+1,-1); r[u]=np.arange(len(u)); return (r[F],*[x[u] for x in A])
def squelette(V,J):
    B=json.load(open(S+'rigs/standard/rig.game_engine.json')); B=B.get('bones',B); W=json.load(open(S+'rigs/standard/weights.game_engine.json'))['weights']; noms=[]
    def pose(n):
        if n in noms: return
        p=B[n].get('parent'); p and pose(p); noms.append(n)
    [pose(n) for n in B if B[n]['head'].get('cube_name','').startswith('joint') or n!='Root' and n in W]; par=[noms.index(B[n]['parent']) if B[n].get('parent') else -1 for n in noms]
    def pt(q):
        s=q.get('strategy')
        if s=='CUBE': return V[J[q['cube_name'][6:]]].mean(0)
        if s=='VERTEX': return V[q['vertex_index']]
        if s=='MEAN': return V[q['vertex_indices']].mean(0)
        x,y,z=q['default_position']; return np.array([x,z,-y])*10
    H=np.array([pt(B[n]['head']) for n in noms]); Q=np.zeros((len(V),len(noms)),'f4')
    for n,L in W.items():
        if n in noms and len(L): L=np.array(L); Q[L[:,0].astype(int),noms.index(n)]=L[:,1]
    return noms,par,H,Q/Q.sum(1,keepdims=True).clip(1e-6),np.array([pt(B[n]['tail']) for n in noms])
def fermer_mains(V,noms,par,H,Q,D={'01':22,'02':38,'03':30},pouce=14):  # doigts à demi fermés, prêts à tenir une arme
    V=V.copy(); H=H.copy()
    for c in 'lr':
        p=lambda n:noms.index(n+'_'+c); a,b,m=H[p('index_01')],H[p('pinky_01')],H[p('middle_02')]-H[p('middle_01')]; paume=np.cross(a-b,m); paume/=np.linalg.norm(paume); ref=H[p('thumb_03')]-H[p('hand')]; paume*=np.sign(paume@ref) or 1
        for d in ('index','middle','ring','pinky','thumb'):
            for k in ('01','02','03'):
                i=p(f'{d}_{k}'); s=[i]; [s.append(q) for q in range(len(noms)) if par[q] in s]; dirn=(H[p(f'{d}_03')]-H[p(f'{d}_01')]); ax=np.cross(dirn,paume); ax/=np.linalg.norm(ax); an=np.radians(pouce if d=='thumb' else D[k]); K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]); R=np.eye(3)+np.sin(an)*K+(1-np.cos(an))*K@K; o=H[i].copy(); w=Q[:,s].sum(1)[:,None]; V=V*(1-w)+((V-o)@R.T+o)*w; H[s]=(H[s]-o)@R.T+o
    return V,H
class Glb:
    def __init__(s): s.j=dict(asset=dict(version='2.0',generator='atelier de corps (nous)'),scene=0,scenes=[dict(nodes=[])],nodes=[],meshes=[],materials=[],textures=[],images=[],samplers=[dict(magFilter=9729,minFilter=9987,wrapS=10497,wrapT=10497)],accessors=[],bufferViews=[]); s.b=bytearray()
    def vue(s,d,t=None):
        while len(s.b)%4: s.b.append(0)
        s.j['bufferViews'].append(dict(buffer=0,byteOffset=len(s.b),byteLength=len(d),**({'target':t} if t else {}))); s.b+=d; return len(s.j['bufferViews'])-1
    def acc(s,A,ty,ct,t=None,mm=False): v=s.vue(A.tobytes(),t); s.j['accessors'].append(dict(bufferView=v,componentType=ct,count=len(A),type=ty,**(dict(min=A.min(0).tolist(),max=A.max(0).tolist()) if mm else {}))); return len(s.j['accessors'])-1
    def image(s,A,q=88): f=io.BytesIO(); Image.fromarray(A).save(f,'JPEG',quality=q,subsampling=0); v=s.vue(f.getvalue()); s.j['images'].append(dict(bufferView=v,mimeType='image/jpeg')); s.j['textures'].append(dict(sampler=0,source=len(s.j['images'])-1)); return dict(index=len(s.j['textures'])-1)
    def matiere(s,nom,coul=None,norm=None,orm=None,facteur=(1,1,1,1),rug=.9,met=0,deux=False): p=dict(baseColorFactor=list(facteur),roughnessFactor=1 if orm else rug,metallicFactor=1 if orm else met); coul and p.update(baseColorTexture=coul); orm and p.update(metallicRoughnessTexture=orm); s.j['materials'].append(dict(name=nom,pbrMetallicRoughness=p,**({'normalTexture':norm} if norm else {}),**({'doubleSided':True} if deux else {}))); return len(s.j['materials'])-1
    def os(s,noms,par,H):
        b=len(s.j['nodes']); s.j['nodes']+=[dict(name=n,translation=((H[i]-(H[par[i]] if par[i]>=0 else 0))/10).tolist()) for i,n in enumerate(noms)]
        for i,p in enumerate(par): (s.j['nodes'][b+p].setdefault('children',[]) if p>=0 else s.j['scenes'][0]['nodes']).append(b+i)
        M=np.tile(np.eye(4,dtype='f4'),(len(noms),1,1)); M[:,3,:3]=-H/10; s.j['skins']=[dict(joints=[b+i for i in range(len(noms))],inverseBindMatrices=s.acc(M.reshape(-1,16).astype('f4'),'MAT4',5126))]
    def maille(s,nom,V,F,m,Q,T=None,FT=None,C=None,Nf=None):
        N=normales(V,F) if Nf is None else Nf
        if C is not None and T is None:  # jamais de couleurs par sommet (Godot les assombrit) : une petite image, clarté en largeur, teinte en hauteur
            C=np.asarray(C,float); cl=C.max(1).clip(1e-6); h=np.round(C/cl[:,None],1); H_,ih=np.unique(h,axis=0,return_inverse=True); ih=ih.ravel(); hue=np.array([(C[ih==k]/cl[ih==k,None]).mean(0) for k in range(len(H_))]); mx=cl.max(); im=(np.linspace(0,1,64)[None,:,None]*mx*hue[:,None,:]).repeat(8,0); s.j['materials'][m]['pbrMetallicRoughness']['baseColorTexture']=s.image(srgb(im),95); T=np.stack([(cl/mx*63+.5)/64,1-(ih+.5)/len(H_)],1); FT=F; C=None
        if T is not None: K=np.stack([F.ravel(),FT.ravel()],1); U,inv=np.unique(K,axis=0,return_inverse=True); F=inv.reshape(F.shape); V,N,Q,T=V[U[:,0]],N[U[:,0]],Q[U[:,0]],T[U[:,1]]; C=C[U[:,0]] if C is not None else None
        o=np.argsort(-Q,1)[:,:4]; w=np.take_along_axis(Q,o,1); w=(w/w.sum(1,keepdims=True).clip(1e-6)).astype('f4'); A=dict(POSITION=s.acc((V/10).astype('f4'),'VEC3',5126,34962,True),NORMAL=s.acc(N.astype('f4'),'VEC3',5126,34962),JOINTS_0=s.acc(o.astype('u1'),'VEC4',5121,34962),WEIGHTS_0=s.acc(w,'VEC4',5126,34962))
        if T is not None: A['TEXCOORD_0']=s.acc(np.stack([T[:,0],1-T[:,1]],1).astype('f4'),'VEC2',5126,34962)
        if C is not None: A['COLOR_0']=s.acc(np.c_[C,np.ones(len(C))].astype('f4'),'VEC4',5126,34962)
        I=(np.concatenate([F[:,[0,1,2]],F[:,[0,2,3]]]) if F.shape[1]==4 else F).astype('u4').reshape(-1,1); s.j['meshes'].append(dict(name=nom,primitives=[dict(attributes=A,indices=s.acc(I,'SCALAR',5125,34963),material=m)])); s.j['nodes'].append(dict(name=nom,mesh=len(s.j['meshes'])-1,skin=0)); s.j['scenes'][0]['nodes'].append(len(s.j['nodes'])-1); print('  morceau',nom,len(I)//3,'triangles')
    def ecrire(s,f): 
        while len(s.b)%4: s.b.append(0)
        s.j['buffers']=[dict(byteLength=len(s.b))]; h=json.dumps(s.j,separators=(',',':')).encode(); h+=b' '*(-len(h)%4); open(f,'wb').write(struct.pack('<III',0x46546C67,2,28+len(h)+len(s.b))+struct.pack('<II',len(h),0x4E4F534A)+h+struct.pack('<II',len(s.b),0x004E4942)+bytes(s.b)); print('ÉCRIT',f,round((28+len(h)+len(s.b))/1e6,1),'Mo')
GIT=os.path.expanduser('~/.cache/mon-jeu-tests/habitants/sources/git/'); GR=GIT+'makehuman-threejs/data/wardrobe/'; MOINE=GIT+'moine/assets/parts/'
def groupe(*noms):  # faces d'un morceau annexe du corps (yeux, dents)
    L=[];g=None
    for l in open(S+'3dobjs/base.obj'):
        if l.startswith('g '): g=l.split()[1]
        elif l.startswith('f ') and g in noms: L.append([int(a.split('/')[0])-1 for a in l.split()[1:]])
    return np.array(L)
def vetement(f,V,Q):  # un habit .mhclo posé sur ce corps-ci : sommets, faces, UV, poids, groupes d'un seul tenant
    B=[];ec=[1,1,1];on=False
    for l in open(f,errors='replace'):
        p=l.split()
        if not p or p[0][0]=='#': continue
        if p[0] in ('x_scale','y_scale','z_scale'): k='xyz'.index(p[0][0]); ec[k]=abs(V[int(p[1])][k]-V[int(p[2])][k])/float(p[3])
        elif p[0]=='verts': on=True
        elif on and (p[0].lstrip('-').isdigit()): B.append([float(x) for x in p] if len(p)>=9 else [int(p[0]),0,0,1,0,0,0,0,0])
        elif on: on=False
    B=np.array([b[:9] for b in B]); i=B[:,:3].astype(int); w=B[:,3:6]; X=np.einsum('nk,nkd->nd',w,V[i])+B[:,6:9]*np.array(ec); wq=np.clip(w,.05,None); q=np.einsum('nk,nkd->nd',wq/wq.sum(1,keepdims=True),Q[i]); d=os.path.dirname(f); o=[a for a in os.listdir(d) if a.endswith('.obj')][0]; T=[];F=[];FT=[]
    for l in open(d+'/'+o):
        if l.startswith('vt '): T.append(list(map(float,l.split()[1:3])))
        elif l.startswith('f '):
            a=[x.split('/') for x in l.split()[1:]]; a=a+[a[-1]] if len(a)==3 else a[:4]; F.append([int(x[0])-1 for x in a]); FT.append([int(x[1])-1 for x in a])
    F=np.array(F); T=np.array(T); FT=np.array(FT); c=np.arange(len(X))
    while True:
        n=c.copy(); [np.minimum.at(n,F[:,a],c[F[:,b]]) for a in range(4) for b in range(4) if a!=b]; n=n[n]
        if (n==c).all(): break
        c=n
    print(' habit',os.path.basename(f),len(X),'sommets, échelle',np.round(ec,2),'pièces',len(np.unique(c))); return X,F,T,FT,q,c
def image_uv(f,T_uv,R):  # une image d'habit relue à la taille voulue
    return (np.asarray(Image.open(f).convert('RGB').resize((R,R),Image.LANCZOS),'f4')/255)**2.2
def etoffe(g,nom,X,F,T,FT,q,fn,R,trou=None,rug=.95,photo=None,froisse=0,n=0,ech=.8):  # peint et range une étoffe ; trou(P) = vrai là où elle manque (bords nets, dans l'image)
    if n: X,F,T,FT,(q,)=subdiviser(X,F,T,FT,[q])
    if froisse: X=X+normales(X,F)*((fbm(X,1.5,4,len(nom))-.5)*froisse)[:,None]
    c=creux(X,F,voisins(F,len(X))); I,M=carte(T,FT,F,np.c_[X,c[2],c[12]],R); P=I[...,:3]; C,H=fn(P,I[...,3],I[...,4])
    if photo is not None: L=image_uv(photo,None,R); C=C*(.25+ech*L/L[M].mean(0).mean())
    C=np.where(M[...,None],C,C[M].mean(0)); m=dict(coul=None); A=srgb(C)
    if trou is not None:
        a=np.where(trou(P)&M,0,255).astype('u1'); f=io.BytesIO(); Image.fromarray(np.dstack([A,a])).save(f,'PNG'); v=g.vue(f.getvalue()); g.j['images'].append(dict(bufferView=v,mimeType='image/png')); g.j['textures'].append(dict(sampler=0,source=len(g.j['images'])-1)); co=dict(index=len(g.j['textures'])-1)
        k=~trou(X[F].reshape(-1,3)).reshape(-1,4).all(1); F,FT=F[k],FT[k]; F,X,q=tasser(F,X,q); FT,T=tasser(FT,T)
    else: co=g.image(A)
    mt=g.matiere(nom,co,g.image(relief(H,P,M),92),rug=rug,deux=True)
    if trou is not None: g.j['materials'][mt].update(alphaMode='MASK',alphaCutoff=.5)
    g.maille(nom,X,F,mt,q,T,FT)
def bord_doux(v,f,q,nn,n=25):  # arrondit le contour d'une plaque découpée dans un maillage
    d=np.stack([f,np.roll(f,-1,1)],2).reshape(-1,2); e=np.sort(d,1); u,c=np.unique(e,axis=0,return_counts=True); E=u[c==1]; b=np.unique(E); v=v.copy()
    if not len(b): return v
    dg=np.bincount(E.ravel(),minlength=len(v)).clip(1)[:,None]
    for k in range(n):
        for s in (.5,-.52): Y=np.zeros_like(v); np.add.at(Y,E[:,0],v[E[:,1]]); np.add.at(Y,E[:,1],v[E[:,0]]); v[b]+=s*(Y/dg-v)[b]
    return v
def crane(V,tete,yb):  # rend au crâne sa rondeur
    k=tete>.5; yt=V[k][:,1].max(); c=V[k&(V[:,1]>yt-.5)][:,[0,2]].mean(0); r=np.hypot((V[:,0]-c[0])/.80,(V[:,2]-c[1])/.95); V=V.copy(); V[:,1]+=.42*np.exp(-1.6*r**2)*liss(yt-.75,yt-.02,V[:,1])*k; return V

def crane_rond(V,tete,yo,F_corps,force=.85,haut=1.0):  # au-dessus des sourcils (yo), ramène la tête vers une calotte ronde
    u=np.zeros(len(V),bool); u[np.unique(F_corps)]=True; k=u&(tete>.5); b=V[k&(np.abs(V[:,1]-yo)<.15)]; x0=(b[:,0].max()+b[:,0].min())/2
    b=b[np.abs(b[:,0]-x0)<np.percentile(np.abs(b[:,0]-x0),88)]; a=np.abs(b[:,0]-x0).max(); z0=(b[:,2].max()+b[:,2].min())/2; c=(b[:,2].max()-b[:,2].min())/2; h=haut*(a+c)/2*.92; D=(V-[x0,yo,z0])/[a,h,c]; r=np.linalg.norm(D,axis=1,keepdims=True).clip(1e-6); w=(force*liss(yo+.02,yo+.45,V[:,1])*(tete>.5))[:,None]; print('crâne : demi-largeur',a.round(2),'demi-profondeur',c.round(2),'hauteur',h.round(2)); return V*(1-w)+(D/r*[a,h,c]+[x0,yo,z0])*w
