# gestes.py -- modele.glb sortie.glb dossier_kaykit nom=Fichier/Clip … [ecart=degres] [jambe=metres] : pose nos gestes KayKit sur un humanoïde dont les os ont d'autres noms.
# Méthode de outils/recopier_gestes.gd (rotation de chaque os par rapport à son repos), plus : os reconnus par leur nom, membres réalignés sur la pose de KayKit,
# mains et pieds isolés (os de commande) rattachés au membre, sens du regard retrouvé avec les épaules.
import bpy,sys,os,re,math,numpy as np
from mathutils import Matrix,Vector,Quaternion
A=sys.argv[sys.argv.index('--')+1:]; F,S,K=A[:3]; ecart=jambe=0.0; G=[]
for a in A[3:]:
    n,v=a.split('=')
    if n=='ecart': ecart=float(v)
    elif n=='jambe': jambe=float(v)
    else: G.append((n,*v.split('/')))
M={'hips':r'hips|||pelvis','spine':r'spine|spine1\.001|spine_?01','chest':r'chest|||torso|||spine2|||spine_?03','head':r'head',
'upperarm.':r'@_arm|upper ?_?arm[._]@|@arm','lowerarm.':r'@_elbow|(fore|lower) ?_?arm[._]@|@forearm','hand.':r'@_wrist|hand[._]@|@hand',
'upperleg.':r'@_leg|(thigh|upperleg)[._]@|@upleg','lowerleg.':r'@_knee|(lower ?leg|shin|calf)[._]@|@leg','foot.':r'@_ank\w*|foot[._]@|@foot'}
def chercher(arm,cle):
    for m in (M[cle] if cle in M else M[cle[:-1]].replace('@','(?:'+{'l':'l|left','r':'r|right'}[cle[-1]]+')')).split('|||'):  # par ordre de préférence
        for b in arm.data.bones:
            n=b.name.replace('mixamorig:','').lower()
            if re.fullmatch(m,n) or re.fullmatch(m,re.sub(r'(_\d+)$','',n)): return b.name  # nom entier d'abord (spine_03), puis sans le numéro ajouté par Sketchfab
CLES=['hips','spine','chest','head']+[k+c for k in ('upperarm.','lowerarm.','hand.','upperleg.','lowerleg.','foot.') for c in 'lr']
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.render.fps=30
bpy.ops.import_scene.gltf(filepath=F); arm=max((o for o in bpy.data.objects if o.type=='ARMATURE'),key=lambda o:len(o.data.bones)); dep=list(bpy.data.objects)
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
if arm.animation_data:
    for t in list(arm.animation_data.nla_tracks): arm.animation_data.nla_tracks.remove(t)
C={k:chercher(arm,k) for k in CLES}; print('VUE os',{k:v for k,v in C.items()}); manque=[k for k,v in C.items() if not v and k not in('spine',)]
if manque: sys.exit('Error os introuvables '+str(manque))
bpy.context.view_layer.objects.active=arm; arm.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); E=arm.data.edit_bones
def sous(b,p):
    while b:
        if b.name==p: return True
        b=b.parent
for a,b in [(x+c,y+c) for x,y in (('hand.','lowerarm.'),('foot.','lowerleg.')) for c in 'lr']+[('head','chest')]:
    if not sous(E[C[a]],C[b]): E[C[a]].use_connect=False; E[C[a]].parent=E[C[b]]; print('VUE rattaché',C[a],'->',C[b])
for b in E:
    if re.match(r'(spear|sword|weapon|axe|mace|shield)',b.name.lower()) and not sous(b,C['hand.r']) and not sous(b,C['hand.l']): b.use_connect=False; b.parent=E[C['hand.r']]; print('VUE arme rattachée',b.name)
bpy.ops.object.mode_set(mode='OBJECT')
for p in arm.pose.bones: p.matrix_basis=Matrix(); p.rotation_mode='QUATERNION'
def importer(f):
    av=set(bpy.data.objects); aa=set(bpy.data.actions); bpy.ops.import_scene.gltf(filepath=next(x for x in (f'{K}/{f}.glb',f'{K}/Rig_Medium_{f}.glb') if os.path.isfile(x))); n=[o for o in bpy.data.objects if o not in av]; s=next(o for o in n if o.type=='ARMATURE'); s.animation_data_create()
    for t in list(s.animation_data.nla_tracks): s.animation_data.nla_tracks.remove(t)
    return s,{re.sub(r'(_Armature|_Rig_\w+|\.\d+)$','',a.name):a for a in bpy.data.actions if a not in aa}
