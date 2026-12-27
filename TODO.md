# À faire

Les questions de game design sont dans les [issues](https://github.com/Chakapif/mon-jeu/issues), les grands chantiers dans la [feuille de route](./ROADMAP.md). Ici, les tâches qui restent.

## À essayer en jouant

Testé sans fenêtre ; à juger à l'œil, à l'oreille et à la main.

- [ ] Combat : gestes, lisibilité des coups, difficulté, esquive des tirs
- [ ] Cible au clic droit : facile à prendre sur un squelette qui bouge ?
- [ ] Arc et arbalète (`1` et tir automatique, 40 m), carte d'essai : tenue des armes, visée, portée (issue #157)
- [ ] Rachat chez les marchands (carte d'essai) : largeur de la fenêtre, lisibilité
- [ ] Butin, sac et marchand : lisibilité, prix, gains
- [ ] Vitesse doublée, sur la carte d'essai : trop rapide ? (issue #2)
- [ ] Carte d'essai : cibler avec Tab (et Maj+Tab), facile à prendre en main ?
- [ ] Carte d'essai : 3000 de mana et sa remontée, trop ou pas assez ? (#7)
- [ ] Carte d'essai : hache et récolte de bois, chute de l'arbre, fumée et sons
- [ ] Carte d'essai : vagues (`Entrée`, puis `/vague`), difficulté et fluidité
- [ ] Carte d'essai : coups au corps à corps, portées, incantations et recharges : agréable à jouer ?
- [ ] Carte d'essai : mort du héros et squelettes qui volent en morceaux
- [ ] Carte d'essai : Cethiel (griffes, étourdissement, reste-t-il au sol sans se coincer ?)
- [ ] Qualité des objets sur le profil et dans le sac : lisible ?
- [ ] Carte d'essai : abords du château dégagés, assez de place ?
- [ ] Dragon volant : battements d'ailes sans pause
- [ ] Caméra, arbres qui s'effacent et marche avec Maj, sur les deux cartes
- [ ] Squelettes en groupe : allure quand ils se traversent (#146)
- [ ] Sons : niveau de la musique face aux bruitages, rythme des pas, points de boucle
- [ ] Interface : place, taille et couleurs des barres, boutons, panneaux et cartes
- [ ] Squelettes : plus de demi-tour en pente ni de blocage contre un tronc (issue #70)
- [ ] Fluidité : nombre d'images par seconde sur la machine de jeu
- [ ] Gorge de la rivière adoucie (issue #34)

### Arrivés ensuite

- [ ] Carte d'essai : les squelettes restent à 25 m au moins de l'escalier des îles (#208) : la montée est-elle tranquille ?

- [ ] Carte d'essai : `2` lève le bouclier 2 s (10 de mana, recharge 5 s) ; le mur de feu passe à travers (#210)

- [ ] Carte d'essai : diriger la descente après le vol de combat, jusqu'au sol (#206)

- [ ] Carte d'essai : 1000 PV et 1000 de mana, +100 par niveau, dégâts +10 % par niveau ; l'arme frappe seule toutes les secondes (50) ; la mort ramène au niveau 1 ; combats de boss d'environ 2 minutes (#201)

- [ ] Carte d'essai : un monstre garde chaque île (ogre, yéti, élémentaire, géant) ; le battre ouvre le pont suivant (#211) : environ 10 s par combat, assez clair ?

- [ ] Carte d'essai : Cethiel crache 5 météorites : zones rouges de 3 m, 5 s pour s'écarter, mortelles

- [ ] Carte d'essai : la mort coûte aussi tout l'équipement, porté et dans le sac ; or, potions et quêtes sont gardés

- [ ] Boss : le souffle porte à 22 m au lieu de 14, et on n'est touché que dans la zone dessinée ; la charge est revue

- [ ] Carte d'essai : barre de 6 objets au-dessus des sorts, à remplir depuis le sac, `Alt` + `1` à `6`

- [ ] Carte d'essai : rachat des 12 derniers objets vendus chez le marchand (#185)

- [ ] Carte d'essai : plus rien d'invisible ne bloque : troncs, petits objets, pentes

- [ ] Carte d'essai : trois cascades tombent des îles (#135) : rendu et fluidité

- [ ] Carte d'essai : `F1` ouvre un interrupteur par système, des outils d'essai et trois mannequins au départ (#187)

- [ ] Animations du héros et des squelettes (fondus, course sans glisse, coup en courant), sur les deux cartes (#181)

- [ ] Sensation d'impact (arrêt bref, secousse, traînée, éclat, recul), sur les deux cartes

- [ ] Carte d'essai : arc et arbalète, tirs à 40 m (#183, issue #157) : tenue de l'arme, visée, portée

## Carte de jeu (Chakapif)

Décisions dans la [feuille de route](./ROADMAP.md).

- [ ] Courbe d'expérience (`scripts/bdd/data/niveaux.json`, #47)
- [ ] Récompenses, textes et destinations de Maëlle (#62)
- [ ] Prix et proportions du butin (#9, #10)
- [ ] Règles définitives du combat (#90)
- [ ] Combat automatique, esquive, souffle (#90), et améliorations tous les 10 niveaux (#47, #62) : branche `chantier-carte-de-jeu`
- [ ] Allumer les mécanismes sur la carte de jeu (#130)

## Carte d'essai et mécaniques communes (`@jalcim`)

- [ ] Collisions du château ajustées aux murs (#86)
- [ ] Tout perdre à la mort (#7)
- [ ] Coffres, arme légendaire, lingot et piles de potions (#9, #12)

### Plus tard

- [ ] Dragon volant : rendre ses mouvements plus naturels (`scripts/dragon.gd`)
  - le corps monte et descend avec les battements
  - des virages plus penchés, sur un trajet moins régulier que le cercle parfait actuel
  - le cou et la queue suivent le virage avec un léger retard
  - le rythme des ailes change selon la montée ou la descente

## Jeu

- [ ] Écran de crédits : les auteurs des icônes doivent être cités dans le jeu distribué
- [ ] Vraies classes, à la place de la classe de test « MJ » (issue #7)
- [ ] Brancher les clips utiles de `kaykit/character-animations` (voir [`assets/README_assets.md`](./assets/README_assets.md))

## Technique

- [ ] `verifier_monde.gd` annonce une bande de 4 m autour du couloir du château, mais vérifie seulement que rien ne coupe l'axe
- [ ] `verifier_terrain.gd` ne compare pas les couleurs
- [ ] Données : revoir le stockage si un des seuils de [`scripts/bdd/ECHELLE.md`](./scripts/bdd/ECHELLE.md) est franchi
