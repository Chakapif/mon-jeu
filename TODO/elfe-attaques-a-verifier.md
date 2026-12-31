# Les nouvelles attaques de l'elfe : à vérifier avant la fusion

Sur Jeanzantest : la flèche explosive en 2, le piqué en 4.
Ce qu'ils font de plus allumés : `TODO/quatre-coups-a-verifier.md`.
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
- [ ] À la manette, plus tard : `_tenue()` dans `tir_tenu.gd` lit la touche du clavier, c'est là qu'ira le bouton.

## Le rebond après le piqué

- [ ] Le geste : la lame s'abat, puis il repart dans la même image. Voit-on encore l'arme se planter ?
- [ ] 4 m de haut et 15 m en courant (`rebond_m` dans `scripts/bdd/data/capacites.json`) : assez pour sortir d'une grosse vague, pas trop ?
- [ ] La caméra suit bien la chute puis la remontée.
- [ ] Les archers et les boules de feu le touchent en l'air : est-ce que ça gêne ?

## L'équilibre : l'explosion et le piqué sont ses gros coups

Mesuré avec un robot, sur 60 ennemis serrés de la vague 8, au niveau 10, en tenue complète.

- [ ] La touche 1 perce quatre ennemis à l'arc et trois à l'arbalète : on sent encore qu'elle sert, sans vider la foule à elle seule ?
- [ ] La flèche explosive visée au milieu de la foule en touche 50. Tirée sans viser, elle se plante dans le premier de devant et en touche une trentaine : est-ce clair en jeu ?
- [ ] Le piqué lancé en gardant la direction appuyée part jusqu'à 7 m devant, et peut dépasser la foule qu'on survole. Sans direction, il tombe sur le plus proche. À essayer à la manette, où le pouce reste sur le stick.
- [ ] À décider : `test_six_sorts.gd` a une ligne rouge. À l'arbalète blanche, le coup ultime vient en 15 s contre un dragon blanc. Le test attend 19 s, à 15 % près, et l'arc met 17 s, le magicien 16 s.
- [ ] À décider : l'arc avec la robe de magicien vide cette foule en 15 s en blanc, trois fois plus lentement que les classes complètes. Il n'a qu'une seule attaque de zone, la flèche explosive.

## Le bouclier levé qui prévient

Chevalier de niveau 8 et plus, touche 5. Pendant la dernière seconde, le héros s'éclaire en bleu cinq fois par seconde.

- [ ] Au milieu d'une foule, on voit qu'il va finir, sans le chercher des yeux.
- [ ] Le bleu (`OPACITE_REFLET` dans `scripts/pouvoirs.gd`) : ni trop fort, ni trop pâle, de jour comme de nuit.
- [ ] La parade, sans bouclier, prévient pareil. Elle ne dure que 2 s : le clignotement en prend la moitié.
- [ ] Il n'y a pas de bruit, parce que la bulle n'en a pas : en faudrait-il un pour les deux ?

## Le coffre d'essai, derrière Luthien

Dans le donjon, seulement quand le jeu est lancé avec `-- --coffre-d-essai`. Le titre de la fenêtre dit « Coffre d'essai ».

- [ ] Les coiffes, les tenues et la main gauche en haut, les armes et les potions en bas : on trouve un objet d'un coup d'œil ?
- [ ] Une ligne par couleur, du blanc à l'orange : est-ce clair, ou faut-il écrire le nom des places ?
- [ ] Clic droit pour prendre, clic droit pour rendre : changer de build va-t-il assez vite ? Le sac n'a que 24 cases.
- [ ] Ce qu'on range dedans disparaît à la prochaine ouverture : personne n'y perd quelque chose sans le vouloir.
- [ ] Le lanceur d'essai doit garder sa partie à part : ce qu'on met dans le sac est enregistré avec elle.
