# ossature.py -- modele.glb sortie.glb mesures.json : donne les os de KayKit à un corps debout qui n'en a pas (face à +Z du jeu).
# mesures.json : articulations en parts de la hauteur (x vers sa gauche, y haut, z avant), rayons des membres, "rigides": {numéro de morceau: os}, "teinte" facultative.
import bpy,sys,json,numpy as np,bmesh
from mathutils import Vector
A=sys.argv[sys.argv.index('--')+1:]; T=json.load(open(A[2])); bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=A[0])
O=[o for o in bpy.data.objects if o.type=='MESH' and not o.name.startswith('Icosphere')]; garde=T.get('morceaux')
for i,o in enumerate(O): print('VUE morceau',i,o.name,len(o.data.vertices),[round(x,1) for x in o.dimensions])
if garde: O=[o for i,o in enumerate(O) if i in garde]
for o in O: M=o.matrix_world.copy(); o.parent=None; o.data.transform(M); o.matrix_world.identity()
for o in list(bpy.data.objects):
    if o not in O: bpy.data.objects.remove(o)
if len(O)>1:
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in O]; bpy.context.view_layer.objects.active=O[0]; bpy.ops.object.join(); O=[bpy.context.view_layer.objects.active]
P=np.concatenate([np.array([v.co for v in o.data.vertices]) for o in O]); lo,hi=P.min(0),P.max(0); h=(hi[2]-lo[2])/T.get('part',1); c=np.array([(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]-T.get('bas',0)*h]); H=T.get('hauteur',1.8)
if T.get('deja_place'): c=np.zeros(3); h=H   # déjà debout au milieu, pieds à zéro, à sa hauteur (outils/chevaliers/chaine.py) : une arme qui dépasse ne le décentre plus
for o in O:
    V=np.array([v.co for v in o.data.vertices]); V=(V-c)/h*H; o.data.vertices.foreach_set('co',V.astype('f').ravel()); o.data.update()
J=T['articulations']; pt=lambda k,s=1:Vector((J[k][0]*s*H,-J[k][2]*H,J[k][1]*H))
ar=bpy.data.armatures.new('Squelette'); a=bpy.data.objects.new('Squelette',ar); bpy.context.scene.collection.objects.link(a); bpy.context.view_layer.objects.active=a; bpy.ops.object.mode_set(mode='EDIT'); S={}
def os_(n,p,d,f): b=ar.edit_bones.new(n); b.head=d; b.tail=f; b.parent=ar.edit_bones.get(p) if p else None; S[n]=(np.array(d),np.array(f)); return b
os_('root',None,Vector((0,0,0)),Vector((0,0,.1*H))); os_('hips','root',pt('hips'),pt('spine')); os_('spine','hips',pt('spine'),pt('chest')); os_('chest','spine',pt('chest'),pt('head')); os_('head','chest',pt('head'),pt('sommet'))
for s,e in ((1,'.l'),(-1,'.r')):
    os_('upperarm'+e,'chest',pt('upperarm',s),pt('lowerarm',s)); os_('lowerarm'+e,'upperarm'+e,pt('lowerarm',s),pt('hand',s)); os_('hand'+e,'lowerarm'+e,pt('hand',s),pt('doigts',s))
    os_('upperleg'+e,'hips',pt('upperleg',s),pt('lowerleg',s)); os_('lowerleg'+e,'upperleg'+e,pt('lowerleg',s),pt('foot',s)); os_('foot'+e,'lowerleg'+e,pt('foot',s),pt('orteils',s))
