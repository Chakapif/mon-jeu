# Les nouvelles attaques de l'elfe : à vérifier avant la fusion

Sur Jeanzantest : la flèche explosive en 2, une seconde de moins par tir qui touche, le piqué en 4.
Les tests tournent sans image : personne n'a encore vu le piqué à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] Le geste du piqué, avec chaque sorte d'arme : on voit bien l'arme se planter.
- [ ] La poussière et la secousse au choc : plus fortes quand il tombe de haut, sans gêner la vue.
- [ ] Bond, double saut, puis piqué : l'enchaînement se fait sans réfléchir, à la bonne hauteur.
- [ ] Sans courir, il fond sur l'ennemi le plus proche : est-ce bien là qu'on voulait aller ?
- [ ] Sur une île volante et au bord du vide.
- [ ] L'icône de la touche 4, lisible en petit.

## À lancer au coucher

- [ ] La liste complète des tests.
- [ ] À la réunion avec la carte des mines (`"comme": "jeanzantest"`) : elle reçoit le même elfe.

## Réglages, dans `scripts/bdd/data/capacites.json`, fiche `pique`

`degats` et `rayon` depuis le sol, `degats_max` et `rayon_max` de `hauteur_pleine_m` et plus, `touches_max` ennemis au plus.
