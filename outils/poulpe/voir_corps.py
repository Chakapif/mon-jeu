# voir_corps.py : remonte le GLB du corps et ses huit bras comme le jeu, et photographie : repos, bec ouvert, avaler, mort
import json; from monstre import *
D=B+'rendus/'; I=json.load(open(D+'corps_poulpe.json')); BL=lambda p:Vector((p[0],-p[2],p[1])); scene(620,560,14); S=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=D+'corps_poulpe.glb'); ar=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]; actes=list(bpy.data.actions); S.render.fps=30; print('gestes',[a.name for a in actes],[b.name for b in ar.data.bones])
for r in I['racines']:
    a=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=B+'bras/bras_vivant.glb'); y=BL(r['vers']); w=BL(r['ventre']); x=(-w).cross(y); M=Matrix((x,-w,y)).transposed().to_4x4(); M.translation=BL(r['ou'])
    neufs=[o for o in bpy.data.objects if o not in a]; n_=I['racines'].index(r)
    for o in neufs:
        if o.type=='ARMATURE':
            ac=[x for x in bpy.data.actions if x.name.startswith(f'Idle_{n_}')][0]; o.animation_data_create(); [setattr(k,'mute',True) for k in o.animation_data.nla_tracks]; o.animation_data.action=ac; o.animation_data.action_slot=ac.slots[0]
        if o.parent is None: o.matrix_world=M@o.matrix_world
lumieres(2.4); bpy.ops.mesh.primitive_cylinder_add(radius=.28,depth=1.8,location=(-9,-9,-4))  # 1,80 m
def pose(nom,t):
    ac=[a for a in actes if a.name.startswith(nom)][0]; ar.animation_data_create(); [setattr(k,'mute',True) for k in ar.animation_data.nla_tracks]; ar.animation_data.action=ac
    if getattr(ac,'slots',None): ar.animation_data.action_slot=ac.slots[0]
    S.frame_set(int(t*S.render.fps))
ax=BL(I['charniere'])
def ouvre(deg):
    from mathutils import Quaternion as Qn
    for n,s in (('bec_haut',-1),('bec_bas',1)): q=ar.pose.bones[n]; M=ar.data.bones[n].matrix_local.to_3x3(); q.rotation_mode='QUATERNION'; q.rotation_quaternion=(M.inverted()@Qn(ax,math.radians(s*deg)).to_matrix()@M).to_quaternion()
bec=BL(I['bec']); vues=[('repos',('Flying_Idle',.5,0),(20,-35,0),(-1.2,0,-1),44),('face',('Flying_Idle',.5,28),(1,-30,1),(0,0,1),44),('bec',('Flying_Idle',.5,30),tuple(bec+Vector((3,-11,1))),tuple(bec),44),('avaler',('HitReact',.2,30),(17,-26,4),(0,0,1),44),('cri',('Headbutt',.95,34),(20,-32,2),(0,0,1),44),('blessure',('Blessure',.14,8),(20,-35,0),(0,0,0),44),('mort',('Death',3.1,18),(20,-35,0),(0,0,0),44)]
import subprocess
for n,(g,t,o),c,v,fo in vues: pose(g,t); ouvre(o); bpy.context.view_layer.update(); camera(c,v,fo); photo(D+f'corps_{n}.png')
from PIL import Image as PI
P=PI.new('RGB',(1860,1680)); [P.paste(PI.open(D+f'corps_{n[0]}.png').convert('RGB'),(i%3*620,i//3*560)) for i,n in enumerate(vues)]; P.save(D+'corps_planche.jpg',quality=86); print('PLANCHE',flush=True)
