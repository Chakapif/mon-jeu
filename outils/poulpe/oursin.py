# oursin.py : 1 = oursin des abysses (vraie coque + épines fines) ; 2 = mine vivante (vrai oursin rouge, épines épaisses, coquillages)
from monstre import *
from glb import Glb
def lire(k):
    g=Glb(B+f'sources/{k}/modele.glb'); j=g.j; V=[];F=[];U=[];b=0
    for m in j['meshes']:
        p=m['primitives'][0]; v=g.acc(p['attributes']['POSITION']); V.append(v); U.append(g.acc(p['attributes']['TEXCOORD_0'])); F.append(g.acc(p['indices']).reshape(-1,3).astype(np.int64)+b); b+=len(v)
    V=np.vstack(V);F=np.vstack(F);U=np.vstack(U); q,i=np.unique(np.round(V,5),axis=0,return_inverse=True); f=i.ravel()[F]; ok=(f[:,0]!=f[:,1])&(f[:,1]!=f[:,2])&(f[:,0]!=f[:,2]); return q.astype(float),f[ok],U[F[ok]]
def normales(v,f): N=np.zeros_like(v); n=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]); [np.add.at(N,f[:,i],n) for i in range(3)]; return u(N)
def epines(nom,P,D,L,R,mat,rng,cotes=7,etages=9,courbe=.12,bague=0.):
    n=len(P); a=np.arange(cotes)*2*np.pi/cotes; V=np.zeros((n,etages*cotes+1,3)); H=np.zeros((n,etages*cotes+1)); G=np.zeros((n,etages*cotes+1)); X=u(np.cross(D,rng.normal(size=(n,3)))); Y=np.cross(D,X); flex=rng.normal(size=(n,2))*courbe
    for e in range(etages):
        s=e/etages; r=R*(1-s)**.75*(1+bague*.18*np.sin(s*34+rng.random(n)*6)); c=P+D*(L*s)[:,None]+(X*flex[:,:1]+Y*flex[:,1:])*(L*s*s)[:,None]
        for k in range(cotes): V[:,e*cotes+k]=c+X*(np.cos(a[k])*r)[:,None]+Y*(np.sin(a[k])*r)[:,None]; H[:,e*cotes+k]=s; G[:,e*cotes+k]=rng.random(n) if k==0 else G[:,e*cotes]
    V[:,-1]=P+D*L[:,None]+(X*flex[:,:1]+Y*flex[:,1:])*L[:,None]; H[:,-1]=1; F=[]
    for e in range(etages-1):
        for k in range(cotes): b=e*cotes+k; c=e*cotes+(k+1)%cotes; F+= [(b,c,c+cotes),(b,c+cotes,b+cotes)]
    for k in range(cotes): F.append(((etages-1)*cotes+k,(etages-1)*cotes+(k+1)%cotes,etages*cotes))
    F=np.array(F); N=etages*cotes+1; o=maille(nom,V.reshape(-1,3),(F[None]+np.arange(n)[:,None,None]*N).reshape(-1,3),None,[mat]); x=o.data.attributes.new('h','FLOAT','POINT'); x.data.foreach_set('value',H.ravel().astype(np.float32)); x=o.data.attributes.new('g','FLOAT','POINT'); x.data.foreach_set('value',np.repeat(rng.random(n),N).astype(np.float32)); return o
def mat_epine(nom,bas,haut,lueur,force,seuil=.72,bagues=None):
    m=bpy.data.materials.new(nom); m.use_nodes=True; N=m.node_tree.nodes; K=m.node_tree.links; P=N['Principled BSDF']; h=N.new('ShaderNodeAttribute'); h.attribute_name='h'; g=N.new('ShaderNodeAttribute'); g.attribute_name='g'
    r=N.new('ShaderNodeValToRGB'); e=r.color_ramp.elements; e[0].color=(*bas,1); e[1].color=(*haut,1); e[1].position=.8; K.new(h.outputs['Fac'],r.inputs[0]); col=r.outputs[0]
    if bagues: w=N.new('ShaderNodeMath'); w.operation='SINE'; k=N.new('ShaderNodeMath'); k.operation='MULTIPLY'; k.inputs[1].default_value=42; K.new(h.outputs['Fac'],k.inputs[0]); K.new(k.outputs[0],w.inputs[0]); q=N.new('ShaderNodeMapRange'); q.inputs['From Min'].default_value=.2; q.inputs['From Max'].default_value=.9; q.inputs['To Max'].default_value=.55; K.new(w.outputs[0],q.inputs['Value']); x=N.new('ShaderNodeMix'); x.data_type='RGBA'; K.new(q.outputs[0],x.inputs[0]); K.new(col,x.inputs[6]); x.inputs[7].default_value=(*bagues,1); col=x.outputs[2]
    K.new(col,P.inputs['Base Color']); P.inputs['Roughness'].default_value=.32; P.inputs['Coat Weight'].default_value=.3; q=N.new('ShaderNodeMapRange'); q.interpolation_type='SMOOTHSTEP'; q.inputs['From Min'].default_value=seuil; q.inputs['From Max'].default_value=1.; K.new(h.outputs['Fac'],q.inputs['Value']); y=N.new('ShaderNodeMath'); y.operation='MULTIPLY'; K.new(q.outputs[0],y.inputs[0]); z=N.new('ShaderNodeMapRange'); z.inputs['To Min'].default_value=force*.25; z.inputs['To Max'].default_value=force; K.new(g.outputs['Fac'],z.inputs['Value']); K.new(z.outputs[0],y.inputs[1]); P.inputs['Emission Color'].default_value=(*lueur,1); K.new(y.outputs[0],P.inputs['Emission Strength']); return m
