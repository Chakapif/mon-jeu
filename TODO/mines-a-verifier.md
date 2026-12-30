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

## Fluidité (30/12)

Les deux cartes mesurées en même temps, en 1920 par 1080 sans limite d'images, avec 5 à 7 autres Godot à côté : seul l'écart entre les deux compte.
Images par seconde en moyenne, les mines puis Jeanzantest :

| Scène | Mines | Jeanzantest |
|---|---|---|
| Vide | 298 | 249 |
| 36 ennemis au tombeau, ou autour du héros à Jeanzantest | 126 | 97 |
| 72, pareil | 73 | 49 |
| 72 collés au héros | 60 | 48 |
| 72 qui poursuivent un héros qui court | 31 | 7 |
| 72 en marche vers la porte | 60 | 8 |

La mine n'est donc pas plus lente, et rien n'a été changé.
Ce qui coûte, avec 72 gobelins : leurs calculs, environ 11 ms sur les 13 d'un pas de physique. Les torches et leurs flammes coûtent moins d'une milliseconde, les ombres rien (il n'y en a pas), les chemins une demi-milliseconde au plus.

- [ ] Le meilleur gain possible, à décider : allumer ici « ennemis_debout », réservé à la carte d'essai (`systemes_reserves.json`). Essayé sans le garder : le pas passe de 12 à 8 ms avec la foule sur le tombeau, 81 images par seconde au lieu de 37 à 52 dans la même minute.
- [ ] Les manches 9 et 10 entières, avec trolls, grand troll et sorts, et la deuxième phase du démon : pas mesurées.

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
