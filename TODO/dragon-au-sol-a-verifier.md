# Le dragon vert posé au sommet : à vérifier avant la fusion

Jeanzantest seulement (système `dragon_sur_l_ile`). Cethiel se bat une fois, puis le dragon vert se pose sur la dernière île.
Il se tourne vers le héros et attaque toujours dans le même ordre : mâchoire, souffle, boules de feu.
Déjà passés : `test_dragon_feu`, `test_dragon_machoire`, `test_dragon_ile`, `test_combat_du_lac`, `test_coups_nommes`, `test_dragon_camera`, `test_dragon_combat`, `test_grande_ile`, `test_reglages_cartes`, `test_kill`, `test_evenement_manche`, `test_pierre_des_iles`, `test_dragon_couleur`, `test_vagues_chateau`, `test_jeanzantest`.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`).
- [ ] En premier, les voisins pas encore relancés : `duel_dragons`, `corps_vorndrak`, `dragon_attaques`, `partie_neuve`, `quitter_la_vague`, `iles`, `butin_boss`, `restart`.

## À décider

- [ ] Le chevalier le tue deux fois plus vite que les deux autres. Une seule vie ne peut pas donner 1 à 2 minutes aux trois. Son bonus de 50 % contre les dragons y est pour beaucoup.
- [ ] Vagues 30, 50 et 70 : Cethiel ne s'y relève plus, et le dragon vert s'y pose aussi. Sa vie n'y est pas multipliée comme celle de Cethiel.

## À regarder en jeu

- [ ] Les zones rouges se lisent-elles bien dans l'herbe ? A-t-on le temps de sortir ? Le moment où il a la tête au sol donne-t-il envie de frapper ?
- [ ] Le souffle : les flammes remplissent-elles la zone rouge ?
- [ ] Les boules de feu : les voit-on monter, puis tomber ? Quand on est sous son ventre, elles passent à travers son corps.
- [ ] Ses gestes : ses pas sur place, sa tête qui tombe, qui recule avant le souffle, et qui se lève vers le ciel pour les boules. Vus seulement en dessin, pas dans le jeu.
- [ ] `/niveau 14`, puis `/dragon` : le combat, sa mort, la fouille sur l'île, le tremplin pour redescendre, puis Luthien.
- [ ] Pendant ce combat, tomber exprès de l'île et remonter en courant : les ponts sont ouverts, et il garde ses blessures. Ne pas retaper `/dragon`, qui lui rend toute sa vie.