def semer(v,n_,combien,ecart,rng):
    from scipy.spatial import cKDTree
    o=rng.permutation(len(v)); pris=[]; t=np.zeros(len(v),bool); K=cKDTree(v)
    for i in o:
        if t[i]: continue
        pris.append(i); t[K.query_ball_point(v[i],ecart)]=True
        if len(pris)>=combien: break
    return np.array(pris)
def oursin1(c=(0,0,0),R=.82):
    rng=np.random.default_rng(5); v,f,U=lire('88c91a3b'); m=(v.min(0)+v.max(0))/2; v=(v-m)/(np.ptp(v[:,0])/2)*R; v=np.stack((v[:,0],-v[:,2],v[:,1]*1.15),1)+c
    p=peau('coque',image(B+'sources/88c91a3b/im0.png' if os.path.exists(B+'sources/88c91a3b/im0.png') else B+'sources/88c91a3b/im0.jpeg'),[(0,(.004,.004,.007)),(.45,(.022,.012,.028)),(.75,(.075,.035,.065)),(1,(.22,.12,.15))],moy=.3,gain=1.5,ech=3,bosse=.4,vraie=.12,pustules=.2)
    o=maille('coque',v,f,U,[p]); d=o.modifiers.new('d','DECIMATE'); d.ratio=60000/len(f); N=normales(v,f); cen=np.array(c,float)
    e=mat_epine('epine',(.010,.006,.012),(.05,.035,.055),(.35,.85,1.),5.,.80); a=semer(v,N,330,.085,rng); D=u(.55*N[a]+.6*u(v[a]-cen)+rng.normal(size=(len(a),3))*.16); L=np.where(rng.random(len(a))<.42,rng.uniform(.95,1.55,len(a)),rng.uniform(.35,.8,len(a))); epines('longues',v[a]-D*.02,D,L,.022+.010*L,e,rng,courbe=.10)
    e2=mat_epine('courte',(.018,.010,.020),(.10,.06,.085),(.3,.8,1.),0.,.9); a=semer(v,N,1500,.032,rng); D=u(N[a]+rng.normal(size=(len(a),3))*.28); epines('courtes',v[a],D,rng.uniform(.07,.2,len(a)),np.full(len(a),.009),e2,rng,cotes=5,etages=3)
def oursin2(c=(0,0,0),R=1.25):
    rng=np.random.default_rng(9); v,f,U=lire('2adc33a3'); m=(v.min(0)+v.max(0))/2; v=(v-m)/(np.ptp(v[:,0])/2)*R; v=np.stack((v[:,0],-v[:,2],v[:,1]*1.12),1)+c; cen=np.array(c,float)
    p=peau('vivant',image(B+'sources/2adc33a3/im0.png' if os.path.exists(B+'sources/2adc33a3/im0.png') else B+'sources/2adc33a3/im0.jpeg'),[(0,(.006,.005,.005)),(.4,(.035,.022,.016)),(.75,(.11,.075,.05)),(1,(.30,.24,.18))],moy=.2,gain=1.8,ech=3,bosse=.4,vraie=.25,pustules=.2,mouille=.2); maille('vivant',v,f,U,[p])
    a=rng.normal(size=(4000,3)); a=u(a); k=semer(a,a,46,.42,rng); D=u(a[k]+rng.normal(size=(len(k),3))*.10); e=mat_epine('pique',(.03,.022,.016),(.12,.10,.08),(.45,1.,.75),6.,.84,bagues=(.17,.14,.11)); L=rng.uniform(.95,1.5,len(k)); epines('piques',cen+D*.45,D,L,.075+.02*rng.random(len(k)),e,rng,cotes=10,etages=26,courbe=.05,bague=1.)
