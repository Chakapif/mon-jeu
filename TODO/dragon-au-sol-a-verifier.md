# Le dragon vert posé au sommet : à vérifier avant la fusion

Jeanzantest seulement (système `dragon_sur_l_ile`). Cethiel se bat une fois, puis le dragon vert se pose sur la dernière île.
Déjà passés : `test_dragon_ile`, `test_combat_du_lac`, `test_grande_ile`, `test_dragon_camera`, `test_reglages_cartes`, `test_kill`, `test_dragon_combat`, `test_evenement_manche`, `test_pierre_des_iles`, `test_dragon_couleur`, `test_vagues_chateau`.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `duel_dragons`, `corps_vorndrak`, `dragon_attaques`, `partie_neuve`, `quitter_la_vague`, `jeanzantest`, `iles`, `butin_boss`, `restart`.

## À faire

- [ ] Il n'attaque pas encore une fois posé, et ne se tourne pas vers le héros : la mâchoire, le souffle, les boules de feu.

## À décider

- [ ] Vagues 30, 50 et 70 : Cethiel ne s'y relève plus, et le dragon vert s'y pose aussi. Sa vie n'y est pas multipliée comme celle de Cethiel.

## À regarder en jeu

- [ ] `/niveau 14`, puis `/dragon` : le combat, sa mort, la fouille sur l'île, le tremplin pour redescendre, puis Luthien.
