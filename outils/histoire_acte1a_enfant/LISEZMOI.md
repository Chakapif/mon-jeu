# L'enfant du village vide (quête 3)

`assets/habitants/enfant.glb` sort d'ici. Provisoire : « Young Medieval Boy [MESHY] » d'Ethan C (CC-BY 4.0), dans `$BANQUE/98a65f318b2c7578/young_medieval_boy_meshy.zip`. Debout bras écartés, sans os.

    unzip young_medieval_boy_meshy.zip -d src
    python3 outils/benkei/ossature.py -- src/scene.gltf rig.glb outils/histoire_acte1a_enfant/mesures_enfant.json
    python3 outils/gestes/poser_gestes.py rig.glb enfant.glb attente=General/Idle_A marche=MovementBasic/Walking_A \
        course=MovementBasic/Running_A peur=MovementAdvanced/Crouching assis=Simulation/Sit_Floor_Idle \
        --jambe=0.6 --gestes=<dossier des Rig_Medium_*.glb de assets/kaykit/character-animations/gltf/Rig_Medium>
    python3 outils/histoire_acte1a_enfant/apercu.py -- enfant.glb apercu   # une image par geste, sans carte graphique

`mesures_enfant.json` : ses articulations en parts de sa hauteur (1,33 m, un enfant de neuf ans), bras à l'horizontale.
Il n'y a pas de geste « avoir peur » chez KayKit : « peur » est l'accroupi (Crouching). Les gestes de chaque état sont dans `data/essai/histoire/acte1a.json`, `village.enfant.gestes`.

Ses pas : `python3 outils/histoire_acte1a_enfant/pas.py enfant.glb marche course` donne, pour chaque geste, la vitesse au sol où le pied posé glisse le moins (marche 3,9 m/s, glisse 27 % : à l'appui, le talon avance encore un peu ; course 4,3 m/s, glisse 13 %). En jeu, l'enfant marche sous 3,6 m/s et court au-dessus, joué à son allure vraie divisée par celle-ci : à 8,6 m/s, la course passe à 2 fois sa vitesse (`village.enfant.allures`, test `test_histoire_enfant_pas.gd`, qui mesure le pied posé en jeu et essaie d'autres valeurs).
