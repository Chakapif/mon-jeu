# Les mines : à vérifier avant la fusion

## Les quatre morceaux réunis (30/12)

Déjà fait : `test_mines_partie` joue une partie entière, du réveil à la mort, avec un faux joueur invincible qui tue de loin.
`test_mines_manches` passe aussi. Les images du tombeau, de la salle, de la foule, des trolls et du démon ont été regardées : tout se lit, même dans le noir.

Pas fait :
- [ ] Personne n'a encore joué : ni la difficulté, ni la durée, ni les sons ne sont jugés. `test_mines_partie` ne dit que l'enchaînement.
- [ ] `mines`, `mines_lieu`, `mines_ennemis` et `mines_demon`, verts sur leur branche, à relancer sur la réunion.
- [ ] Depuis une tribune, hors du tombeau, le héros attire toute la foule : elle monte vers lui et ne touche plus à la porte. Voulu, ou faut-il qu'une partie continue vers le tombeau ?
- [ ] La grande barre « Tombeau » et celle du démon, l'une sous l'autre, cachent sa tête quand il est loin.
- [ ] Le démon laisse 500 à 900 pièces de cuivre (5 à 9 d'argent), comme Cethiel. La bourse que propose le nain, elle, en vaut 25 d'argent.
- [ ] Le son de mort d'un gobelin est encore un bruit d'os.

# Les fondations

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
