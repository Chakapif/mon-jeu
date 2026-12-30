# monstre.py : outils communs. Unités : mètres du jeu. Blender : X à droite, -Y vers nous, Z en haut.
# KR : dossier de travail ; HEROS : le .glb du héros ; FILS : nombre de fils
import sys,os; B=os.environ.get('KR','.').rstrip('/')+'/'; sys.path.insert(0,B+'outils')
if os.environ.get('BPY'): sys.path.insert(0,os.environ['BPY'])
import bpy,math,time,re,numpy as np
from mathutils import Vector,Matrix
RO=os.environ.get('HEROS','assets/quaternius/rodeur/rodeur.glb'); FILS=int(os.environ.get('FILS','2'))
def u(v): v=np.asarray(v,float); return v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-12)
def maille(nom,v,f,uv=None,mats=(),t=None,lisse=True):
    m=bpy.data.meshes.new(nom); v=np.asarray(v,np.float32); f=np.asarray(f,np.int32); m.vertices.add(len(v)); m.vertices.foreach_set('co',v.ravel()); m.loops.add(f.size); m.loops.foreach_set('vertex_index',f.ravel()); m.polygons.add(len(f)); m.polygons.foreach_set('loop_start',np.arange(0,f.size,3,dtype=np.int32))
    for x in mats: m.materials.append(x)
    if t is not None: m.polygons.foreach_set('material_index',np.asarray(t,np.int32))
    if uv is not None: l=m.uv_layers.new(name='UV'); w=np.asarray(uv,np.float32).reshape(-1,2).copy(); w[:,1]=1-w[:,1]; l.data.foreach_set('uv',w.ravel())
    m.polygons.foreach_set('use_smooth',np.full(len(f),lisse)); m.update(calc_edges=True); m.validate(); o=bpy.data.objects.new(nom,m); bpy.context.scene.collection.objects.link(o); return o
def image(p,couleur=True):
    i=bpy.data.images.load(p,check_existing=True); i.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; return i
