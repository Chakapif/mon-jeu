# Les mines, les fondations : à vérifier avant la fusion

Contrôle léger déjà fait : le projet s'importe sans erreur de script, la carte s'ouvre, le héros marche du tombeau à la galerie du nord, la manche 3 casse la herse et abîme le tombeau (`test_mines`).
Pour Jeanzantest, `test_assaut`, `test_herse`, `test_ecran_bilan`, `test_reglages_cartes` et `test_monde` passent. `test_vagues_chateau` donne exactement le même résultat avant et après.
Chaque agent note la suite dans son fichier : `mines-a-verifier-lieu.md`, `mines-a-verifier-ennemis.md`, `mines-a-verifier-manches.md`, `mines-a-verifier-demon.md`.

## Tests à passer

- [ ] La liste complète (`outils/verifier.sh`), et d'abord ces groupes.
- [ ] Cartes et données : `cartes`, `jeanzantest`, `fiches_essais`, `donnees`, `onglets_f1`, `catalogue`.
- [ ] Vagues de Jeanzantest : `marche_foule`, `tireurs_de_vague`, `gardiens_de_vague`, `brute`, `danger`, `plaisirs`, `combat_du_lac`, `elephant_de_vague`, `partie_neuve`.
- [ ] `test_vagues_chateau` a trois contrôles rouges, déjà rouges avant les mines : les deux archers descendus de l'éléphant comptent en plus (77 ennemis au lieu de 75, 157 au lieu de 155), et « pas ceux de la carte ».

## À regarder en jeu

- [ ] La lumière : personne n'a encore vu la carte. Fait-il assez clair pour jouer, assez sombre pour une mine ?
- [ ] La caméra contre les murs du tombeau et dans les galeries.
- [ ] 72 gobelins à l'écran : l'image reste-t-elle fluide ? Leurs corps ne sont pas allégés comme ceux des squelettes.
- [ ] Le menu : le bouton « Les mines » et son explication tiennent à l'écran.
- [ ] Mourir dans les mines, puis rouvrir Jeanzantest : sa partie est intacte.
