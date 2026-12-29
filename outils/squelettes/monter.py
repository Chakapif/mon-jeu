# monter.py : outils communs. Charge des morceaux, les ramène à 1 de haut, pose T, gestes du jeu, photos.
import sys
import bpy,json,math,os,numpy as np
from mathutils import Vector
R_=ATELIER; G=json.load(open(R_+'brouillons/gestes.json'))
PARENT={'hips':None,'spine':'hips','chest':'spine','head':'chest','upperarm.l':'chest','lowerarm.l':'upperarm.l','hand.l':'lowerarm.l','upperarm.r':'chest','lowerarm.r':'upperarm.r','hand.r':'lowerarm.r','upperleg.l':'hips','lowerleg.l':'upperleg.l','foot.l':'lowerleg.l','toes.l':'foot.l','upperleg.r':'hips','lowerleg.r':'upperleg.r','foot.r':'lowerleg.r','toes.r':'foot.r'}
OS=list(PARENT); IX={b:i for i,b in enumerate(OS)}
def rot(axe,deg):
    a=np.asarray(axe,float); a=a/np.linalg.norm(a); t=math.radians(deg); K=np.array([[0,-a[2],a[1]],[a[2],0,-a[0]],[-a[1],a[0],0]]); return np.eye(3)+math.sin(t)*K+(1-math.cos(t))*K@K
def aligner(a,b):
    a=np.asarray(a,float)/np.linalg.norm(a); b=np.asarray(b,float)/np.linalg.norm(b); v=np.cross(a,b); s=np.linalg.norm(v)
    return np.eye(3) if s<1e-9 else rot(v,math.degrees(math.atan2(s,a@b)))
def vider(): bpy.ops.wm.read_factory_settings(use_empty=True)
def seul(o): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
def charger(k,garder=None,souder=False,repos=False,image=None):
    av=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=k if '/' in k else R_+f'sources/{k}/modele.glb')
    for x in bpy.data.objects:
        if repos and x.type=='ARMATURE': x.data.pose_position='REST'
    if image is not None: bpy.context.scene.frame_set(image)
    bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get(); S=[]
    for o in [o for o in bpy.data.objects if o not in av]:
        if o.type!='MESH' or o.name.startswith('Icosphere'): continue
        me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world); n=bpy.data.objects.new(o.name+'_'+k[-8:],me); n['mat']=me.materials[0].name if me.materials else ''; n['orig']=o.name; S.append(n)
    for o in [o for o in bpy.data.objects if o not in av and o not in S]: bpy.data.objects.remove(o,do_unlink=True)
    for o in S: bpy.context.scene.collection.objects.link(o)
    if garder:
        for o in [o for o in S if not garder(o)]: S.remove(o); bpy.data.objects.remove(o,do_unlink=True)
    for o in S:
        seul(o)
        try: bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except Exception: pass
        o.data.shade_smooth()
        if souder: bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5*max(o.dimensions)); bpy.ops.object.mode_set(mode='OBJECT')
    return S
def lire(o): a=np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('co',a); return a.reshape(-1,3)
def ecrire(o,V): o.data.vertices.foreach_set('co',np.asarray(V,float).ravel()); o.data.update()
def triangles(L):
    n=0
    for o in L: o.data.calc_loop_triangles(); n+=len(o.data.loop_triangles)
    return n
def alleger(o,ratio):
    seul(o); m=o.modifiers.new('d','DECIMATE'); m.ratio=ratio; bpy.ops.object.modifier_apply(modifier='d'); o.data.shade_smooth()
def ilots(o): seul(o); bpy.ops.mesh.separate(type='LOOSE'); return list(bpy.context.selected_objects)
def couper(o,masque):
    import bmesh; b=bmesh.new(); b.from_mesh(o.data); b.verts.ensure_lookup_table(); F=[f for f in b.faces if all(masque[v.index] for v in f.verts)]; bmesh.ops.delete(b,geom=F,context='FACES'); bmesh.ops.delete(b,geom=[v for v in b.verts if not v.link_faces],context='VERTS'); b.to_mesh(o.data); b.free(); o.data.update()
def normer(L,tour=0):
    V=np.concatenate([lire(o) for o in L]); z0,z1=V[:,2].min(),V[:,2].max(); k=1/(z1-z0); R=rot((0,0,1),tour)
    for o in L: ecrire(o,((lire(o)-[0,0,z0])*k)@R.T)
def seg(P,a,b):
    a,b=np.asarray(a,float),np.asarray(b,float); d=b-a; t=np.clip((P-a)@d/max(d@d,1e-12),0,1); return np.linalg.norm(P-(a+t[:,None]*d),axis=1)
