# Allègement d'abord : python3 -I outils/benkei/alleger.py 65d222bf95ea463d/shipwreck carcasse-250k.glb 250000 2048
# puis : blender -b --factory-startup --python outils/poseur_cote/carcasse.py -- carcasse-250k.glb carcasse.glb 2.0 1.0
# Nettoie la carcasse scannée : sable mis à plat (z=0), ne garde qu'une bande de sable autour de la coque,
# retire la jupe et les éclats du bord, exporte un seul glb (images WebP).
import bpy,sys,math,bmesh
import numpy as np
from mathutils import Vector,Matrix
a=sys.argv[sys.argv.index('--')+1:]; src,dst=a[0],a[1]; marge=float(a[2]) if len(a)>2 else 2.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms=[o for o in bpy.context.scene.objects if o.type=='MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in ms: o.select_set(True)
bpy.context.view_layer.objects.active=ms[0]
bpy.ops.object.join()
o=bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
o.parent=None
for x in [x for x in bpy.data.objects if x.type!="MESH"]: bpy.data.objects.remove(x)
me=o.data
V=np.array([v.co[:] for v in me.vertices])
# plan du sable : par case de 1 m le bas (30 %), puis moindres carrés sans les cases écartées
import collections
cases=collections.defaultdict(list)
for x,y,z in V: cases[(int(math.floor(x)),int(math.floor(y)))].append(z)
C=np.array([(k[0]+.5,k[1]+.5,np.percentile(z,30)) for k,z in cases.items() if len(z)>20])
m=np.ones(len(C),bool)
for it in range(8):
    A=np.c_[C[m,0],C[m,1],np.ones(m.sum())]; c,_,_,_=np.linalg.lstsq(A,C[m,2],rcond=None)
    d=C[:,2]-(C[:,0]*c[0]+C[:,1]*c[1]+c[2]); m=np.abs(d)<max(0.15,np.percentile(np.abs(d),70))
print('plan',c,'pente deg',math.degrees(math.atan(math.hypot(c[0],c[1]))))
n=Vector((-c[0],-c[1],1)).normalized()
R=n.rotation_difference(Vector((0,0,1))).to_matrix().to_4x4()
me.transform(Matrix.Translation((0,0,-c[2])))
me.transform(R)
V=np.array([v.co[:] for v in me.vertices])
# sable : la hauteur médiane au loin
seuil=float(a[3]) if len(a)>3 else 1.0
haut=V[:,2]>seuil
H=V[haut]
print('coque pts',len(H),'x',H[:,0].min(),H[:,0].max(),'y',H[:,1].min(),H[:,1].max())
# empreinte de la coque sur une grille de 0.5 m, dilatée de marge
pas=0.5; x0,y0=V[:,0].min(),V[:,1].min()
nx=int((V[:,0].max()-x0)/pas)+2; ny=int((V[:,1].max()-y0)/pas)+2
g=np.zeros((nx,ny),bool)
g[((H[:,0]-x0)/pas).astype(int),((H[:,1]-y0)/pas).astype(int)]=True
k=int(math.ceil(marge/pas)); gd=np.zeros_like(g)
ii,jj=np.nonzero(g)
for di in range(-k,k+1):
    for dj in range(-k,k+1):
        if di*di+dj*dj<=k*k:
            a_=np.clip(ii+di,0,nx-1); b_=np.clip(jj+dj,0,ny-1); gd[a_,b_]=True
garde=gd[((V[:,0]-x0)/pas).astype(int),((V[:,1]-y0)/pas).astype(int)]
bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=0.002); bm.verts.ensure_lookup_table()
V=np.array([v.co[:] for v in bm.verts]); garde=gd[np.clip(((V[:,0]-x0)/pas).astype(int),0,nx-1),np.clip(((V[:,1]-y0)/pas).astype(int),0,ny-1)]
mort=[f for f in bm.faces if not all(garde[v.index] for v in f.verts) or any(v.co.z<-0.8 for v in f.verts)]
# éclats : faces très allongées loin du sol de la coque
print('faces',len(bm.faces),'retirées',len(mort))
bmesh.ops.delete(bm,geom=mort,context='FACES')
# petits morceaux isolés
bm.verts.ensure_lookup_table()
lies=[len(v.link_faces) for v in bm.verts]
bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
bm.to_mesh(me); bm.free()
# îlots de moins de 30 faces
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT'); bpy.ops.object.mode_set(mode='OBJECT')
bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
vu=set(); petits=[]
for f in bm.faces:
    if f.index in vu: continue
    pile=[f]; ile=[]; vu.add(f.index)
    while pile:
        g_=pile.pop(); ile.append(g_)
        for e in g_.edges:
            for h in e.link_faces:
                if h.index not in vu: vu.add(h.index); pile.append(h)
    if len(ile)<30: petits+=ile
print('îlots retirés',len(petits))
bmesh.ops.delete(bm,geom=petits,context='FACES')
bm.to_mesh(me); bm.free()
# centre : milieu de la coque en xy, sable à z=0 ; la coque le long de x
V=np.array([v.co[:] for v in me.vertices]); H=V[V[:,2]>seuil]
cx,cy=(H[:,0].min()+H[:,0].max())/2,(H[:,1].min()+H[:,1].max())/2
me.transform(Matrix.Translation((-cx,-cy,0)))
if (H[:,1].max()-H[:,1].min())>(H[:,0].max()-H[:,0].min()): me.transform(Matrix.Rotation(math.pi/2,4,'Z'))
V=np.array([v.co[:] for v in me.vertices])
print('final tris',sum(len(p.vertices)-2 for p in me.polygons),'min',V.min(0),'max',V.max(0))
bord=V[np.hypot(V[:,0]/max(abs(V[:,0]).max(),1e-3),V[:,1]/max(abs(V[:,1]).max(),1e-3))>0.0]
o.name='Carcasse'; me.name='Carcasse'
bpy.ops.export_scene.gltf(filepath=dst,export_format='GLB',export_image_format='WEBP',export_yup=True,export_apply=True)