def oursin3(c=(0,0,0),R=1.95):
    """Un vrai oursin-crayon (Eucidaris), avec sa vraie photo : piquants usés, encroûtés."""
    v,f,U=lire('bb5a976a'); m=(v.min(0)+v.max(0))/2; v=v-m; v*=R/np.quantile(np.linalg.norm(v,axis=1),.999); v=np.stack((v[:,0],-v[:,2],v[:,1]),1); b=math.radians(24); v=np.stack((v[:,0]*math.cos(b)-v[:,2]*math.sin(b),v[:,1],v[:,0]*math.sin(b)+v[:,2]*math.cos(b)),1)+c
    g=Glb(B+'sources/bb5a976a/modele.glb'); i=g.j['images'][0]; w=g.j['bufferViews'][i['bufferView']]; p=B+'sources/bb5a976a/im0.'+i['mimeType'].split('/')[1]; open(p,'wb').write(g.b[w.get('byteOffset',0):w.get('byteOffset',0)+w['byteLength']])
    x=peau('crayon',image(p),[(0,(.006,.006,.007)),(.4,(.045,.040,.036)),(.75,(.14,.125,.11)),(1,(.32,.29,.25))],moy=.3,gain=1.4,ech=3,bosse=.45,vraie=.85,teinte=(.42,.44,.46),sature=.55,pustules=0,mouille=.35,algues=.4,cicatrices=0)
    # La lueur : le dernier bout de chaque piquant, long ou court (le point le plus loin dans sa direction), piquée par la croûte.
    from scipy.spatial import cKDTree
    q=v-np.array(c,float); r=np.linalg.norm(q,axis=1); T=cKDTree(u(q)); loin=np.array([r[k].max() for k in T.query_ball_point(u(q),.075)]); bout=np.clip((r-(loin-.20))/.20,0,1)*np.clip((loin-R*.55)/(R*.12),0,1)
    N=x.node_tree.nodes; K=x.node_tree.links; P=N['Principled BSDF']; t=N.new('ShaderNodeTexCoord'); h=N.new('ShaderNodeAttribute'); h.attribute_name='bout'; z=N.new('ShaderNodeTexNoise'); z.inputs['Scale'].default_value=11; z.inputs['Detail'].default_value=6; z.inputs['Roughness'].default_value=.7; K.new(t.outputs['Object'],z.inputs['Vector']); y=N.new('ShaderNodeMapRange'); y.interpolation_type='SMOOTHSTEP'; y.inputs['From Min'].default_value=.40; y.inputs['From Max'].default_value=.66; y.inputs['To Min'].default_value=.12; K.new(z.outputs[0],y.inputs['Value'])
    w=N.new('ShaderNodeMath'); w.operation='POWER'; K.new(h.outputs['Fac'],w.inputs[0]); w.inputs[1].default_value=1.6; w2=N.new('ShaderNodeMath'); w2.operation='MULTIPLY'; K.new(w.outputs[0],w2.inputs[0]); K.new(y.outputs[0],w2.inputs[1]); w3=N.new('ShaderNodeMath'); w3.operation='MULTIPLY'; K.new(w2.outputs[0],w3.inputs[0]); w3.inputs[1].default_value=1.5; K.new(w3.outputs[0],P.inputs['Emission Strength']); P.inputs['Emission Color'].default_value=(.16,.62,.58,1)
    o=maille('crayon',v,f,U,[x]); x=o.data.attributes.new('bout','FLOAT','POINT'); x.data.foreach_set('value',bout.astype(np.float32))
if __name__=='__main__':
    from PIL import Image as _I
    import glb
    for k in ('88c91a3b','2adc33a3'):
        g=Glb(B+f'sources/{k}/modele.glb')
        for n,i in enumerate(g.j['images'][:1]): w=g.j['bufferViews'][i['bufferView']]; open(B+f'sources/{k}/im{n}.'+i['mimeType'].split('/')[1],'wb').write(g.b[w.get('byteOffset',0):w.get('byteOffset',0)+w['byteLength']])
    if sys.argv[1]=='images': sys.exit()
    l,h,ech=map(int,sys.argv[1:4])
    for n in sys.argv[4:]:
        scene(l,h,ech); dict(a=oursin1,b=oursin2,c=oursin3)[n]((0,0,0)); echelle((-2.6,-.2,-1.45)); lumieres(1.9); camera((-.5,-9.6,1.1),(-.7,0,-.1),50); photo(B+f'rendus/oursin_{n}.png')