RAYON={'hips':.085,'spine':.08,'chest':.095,'head':.07,'upperarm':.03,'lowerarm':.028,'hand':.03,'upperleg':.05,'lowerleg':.042,'foot':.04,'toes':.03}
def poids(P,J,p=5,rayon={},interdit=None):
    S={'hips':('hips','spine'),'spine':('spine','chest'),'chest':('chest','_cou'),'head':('head','_crane')}
    for c in 'lr': S.update({f'{a}.{c}':(f'{a}.{c}',f'{b}.{c}') for a,b in (('upperarm','lowerarm'),('lowerarm','hand'),('hand','_doigts'),('upperleg','lowerleg'),('lowerleg','foot'),('foot','toes'),('toes','_bout'))})
    W=np.zeros((len(P),len(OS))); r={**RAYON,**rayon}
    for b,(u,v) in S.items():
        W[:,IX[b]]=(r[b.split('.')[0]]/np.maximum(seg(P,J[u],J[v]),.004))**p
        if b.endswith('.l'): W[P[:,0]<-.004,IX[b]]=0
        if b.endswith('.r'): W[P[:,0]>.004,IX[b]]=0
    if interdit: interdit(P,W)
    W[W.sum(1)<=0,0]=1
    t=np.sort(W,1)[:,-4][:,None]; W[W<t]=0; return W/W.sum(1,keepdims=True)
def miroir(J):
    for k in list(J):
        if k.endswith('.l'): v=J[k]; J[k[:-1]+'r']=(-v[0],v[1],v[2])
    return {k:np.array(v,float) for k,v in J.items()}
def ymilieu(P,x,z,r=.03):
    m=np.hypot(P[:,0]-x,P[:,2]-z)<r; return float((P[m,1].min()+P[m,1].max())/2) if m.any() else 0.
def melanger(V,W,Rm,J0,J1): return sum(W[:,i:i+1]*((V-J0[b])@Rm[b].T+J1[b]) for i,b in enumerate(OS))
def enchainer(J,Rm,h=None):
    N={}
    for b in OS: p=PARENT[b]; N[b]=(J[b]+(0 if h is None else h)) if p is None else N[p]+Rm[p]@(J[b]-J[p])
    return N