# --- La peau : la vraie photo de l'animal, assombrie et refroidie, puis des taches, des cicatrices et des plaques d'algues. Mouillée par endroits seulement.
def peau(nom,img,pal,moy=.25,gain=1.6,brut=.55,ech=1.,bosse=.8,mouille=.55,vraie=.6,teinte=(.30,.33,.36),sature=.45,pustules=.3,algues=.35,cicatrices=.5,plis=1.):
    m=bpy.data.materials.new(nom); m.use_nodes=True; N=m.node_tree.nodes; L=m.node_tree.links; P=N['Principled BSDF']; lie=lambda a,b: L.new(a,b)
    def n(t,**k):
        x=N.new(t)
        for a,b in k.items(): setattr(x,a,b)
        return x
    def mat(op,a,b=None,c=None,borne=False):
        x=n('ShaderNodeMath',operation=op,use_clamp=borne)
        for i,q in enumerate((a,b,c)):
            if q is None: continue
            if isinstance(q,(int,float)): x.inputs[i].default_value=q
            else: lie(q,x.inputs[i])
        return x.outputs[0]
    def mel(f,a,b,mode='MIX'):
        x=n('ShaderNodeMix',data_type='RGBA',blend_type=mode)
        for i,q in ((0,f),(6,a),(7,b)):
            if isinstance(q,(int,float)): x.inputs[i].default_value=q
            elif isinstance(q,tuple): x.inputs[i].default_value=(*q,1)
            else: lie(q,x.inputs[i])
        return x.outputs[2]
    co=n('ShaderNodeTexCoord').outputs['Object']
    def bruit(e,d=4,r=.55,dec=0.):
        x=n('ShaderNodeTexNoise'); x.inputs['Scale'].default_value=e*ech; x.inputs['Detail'].default_value=d; x.inputs['Roughness'].default_value=r; v=n('ShaderNodeVectorMath',operation='ADD'); lie(co,v.inputs[0]); v.inputs[1].default_value=(dec,dec*1.7,-dec); lie(v.outputs[0],x.inputs['Vector']); return x.outputs[0]
    def bord(x,a,b): r=n('ShaderNodeMapRange',interpolation_type='SMOOTHSTEP'); r.inputs['From Min'].default_value=a; r.inputs['From Max'].default_value=b; lie(x,r.inputs['Value']); return r.outputs[0]
    t=n('ShaderNodeTexImage',image=img); g=n('ShaderNodeRGBToBW'); lie(t.outputs[0],g.inputs[0]); lum=mat('MULTIPLY_ADD',mat('SUBTRACT',g.outputs[0],moy),gain,.42)
    taches=bruit(.35,6,.62); fin=bruit(2.6,7,.68,3.); val=mat('ADD',lum,mat('ADD',mat('MULTIPLY',mat('SUBTRACT',taches,.5),1.5),mat('MULTIPLY',mat('SUBTRACT',fin,.5),.8)),borne=True)
    r=n('ShaderNodeValToRGB'); e=r.color_ramp.elements
    while len(e)<len(pal): e.new(.5)
    for i,(p,c) in enumerate(pal): e[i].position=p; e[i].color=(*c,1)
    lie(val,r.inputs[0]); h=n('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value=sature; lie(t.outputs[0],h.inputs['Color']); photo_=mel(1.,h.outputs[0],teinte,'MULTIPLY'); photo_=mel(mat('MULTIPLY',bord(taches,.46,.57),.85),photo_,(.012,.013,.017)); c=mel(vraie,r.outputs[0],photo_); mar=bord(bruit(1.5,6,.62,41.),.47,.56); c=mel(mat('MULTIPLY',mar,.55),c,(.016,.012,.012)); pale=bord(bruit(.9,8,.72,57.),.56,.64); c=mel(mat('MULTIPLY',pale,.35),c,(.30,.26,.24))
    c=mel(mat('MULTIPLY',mat('MULTIPLY',bord(bruit(.55,7,.7,11.),.49,.58),bord(fin,.44,.56)),algues),c,(.030,.040,.022))
    v=n('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v.inputs['Scale'].default_value=.55*ech; d=n('ShaderNodeVectorMath',operation='ADD'); lie(co,d.inputs[0]); q=n('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=1.1*ech; lie(co,q.inputs['Vector']); q2=n('ShaderNodeVectorMath',operation='SCALE'); lie(q.outputs[1],q2.inputs[0]); q2.inputs['Scale'].default_value=.9/ech; lie(q2.outputs[0],d.inputs[1]); lie(d.outputs[0],v.inputs['Vector'])
    cic=mat('MULTIPLY',mat('SUBTRACT',1,bord(v.outputs['Distance'],.004,.028)),bord(bruit(.4,3,.5,23.),.47,.56)); c=mel(mat('MULTIPLY',cic,cicatrices),c,(.27,.23,.22))
    vo=n('ShaderNodeTexVoronoi',feature='SMOOTH_F1'); vo.inputs['Scale'].default_value=3.2*ech; lie(co,vo.inputs['Vector']); pust=mat('POWER',mat('SUBTRACT',1,vo.outputs['Distance'],borne=True),6)
    rides=bruit(7,6,.72,5.); pl=n('ShaderNodeTexNoise'); pl.inputs['Scale'].default_value=.8*ech; pl.inputs['Detail'].default_value=2.5; pl.inputs['Roughness'].default_value=.62; pl.inputs['Distortion'].default_value=.25; lie(co,pl.inputs['Vector']); pli=mat('POWER',mat('SUBTRACT',1,mat('MULTIPLY',mat('ABSOLUTE',mat('SUBTRACT',pl.outputs[0],.5)),16),borne=True),2.); c=mel(mat('MULTIPLY',pli,.38*plis),c,(.010,.010,.012)); H=mat('ADD',mat('MULTIPLY',lum,.8),mat('ADD',mat('MULTIPLY',rides,.6),mat('ADD',mat('MULTIPLY',pust,pustules),mat('ADD',mat('MULTIPLY',cic,-.6),mat('MULTIPLY',pli,-.9*plis)))))
    b=n('ShaderNodeBump'); b.inputs['Strength'].default_value=bosse; b.inputs['Distance'].default_value=.10/ech; lie(H,b.inputs['Height'])
    k=float(os.environ.get('CLAIR','1.45')); g_=n('ShaderNodeGamma'); g_.inputs['Gamma'].default_value=.85; lie(c,g_.inputs[0]); c=mel(1.,g_.outputs[0],(k,k,k),'MULTIPLY')  # peau plus claire : la photo n'est jamais éclaircie après coup
    ao=n('ShaderNodeAmbientOcclusion',samples=6); ao.inputs['Distance'].default_value=.9/ech; c=mel(.9,c,ao.outputs['Color'],'MULTIPLY')
    lie(c,P.inputs['Base Color']); lie(b.outputs[0],P.inputs['Normal']); lie(mat('MULTIPLY_ADD',fin,.5,brut-.25,borne=True),P.inputs['Roughness']); lie(mat('MULTIPLY',bord(bruit(.8,5,.6,31.),.44,.56),mouille),P.inputs['Coat Weight']); P.inputs['Coat Roughness'].default_value=.16; lie(b.outputs[0],P.inputs['Coat Normal']); P.inputs['Specular IOR Level'].default_value=.35
    return m
def uni(nom,c,r=.5,emission=None,force=0,metal=0,bosse=0,ech=8):
    m=bpy.data.materials.new(nom); m.use_nodes=True; P=m.node_tree.nodes['Principled BSDF']; P.inputs['Base Color'].default_value=(*c,1); P.inputs['Roughness'].default_value=r; P.inputs['Metallic'].default_value=metal
    if emission: P.inputs['Emission Color'].default_value=(*emission,1); P.inputs['Emission Strength'].default_value=force
    if bosse: q=m.node_tree.nodes.new('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=ech; q.inputs['Detail'].default_value=6; b=m.node_tree.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value=bosse; b.inputs['Distance'].default_value=.05; m.node_tree.links.new(q.outputs[0],b.inputs['Height']); m.node_tree.links.new(b.outputs[0],P.inputs['Normal'])
    return m
def courbe(p0,T,O,L,oral,cote,n=240):
    """Avance de L mètres ; oral(s), cote(s) : courbures (radians par longueur de bras), s de 0 à 1."""
    p=np.array(p0,float); T=u(T); O=np.array(O,float); O=u(O-T*(O@T)); P=[];R=[]; h=1/n
    for i in range(n+1):
        s=i*h; X=np.cross(O,T); P.append(p.copy()); R.append((X.copy(),O.copy(),T.copy())); a,b=oral(s)*h,cote(s)*h; T2=u(T+O*a+X*b); O=u(O-T*a); O=u(O-T2*(O@T2)); T=T2; p=p+T*L*h
    return np.array(P),np.array(R)
# --- Un bras : le vrai bras numérisé (bras_droit.npz), répété en plus petit jusqu'à la pointe, plié le long d'une courbe
_BR={}
def bras_modele(q=.5,suite=8,z0=.38,z1=3.02):
    if q in _BR: return _BR[q]
    z=np.load(B+'sources/bras_droit.npz'); v,f,uv,t=z['v'],z['f'],z['uv'],z['t']; k=((v[f][:,:,2]>z0)&(v[f][:,:,2]<z1)).all(1); f,uv,t=f[k],uv[k],t[k]; a=np.unique(f); n=np.full(len(v),-1); n[a]=np.arange(len(a)); v=v[a].copy(); f=n[f]; r0=np.interp(z0,z['zs'],z['ray']); r1=r0*q; l=z1-z0
    v[:,2]-=z0; s=v[:,2]/l; doux=np.interp(v[:,2]+z0,z['zs'],z['ray']); v[:,:2]*=((r0*(1-s)+r1*s)/doux)[:,None]/r0; v[:,:2]*=((1-.12*np.clip(1-s/.05,0,1))*(1-.32*np.clip((s-.95)/.05,0,1)))[:,None]; V=[];F=[];o=0.; e=1.
    for i in range(suite):
        x=v.copy(); 
        if i%2: x[:,0]*=-1
        x[:,:2]*=e; x[:,2]=x[:,2]*e/r0+o-.10*e*l/r0*(i>0); V.append(x); F.append((f[:,::-1] if i%2 else f)+i*len(v)); o=x[:,2].max(); e*=q
    U=[uv[:,::-1] if i%2 else uv for i in range(suite)]; V=np.vstack(V); print('bras modèle : longueur',round(o,1),'rayons, rapport',round(q,2),'triangles',sum(map(len,F))); _BR[q]=dict(v=V,f=np.vstack(F),uv=np.vstack(U),t=np.tile(t,suite),L=o); return _BR[q]
def bras(nom,mats,p0,T,O,L,larg,oral,cote,ouvre=1.,vrille=0.,q=.5):
    """larg : rayon à la racine, en mètres."""
    m=bras_modele(q); v=m['v']; s=np.clip(v[:,2]/m['L'],0,1); P,R=courbe(p0,T,O,L,oral,cote); k=s*(len(P)-1); i=np.minimum(k.astype(int),len(P)-2); a=(k-i)[:,None]; pos=P[i]*(1-a)+P[i+1]*a; fr=u(R[i]*(1-a[...,None])+R[i+1]*a[...,None])
    g=larg*(1+(ouvre-1)*np.clip(1-s/.12,0,1)**2)*(1-np.clip((s-.97)/.03,0,1)); c,d=np.cos(vrille*s),np.sin(vrille*s); x,y=v[:,0],v[:,1]; x,y=(x*c-y*d)*g,(x*d+y*c)*g
    return maille(nom,pos+fr[:,0]*x[:,None]-fr[:,1]*y[:,None],m['f'],m['uv'],mats,m['t']),P,R
def echelle(lieu,h=1.8,tourne=0):
    """La silhouette humaine de 1,80 m de photo-modeles : le même témoin que les autres sujets."""
    a=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.environ.get('ECHELLE',B+'echelle/silhouette.glb')); neuf=[o for o in bpy.data.objects if o not in a]; act=[x for x in bpy.data.actions if re.search('idle|repos',x.name,re.I)] or list(bpy.data.actions); print('échelle :',[x.name for x in bpy.data.actions])
    for o in neuf:
        if o.type=='ARMATURE' and act:
            o.animation_data_create(); [t.__setattr__('mute',True) for t in o.animation_data.nla_tracks]; o.animation_data.action=act[0]
            if getattr(act[0],'slots',None): o.animation_data.action_slot=act[0].slots[0]
    bpy.context.scene.frame_set(12); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get(); pts=[]
    for o in neuf:
        if o.type=='MESH':
            if o.name.startswith('Icosphere'): o.hide_render=True; continue
            e=o.evaluated_get(dg); m=e.to_mesh(); c=np.empty(len(m.vertices)*3); m.vertices.foreach_get('co',c); M=np.array(e.matrix_world); pts.append(c.reshape(-1,3)@M[:3,:3].T+M[:3,3])
    pts=np.vstack(pts); k=h/np.ptp(pts[:,2]); r=bpy.data.objects.new('echelle',None); bpy.context.scene.collection.objects.link(r)
    for o in neuf:
        if o.parent is None: o.parent=r
    r.scale=(k,)*3; r.rotation_euler=(0,0,tourne); r.location=Vector(lieu)-Vector((0,0,pts[:,2].min()*k)); return r
def scene(l,h,ech=24,fond=(.013,.020,.026)):
    bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; S.render.engine='CYCLES'; S.cycles.device='CPU'; S.cycles.samples=ech; S.cycles.use_denoising=True; S.cycles.max_bounces=4; S.render.threads_mode='FIXED'; S.render.threads=FILS; S.view_settings.view_transform='AgX'; S.render.resolution_x=l; S.render.resolution_y=h; S.render.image_settings.file_format='PNG'
    w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; N=w.node_tree.nodes; K=w.node_tree.links; b=N['Background']; t=N.new('ShaderNodeTexCoord'); s=N.new('ShaderNodeSeparateXYZ'); r=N.new('ShaderNodeValToRGB'); K.new(t.outputs['Window'],s.inputs[0]); K.new(s.outputs[1],r.inputs[0]); r.color_ramp.elements[0].color=(fond[0]*.35,fond[1]*.35,fond[2]*.4,1); r.color_ramp.elements[1].color=(fond[0]*3,fond[1]*3.2,fond[2]*3.3,1)
    p=N.new('ShaderNodeLightPath'); mx=N.new('ShaderNodeMix'); mx.data_type='RGBA'; K.new(p.outputs['Is Camera Ray'],mx.inputs[0]); mx.inputs[6].default_value=(.12,.165,.20,1); K.new(r.outputs[0],mx.inputs[7]); K.new(mx.outputs[2],b.inputs[0]); b.inputs[1].default_value=1.
    return S
def soleil(d,e,c=(1,1,1),angle=.1):
    l=bpy.data.lights.new('s','SUN'); l.energy=e; l.color=c; l.angle=angle; o=bpy.data.objects.new('s',l); o.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); bpy.context.scene.collection.objects.link(o); return o
def camera(de,vers,focale=50):
    S=bpy.context.scene; c=bpy.data.cameras.new('c'); c.lens=focale; c.clip_end=500; o=bpy.data.objects.new('c',c); S.collection.objects.link(o); o.location=de; o.rotation_euler=(Vector(de)-Vector(vers)).to_track_quat('Z','Y').to_euler(); S.camera=o; return o
def photo(p): bpy.context.scene.render.filepath=p; bpy.ops.render.render(write_still=True); print('PHOTO',p,flush=True)
def lumieres(k=1.):
    soleil((-.55,-.6,1.1),2.6*k,(.80,.91,1.0),.25); soleil((.9,.7,.35),3.2*k,(.50,.74,.92),.15); soleil((.2,-1,-.3),.35*k,(.6,.75,.8),.5)
def temoin(cam,vise,droite,haut):
    d=u(np.array(vise,float)-np.array(cam,float)); r=u(np.cross(d,[0,0,1.])); h=np.cross(r,d); echelle(tuple(np.array(vise)+r*droite+h*haut),tourne=math.atan2(-d[0],d[1])*1.+0*math.pi)

def boucher(v,f,mini=8):
    """Ferme les bords ouverts d'un scan coupé : un éventail par trou, un peu rentré. Rend les points et les triangles en plus."""
    e=np.vstack((f[:,[0,1]],f[:,[1,2]],f[:,[2,0]])); k=e[:,0].astype(np.int64)*len(v)+e[:,1]; inv=e[:,1].astype(np.int64)*len(v)+e[:,0]; b=e[~np.isin(k,inv)]; suite={int(a):int(c) for a,c in b}; vus=set(); P=[];F=[]; c0=v.mean(0)
    for d in list(suite):
        if d in vus: continue
        L=[]; x=d
        while x in suite and x not in vus: vus.add(x); L.append(x); x=suite[x]
        if len(L)<mini: continue
        c=v[L].mean(0); n=len(v)+len(P); P.append(c); F+=[(L[i+1],L[i],n) for i in range(len(L)-1)]
        if x==d: F.append((L[0],L[-1],n))
    print('trous bouchés',len(P),'triangles',len(F)); return np.array(P).reshape(-1,3),np.array(F,np.int64).reshape(-1,3)