src={f:importer(f) for f in {g[1] for g in G}}; bpy.context.view_layer.update()
def rot(m): return m.to_3x3().normalized().to_quaternion()
p0=lambda k:arm.matrix_world@arm.data.bones[C[k]].head_local
hau=(p0('head')-p0('hips')).normalized()+(p0('hips')-(p0('foot.l')+p0('foot.r'))/2).normalized(); gau=(p0('upperarm.l')-p0('upperarm.r')).normalized(); hau.normalize(); dev=gau.cross(hau).normalized()  # gauche, avant, haut du modèle
O=np.array([gau,-dev,hau]); O=np.where(np.abs(O)==np.abs(O).max(1,keepdims=True),np.sign(O),0)  # au quart de tour près
if abs(np.linalg.det(O)-1)>.01: sys.exit('Error orientation illisible '+str(O))
haut=arm
while haut.parent: haut=haut.parent
haut.matrix_world=Matrix(O.tolist()).to_4x4()@haut.matrix_world; bpy.context.view_layer.update(); print('VUE redressé',O.astype(int).tolist())
W=arm.matrix_world.copy(); Wi=W.inverted(); Wq=rot(W); R={b.name:b.matrix_local.copy() for b in arm.data.bones}; T=lambda k:W@R[C[k]].translation
s0=next(iter(src.values()))[0]; CS={k:chercher(s0,k) for k in CLES}; print('VUE os de la source',CS)  # la source peut être KayKit ou un autre squelette humain
if [k for k in CLES if k!='spine' and not CS[k]]: sys.exit('Error os de la source introuvables')
r0={k:s0.matrix_world@s0.data.bones[v].matrix_local for k,v in CS.items() if v}; U=lambda k:r0[k].translation
g1=T('upperarm.l')-T('upperarm.r'); g0=U('upperarm.l')-U('upperarm.r'); Y=Quaternion((0,0,1),math.atan2(g1.y,g1.x)-math.atan2(g0.y,g0.x)); print('VUE regard, tour de',round(math.degrees(Y.angle),1))
k=T('hips').z/U('hips').z if T('foot.l').z>-.2*abs(T('hips').z) else 1; sol=min(T('foot.l').z,T('foot.r').z); k=(T('hips').z-sol)/(U('hips').z-U('foot.l').z); print('VUE rapport de taille',round(k,3))
QA={}
for c in 'lr':
    for a,b in (('upperarm.','lowerarm.'),('lowerarm.','hand.'),('upperleg.','lowerleg.'),('lowerleg.','foot.')):
        d1=(T(b+c)-T(a+c)).normalized(); d0=(Y@(U(b+c)-U(a+c))).normalized()
        if a=='upperarm.' and ecart: pass
        QA[a+c]=d1.rotation_difference(d0)
    QA['hand.'+c]=QA['lowerarm.'+c]
jb=sum((T(b)-T(a)).length for a,b in (('upperleg.l','lowerleg.l'),('lowerleg.l','foot.l'))); print('VUE jambe, hanche à cheville, dans le fichier',round(jb,3))
inv={v:q for q,v in C.items() if v}; ordre=[]
def desc(b): ordre.append(b.name); [desc(x) for x in b.children]
[desc(b) for b in arm.data.bones if not b.parent]
arm.animation_data_create(); par={b.name:b.parent.name if b.parent else None for b in arm.data.bones}; loc={n:(R[par[n]].inverted()@R[n] if par[n] else R[n]) for n in ordre}; avant=Vector((0,-1,0)); face=Y@avant
for nom,fi,clip in G:
    s,ac=src[fi]; a=ac.get(clip)
    if not a: print('Error geste introuvable',clip,list(ac)[:40]); continue
    s.animation_data.action=a
    if hasattr(a,'slots') and a.slots: s.animation_data.action_slot=a.slots[0]
    al=jambe/1.08 if jambe and ('Running' in clip or 'Walking' in clip) else 1  # une course réglée pour une jambe de 1,08 m glisse sur une autre
    d,f=a.frame_range; act=bpy.data.actions.new(nom); arm.animation_data.action=act; bas=1e9
    for i in range(int(round(f-d))+1):
        sc.frame_set(int(round(d))+i); P={}
        for n in ordre:
            m=P[par[n]]@loc[n] if par[n] else loc[n].copy(); q=inv.get(n)
            if q and CS.get(q):
                sw=s.matrix_world@s.pose.bones[CS[q]].matrix; D=Y@(rot(sw)@rot(r0[q]).inverted())@Y.inverted()
                if q[:-1]=='upperarm.' and ecart: D=Quaternion(face,math.radians(ecart)*(1 if q[-1]=='r' else -1))@D
                t=(D@QA.get(q,Quaternion()))@(Wq@rot(R[n])); pos=m.translation.copy()
                if q=='hips': pos=Wi@(T('hips')+Y@(sw.translation-r0[q].translation)*k)
                m=Matrix.LocRotScale(pos,Wq.inverted()@t,m.to_scale())
                b=(P[par[n]]@loc[n] if par[n] else loc[n]).inverted()@m; pb=arm.pose.bones[n]; pb.rotation_quaternion=b.to_quaternion(); pb.keyframe_insert('rotation_quaternion',frame=i*al,group=n)
                if q=='hips': pb.location=b.translation; pb.keyframe_insert('location',frame=i*al,group=n)
            P[n]=m
        bas=min(bas,*[(W@P[C['foot.'+c]].translation).z for c in 'lr'])
    print('VUE geste',nom,clip,'images',i+1,'pied au plus bas',round((bas-sol)/k,3)); tr=arm.animation_data.nla_tracks.new(); tr.name=nom; tr.strips.new(nom,0,act); arm.animation_data.action=None
    for p in arm.pose.bones: p.matrix_basis=Matrix()
for o in list(bpy.data.objects):
    if o not in dep: bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    if a.name not in [g[0] for g in G]: bpy.data.actions.remove(a)
bpy.ops.export_scene.gltf(filepath=S,export_format='GLB',export_animation_mode='NLA_TRACKS',export_force_sampling=True,export_image_format='AUTO',export_optimize_animation_size=True); print('VUE FAIT',S,flush=True)