class Perso:
    def __init__(s,J): s.J=J; s.M=[]
    def ajouter(s,o,W): s.M.append([o,lire(o),W])
    def rigide(s,o,os): V=lire(o); W=np.zeros((len(V),len(OS))); W[:,IX[os]]=1; s.M.append([o,V,W])
    def pose_T(s,torsion=0,jambes=True):
        J=s.J; Rm={b:np.eye(3) for b in OS}
        for c,x in (('l',1),('r',-1)):
            for a,b in (('upperarm','lowerarm'),('lowerarm','hand'),('hand','_doigts')): Rm[f'{a}.{c}']=aligner(J[f'{b}.{c}']-J[f'{a}.{c}'],(x,0,0))
            if jambes:
                for a,b in (('upperleg','lowerleg'),('lowerleg','foot')): Rm[f'{a}.{c}']=aligner(J[f'{b}.{c}']-J[f'{a}.{c}'],(0,0,-1))
        N=enchainer(J,Rm)
        for k,p in (('_doigts.l','hand.l'),('_doigts.r','hand.r'),('_cou','chest'),('_crane','head'),('_bout.l','toes.l'),('_bout.r','toes.r')): N[k]=N[p]+Rm[p]@(J[k]-J[p])
        for m in s.M: m[1]=melanger(m[1],m[2],Rm,J,N)
        s.J=N
        if torsion=='auto': torsion={c:s.pouce(c) for c in 'lr'}; print('TORSION',torsion,flush=True)
        if torsion:
            for m in s.M:
                V=m[1]
                for c,x in (('l',1),('r',-1)):
                    q=m[2][:,IX['lowerarm.'+c]]+m[2][:,IX['hand.'+c]]; e,h=N['lowerarm.'+c],N['hand.'+c]; t=np.clip((V[:,0]-e[0])*x/abs(h[0]-e[0]),0,1); t=t*t*(3-2*t)*q*math.radians(torsion[c] if isinstance(torsion,dict) else torsion)
                    y,z=V[:,1]-h[1],V[:,2]-h[2]; V[:,1]=h[1]+y*np.cos(t)-z*np.sin(t); V[:,2]=h[2]+y*np.sin(t)+z*np.cos(t)
    def main(s,c):
        x=1 if c=='l' else -1; h=s.J['hand.'+c]; P=np.concatenate([m[1][m[2][:,IX['hand.'+c]]>.5]-h for m in s.M]); P[:,0]*=x; return P
    def pouce(s,c):
        # angle qui ramène le pouce vers l'avant (-Y) quand le bras est tendu sur le côté
        P=s.main(c); L=P[:,0].max(); F=P[P[:,0]>.72*L][:,1:].mean(0); Q=P[(P[:,0]>.15*L)&(P[:,0]<.7*L)][:,1:]-F; w=np.linalg.eigh(np.cov(Q.T))[1][:,1]; a=Q@w; w=w if a.max()>-a.min() else -w
        d=(180-math.degrees(math.atan2(w[1],w[0]))+180)%360-180; print('POUCE',c,'longueur',round(float(L),3),'direction',w.round(2),'angle',round(d),flush=True); return d
    def fermer(s,c,xk,r,z=None,pouce=None,serre=False):
        # serre : les doigts épousent le manche (r : ses deux demi-largeurs), leur dessous touche le bois, et ils font moins d'un tour
        rx,rz=r if isinstance(r,tuple) else (r,r)
        x=1 if c=='l' else -1; h=s.J['hand.'+c]; zc=h[2] if z is None else h[2]+z
        for m in s.M:
            V=m[1]; u=(V[:,0]-h[0])*x-xk; k=(u>0)&(m[2][:,IX['hand.'+c]]>.5)
            if pouce is not None: k&=~(V[:,1]-h[1]<pouce)
            a=u[k]/((rx+rz)/2); e=V[k,2]-zc
            if serre and k.any():
                uk,yk,zk=u[k],V[k,1],V[k,2]; e=zk-np.array([zk[(np.abs(uk-i)<.09*uk.max()+.004)&(np.abs(yk-j)<.0065)].min() for i,j in zip(uk,yk)]); a=a*min(1,4.0/a.max())   # chaque doigt a sa courbure : son dessous à lui, pas celui du plus bas
            V[k,0]=h[0]+x*(xk+(rx+e)*np.sin(a)); V[k,2]=zc-rz+(rz+e)*np.cos(a)
        s.J['prise.'+c]=np.array([h[0]+x*xk,h[1],zc-rz])
    def poser(s,geste,taille,lieu=(0,0,0),cap=0,plus={}):
        g=G[geste] if geste else None; Rm={b:(np.array(g[b]) if g and b in g else np.eye(3)) for b in OS}
        for b,(ax,deg) in plus.items():
            q=rot(ax,deg)
            for x in OS:
                if x==b or b in s.ascendants(x): Rm[x]=q@Rm[x]
        h=np.array(g['_hips'])*(s.J['hips'][2]/g['_hz']) if g else np.zeros(3); N=enchainer(s.J,Rm,h); C=rot((0,0,1),cap); s.N,s.Rm,s.C,s.k,s.lieu=N,Rm,C,taille,np.array(lieu,float)
        s.z=min(melanger(V,W,Rm,s.J,N)[:,2].min() for o,V,W in s.M if not o.get('arme')) if g else 0
        for o,V,W in s.M: ecrire(o,((melanger(V,W,Rm,s.J,N)-[0,0,s.z])*taille)@C.T+s.lieu)
    def ascendants(s,b):
        r=[]
        while PARENT[b]: b=PARENT[b]; r.append(b)
        return r
    def point(s,p,os): return ((s.Rm[os]@(np.asarray(p,float)-s.J[os])+s.N[os]-[0,0,s.z])*s.k)@s.C.T+s.lieu
def image_de(o,entree):
    for m in o.data.materials:
        if not m or not m.node_tree: continue
        for l in m.node_tree.links:
            if l.to_socket.name==entree and l.to_node.type=='BSDF_PRINCIPLED':
                n=l.from_node
                for _ in range(8):
                    if n.type=='TEX_IMAGE': break
                    s=[x for i in n.inputs for x in i.links]
                    if not s: break
                    n=s[0].from_node
                if n.type=='TEX_IMAGE' and n.image: yield n.image
def bruit(h,w,graine,oct=((6,1),(14,.7),(40,.5),(110,.35))):
    from PIL import Image as I; r=np.random.default_rng(graine); a=np.zeros((h,w))
    for n,p in oct: a+=p*np.asarray(I.fromarray((r.random((n,n))*255).astype('u1')).resize((w,h),I.BICUBIC),float)/255
    return (a-a.min())/(a.max()-a.min())
