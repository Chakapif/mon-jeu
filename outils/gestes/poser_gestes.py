#!/usr/bin/env python3
"""poser_gestes.py modele.glb sortie.glb [options] [nom=Fichier/Clip …] : pose nos gestes sur un corps humanoïde dont les os ont d'autres noms (quelques secondes).

  Sans liste : attente, marche, course, coupe, fauche, touche, mort (KayKit).
  Avec : poser_gestes.py corps.glb corps_g.glb estoc=CombatMelee/Melee_2H_Attack_Stab
  --gestes=<dossier>   d'autres gestes : <Fichier>.glb ou Rig_Medium_<Fichier>.glb, squelette humain debout, bras écartés ou en croix
  --jambe=1.2          longueur de jambe en mètres une fois dans le jeu (hanche à cheville) : règle la durée de la marche et des courses,
                       faites pour 1,08 m, sinon le pied glisse
  --ecart=8            écarte les bras de 8 degrés, pour un corps large ou en armure
  --planche=p.jpg      une photo de chaque geste à mi-course (outils/photo_modeles) ; --hauteur=2.2 : sa taille, 1,80 m sinon
  --blender            passe par Blender, pour un corps mal orienté (dans le PATH, ou BLENDER=<chemin>)
Le modèle doit avoir : bassin, torse, tête, bras, avant-bras, mains, cuisses, tibias, pieds. La liste des os reconnus s'affiche ; s'il en manque
un, rien n'est écrit. Le corps sort debout, face à +Z. Les doigts et la cape ne bougent pas seuls. Regarde toujours la planche.

Le calcul est dans outils/benkei (transposer.py, au_sol.py, gestes.py), partagé avec ce boss. Il faut numpy.
Sans squelette : outils/benkei/ossature.py. Bête à quatre pattes : copier.py, avec une table os par os. Geste à inventer : inventer.py.
"""
import os,re,subprocess,sys
from pathlib import Path
ICI=Path(__file__).resolve().parent; DEPOT=ICI.parents[1]; CALCUL=ICI.parent/'benkei'; PHOTO=ICI.parent/'photo_modeles/photo_modeles.py'
KAYKIT=DEPOT/'assets/kaykit/character-animations/gltf/Rig_Medium'
D=['attente=General/Idle_A','marche=MovementBasic/Walking_A','course=MovementBasic/Running_A','coupe=CombatMelee/Melee_1H_Attack_Chop','fauche=CombatMelee/Melee_1H_Attack_Slice_Diagonal','touche=General/Hit_A','mort=General/Death_A']
o={k:v for k,v in (a[2:].split('=',1) for a in sys.argv[1:] if re.match(r'--\w+=',a))}; a=[x for x in sys.argv[1:] if not x.startswith('--')]
if len(a)<2 or set(o)-{'gestes','ecart','planche','hauteur','jambe'} or {x for x in sys.argv[1:] if x.startswith('--') and '=' not in x}-{'--blender'}: sys.exit(__doc__)
F,S,G=os.path.abspath(a[0]),os.path.abspath(a[1]),a[2:] or D; src=os.path.abspath(os.path.expanduser(o.get('gestes',KAYKIT)))
if not F.endswith('.glb') or not os.path.isfile(F): sys.exit('pas de modèle .glb ici : '+F)
if any(not re.fullmatch(r'\w+=[\w.-]+/.+',g) for g in G): sys.exit('un geste s\'écrit nom=Fichier/Clip')
manque=[f for f in {g.split('=')[1].split('/')[0] for g in G} if not any(os.path.isfile(f'{src}/{p}{f}.glb') for p in ('','Rig_Medium_'))]
if manque: sys.exit('gestes introuvables dans '+src+' : '+', '.join(manque))
reglages=[f"ecart={float(o.get('ecart',0))}",f"jambe={float(o.get('jambe',0))}"]
if '--blender' in sys.argv:
    b=os.environ.get('BLENDER','blender'); r=subprocess.run([b,'-b','--python-exit-code','1','-P',CALCUL/'gestes.py','--',F,S,src,*G,*reglages])
    if r.returncode: sys.exit(r.returncode)
    morts=[g.split('=')[0] for g in G if re.search(r'(?i)death|mort|lie_',g)]  # couché, le corps finit dans le vide : ramené au sol
    if morts and subprocess.run([sys.executable,CALCUL/'au_sol.py',S,S,*morts]).returncode: print('ATTENTION : mort non posée au sol, regarde-la')
elif subprocess.run([sys.executable,CALCUL/'transposer.py',F,S,src,*G,*reglages]).returncode: sys.exit('pas possible sans Blender : essaie --blender')
if 'planche' in o:
    sys.path.insert(0,str(CALCUL)); from au_sol import lire
    j=lire(S)[0]; duree={x['name']:max(j['accessors'][s['input']]['max'][0] for s in x['samplers']) for x in j['animations']}; h=float(o.get('hauteur',1.8))
    sys.exit(subprocess.run([sys.executable,PHOTO,os.path.abspath(o['planche']),'--case=480x480',*[f"{S}:haut={h}:angle=45:anim={n}@{d if re.match('(?i)mort',n) else d/2:.2f}:nom={n}" for n,d in duree.items()]]).returncode)
