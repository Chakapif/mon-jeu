# inventer.py -- source.glb sortie.glb gestes.json : invente des gestes sur le squelette KayKit, par directions. sortie.glb = un nouveau « Fichier » pour gestes.py.
# gestes.json : {"Clip": {"boucle": true, "cles": [[temps, {"os": [gauche, haut, avant], …, "hips+": [dx, dy, dz], "hips@": [penché, tourné, couché en degrés]}], …]}}. Un os non cité garde sa valeur de la clé précédente.
import bpy,sys,json,math
from mathutils import Vector,Quaternion,Matrix,Euler
A=sys.argv[sys.argv.index('--')+1:]; J=json.load(open(A[2])); bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; S.render.fps=30; bpy.ops.import_scene.gltf(filepath=A[0])
a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
for t in list(a.animation_data.nla_tracks): a.animation_data.nla_tracks.remove(t)
a.animation_data.action=None
for x in list(bpy.data.actions): bpy.data.actions.remove(x)
B=a.data.bones; R={b.name:b.matrix_local.copy() for b in B}; par={b.name:b.parent.name if b.parent else None for b in B}; ordre=[]
def desc(b): ordre.append(b.name); [desc(c) for c in b.children]
[desc(b) for b in B if not b.parent]
suite={'spine':'chest','chest':'head','upperarm':'lowerarm','lowerarm':'wrist','wrist':'hand','upperleg':'lowerleg','lowerleg':'foot','foot':'toes'}
def bout(n):  # direction de l'os au repos, vers l'articulation suivante
    b,p,s=n.partition('.'); q=suite.get(b)
    return ((R[q+p+s].translation-R[n].translation) if q and q+p+s in R else R[n].to_3x3()@Vector((0,1,0))).normalized()
D0={n:bout(n) for n in ordre}; V=lambda v:Vector((v[0],-v[2],v[1])).normalized()  # gauche, haut, avant → repère de Blender, visage vers -Y
print('VUE os',ordre)
for nom,G in J.items():
    if nom[0]=='_': continue
    C=[];e={}
    for t,d in G['cles']:
        for k in d:
            if k.rstrip('+@') not in R: sys.exit(f'Error {nom} : os inconnu {k}')
        e={**e,**d}; C.append((t,dict(e)))
    n=int(round(C[-1][0]*30)); act=bpy.data.actions.new(nom); a.animation_data.action=act
    for i in range(n+1):
        t=i/30; k=max(0,max(q for q,c in enumerate(C) if c[0]<=t+1e-6)); k=min(k,len(C)-2); (t0,c0),(t1,c1)=C[k],C[k+1]; u=(t-t0)/(t1-t0); u=u*u*(3-2*u); P={}
        for b in ordre:
            m=P[par[b]]@R[par[b]].inverted()@R[b] if par[b] else R[b].copy(); av=(P[par[b]]@R[par[b]].inverted()).to_3x3() if par[b] else Matrix.Identity(3); base=m.copy()
            if b=='hips':
                p=Vector(c0.get('hips+',(0,0,0))).lerp(Vector(c1.get('hips+',(0,0,0))),u); r=Vector(c0.get('hips@',(0,0,0))).lerp(Vector(c1.get('hips@',(0,0,0))),u)
                q=Quaternion((0,0,1),math.radians(r[1]))@Quaternion((1,0,0),math.radians(r[0]))@Quaternion((0,1,0),math.radians(r[2])); m=Matrix.LocRotScale(m.translation+Vector((p[0],-p[2],p[1])),q@m.to_quaternion(),None)
            elif b in c0 or b in c1:
                f=av@D0[b]; g0=V(c0[b]) if b in c0 else f; g1=V(c1[b]) if b in c1 else f; g=g0.slerp(g1,u) if g0.angle(g1)<3.1 else g1; m=Matrix.LocRotScale(m.translation,f.rotation_difference(g)@m.to_quaternion(),None)
            P[b]=m; l=base.inverted()@m; pb=a.pose.bones[b]; pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=l.to_quaternion(); pb.keyframe_insert('rotation_quaternion',frame=i,group=b)
            if b=='hips': pb.location=l.translation; pb.keyframe_insert('location',frame=i,group=b)
    tr=a.animation_data.nla_tracks.new(); tr.name=nom; tr.strips.new(nom,0,act); a.animation_data.action=None; print('VUE inventé',nom,n+1,'images')
    for p in a.pose.bones: p.matrix_basis=Matrix()
bpy.ops.export_scene.gltf(filepath=A[1],export_format='GLB',export_animation_mode='NLA_TRACKS',export_force_sampling=True); print('VUE FAIT',A[1])
