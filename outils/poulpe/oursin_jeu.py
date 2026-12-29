# oursin_jeu.py : l'oursin n° 1 de la galerie (« Épines fines »), allégé, prêt pour boss_final/eau/oursins.gd. Sort : rendus/oursin.glb
import sys; sys.argv=sys.argv[:1]; from oursin import *
from PIL import Image as PI
D=B+'rendus/'; T=1024; scene(700,620,16); S=bpy.context.scene; S.render.bake.margin=8
if not os.path.exists(B+'sources/88c91a3b/im0.jpeg') and not os.path.exists(B+'sources/88c91a3b/im0.png'):
    g=Glb(B+'sources/88c91a3b/modele.glb'); i=g.j['images'][0]; w=g.j['bufferViews'][i['bufferView']]; open(B+'sources/88c91a3b/im0.'+i['mimeType'].split('/')[1],'wb').write(g.b[w.get('byteOffset',0):w.get('byteOffset',0)+w['byteLength']])
import oursin as O
if os.path.exists(B+'sources/88c91a3b/lu.npz'): z=np.load(B+'sources/88c91a3b/lu.npz'); O.lire=lambda k: (z['q'].astype(float),z['f'].astype(np.int64),z['U']/65535.)
# Les mêmes tirages que l'image choisie ; seules les épines ont moins de facettes
vrai=O.epines; O.epines=lambda nom,P,D_,L,R,mat,rng,cotes=7,etages=9,courbe=.12,bague=0.: vrai(nom,P,D_,L,R*(1.12 if nom=='longues' else 1.5),mat,rng,cotes=4 if nom=='longues' else 3,etages=5 if nom=='longues' else 1,courbe=courbe)
O.oursin1(); haut,lo,co=[bpy.data.objects[n] for n in ('coque','longues','courtes')]
def seul(*o): bpy.ops.object.select_all(action='DESELECT'); [x.select_set(True) for x in o]; bpy.context.view_layer.objects.active=o[0]
seul(haut); bpy.ops.object.modifier_apply(modifier='d'); bas=haut.copy(); bas.data=haut.data.copy(); bas.name='Coque'; S.collection.objects.link(bas); seul(bas); d=bas.modifiers.new('d','DECIMATE'); d.ratio=4000/len(bas.data.polygons); bpy.ops.object.modifier_apply(modifier='d'); bpy.ops.object.shade_smooth()
while bas.data.uv_layers: bas.data.uv_layers.remove(bas.data.uv_layers[0])
bas.data.uv_layers.new(name='UV'); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.006); bpy.ops.object.mode_set(mode='OBJECT')
def cuire(genre,nom,couleur):
    i=bpy.data.images.new(nom,T,T); i.colorspace_settings.name='sRGB' if couleur else 'Non-Color'; x=bpy.data.materials.new('cuisson'); x.use_nodes=True; n=x.node_tree.nodes.new('ShaderNodeTexImage'); n.image=i; x.node_tree.nodes.active=n; bas.data.materials.clear(); bas.data.materials.append(x); seul(bas); haut.select_set(True); [setattr(o,'hide_render',o not in (haut,bas)) for o in S.objects if o.type=='MESH']
    bpy.ops.object.bake(type=genre,pass_filter={'COLOR'} if genre=='DIFFUSE' else set(),use_selected_to_active=True,cage_extrusion=.03,max_ray_distance=.08,margin=8,use_clear=True); p=D+f'oursin_{nom}.png'; i.filepath_raw=p; i.file_format='PNG'; i.save(); j=bpy.data.images.load(p); j.colorspace_settings.name=i.colorspace_settings.name; return j
alb,nor=cuire('DIFFUSE','couleur',True),cuire('NORMAL','relief',False)
def matiere(nom,rug,**im):
    m=bpy.data.materials.new(nom); m.use_nodes=True; N=m.node_tree; P=N.nodes['Principled BSDF']; P.inputs['Roughness'].default_value=rug
    for k,i in im.items():
        t=N.nodes.new('ShaderNodeTexImage'); t.image=i
        if k=='relief': q=N.nodes.new('ShaderNodeNormalMap'); N.links.new(t.outputs[0],q.inputs['Color']); N.links.new(q.outputs[0],P.inputs['Normal'])
        else: N.links.new(t.outputs[0],P.inputs[dict(couleur='Base Color',lueur='Emission Color')[k]])
    if 'lueur' in im: P.inputs['Emission Strength'].default_value=2.
    return m
bas.data.materials.clear(); bas.data.materials.append(matiere('coque',.55,couleur=alb,relief=nor))
# Une bande de couleurs : le long de l'épine d'un côté, seize éclats différents de l'autre
x=np.linspace(0,1,128); sr=lambda c:np.where(c<.0031308,12.92*c,1.055*np.clip(c,0,None)**(1/2.4)-.055); base=np.array([.010,.006,.012])[None]*(1-np.clip(x/.8,0,1))[:,None]+np.array([.05,.035,.055])[None]*np.clip(x/.8,0,1)[:,None]; q=np.clip((x-.80)/.2,0,1); q=q*q*(3-2*q); eclat=np.linspace(.25,1,16)
def bande(a,nom): PI.fromarray((np.clip(sr(a),0,1)*255).astype(np.uint8)).save(D+nom); return bpy.data.images.load(D+nom)
bb=bande(np.repeat(base[None],16,0),'oursin_epine.png'); bl=bande(q[None,:,None]*eclat[:,None,None]*np.array([.35,.85,1.])[None,None],'oursin_lueur.png')
me=matiere('epine',.32,couleur=bb,lueur=bl); mk=matiere('courte',.4,couleur=bb)
for o,m in ((lo,me),(co,mk)):
    n=len(o.data.vertices); h=np.empty(n,np.float32); g=np.empty(n,np.float32); o.data.attributes['h'].data.foreach_get('value',h); o.data.attributes['g'].data.foreach_get('value',g); k=np.empty(len(o.data.loops),np.int32); o.data.loops.foreach_get('vertex_index',k); l=o.data.uv_layers.new(name='UV'); l.data.foreach_set('uv',np.stack((np.clip(h[k],.004,.996),(np.floor(g[k]*15.99)+.5)/16),1).astype(np.float32).ravel()); o.data.materials.clear(); o.data.materials.append(m); [o.data.attributes.remove(o.data.attributes[a]) for a in ('h','g')]
lo.name='Epines'; co.name='Duvet'; garde=(bas,lo,co); bpy.data.objects.remove(haut); [setattr(o,'hide_render',False) for o in garde]; pts=np.vstack([np.array([v.co[:] for v in o.data.vertices]) for o in garde]); print('rayon',np.linalg.norm(pts,axis=1).max().round(2),'triangles',[len(o.data.polygons) for o in garde])
seul(*garde); s_=D+'oursin.glb'; bpy.ops.export_scene.gltf(filepath=s_,export_format='GLB',use_selection=True,export_image_format='AUTO',export_animations=False,export_tangents=False,export_yup=True); print('PHOTO',s_,round(os.path.getsize(s_)/1e6,1),'Mo',flush=True)
lumieres(1.9); bpy.ops.mesh.primitive_cylinder_add(radius=.28,depth=1.8,location=(-2.6,-.2,-.55)); camera((-.5,-9.6,1.1),(-.7,0,-.1),50); photo(D+'oursin_jeu.png'); PI.open(D+'oursin_jeu.png').convert('RGB').save(D+'oursin_jeu.jpg',quality=88)
