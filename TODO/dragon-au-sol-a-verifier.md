# Le dragon vert posé au sommet : à vérifier avant la fusion

Jeanzantest seulement (système `dragon_sur_l_ile`). Cethiel se bat une fois, puis le dragon vert se pose sur la dernière île.
Il se tourne vers le héros et mord. Le souffle et les boules de feu manquent encore.
Déjà passés : `test_dragon_machoire`, `test_dragon_ile`, `test_combat_du_lac`, `test_grande_ile`, `test_dragon_camera`, `test_reglages_cartes`, `test_kill`, `test_dragon_combat`, `test_evenement_manche`, `test_pierre_des_iles`, `test_dragon_couleur`, `test_vagues_chateau`.

## Tests à passer

- [ ] Pas relancés depuis la mâchoire : `combat_du_lac` (un vrai combat aux vagues 10, 11 et 30) et `coups_nommes` (chaque coup dit son nom).
- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `duel_dragons`, `corps_vorndrak`, `dragon_attaques`, `partie_neuve`, `quitter_la_vague`, `jeanzantest`, `iles`, `butin_boss`, `restart`.

## À faire

- [ ] Le souffle, puis les boules de feu. Avant eux, deux endroits sont sans danger : loin de lui (à plus de 12 m), et sous son cou (à moins de 8 m du milieu de son corps).

## À décider

- [ ] Vagues 30, 50 et 70 : Cethiel ne s'y relève plus, et le dragon vert s'y pose aussi. Sa vie n'y est pas multipliée comme celle de Cethiel.

## À regarder en jeu

- [ ] La morsure : la zone rouge se lit-elle bien dans l'herbe ? A-t-on le temps de sortir ? Le moment où il a la tête au sol donne-t-il envie de frapper ?
- [ ] Ses pas sur place quand il se tourne, et sa tête qui se lève puis tombe. Vus seulement en dessin, pas dans le jeu.
- [ ] `/niveau 14`, puis `/dragon` : le combat, sa mort, la fouille sur l'île, le tremplin pour redescendre, puis Luthien.
