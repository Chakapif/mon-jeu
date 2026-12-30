# Les mines, les personnages : à vérifier

Ils sont branchés dans la carte des mines.
Regardés sur des images prises dans Godot : la foule, les trolls, les archers sur les épaules, le nain, les quatre attaques du démon et sa mort.
Personne ne les a encore vus bouger en jouant.
La note : [`docs/conception/2026-12-30-mines-modeles-personnages.md`](../docs/conception/2026-12-30-mines-modeles-personnages.md).

## À regarder dans Godot

- [ ] Les couleurs dans le noir de la mine : distingue-t-on les gobelins entre eux, et du décor ?
- [ ] La peau du démon avec sa lave vivante : trop de feu, ou pas assez ? Voit-on ses yeux depuis le sol ?
- [ ] Ses 72 points de flamme : bien répartis, à la bonne taille pour 9 m ?
- [ ] Ses ailes : le battement au repos, le repli à la marche et à la mort, sans pli bizarre.
- [ ] Son épée dans sa main pendant tous ses gestes. Le coup tombe dans le rond, c'est contrôlé par `test_mines_demon`.
- [ ] Son corps au sol : la fouille reste-t-elle facile sous les ailes ?
- [ ] Les poils blancs du troll à la masse : bords propres de près et de loin.
- [ ] Le vieux troll : les pieds des deux archers pendant sa course et son vertige.
- [ ] Le roi nain qui parle, à côté du cercueil.
- [ ] Les versions lointaines que Godot prépare tout seul : un corps ne doit pas se trouer.

## À mesurer à l'écran

- [ ] 72 gobelins mélangés autour du héros, fenêtre de 1280 x 720 sans limite d'images. La première version : 176 images par seconde en moyenne, 77 dans les pires moments.
- [ ] `ennemis_debout` : son gain n'est pas prouvé. Trois paires de mesures, 72 gobelins au corps à corps en 1920 x 1080, neuf autres Godot allumés : 48, 41 et 34 images par seconde avec, 26, 55 et 31 sans. À refaire sur une machine au calme.
- [ ] La même chose avec six trolls à la masse et un grand troll.
- [ ] Le démon seul, puis avec ses 72 flammes et ses quatre attaques.
- [ ] Si la foule ralentit : c'est sans doute le nombre d'os, 29 par gobelin au lieu de 12. Les doigts et les oreilles peuvent partir en premier.

## À essayer dans la partie

- [ ] La caméra contre un démon de 9 m : elle recule de 4 m, mais de près sa tête passe derrière les barres du haut de l'écran. Le nombre à changer : `combat.camera.recul_m`, dans `assauts_demon.json`.
- [ ] Le démon sur son pont, dans la galerie et dans l'allée : ses ailes touchent-elles la roche ?
- [ ] Le rond de son épée, plus grand qu'avant (4,9 m au lieu de 3,8) : a-t-on le temps d'en sortir ?
- [ ] Le troll de porte devant la herse : sa masse part-elle au bon moment ?

## Pas lancé

- [ ] La liste complète des tests. Deux fichiers communs ont changé : `scripts/bdd/catalogue.gd` et `scripts/bdd/schemas/pnjs.schema.json`, pour le geste de parole du nain.
