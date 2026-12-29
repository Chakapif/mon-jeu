# Outils communs : ouvrir un modèle, le fondre en une maille, lire et poser ses points.
import bpy,glob,os,sys,math
import numpy as np
from mathutils import Matrix,Vector
ICI=os.path.dirname(os.path.abspath(__file__))
def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def ouvrir(chemin,nom):
    avant=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=chemin)
    n=[o for o in bpy.data.objects if o not in avant]; m=[o for o in n if o.type=='MESH']
    for o in m:
        w=o.matrix_world.copy(); o.parent=None; o.data=o.data.copy(); o.data.transform(w); o.matrix_world=Matrix.Identity(4); o.modifiers.clear()
    for o in n:
        if o.type!='MESH': bpy.data.objects.remove(o)
    for t in {x for o in m for x in o.data.materials if x}:   # « unlit » (éclairage figé du relevé) : une vraie matière, qui prend la lumière du jeu
        k=t.node_tree; im=next((n for n in k.nodes if n.type=='TEX_IMAGE'),None)
        if im and not any(n.type=='BSDF_PRINCIPLED' for n in k.nodes):
            i=im.image; k.nodes.clear(); b=k.nodes.new('ShaderNodeBsdfPrincipled'); s=k.nodes.new('ShaderNodeOutputMaterial'); x=k.nodes.new('ShaderNodeTexImage'); x.image=i; k.links.new(x.outputs[0],b.inputs['Base Color']); k.links.new(b.outputs[0],s.inputs[0]); b.inputs['Roughness'].default_value=.8
    choisir(m); bpy.context.view_layer.objects.active=m[0]
    if len(m)>1: bpy.ops.object.join()
    o=bpy.context.view_layer.objects.active; o.name=nom; return o
def choisir(l):
    bpy.context.view_layer.update()
    for o in list(bpy.context.view_layer.objects):
        if o: o.select_set(False)
    for o in l: o.select_set(True)
def points(o):
    a=np.empty(len(o.data.vertices)*3,np.float32); o.data.vertices.foreach_get('co',a); return a.reshape(-1,3)
def poser_points(o,p): o.data.vertices.foreach_set('co',p.astype(np.float32).ravel()); o.data.update()
def cap(p):
    q=p[:,:2]-p[:,:2].mean(0); w,v=np.linalg.eigh(np.cov(q[::max(1,len(q)//50000)].T)); a=v[:,1]; return math.atan2(a[1],a[0])
def tourner(o,angle):
    o.data.transform(Matrix.Rotation(angle,4,'Z'))
def cadrer(o,longueur=None):
    p=points(o); lo,hi=p.min(0),p.max(0); c=(lo+hi)/2; p=p-[c[0],c[1],lo[2]]
    if longueur: p*=longueur/(hi[0]-lo[0])
    poser_points(o,p); return p
def supprimer(o,masque_sommets):
    import bmesh
    b=bmesh.new(); b.from_mesh(o.data); b.verts.ensure_lookup_table()
    bmesh.ops.delete(b,geom=[b.verts[i] for i in np.nonzero(masque_sommets)[0]],context='VERTS'); b.to_mesh(o.data); b.free(); o.data.update()
def ilots(o):
    # numéro d'îlot de chaque sommet, sommets confondus à la même place réunis
    p=points(o); e=np.empty(len(o.data.edges)*2,np.int32); o.data.edges.foreach_get('vertices',e); e=e.reshape(-1,2)
    t=(p.max(0)-p.min(0)).max()*2e-6; _,u=np.unique(np.round(p/t).astype(np.int64),axis=0,return_inverse=True); u=u.ravel(); a,b=u[e[:,0]],u[e[:,1]]; l=np.arange(u.max()+1)
    while True:
        m=np.minimum(l[a],l[b]); n=l.copy(); np.minimum.at(n,l[a],m); np.minimum.at(n,l[b],m); np.minimum.at(n,a,m); np.minimum.at(n,b,m)
        while True:
            k=n[n]
            if (k==n).all(): break
            n=k
        if (n==l).all(): break
        l=n
    _,l=np.unique(l,return_inverse=True); l=l.ravel(); return l[u],l.max()+1
def moteur(fils,echant=24):
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=echant; s.cycles.use_denoising=True; s.render.threads_mode='FIXED'; s.render.threads=fils
    s.view_settings.view_transform='AgX'; s.render.image_settings.file_format='PNG'; s.cycles.max_bounces=4; return s
