<!-- Fichier généré par outils/generer_carte_essai.gd : ne pas le modifier à la main. -->
# La carte d'essai

Tout ce qui est essayé sur la carte d'essai, pour choisir ce qui ira dans la carte de jeu.
En jeu, sur la carte d'essai, la touche **F2** ouvre cette liste, avec un bouton « Y aller ».

| Essai | État |
|---|---|
| Hache et bois | en préparation |
| Dragon volant | jouable |
| Sorts à 20 m | jouable |
| Squelettes et joueur perché | en préparation |
| Tremplin et vol plané | jouable |

## Hache et bois

**État** : en préparation (suivi : [#121](https://github.com/Chakapif/mon-jeu/issues/121))

Couper des arbres avec une hache pour récolter du bois.

- **Où** : Près d'un arbre.
- **Comment l'essayer** : À préciser quand l'essai sera jouable.
- **Pour le mettre dans le jeu** : Mettre "bois" à true dans scripts/bdd/data/systemes.json et l'enlever de scripts/bdd/data/essai/systemes.json.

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