bpy.ops.object.mode_set(mode='OBJECT'); K=[k for k in S if k!='root']; r=dict(hips=.10,spine=.10,chest=.10,head=.05,upperarm=.035,lowerarm=.03,hand=.025,upperleg=.055,lowerleg=.045,foot=.035)|T.get('rayons',{})
def seg(P,a_,b_): d=b_-a_; t=np.clip(((P-a_)@d)/(d@d),0,1); return np.linalg.norm(P-a_-t[:,None]*d,axis=1)
rig=T.get('rigides',{}); seuil=T.get('durete',6)
for i,o in enumerate(O):
    V=np.array([v.co for v in o.data.vertices]); n=len(V)
    if str(i) in rig: W=np.zeros((n,len(K))); W[:,K.index(rig[str(i)])]=1
    else:
        W=np.stack([(np.maximum(seg(V,*S[k]),1e-4)/(r[k.split('.')[0]]*H))**-seuil for k in K],1)
        for q,k in enumerate(K):  # un côté ne tire pas l'autre ; la tête ne tire que le haut
            if k.endswith('.l'): W[:,q]*=np.clip(V[:,0]/(.02*H)+.5,0,1)
            if k.endswith('.r'): W[:,q]*=np.clip(-V[:,0]/(.02*H)+.5,0,1)
        if T.get('jupe'):  # robe : les jambes ne tirent qu'une part du tissu, le bassin garde le reste
            y0,part=T['jupe']; jb=[q for q,k in enumerate(K) if 'leg' in k or 'foot' in k]; W/=W.sum(1,keepdims=True); bas_=V[:,2]/H<y0; x_=W[np.ix_(bas_,jb)]; W[np.ix_(bas_,[K.index('hips')])]+=x_.sum(1,keepdims=True)*(1-part); W[np.ix_(bas_,jb)]=x_*part
        W/=W.sum(1,keepdims=True)
        E=np.array([e.vertices for e in o.data.edges]); _,u=np.unique(V.round(4),axis=0,return_inverse=True); u=u.ravel(); m=u.max()+1; Wm=np.zeros((m,len(K))); ct=np.bincount(u,minlength=m)[:,None]; np.add.at(Wm,u,W); Wm/=ct; Eu=u[E]; dg=np.bincount(Eu.ravel(),minlength=m)[:,None].clip(1)
        for _ in range(T.get('lissage',6)):
            Y=np.zeros_like(Wm); np.add.at(Y,Eu[:,0],Wm[Eu[:,1]]); np.add.at(Y,Eu[:,1],Wm[Eu[:,0]]); Wm=.5*Wm+.5*np.where(dg>0,Y/dg,Wm); Wm/=Wm.sum(1,keepdims=True)
        W=Wm[u]
        if T.get('pieces'):  # pièces d'un seul tenant contenues dans une boîte (|x|, y) : fixées à un seul os
            L=np.arange(m)
            while True:
                q=L.copy(); np.minimum.at(q,Eu[:,0],L[Eu[:,1]]); np.minimum.at(q,Eu[:,1],L[Eu[:,0]]); q=q[q]
                if (q==L).all(): break
                L=q
            X=np.abs(V[:,0])/H; Y_=V[:,2]/H; l=L[u]; nb=0
            for x0,x1,y0,y1,os0 in T['pieces']:
                dehors=np.bincount(l[(X<x0)|(X>x1)|(Y_<y0)|(Y_>y1)],minlength=m)>0; ok=~dehors[l]
                for e,sg in (('.l',1),('.r',-1)): z=ok&(V[:,0]*sg>0); W[z]=0; W[z,K.index(os0+e)]=1; nb+=z.sum()
            print('VUE pièces fixées, sommets',nb,'sur',n)
    tri=np.sort(W,1)[:,-4][:,None]; W=np.where(W>=tri,W,0); W[W<.01]=0; W/=W.sum(1,keepdims=True); o.vertex_groups.clear()
    for q,k in enumerate(K):
        g=o.vertex_groups.new(name=k)
        for v in np.nonzero(W[:,q])[0]: g.add([int(v)],float(W[v,q]),'REPLACE')
    o.parent=a; md=o.modifiers.new('os','ARMATURE'); md.object=a; print('VUE lié',i,o.name,{k:int(x) for k,x in zip(K,W.sum(0)) if x>1})
if T.get('teinte'):
    for m in bpy.data.materials:
        p=m.node_tree and m.node_tree.nodes.get('Principled BSDF')
        if p and p.inputs['Base Color'].links:
            for x in m.node_tree.nodes:
                if x.type=='TEX_IMAGE' and any(l.to_socket==p.inputs['Base Color'] for q in x.outputs for l in q.links): im=x.image; X=np.empty(len(im.pixels),'f'); im.pixels.foreach_get(X); X=X.reshape(-1,4); X[:,:3]=np.clip(X[:,:3]*np.array(T['teinte'],'f'),0,1); im.pixels.foreach_set(X.ravel()); im.pack()
bpy.ops.export_scene.gltf(filepath=A[1],export_format='GLB',export_image_format='WEBP'); print('VUE FAIT',A[1],flush=True)