FAITES=set()
def pixels(im,cote):
    if im.size[0]>cote: im.scale(cote,max(1,cote*im.size[1]//im.size[0]))
    w,h=im.size; a=np.empty(w*h*4,'f4'); im.pixels.foreach_get(a); return a.reshape(h,w,4)
def patiner(L,teinte=(1,1,1),gris=0,rouille=0,couleur=(.30,.13,.055),sombre=1.,contraste=1.,rug=None,metal=None,graine=1,cote=1024,lever=0,givre=0,cgivre=(.56,.66,.72)):
    for o in L:
        for im in set(image_de(o,'Base Color')):
            if im.name in FAITES: continue
            FAITES.add(im.name); a=pixels(im,cote); h,w=a.shape[:2]; c=a[...,:3]; l=c.mean(2,keepdims=True); c=c*(1-gris)+l*gris; c=np.clip((c-.35)*contraste+.35+lever,0,1)*np.array(teinte)*sombre
            if rouille: b=np.clip((bruit(h,w,graine)[...,None]-(1-rouille))*4,0,1); c=c*(1-b)+(np.array(couleur)*(.45+1.6*np.clip(l,0,.8)))*b
            if givre: f=np.clip((bruit(h,w,graine+50,((9,1),(30,.8),(120,.8),(300,.7)))[...,None]-(1-givre))*5,0,1)*(.45+.55*bruit(h,w,graine+51,((200,1),(450,1)))[...,None]); c=c*(1-f*.8)+np.array(cgivre)*f*.8
            a[...,:3]=np.clip(c,0,1); im.pixels.foreach_set(a.astype('f4').ravel()); im.update()
        for e,i,v in (('Roughness',1,rug),('Metallic',2,metal)):
            if v is None: continue
            for im in set(image_de(o,e)):
                if im.name+e in FAITES: continue
                FAITES.add(im.name+e); a=pixels(im,cote); a[...,i]=np.clip(a[...,i]*v[0]+v[1],0,1); im.pixels.foreach_set(a.ravel()); im.update()
def matiere(nom,coul,rug=.9,metal=0,lueur=None,force=0):
    m=bpy.data.materials.new(nom); m.use_nodes=True; b=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); b.inputs['Base Color'].default_value=(*coul,1); b.inputs['Roughness'].default_value=rug; b.inputs['Metallic'].default_value=metal
    if lueur: b.inputs['Emission Color'].default_value=(*lueur,1); b.inputs['Emission Strength'].default_value=force
    return m
def boule(p,r,m,etire=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10,ring_count=6,radius=1); o=bpy.context.object; ecrire(o,lire(o)*r*np.array(etire)+np.array(p)); o.data.materials.append(m); o.data.shade_smooth(); return o
def decor(fond=(.115,.135,.17)):
    S=bpy.context.scene; S.render.engine='CYCLES'; S.cycles.device='CPU'; S.cycles.samples=int(os.environ.get('ECH','12')); S.cycles.use_denoising=not os.environ.get('BRUT'); S.render.threads_mode='FIXED'; S.render.threads=2; S.view_settings.view_transform='Standard'; S.cycles.max_bounces=3
    w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; b=w.node_tree.nodes['Background']; b.inputs[0].default_value=(.42,.48,.58,1); b.inputs[1].default_value=.62
    for d,e,c in (((-1,-1.6,1.7),3.3,(1,.95,.86)),((1.6,1.2,1.1),2.2,(.7,.8,1))):
        l=bpy.data.lights.new('l','SUN'); l.energy=e; l.color=c; l.angle=.05; o=bpy.data.objects.new('l',l); o.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler(); S.collection.objects.link(o)
    bpy.ops.mesh.primitive_plane_add(size=60); bpy.context.object.data.materials.append(matiere('sol',(.10,.105,.11),.95))
    k=bpy.data.cameras.new('c'); cam=bpy.data.objects.new('c',k); S.collection.objects.link(cam); S.camera=cam
def photo(nom,centre,dist,cap=0,haut=.06,focale=60,taille=(300,400)):
    S=bpy.context.scene; cam=S.camera; v=Vector((math.sin(math.radians(cap)),-math.cos(math.radians(cap)),haut)).normalized(); cam.data.lens=focale; cam.data.sensor_fit='VERTICAL'; cam.location=Vector(centre)+v*dist; cam.rotation_euler=v.to_track_quat('Z','Y').to_euler(); S.render.resolution_x,S.render.resolution_y=taille; S.render.filepath=R_+f'rendus/{nom}.png'; bpy.ops.render.render(write_still=True)
