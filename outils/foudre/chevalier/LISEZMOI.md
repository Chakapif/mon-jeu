# Le chevalier sans tête : refaire son corps

`assets/boss_final/foudre/chevalier.glb` sort d'ici. Il faut Blender en module Python (`bpy`) et `numpy`.

    python3 squelette.py fendu.glb brut.glb
    python3 transposer.py brut.glb chevalier.glb <gestes> garde=Skeleton_Warrior/2H_Melee_Idle \
        course=Skeleton_Warrior/Running_C plongeon=Nouveaux/Coup_Plongeant coupe=Skeleton_Warrior/2H_Melee_Attack_Chop \
        appel=Skeleton_Warrior/Spellcast_Raise releve=Skeleton_Warrior/Lie_StandUp jambe=1.3
    python3 attente.py chevalier.glb
    python3 planche.py chevalier.glb planche.jpg attente@1 coupe@.8 a_terre@1

| Fichier | Ce qu'il fait |
|---|---|
| `squelette.py` | allège l'armure, pose les os, dit quelle pièce suit quel os, ajoute les brins de foudre |
| `transposer.py`, `au_sol.py` | mettent des gestes KayKit sur ces os ; l'épée suit l'arme du geste |
| `attente.py` | la pose d'origine qui respire, « à terre », et la course calmée |
| `planche.py` | une planche pour vérifier les gestes d'un coup d'œil |

- `fendu.glb` : le « Stone Knight » de MZAK3D, sans son socle, coupé en blocs. Il n'est pas au dépôt.
- `<gestes>` : les gestes réalistes de Mesh2Motion (CC0) sur le squelette de KayKit, un fichier par groupe.
- Dans le fichier de l'auteur, « left_arm » est le bras à gauche de l'image : son bras droit.
