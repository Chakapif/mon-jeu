# blender -b -P separer_roues.py -- voiture.glb reglages.json nom sortie.glb : les vraies roues d'un relevé, détachées pour tourner
# Pour une voiture dont les roues du relevé sont rondes et entières (sinon : roues.py, qui en pose de neuves).
# réglages : {"nom": {"essieux": [[x, hauteur du centre, rayon], …], "epaisseur": m, "bas": tout ce qui est plus bas et hors des roues s'en va}}
# Repère du jeu : x vers l'avant, y vers le haut, z vers la droite. roues_et_bielles.gd les fait tourner, par leur nom.
import bpy,bmesh,json,os,sys,numpy as np
a=sys.argv[sys.argv.index('--')+1:]; V=json.load(open(a[1]))[a[2]]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=os.path.abspath(a[0]))
O=[x for x in bpy.data.objects if x.type=='MESH']   # déjà découpée une fois ? on recolle d'abord
for o in O: m=o.matrix_world.copy(); o.parent=None; o.data.transform(m); o.matrix_world.identity()
bpy.ops.object.select_all(action='DESELECT'); [x.select_set(True) for x in O]; bpy.context.view_layer.objects.active=o=O[0]
if len(O)>1: bpy.ops.object.join()
bpy.context.view_layer.update()
def centres(o):
    n=len(o.data.polygons); c=np.empty(n*3,np.float32); o.data.polygons.foreach_get('center',c); c=c.reshape(-1,3); return c[:,0],c[:,2],-c[:,1]
def detacher(o,faces,nom):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; s=np.zeros(len(o.data.vertices),bool); o.data.vertices.foreach_set('select',s); o.data.edges.foreach_set('select',np.zeros(len(o.data.edges),bool)); o.data.polygons.foreach_set('select',faces)
    avant=set(bpy.data.objects); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.separate(type='SELECTED'); bpy.ops.object.mode_set(mode='OBJECT'); r=next(x for x in bpy.data.objects if x not in avant); r.name=nom; r.data.name=nom; return r
X,Y,Z=centres(o); FACE={}   # la face des roues, de chaque côté : le milieu de ce que donnent toutes, un tuyau peut en cacher une
for s in(-1,1): FACE[s]=float(np.median([np.quantile(Z[(np.hypot(X-x,Y-y)<q*.97)&(np.hypot(X-x,Y-y)>q*.6)&(Z*s>.45)&(Z*s<.80)]*s,.92) for x,y,q in V['essieux']]))
for i,(x,y,q) in enumerate(V['essieux'],1):
    for cote,s in(('G',-1),('D',1)):
        X,Y,Z=centres(o); d=np.hypot(X-x,Y-y); face=FACE[s]; f=(d<q*1.03)&(Z*s>face-V['epaisseur'])&(Z*s<face+.05); r=detacher(o,f,f'Roue_{i}_{cote}'); print('ROUE',i,cote,'face',round(face,2),int(f.sum()),'triangles',flush=True)
X,Y,Z=centres(o); f=Y<V.get('bas',-9)
if f.any(): bpy.data.objects.remove(detacher(o,f,'reste')); print('BAS',int(f.sum()),'triangles enlevés')
o.name='Corps'; p=np.empty(len(o.data.vertices)*3,np.float32); o.data.vertices.foreach_get('co',p); p=p.reshape(-1,3); h=p[p[:,2]>p[:,2].max()-.15]; print('BORNES',p.min(0).round(2),p.max(0).round(2),'SOMMET',h.mean(0).round(2))
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=os.path.abspath(a[3]),use_selection=True,export_format='GLB',export_image_format='WEBP',export_image_quality=86,export_animations=False,export_yup=True); print('ECRIT',a[3],os.path.getsize(a[3])//1024,'Ko')
