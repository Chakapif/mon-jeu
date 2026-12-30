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

Ses pas : `python3 outils/histoire_acte1a_enfant/pas.py enfant.glb marche course` donne une première vitesse au sol par geste, celle où le pied posé glisse le moins dans le fichier (marche 3,9 m/s ; course 4,3 m/s). Le réglage se fait en jeu : `test_histoire_enfant_pas.gd` lit les os de l'enfant au ralenti et mesure la vitesse du pied posé, pour la valeur réglée et pour ses voisines. Mesuré (033601), le héros à 1,8 puis 8,6 m/s :

| geste | vitesse au sol | joué à | pied posé |
|---|---|---|---|
| marche | 3,0 / **3,9** / 4,8 m/s | x0,60 / **x0,46** / x0,40 | 0,54 / **0,44** / 0,59 m/s |
| course | 4,3 / 5,2 / **6,1** / 7,0 m/s | x2,00 / x1,65 / **x1,41** / x1,23 | 3,15 / 1,39 / **0,92** / 1,34 m/s |

En jeu, l'enfant marche sous 3,6 m/s et court au-dessus, joué à son allure vraie divisée par la vitesse au sol du geste (`village.enfant.allures`). À 8,6 m/s, son pied posé glisse de 0,9 m/s (11 %). La marche glisse de 24 % : à l'appui, le talon de ce geste avance encore un peu.
