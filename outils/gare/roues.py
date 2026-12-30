# blender -b -P outils/gare/roues.py -- voiture.glb reglages.json nom sortie.glb : des roues et des bielles qui bougent
# Un relevé en photo est d'un seul morceau : ses roues sont figées. On enlève les siennes, et on pose à la place des pièces
# séparées, faites ici, aux mêmes endroits. Le jeu les fait bouger tout seul (scripts/roues_et_bielles.gd), par leur nom et
# leur point zéro. Commun à toutes les voitures : seuls les nombres du fichier de réglages changent.
# Repère du fichier : x vers l'avant, y vers le haut, z vers la droite (m), comme dans le jeu avant de tourner le modèle.
#   essieux : [x, hauteur du centre, rayon, moteur (1 ou 0)] ; ecart : du milieu de la voiture à la face de la roue
#   rayons : combien de rayons par roue ; enlever : [x0,x1, y0,y1, z0,z1], des deux côtés ; bas : tout ce qui est dessous part
#   maneton : {"G": angle, "D": angle} en degrés, 0 devant, 90 en haut ; manivelle : son rayon
#   milieu : de combien le relevé est décalé vers la droite ; sol : la hauteur du dessus du rail dans le relevé
#   bielle : {"essieu": lequel, "crosse": [x, y] côté D, "tige": x du bout} ; distribution : {"rayon", "avance", "bout": [x, y]}
#   glissieres : [x0, x1], les deux barres où coulisse la crosse ; fond : des tôles noires derrière les roues, [x0,x1, y0,y1, z]
import bpy,bmesh,json,math,os,sys
import numpy as np
from mathutils import Matrix,Vector
a=sys.argv[sys.argv.index('--')+1:]; V=json.load(open(a[1]))[a[2]]; r=np.random.default_rng(7); COTES={'G':-1,'D':1}
bpy.ops.wm.read_factory_settings(use_empty=True); col=bpy.context.scene.collection
bpy.ops.import_scene.gltf(filepath=os.path.abspath(a[0])); corps=next(o for o in bpy.data.objects if o.type=='MESH'); corps.data.transform(corps.matrix_world); corps.parent=None; corps.matrix_world=Matrix.Translation((0,V.get('milieu',0),0)); bpy.context.view_layer.update()
def B(x,y,z): return Vector((x,-z,y))   # du repère du jeu à celui de Blender
# --- les matières : des taches et de l'usure, tirées au hasard, jamais une couleur unie
def nuage(n,octaves):
    s=np.zeros((n,n))
    for k in octaves:
        g=r.random((k,k)); g=np.pad(g,((0,1),(0,1)),'wrap'); t=np.linspace(0,k,n,endpoint=False); i=t.astype(int); f=t-i; f=f*f*(3-2*f)
        s+=((g[i][:,i]*(1-f)[None]+g[i][:,i+1]*f[None])*(1-f)[:,None]+(g[i+1][:,i]*(1-f)[None]+g[i+1][:,i+1]*f[None])*f[:,None])/math.sqrt(k)
    return (s-s.min())/(s.max()-s.min())
def matiere(nom,base,usure,part,rugueux,metal):
    n=256; t=nuage(n,(4,8,16,32,64)); u=np.clip((nuage(n,(8,16,32,64,128))-1+part)/.12,0,1)[...,None]; c=np.array(base)*(.55+.75*t[...,None]); c=c*(1-u)+np.array(usure)*(.6+.7*t[...,None])*u
    m=bpy.data.materials.new(nom); m.use_nodes=True; p=m.node_tree.nodes['Principled BSDF']; p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=rugueux
    i=bpy.data.images.new(nom,n,n); i.pixels.foreach_set(np.concatenate([np.clip(c,0,1)**(1/2.2),np.ones((n,n,1))],2).astype(np.float32).ravel()); i.pack()
    x=m.node_tree.nodes.new('ShaderNodeTexImage'); x.image=i; m.node_tree.links.new(x.outputs[0],p.inputs['Base Color']); return m
