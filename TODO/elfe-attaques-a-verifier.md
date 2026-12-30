# Les nouvelles attaques de l'elfe : à vérifier avant la fusion

Sur Jeanzantest : la flèche explosive en 2, une seconde de moins par tir qui touche, le piqué en 4.
Les tests tournent sans image : personne n'a encore vu le piqué à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] Le geste du piqué, avec chaque sorte d'arme : on voit bien l'arme se planter.
- [ ] La poussière et la secousse au choc : plus fortes quand il tombe de haut, sans gêner la vue.
- [ ] Le bruit du choc du piqué et celui de la flèche explosive, au milieu d'une foule : ils partent, personne ne les a écoutés.
- [ ] Bond, double saut, puis piqué : l'enchaînement se fait sans réfléchir, à la bonne hauteur.
- [ ] Sans courir, il fond sur l'ennemi le plus proche : est-ce bien là qu'on voulait aller ?
- [ ] Sur une île volante et au bord du vide.
- [ ] L'icône de la touche 4, lisible en petit.

## À lancer au coucher

- [ ] La liste complète des tests.
- [ ] Dedans, `test_frappes_talents` : la flèche explosive de la carte d'essai fait maintenant son bruit et ses flammes avant de blesser.
- [ ] À la réunion avec la carte des mines (`"comme": "jeanzantest"`) : elle reçoit le même elfe.

## Réglages, dans `scripts/bdd/data/capacites.json`, fiche `pique`

`degats` et `rayon` depuis le sol, `degats_max` et `rayon_max` de `hauteur_pleine_m` et plus, `touches_max` ennemis au plus.

## La touche 1 gardée enfoncée (arc et arbalète)

- [ ] Une flèche par seconde à l'arc, une toutes les 2 s à l'arbalète : le rythme plaît-il, doigt posé sur la touche ?
- [ ] En courant dos à l'ennemi choisi, le haut du corps reste tourné vers lui entre deux flèches : est-ce joli ?
- [ ] `test_couleur_des_armes.gd` est rouge exprès : l'arc blanc fait 44 dégâts par seconde, les autres armes de 80 à 95. Dans `test_six_sorts.gd`, les duels à l'arc sont trop longs pour la même raison (Cethiel en blanc : 127 s au lieu de 72). L'équilibre vient à l'étape suivante.
- [ ] À la manette, plus tard : `_tenue()` dans `tir_tenu.gd` lit la touche du clavier, c'est là qu'ira le bouton.

## Le rebond après le piqué

- [ ] Le geste : la lame s'abat, puis il repart dans la même image. Voit-on encore l'arme se planter ?
- [ ] 4 m de haut et 15 m en courant (`rebond_m` dans `scripts/bdd/data/capacites.json`) : assez pour sortir d'une grosse vague, pas trop ?
- [ ] La caméra suit bien la chute puis la remontée.
- [ ] Les archers et les boules de feu le touchent en l'air : est-ce que ça gêne ?
