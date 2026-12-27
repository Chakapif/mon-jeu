<!-- Fichier généré par outils/generer_carte_essai.gd : ne pas le modifier à la main. -->
# La carte d'essai

Tout ce qui est essayé sur la carte d'essai, pour choisir ce qui ira dans la carte de jeu.
En jeu, sur la carte d'essai, la touche **F2** ouvre cette liste, avec un bouton « Y aller ».

| Essai | État |
|---|---|
| Couper du bois à la hache | jouable |
| Boss : le dragon Cethiel | jouable |
| Cibler avec Tab | jouable |
| Dragon volant | jouable |
| Îles volantes | jouable |
| Mana : 3000 et remontée rapide | jouable |
| Porte du château dégagée | jouable |
| Sorts à 20 m | jouable |
| Squelettes et joueur perché | en préparation |
| Terminal de test | jouable |
| Vagues de squelettes | jouable |
| Déplacement plus rapide | jouable |
| Tremplin et vol plané | jouable |

## Couper du bois à la hache

**État** : jouable (suivi : [#121](https://github.com/Chakapif/mon-jeu/issues/121))

Une hache de bûcheron permet d'abattre les arbres. L'arbre tombe, laisse une souche, donne des bûches que Gaspard achète, puis repousse.

- **Où** : Partout où il y a un arbre ; le plus proche est à quelques pas du départ.
- **Comment l'essayer** : La hache est déjà dans le sac. Clic droit bref sur un tronc tout proche, puis ne pas bouger pendant les coups.
- **Pour le mettre dans le jeu** : Mettre "bois": true dans scripts/bdd/data/systemes.json et enlever la ligne de scripts/bdd/data/essai/systemes.json. Le prix de la bûche est sa valeur dans objets.json.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Portée de la hache (m) | 1.6 | 1.6 | `scripts/bdd/data/bois.json` |
| Coups pour abattre un arbre | 5 | 5 | `scripts/bdd/data/bois.json` |
| Durée d'un coup (s) | 0.9 | 0.9 | `scripts/bdd/data/bois.json` |
| Bûches par mètre de hauteur | 0.4 | 0.4 | `scripts/bdd/data/bois.json` |
| Bûches au minimum | 2 | 2 | `scripts/bdd/data/bois.json` |
| Bûches au maximum | 6 | 6 | `scripts/bdd/data/bois.json` |
| Repousse d'un arbre (s) | 180 | 180 | `scripts/bdd/data/bois.json` |

## Boss : le dragon Cethiel

**État** : jouable (suivi : [#131](https://github.com/Chakapif/mon-jeu/issues/131))

Un dragon neutre qui se promène autour du lac. Blessé, il étourdit, souffle du feu et charge ; il tue en un coup.

- **Où** : Autour du lac, au nord-ouest du château (crâne sur les cartes).
- **Comment l'essayer** : Clic droit sur le dragon pour le désigner, puis touches 1 à 6 pour l'attaquer. Clic droit sur le corps, ou F à côté, pour le fouiller.
- **Pour le mettre dans le jeu** : Poser scenes/essais/boss_dragon.tscn dans scenes/main.tscn (deux lignes, voir scenes/essais/LISEZMOI.md) ; le reste est déjà commun.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Points de vie | 1500 | 1500 | `scripts/bdd/data/pnjs.json` |
| Niveaux gagnés | 3 | 3 | `scripts/bdd/data/pnjs.json` |
| Étourdissement | { "annonce": 1.3, "rayon": 2.0, "duree_etourdi": 3.0 } | { "annonce": 1.3, "rayon": 2.0, "duree_etourdi": 3.0 } | `scripts/bdd/data/pnjs.json` |
| Souffle | { "annonce": 3.0, "portee": 14.0, "demi_angle": 45.0, "duree": 0.8 } | { "annonce": 3.0, "portee": 14.0, "demi_angle": 45.0, "duree": 0.8 } | `scripts/bdd/data/pnjs.json` |
| Charge | { "annonce": 3.0, "verrou_avant": 3.0, "multiple_vitesse": 4.0, "distance": 30.0, "marge_contact": 0.5, "essoufflement": 2.5 } | { "annonce": 3.0, "verrou_avant": 3.0, "multiple_vitesse": 4.0, "distance": 30.0, "marge_contact": 0.5, "essoufflement": 2.5 } | `scripts/bdd/data/pnjs.json` |
| Butin | { "objets": [{ "objet": "epee", "poids": 2.0 }, { "objet": "hache", "poids": 2.0 }, { "objet": "ecu", "poids": 1.0 }, { "objet": "cuirasse", "poids": 1.0 }, { "objet": "casque", "poids": 1.0 }], "raretes": { "rare": 75.0, "epique": 25.0 }, "argent": [500.0, 900.0] } | { "objets": [{ "objet": "epee", "poids": 2.0 }, { "objet": "hache", "poids": 2.0 }, { "objet": "ecu", "poids": 1.0 }, { "objet": "cuirasse", "poids": 1.0 }, { "objet": "casque", "poids": 1.0 }], "raretes": { "rare": 75.0, "epique": 25.0 }, "argent": [500.0, 900.0] } | `scripts/bdd/data/pnjs.json` |
| Retour après sa mort (s) | 300 | 300 | `scripts/bdd/data/pnjs.json` |

## Cibler avec Tab

**État** : jouable (suivi : [#137](https://github.com/Chakapif/mon-jeu/issues/137))

Tab cible l'ennemi suivant, Maj+Tab le précédent. Le clic droit reste.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Se placer face à des squelettes et appuyer sur Tab.
- **Pour le mettre dans le jeu** : Mettre "ciblage_tab": true dans scripts/bdd/data/systemes.json et l'enlever de scripts/bdd/data/essai/systemes.json.

## Dragon volant

**État** : jouable (suivi : [#131](https://github.com/Chakapif/mon-jeu/issues/131))

Un grand dragon qui tourne en rond dans le ciel au-dessus du joueur. C'est un décor : il n'attaque pas et on ne peut pas le toucher.

- **Où** : Dans le ciel, partout sur la carte.
- **Comment l'essayer** : Lever la caméra : il passe au-dessus du joueur et le suit.
- **Pour le mettre dans le jeu** : Ajouter une instance de scenes/dragon_volant.tscn dans la carte de jeu, comme enfant de la scène qui contient Player. Garder le crédit de na3ee1 (assets/CREDITS.md).

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Envergure (m) | voir le fichier | voir le fichier | `scripts/dragon.gd` |
| Hauteur au-dessus du joueur (m) | voir le fichier | voir le fichier | `scripts/dragon.gd` |
| Rayon du cercle (m) | voir le fichier | voir le fichier | `scripts/dragon.gd` |
| Durée d'un tour (s) | voir le fichier | voir le fichier | `scripts/dragon.gd` |

## Îles volantes

**État** : jouable (suivi : [#126](https://github.com/Chakapif/mon-jeu/issues/126))

Sept îles au-dessus du lac, reliées par des ponts, avec un seul escalier pour monter. Au sommet, un tremplin lance un vol plané.

- **Où** : Au bord ouest du lac : l'escalier entre les deux grands fanions rouges.
- **Comment l'essayer** : Monter à pied (environ 30 secondes), puis au sommet entrer dans l'anneau du tremplin ; en vol, les touches de déplacement ou le clic droit dirigent.
- **Pour le mettre dans le jeu** : Poser scenes/essais/iles_volantes.tscn en enfant de la racine de scenes/main.tscn et la retirer de scenes/essai.tscn ; il faut les PR #124, #140 et #134.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Hauteur à partir de laquelle un squelette renonce (m) | 0 | 5 | `scripts/bdd/data/reglages.json` |

## Mana : 3000 et remontée rapide

**État** : jouable (suivi : [#7](https://github.com/Chakapif/mon-jeu/issues/7))

Plus de mana, qui remonte bien plus vite, même en combat.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Lancer des sorts et regarder la barre de mana remonter.
- **Pour le mettre dans le jeu** : Reporter les valeurs de scripts/bdd/data/essai/ (classes.json, reglages.json, objets.json) dans les fichiers communs, puis les enlever de essai/.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Mana au maximum | 1000 | 3000 | `scripts/bdd/data/classes.json` |
| Barre vide à pleine hors combat (s, 0 : comme le jeu) | 0 | 20 | `scripts/bdd/data/reglages.json` |
| Barre vide à pleine en combat (s, 0 : jamais) | 0 | 100 | `scripts/bdd/data/reglages.json` |
| Mana rendue par la potion | 200 | 600 | `scripts/bdd/data/objets.json` |
| Texte de la potion | Rend 200 points de mana. | Rend 600 points de mana. | `scripts/bdd/data/objets.json` |

## Porte du château dégagée

**État** : jouable (suivi : [#130](https://github.com/Chakapif/mon-jeu/issues/130))

Plus de squelettes devant la porte, le long des murs ni près du départ.

- **Où** : Autour du château.
- **Comment l'essayer** : Sortir du château par la porte.
- **Pour le mettre dans le jeu** : Copier le contenu de essai/deplacements_ennemis.json dans scripts/bdd/data/deplacements_ennemis.json.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Place des ennemis déplacés (tout le fichier) | [-34.0, 0.32, -28.0] | [-34.0, 0.32, -28.0] | `scripts/bdd/data/essai/deplacements_ennemis.json` |

## Sorts à 20 m

**État** : jouable (suivi : [#8](https://github.com/Chakapif/mon-jeu/issues/8))

La boule de feu, la foudre et les poignards portent à 20 m au lieu de 14, 10 et 12 m.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Cibler un ennemi de loin (clic droit), puis les touches 4, 5 ou 6.
- **Pour le mettre dans le jeu** : Mettre les trois portées dans scripts/bdd/data/capacites.json et les enlever de scripts/bdd/data/essai/capacites.json.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Portée de la boule de feu (m) | 14 | 20 | `scripts/bdd/data/capacites.json` |
| Portée de la foudre (m) | 10 | 20 | `scripts/bdd/data/capacites.json` |
| Portée des poignards (m) | 12 | 20 | `scripts/bdd/data/capacites.json` |

## Squelettes et joueur perché

**État** : en préparation (suivi : [#130](https://github.com/Chakapif/mon-jeu/issues/130))

Un squelette renonce et rentre chez lui quand le joueur est perché trop haut pour lui.

- **Où** : Partout où l'on peut monter.
- **Comment l'essayer** : Monter en hauteur pendant qu'un squelette vous poursuit.
- **Pour le mettre dans le jeu** : Mettre la valeur dans scripts/bdd/data/reglages.json et l'enlever de scripts/bdd/data/essai/reglages.json.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Hauteur à partir de laquelle il renonce (m, 0 = jamais) | 0 | 5 | `scripts/bdd/data/reglages.json` |

## Terminal de test

**État** : jouable (suivi : [#130](https://github.com/Chakapif/mon-jeu/issues/130))

Une ligne de saisie dans le jeu : commandes et messages, gardés sur la machine du joueur.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Entrée, puis /aide pour la liste des commandes.
- **Pour le mettre dans le jeu** : Mettre "terminal": true dans scripts/bdd/data/systemes.json et l'enlever de essai/systemes.json.

## Vagues de squelettes

**État** : jouable (suivi : [#90](https://github.com/Chakapif/mon-jeu/issues/90))

Des vagues de plus en plus grosses, à la demande.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Entrée, puis /vague (ou /vague 5) ; /vague stop pour arrêter.
- **Pour le mettre dans le jeu** : Mettre "vagues": true dans scripts/bdd/data/systemes.json et l'enlever de essai/systemes.json.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Squelettes de la première vague | 3 | 3 | `scripts/bdd/data/vagues.json` |
| Squelettes en plus à chaque vague | 1 | 1 | `scripts/bdd/data/vagues.json` |
| Maximum en même temps | 20 | 20 | `scripts/bdd/data/vagues.json` |

## Déplacement plus rapide

**État** : jouable (suivi : [#2](https://github.com/Chakapif/mon-jeu/issues/2))

Le joueur et les squelettes vont deux fois plus vite, le dash suit.

- **Où** : Partout sur la carte d'essai.
- **Comment l'essayer** : Courir, puis se faire poursuivre par un squelette.
- **Pour le mettre dans le jeu** : Reporter les valeurs de scripts/bdd/data/essai/ dans les fichiers communs, puis les enlever de essai/.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Vitesse du joueur (m/s) | 5 | 10 | `scripts/bdd/data/reglages.json` |
| Durée du dash (s) | 0.4 | 0.2 | `scripts/bdd/data/capacites.json` |
| Vitesse du squelette guerrier (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette à hache (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette bretteur (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette à hache et bouclier (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette arbalétrier (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette mage de feu (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |
| Vitesse du squelette mage de foudre (m/s) | 3.5 | 7 | `scripts/bdd/data/pnjs.json` |

## Tremplin et vol plané

**État** : jouable (suivi : [#123](https://github.com/Chakapif/mon-jeu/issues/123))

Un souffle d'air projette le joueur en l'air, puis il plane en perdant de l'altitude. Pas d'attaque ni de sort en vol.

- **Où** : Près du départ : l'anneau bleu.
- **Comment l'essayer** : Marcher dans l'anneau ; touches de course ou caméra pour tourner ; Espace pour lâcher.
- **Pour le mettre dans le jeu** : Poser scenes/essais/tremplin.tscn dans scenes/main.tscn et l'enlever de scenes/essai.tscn.

| Réglage | Carte de jeu | Carte d'essai | Fichier |
|---|---|---|---|
| Hauteur du saut (m) | 12 | 12 | `scripts/bdd/data/vol.json` |
| Vitesse en vol (m/s) | 20 | 20 | `scripts/bdd/data/vol.json` |
| Descente (m par seconde) | 4 | 4 | `scripts/bdd/data/vol.json` |