FER=matiere('fer',(.020,.020,.022),(.085,.045,.024),.45,.62,.35); ACIER=matiere('acier',(.16,.13,.11),(.10,.055,.035),.5,.5,.6); JANTE=matiere('jante',(.30,.29,.26),(.06,.045,.035),.5,.75,.1); ROUGE=matiere('rouge',(.16,.035,.030),(.035,.025,.022),.5,.75,.05); NOIR=matiere('fond',(.010,.010,.011),(.030,.020,.014),.35,.9,.0)
# --- des formes simples, aux arêtes cassées
class Piece:
    def __init__(s,nom,zero): s.b=bmesh.new(); s.nom=nom; s.zero=B(*zero); s.m=[]
    def _fin(s,F,m,casse=0.):   # la matière d'abord : les faces nées des arêtes cassées la prennent
        if m not in s.m: s.m.append(m)
        for f in F: f.material_index=s.m.index(m)
        if casse: bmesh.ops.bevel(s.b,geom=list({e for f in F for e in f.edges}),offset=casse,segments=1,affect='EDGES')
    def tour(s,profil,m,n=40):   # profil : (rayon, le long de l'essieu, vers dehors) autour du zéro
        an=np.linspace(0,2*math.pi,n,endpoint=False); L=[[s.b.verts.new(B(q*math.cos(t),q*math.sin(t),h)) for t in an] for q,h in profil]
        F=[s.b.faces.new((u[i],u[(i+1)%n],v[(i+1)%n],v[i])) for u,v in zip(L,L[1:]) for i in range(n)]
        if profil[0]!=profil[-1]: F+=[s.b.faces.new(L[0]),s.b.faces.new(L[-1])]
        s._fin(F,m)
    def plaque(s,contour,z0,z1,m,casse=.004):   # contour dans le plan de la roue (x, y), épais de z0 à z1
        u=[s.b.verts.new(B(x,y,z0)) for x,y in contour]; v=[s.b.verts.new(B(x,y,z1)) for x,y in contour]; n=len(u); F=[s.b.faces.new(u),s.b.faces.new(v)]+[s.b.faces.new((u[i],u[(i+1)%n],v[(i+1)%n],v[i])) for i in range(n)]
        s._fin(F,m,casse)
    def finir(s):
        bmesh.ops.recalc_face_normals(s.b,faces=s.b.faces); me=bpy.data.meshes.new(s.nom); uv=s.b.loops.layers.uv.new('UVMap')
        for f in s.b.faces:
            k=max(range(3),key=lambda i:abs(f.normal[i])); q=[i for i in range(3) if i!=k]
            for l in f.loops: l[uv].uv=(l.vert.co[q[0]]*1.7+s.zero.x,l.vert.co[q[1]]*1.7+s.zero.z)
        s.b.to_mesh(me); s.b.free(); [me.materials.append(m) for m in s.m]
        for f in me.polygons: f.use_smooth=True
        me.set_sharp_from_angle(angle=math.radians(35)); o=bpy.data.objects.new(s.nom,me); o.location=s.zero; col.objects.link(o); return o
def rond(cx,cy,q,n=20,t0=0.,t1=2*math.pi): return [(cx+q*math.cos(t),cy+q*math.sin(t)) for t in np.linspace(t0,t1,n,endpoint=t1-t0<6.2)]
def barre(L,h0,h1,q0,q1):   # une bielle le long de x, de 0 à L : une tête ronde à chaque bout, un corps qui s'affine
    a0,a1=math.asin(h0/q0),math.asin(h1/q1)
    return [(q0*math.cos(t),q0*math.sin(t)) for t in np.linspace(a0,2*math.pi-a0,14)]+[(L+q1*math.cos(t),q1*math.sin(t)) for t in np.linspace(math.pi+a1,3*math.pi-a1,14)]
