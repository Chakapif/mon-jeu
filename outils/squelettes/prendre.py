"""Prend les treize modèles de départ (CC-BY 4.0, auteurs dans
assets/creatures/squelettes/License.txt) dans Objaverse, où des copies sont publiées par
l'Allen Institute for AI :  python3 -I outils/squelettes/prendre.py <atelier>"""
import os, subprocess, sys

MODELES = [
    ("000-083", "b8e05af2837d483190d196928b2bd9dc"),  # Skeleton, soidev
    ("000-097", "bb2ebca80471423a93a60a6552928abe"),  # ZOMBIE CORPSE, Colin.Greenall
    ("000-010", "a3f7b44275cf4c489ad62c535268ac16"),  # Skeleton Lord, bumstrum
    ("000-022", "b2e39de76b834d978adee5716aec814d"),  # Cursed Undead Soldier Rig, SuperKapoo913
    ("000-113", "5bcdf7ef7522419aac7c54ca168c496b"),  # Old Armor (Tier_01), Vahil
    ("000-086", "297c2536534c4045aa0be028d10d39d4"),  # Viking lamellar armor, nordwar
    ("000-095", "cc2eeb3748ca486a8a97b4a55fba5658"),  # Viking Helmet, Chuwakcz
    ("000-144", "0ecae4d93e5a4de297b62f9fcb7a127b"),  # Simple Medieval Helmet, Marcin.Kwiatkowski
    ("000-049", "fdf47dbe870946fcbb7fd78de02946b4"),  # Old Viking Sword, nuff3
    ("000-046", "cb8b22f34fa041dfbacf54af99cec8e5"),  # Viking Axe, TomHanssens1
    ("000-076", "2b6ae51fbc5e4349a47c63f9f0497fae"),  # Old viking wooden shield, rakutin
    ("000-107", "4909c74fb03645ac99ca11ddfd036c2a"),  # Medieval Bow (Game Model), makivic
    ("000-124", "c37ece27d1c04aa68f45b813e7a2e04e"),  # Quiver and Arrows, gabdore
]
for dossier, nom in MODELES:
    ici = os.path.join(sys.argv[1], 'sources', nom[:8])
    os.makedirs(ici, exist_ok=True)
    if not os.path.exists(ici + '/modele.glb'):
        subprocess.run(['curl', '-fsSL', '-m', '300', '--retry', '3', '-o', ici + '/modele.glb',
            f'https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/{dossier}/{nom}.glb'], check=True)
    print(nom, os.path.getsize(ici + '/modele.glb') // 1024, 'Ko')
