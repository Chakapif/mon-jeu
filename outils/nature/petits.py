# petits.py : rochers, souches et troncs couchés allégés (Blender), sans image
import os
import bpy,sys,numpy as np,math
from glb import ecrire
B=os.environ['NATURE_TRAVAIL']+'/'; 
def charger(n):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=B+f'sources/{n}/{n}.gltf',import_shading='NORMALS'); o=[x for x in bpy.data.objects if x.type=='MESH']; return sorted(o,key=lambda x:x.data.name)
def sortir(o,nom,tri,mat=None,ombre=True):
    bpy.context.view_layer.objects.active=o; o.select_set(True); m=o.modifiers.new('d','DECIMATE'); n0=sum(len(p.vertices)-2 for p in o.data.polygons); m.ratio=min(1,tri/n0); m.use_collapse_triangulate=True
    d=bpy.context.evaluated_depsgraph_get(); e=o.evaluated_get(d).to_mesh(); e.calc_loop_triangles(); W=np.array(o.matrix_world)
    nl=len(e.loops); vi=np.empty(nl,int); e.loops.foreach_get('vertex_index',vi); co=np.empty(len(e.vertices)*3); e.vertices.foreach_get('co',co); co=co.reshape(-1,3); uv=np.empty(nl*2); e.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2); T=np.empty(len(e.loop_triangles)*3,int); e.loop_triangles.foreach_get('loops',T); T=T.reshape(-1,3)
    co=np.c_[co,np.ones(len(co))]@W.T; co=np.c_[co[:,0],co[:,2],-co[:,1]]  # retour en repère du jeu
    if mat is not None: co=co@np.array(mat).T
    mi,ma=co.min(0),co.max(0)
    V=co[vi]; key=np.round(np.c_[V,uv],5); q,ix,inv=np.unique(key,axis=0,return_index=True,return_inverse=True); F=inv[T]; P=V[ix]; U=uv[ix].copy(); U[:,1]=1-U[:,1]
    if mat is not None and np.linalg.det(np.array(mat))<0: F=F[:,::-1]
    # normales lissées par sommet d'origine
    fn=np.cross(co[vi[T[:,1]]]-co[vi[T[:,0]]],co[vi[T[:,2]]]-co[vi[T[:,0]]]); N=np.zeros_like(co)
    for k in range(3): np.add.at(N,vi[T[:,k]],fn)
    N/=np.linalg.norm(N,axis=1)[:,None]+1e-9; Nn=N[vi][ix]
    ecrire(B+f'produits/{nom}.glb',[dict(P=P,N=Nn,UV=U,F=F,nom=nom)],nom); print(nom,'tri',len(F),'min',mi.round(2),'max',ma.round(2)); o.select_set(False)
debout=[[1,0,0],[0,0,1],[0,-1,0]]  # l'axe long (z) passe debout
o=charger('rock_moss_set_01'); print([x.data.name for x in o]); g={x.data.name:x for x in o}
import re
def pr(d,c): return next(v for k,v in d.items() if k==c or k.startswith(c))
for nom,cle,t,m in (('bloc_a','medium.001',1000,None),('bloc_b','modelShape.002',1000,None),('bloc_c','mesh1-geometry.003',1000,None),('menhir_a','modelShape.005',1000,debout),('menhir_b','modelShape.003',1100,debout),('menhir_c','mesh1-geometry.003',1000,debout)): 
    x=pr(g,cle); 
    for md in list(x.modifiers): x.modifiers.remove(md)
    sortir(x,nom,t,m)
o=charger('rock_moss_set_02'); g={x.data.name:x for x in o}
for nom,cle,t in (('caillou_a','low.001',160),('caillou_b','moss rock 10',190),('caillou_c','moss rock 13',240),('caillou_d','low.004',260)): sortir(pr(g,cle),nom,t)
sortir(charger('tree_stump_01')[0],'souche',300); sortir(charger('dead_tree_trunk')[0],'tronc_fin',260)