def tournee(c,t,x=0.,y=0.): k,q=math.cos(t),math.sin(t); return [(u*k-v*q+x,u*q+v*k+y) for u,v in c]
# --- on enlève les pièces figées
def sommets(o): p=np.empty(len(o.data.vertices)*3,np.float32); o.data.vertices.foreach_get('co',p); p=p.reshape(-1,3)@np.array(o.matrix_world)[:3,:3].T+np.array(o.matrix_world)[:3,3]; return p[:,0],p[:,2],np.abs(p[:,1])
E=V['ecart']; X,Y,Z=sommets(corps); part=Y<V.get('bas',-9)
for x,y,q,*_ in V['essieux']: part|=(np.hypot(X-x,Y-y)<q*1.04)&(Z>E-.2)&(Z<E+.1)
for b in V.get('enlever',[]): part|=(X>b[0])&(X<b[1])&(Y>b[2])&(Y<b[3])&(Z>b[4])&(Z<b[5])
b=bmesh.new(); b.from_mesh(corps.data); b.verts.ensure_lookup_table(); bmesh.ops.delete(b,geom=[b.verts[i] for i in np.nonzero(part)[0]],context='VERTS'); b.to_mesh(corps.data); b.free(); corps.name='Corps'; print('ENLEVE',int(part.sum()),'sommets sur',len(part),flush=True)
# --- on pose les pièces qui bougent
def roue(i,cote,x,y,R,moteur,n):
    s=COTES[cote]; p=Piece(f'Roue_{i}_{cote}',(x,y,s*E)); z=lambda q:s*q; an=math.radians(V['maneton'][cote]) if moteur else 0.
    p.tour([(q*R,z(h)) for q,h in((.85,0),(.955,0),(.965,-.10),(1,-.108),(.99,-.135),(.85,-.13),(.85,0))],JANTE,56)
    for k in range(n): p.plaque(tournee([(R*.2,-.030),(R*.88,-.018),(R*.88,.018),(R*.2,.030)],an+math.pi/n+2*math.pi*k/n),z(-.095),z(-.035),FER,.006)
    p.tour([(R*.26,z(-.12)),(R*.26,z(-.02)),(R*.23,z(.0))],ROUGE,28); p.tour([(R*.12,z(-.02)),(R*.12,z(.025)),(R*.09,z(.035))],FER,18)
    if cote=='G': p.tour([(.075,z(-.10)),(.075,z(-2*E+.10))],FER,16)   # l'essieu
    if moteur:
        c=V['manivelle']; p.plaque(tournee(barre(c,.085,.070,.13,.095),an),z(-.11),z(.005),FER,.008)
        t=np.linspace(math.pi-.95,math.pi+.95,18); p.plaque(tournee([(R*.86*math.cos(u),R*.86*math.sin(u)) for u in t]+[(R*.52*math.cos(u),R*.62*math.sin(u)) for u in t[::-1]],an),z(-.10),z(-.012),ROUGE,.006)
        cx,cy=c*math.cos(an),c*math.sin(an); long=.17 if i-1==V['bielle']['essieu'] else .095
        L=[[p.b.verts.new(B(cx+.042*math.cos(u),cy+.042*math.sin(u),h)) for u in np.linspace(0,2*math.pi,14,endpoint=False)] for h in(z(0),z(long))]
        p._fin([p.b.faces.new((L[0][k],L[0][(k+1)%14],L[1][(k+1)%14],L[1][k])) for k in range(14)]+[p.b.faces.new(L[1])],ACIER)
        if i-1==V['bielle']['essieu'] and V.get('distribution'):   # la contre-manivelle
            d=V['distribution']; ed=an+math.radians(d['avance']); ex,ey=d['rayon']*math.cos(ed),d['rayon']*math.sin(ed); p.plaque(tournee(barre(math.hypot(ex-cx,ey-cy),.030,.026,.055,.045),math.atan2(ey-cy,ex-cx),cx,cy),z(.158),z(.182),ACIER)
    return p.finir()
for i,(x,y,R,moteur,n) in enumerate(V['essieux'],1):
    for c in COTES: roue(i,c,x,y,R,moteur,n)
def lien(nom,x0,y0,x1,y1,z0,z1,tete0,tete1,corps0,corps1,m,cote,tetes=()):
    s=COTES[cote]; L=math.hypot(x1-x0,y1-y0); t=math.atan2(y1-y0,x1-x0); p=Piece(nom,(x0,y0,s*(z0+z1)/2)); e=(z1-z0)/2
    p.plaque(tournee(barre(L,corps0,corps1,tete0,tete1),t),-e,e,m,.006)
    for d,q in((0,tete0),(L,tete1),*tetes): p.plaque(tournee(rond(d,0,q*.98,18),t),-e*1.35,e*1.35,m,.004); p.plaque(tournee(rond(d,0,q*.5,14),t),-e*1.7,e*1.7,FER,.003)
    # la gorge des vraies bielles : un creux sombre au milieu du corps
    g=[(tete0*1.5,-corps0*.45),(L-tete1*1.6,-corps1*.45),(L-tete1*1.6,corps1*.45),(tete0*1.5,corps0*.45)]
    for h in((-e*1.02,-e*.9),(e*.9,e*1.02)): p.plaque(tournee(g,t),*h,FER,0)
    return p.finir()
