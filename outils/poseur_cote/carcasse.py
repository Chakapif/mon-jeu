# Allègement d'abord : python3 -I outils/benkei/alleger.py 65d222bf95ea463d/shipwreck carcasse-250k.glb 250000 2048
# puis : blender -b --factory-startup --python outils/poseur_cote/carcasse.py -- carcasse-250k.glb carcasse.glb 30000 1024
# La carcasse sans son sable : le scan mis à plat (sable à z=0), les faces couleur de sable
# ôtées, les morceaux isolés retirés, allégée à N triangles, les taches blanches teintées rouille.
import bpy,sys,math,bmesh,colorsys
import numpy as np
from mathutils import Vector,Matrix
a=sys.argv[sys.argv.index('--')+1:]; src,dst=a[0],a[1]; but=int(a[2]); taille=int(a[3])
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
for x in [x for x in bpy.data.objects if x.type!='MESH']: bpy.data.objects.remove(x)
me=o.data
V=np.array([v.co[:] for v in me.vertices])
import collections
cases=collections.defaultdict(list)
for x,y,z in V: cases[(int(math.floor(x)),int(math.floor(y)))].append(z)
C=np.array([(k[0]+.5,k[1]+.5,np.percentile(z,30)) for k,z in cases.items() if len(z)>20])
m=np.ones(len(C),bool)
for it in range(8):
    A=np.c_[C[m,0],C[m,1],np.ones(m.sum())]; c,_,_,_=np.linalg.lstsq(A,C[m,2],rcond=None)
    d=C[:,2]-(C[:,0]*c[0]+C[:,1]*c[1]+c[2]); m=np.abs(d)<max(0.15,np.percentile(np.abs(d),70))
n=Vector((-c[0],-c[1],1)).normalized()
me.transform(Matrix.Translation((0,0,-c[2]))); me.transform(n.rotation_difference(Vector((0,0,1))).to_matrix().to_4x4())
im=bpy.data.images[0]; W,H=im.size
px=np.array(im.pixels[:],dtype=np.float32).reshape(H,W,4)
uv=me.uv_layers[0].data
bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=0.002)
ul=bm.loops.layers.uv.active
def couleur(f):
    u=sum(l[ul].uv.x for l in f.loops)/len(f.loops); w=sum(l[ul].uv.y for l in f.loops)/len(f.loops)
    return px[min(H-1,max(0,int(w*H))),min(W-1,max(0,int(u*W))),:3]
sable=[]
for f in bm.faces:
    z=max(v.co.z for v in f.verts); r,g,b=couleur(f); h,s,v=colorsys.rgb_to_hsv(r,g,b)
    if z<0.12 or any(v.co.z<-0.8 for v in f.verts) or (z<1.2 and v>0.42 and s<0.42 and r>=b):
        sable.append(f)
print('faces',len(bm.faces),'sable',len(sable))
bmesh.ops.delete(bm,geom=sable,context='FACES')
# îlots : seuls les grands morceaux de la coque restent
bm.faces.ensure_lookup_table(); vu=set(); iles=[]
for f in bm.faces:
    if f.index in vu: continue
    pile=[f]; ile=[]; vu.add(f.index)
    while pile:
        g=pile.pop(); ile.append(g)
        for e in g.edges:
            for h_ in e.link_faces:
                if h_.index not in vu: vu.add(h_.index); pile.append(h_)
    iles.append(ile)
iles.sort(key=len,reverse=True)
petits=[f for ile in iles if len(ile)<150 for f in ile]
print('îlots',len(iles),'gardés',sum(1 for i in iles if len(i)>=150),'faces retirées',len(petits))
bmesh.ops.delete(bm,geom=petits,context='FACES')
bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
bm.to_mesh(me); bm.free()
t=sum(len(p.vertices)-2 for p in me.polygons)
d=o.modifiers.new('d','DECIMATE'); d.ratio=min(1.0,but/t); d.use_collapse_triangulate=True
bpy.ops.object.modifier_apply(modifier='d')
# centre : la coque au milieu, le long de x, son bas à z=0 gardé comme repère du sable
V=np.array([v.co[:] for v in me.vertices]); cx,cy=(V[:,0].min()+V[:,0].max())/2,(V[:,1].min()+V[:,1].max())/2
me.transform(Matrix.Translation((-cx,-cy,0)))
if (V[:,1].max()-V[:,1].min())>(V[:,0].max()-V[:,0].min()): me.transform(Matrix.Rotation(math.pi/2,4,'Z'))
# taches blanches : la lumière brûlée du scan, ramenée vers la rouille sombre
L=px[:,:,:3].mean(2); sat=px[:,:,:3].max(2)-px[:,:,:3].min(2)
k=np.clip((L-0.17)/0.14,0,1)[:,:,None]  # le clair (sable resté, sel, lumière brûlée)
print('clair avant', float((L>0.3).mean()))
rouille=np.array([0.24,0.15,0.1],dtype=np.float32)
px[:,:,:3]=px[:,:,:3]*(1-k*0.85)+rouille*k*0.85+0*k
px[:,:,:3]*=0.9
print('clair après', float((px[:,:,:3].mean(2)>0.3).mean()))
im.pixels.foreach_set(px.ravel()); im.update()
im.scale(taille,taille)
for p in me.polygons: p.use_smooth=True
V=np.array([v.co[:] for v in me.vertices])
print('final tris',sum(len(p.vertices)-2 for p in me.polygons),'min',V.min(0).round(2),'max',V.max(0).round(2))
for mat in me.materials:
    b=mat.node_tree.nodes.get('Principled BSDF')
    if b: b.inputs['Roughness'].default_value=1.0; b.inputs['Metallic'].default_value=0.0
o.name='Carcasse'; me.name='Carcasse'
bpy.ops.export_scene.gltf(filepath=dst,export_format='GLB',export_image_format='WEBP',export_image_quality=80,export_yup=True,export_apply=True)
