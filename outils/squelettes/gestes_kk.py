# relève les gestes du jeu : rotation de chaque os depuis la pose T, et déplacement des hanches
import os,sys; ICI=os.path.dirname(os.path.abspath(sys.argv[0])); JEU=os.path.abspath(ICI+'/../..')+'/'; ATELIER=os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'),'')
import sys
import bpy,numpy as np,json
KK=JEU+'assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_%s.glb'
Q={'General':['Idle_A','Idle_B','Hit_A','Death_A'],'CombatMelee':['Melee_2H_Idle','Melee_1H_Attack_Chop','Melee_1H_Attack_Slice_Diagonal','Melee_2H_Attack_Chop','Melee_2H_Attack_Slice','Melee_Blocking','Melee_Block_Attack','Melee_Unarmed_Idle'],'CombatRanged':['Ranged_Bow_Aiming_Idle','Ranged_Bow_Draw','Ranged_Bow_Idle','Ranged_Magic_Raise','Ranged_Magic_Summon','Ranged_Magic_Spellcasting','Ranged_Magic_Shoot']}
S={}
for f,C in Q.items():
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=KK%f); a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    for c in C:
        act=next(x for x in bpy.data.actions if x.name==c or x.name.startswith(c+'_Rig') or x.name==c+'_'+a.name) if any(x.name==c for x in bpy.data.actions) else next(x for x in bpy.data.actions if x.name.startswith(c))
        a.animation_data_create(); [a.animation_data.nla_tracks.remove(t) for t in list(a.animation_data.nla_tracks)]; a.animation_data.action=act
        if act.slots: a.animation_data.action_slot=act.slots[0]
        r=act.frame_range
        for i in range(21):
            bpy.context.scene.frame_set(int(round(r[0]+(r[1]-r[0])*i/20))); bpy.context.view_layer.update(); W=a.matrix_world; d={}
            for b in a.pose.bones: d[b.name]=[list(x) for x in ((W@b.matrix).to_3x3().normalized()@(W@b.bone.matrix_local).to_3x3().normalized().inverted())]
            h=a.pose.bones['hips']; d['_hips']=list((W@h.head)-(W@h.bone.head_local)); d['_hz']=(W@h.bone.head_local).z; S[f'{c}:{i}']=d
    if f=='General': print({b.name:[round(x,2) for x in a.matrix_world@b.bone.head_local] for b in a.pose.bones})
json.dump(S,open(ATELIER+'brouillons/gestes.json','w')); print(len(S))