if V.get('bielle'):
    M=[e for e in V['essieux'] if e[3]]; mot=V['essieux'][V['bielle']['essieu']]; c=V['manivelle']; xc,yc=V['bielle']['crosse']; aD=math.radians(V['maneton']['D']); L=math.hypot(xc-mot[0]-c*math.cos(aD),yc-mot[1]-c*math.sin(aD))
    for cote,s in COTES.items():
        an=math.radians(V['maneton'][cote]); px,py=mot[0]+c*math.cos(an),mot[1]+c*math.sin(an); cx=px+math.sqrt(L*L-(yc-py)**2); x0,x1=M[0][0]+c*math.cos(an),M[-1][0]+c*math.cos(an)
        if len(M)>1: lien(f'Accouplement_1_{cote}',x0,py,x1,py,E+.028,E+.072,.085,.085,.045,.045,ACIER,cote,[(e[0]-M[0][0],.085) for e in M[1:-1]])
        lien(f'Bielle_1_{cote}',px,py,cx,yc,E+.100,E+.150,.115,.080,.058,.042,ACIER,cote)
        p=Piece(f'Crosse_1_{cote}',(cx,yc,s*(E+.125))); p.plaque([(-.12,-.125),(.13,-.125),(.13,.125),(-.12,.125)],-.075*s,-.03*s,FER,.012); p.plaque([(-.12,-.125),(.13,-.125),(.13,-.085),(-.12,-.085)],-.075*s,.075*s,ACIER,.008); p.plaque([(-.12,.085),(.13,.085),(.13,.125),(-.12,.125)],-.075*s,.075*s,ACIER,.008); p.plaque(rond(0,0,.045,16),-.04*s,.05*s,ACIER,.004); p.plaque([(.10,-.026),(V['bielle']['tige']-xc+c,-.026),(V['bielle']['tige']-xc+c,.026),(.10,.026)],-.055*s,-.003*s,ACIER,.012); p.finir()
        if V.get('distribution'):
            d=V['distribution']; ed=an+math.radians(d['avance']); ex,ey=mot[0]+d['rayon']*math.cos(ed),mot[1]+d['rayon']*math.sin(ed); lien(f'Bielle_2_{cote}',ex,ey,*d['bout'],E+.186,E+.214,.045,.040,.024,.020,ACIER,cote)
            p=Piece(f'Crosse_2_{cote}',(*d['bout'],s*(E+.20))); p.plaque(rond(0,0,.05,16),-.03,.03,FER,.004); p.finir()
if V.get('glissieres'):   # fixes : elles tiennent au cylindre
    x0,x1=V['glissieres']; yc=V['bielle']['crosse'][1]
    for cote,s in COTES.items():
        p=Piece(f'Glissieres_{cote}',(0,0,s*(E+.125)))
        for y in(-.165,.127): p.plaque([(x0,yc+y),(x1,yc+y),(x1,yc+y+.038),(x0,yc+y+.038)],-.045*s,.045*s,ACIER,.006)
        p.plaque([(x0-.03,yc-.19),(x0+.02,yc-.19),(x0+.02,yc+.19),(x0-.03,yc+.19)],.05*s,.09*s,FER,.006); p.finir()
for k,(x0,x1,y0,y1,z) in enumerate(V.get('fond',[])):   # derrière les roues, le relevé est vide
    for cote,s in COTES.items(): p=Piece(f'Fond_{k}_{cote}',(0,0,s*z)); p.plaque([(x0,y0),(x1,y0),(x1,y1),(x0,y1)],-.01,.01,NOIR,0); p.finir()
for o in bpy.data.objects: o.location.z-=V.get('sol',0)
for o in [o for o in bpy.data.objects if o.type!='MESH']: bpy.data.objects.remove(o)
bpy.ops.object.select_all(action='SELECT'); f=os.path.abspath(a[3]); bpy.ops.export_scene.gltf(filepath=f,use_selection=True,export_format='GLB',export_image_format='WEBP',export_image_quality=86,export_animations=False,export_yup=True)
print('ECRIT',f,os.path.getsize(f)//1024,'Ko ;',sum(len(o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.name!='Corps'),'faces neuves',flush=True)
