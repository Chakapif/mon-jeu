# copier.py -- modele.glb sortie.glb source.glb table.json geste=Clip … : recopie les gestes d'une bête sur une autre. Deux bêtes debout au repos, tournées du même côté.
# table.json : {"racine": [os_modele, os_source], "os": {os_modele: os_source}, "sol": [os_modele, os_source], "teinte": [r,v,b]}. Rotation de chaque os par rapport à son repos, comme gestes.py.
import bpy,sys,json,re
from mathutils import Matrix,Quaternion,Vector
A=sys.argv[sys.argv.index('--')+1:]; F,S,Z,TB=A[:4]; G=[a.split('=') for a in A[4:]]; T=json.load(open(TB))
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.render.fps=30
bpy.ops.import_scene.gltf(filepath=F); dep=list(bpy.data.objects); arm=max((o for o in dep if o.type=='ARMATURE'),key=lambda o:len(o.data.bones))
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
if arm.animation_data:
    for t in list(arm.animation_data.nla_tracks): arm.animation_data.nla_tracks.remove(t)
for p in arm.pose.bones: p.matrix_basis=Matrix(); p.rotation_mode='QUATERNION'
bpy.ops.import_scene.gltf(filepath=Z); s=next(o for o in bpy.data.objects if o.type=='ARMATURE' and o not in dep); s.animation_data_create()
for t in list(s.animation_data.nla_tracks): s.animation_data.nla_tracks.remove(t)
AC=list(bpy.data.actions)
if T.get('redresse'):  # la pose de repos de Blender peut être basculée par rapport à la pose affichée
    haut=arm
    while haut.parent: haut=haut.parent
    import math; from mathutils import Euler; bpy.context.view_layer.update(); haut.matrix_world=Euler([math.radians(x) for x in T['redresse']]).to_matrix().to_4x4()@haut.matrix_world
bpy.context.view_layer.update()
rot=lambda m:m.to_3x3().normalized().to_quaternion(); W=arm.matrix_world.copy(); Wi=W.inverted(); Wq=rot(W); R={b.name:b.matrix_local.copy() for b in arm.data.bones}; r0={b.name:s.matrix_world@b.matrix_local for b in s.data.bones}
nom=lambda k:next(n for n in R if n==k or n.startswith(k+'_')); M={nom(a):b for a,b in T['os'].items()}; ra,rs=nom(T['racine'][0]),T['racine'][1]; M[ra]=rs
z=lambda o,m:(o@m).translation.z; a,b=T['sol']; k=((W@R[ra]).translation.z-(W@R[nom(a)]).translation.z)/(r0[rs].translation.z-r0[b].translation.z); print('VUE rapport de taille',round(k,3))
ordre=[]
def desc(x): ordre.append(x.name); [desc(c) for c in x.children]
[desc(x) for x in arm.data.bones if not x.parent]
par={x.name:x.parent.name if x.parent else None for x in arm.data.bones}; loc={n:(R[par[n]].inverted()@R[n] if par[n] else R[n]) for n in ordre}; arm.animation_data_create()
for g,clip in G:
    ac=next((x for x in AC if x.name==clip),None) or next((x for x in AC if re.match(re.escape(clip)+r'(_|\.|$)',x.name) and not re.match(re.escape(clip)+r'_[A-Z0-9]',x.name.replace('_AnimalArmature',''))),None)
    if not ac: print('Error geste introuvable',clip,[x.name for x in AC][:30]); continue
    s.animation_data.action=ac
    if ac.slots: s.animation_data.action_slot=ac.slots[0]
    d,f=ac.frame_range; act=bpy.data.actions.new(g); arm.animation_data.action=act; bas=9
    for i in range(int(round(f-d))+1):
        sc.frame_set(int(round(d))+i); P={}
        for n in ordre:
            base=P[par[n]]@loc[n] if par[n] else loc[n]; m=base.copy(); q=M.get(n)
            if q:
                sw=s.matrix_world@s.pose.bones[q].matrix; t=rot(sw)@rot(r0[q]).inverted()@Wq@rot(R[n]); pos=m.translation.copy()
                if n==ra: pos=Wi@((W@R[ra]).translation+(sw.translation-r0[q].translation)*k)
                m=Matrix.LocRotScale(pos,Wq.inverted()@t,m.to_scale()); bb=base.inverted()@m; pb=arm.pose.bones[n]; pb.rotation_quaternion=bb.to_quaternion(); pb.keyframe_insert('rotation_quaternion',frame=i,group=n)
                if n==ra: pb.location=bb.translation; pb.keyframe_insert('location',frame=i,group=n)
            P[n]=m
        bas=min(bas,(W@P[nom(a)]).translation.z-(W@R[nom(a)]).translation.z)
    print('VUE geste',g,ac.name,'images',i+1,'sabot au plus bas',round(bas,3)); tr=arm.animation_data.nla_tracks.new(); tr.name=g; tr.strips.new(g,0,act); arm.animation_data.action=None
    for p in arm.pose.bones: p.matrix_basis=Matrix()
for o in list(bpy.data.objects):
    if o not in dep or o.name.startswith('Icosphere') or o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
for x in list(bpy.data.actions):
    if x.name not in [g[0] for g in G]: bpy.data.actions.remove(x)
if T.get('teinte'):  # robe : l'image d'origine multipliée par une couleur
    for m in bpy.data.materials:
        p=m.node_tree and m.node_tree.nodes.get('Principled BSDF')
        if not p: continue
        c=p.inputs['Base Color']
        if not c.links: continue
        im=next((n.image for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and any(l.to_socket==c for o in n.outputs for l in o.links)),None)
        if im:
            import numpy as np
            X=np.empty(len(im.pixels),'f'); im.pixels.foreach_get(X); X=X.reshape(-1,4); X[:,:3]*=np.array(T['teinte'],'f'); im.pixels.foreach_set(X.ravel()); im.update(); im.pack(); print('VUE teinte',m.name,im.name)
bpy.ops.export_scene.gltf(filepath=S,export_format='GLB',export_animation_mode='NLA_TRACKS',export_force_sampling=True,export_image_format='WEBP'); print('VUE FAIT',S,flush=True)
