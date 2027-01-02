# Les mines, les personnages : à vérifier

Ils sont branchés dans la carte des mines.
Regardés sur des images prises dans Godot : la foule, les trolls, les archers sur les épaules, le nain, les quatre attaques du démon et sa mort.
Personne ne les a encore vus bouger en jouant.
La note : [`docs/conception/2026-12-30-mines-modeles-personnages.md`](../docs/conception/2026-12-30-mines-modeles-personnages.md).

## À regarder dans Godot

- [ ] Les couleurs dans le noir de la mine : distingue-t-on les gobelins entre eux, et du décor ?
- [ ] La peau du démon avec sa lave vivante : trop de feu, ou pas assez ? Voit-on ses yeux depuis le sol ?
- [ ] Ses 50 points de flamme, sur 72 possibles : rien ne brûle devant son visage. Assez de feu, ou pas assez ?
- [ ] Ses ailes : le battement au repos, le repli à la marche, et mort, étalées sur le sol de chaque côté.
- [ ] Son épée dans sa main pendant tous ses gestes. Le coup tombe dans le rond, c'est contrôlé par `test_mines_demon`.
- [ ] Son corps au sol : la fouille reste-t-elle facile entre les ailes ?
- [ ] Les poils blancs du troll à la masse : bords propres de près et de loin.
- [ ] Le vieux troll : les pieds des deux archers pendant sa course et son vertige.
- [ ] Le roi nain qui parle, à côté du cercueil.
- [ ] Les versions lointaines que Godot prépare tout seul : un corps ne doit pas se trouer.

## À mesurer à l'écran

- [ ] 72 gobelins mélangés autour du héros, fenêtre de 1280 x 720 sans limite d'images. La première version : 176 images par seconde en moyenne, 77 dans les pires moments.
- [ ] `ennemis_debout` : son gain n'est pas prouvé. Trois paires de mesures, 72 gobelins au corps à corps en 1920 x 1080, neuf autres Godot allumés : 48, 41 et 34 images par seconde avec, 26, 55 et 31 sans. À refaire sur une machine au calme.
- [x] La mine habillée au même moment que la première version et que Jeanzantest, 72 ennemis, 1920 x 1080, trois ou quatre autres Godot allumés.
  Foule sur le tombeau : 113, 129 et 123 images par seconde, contre 101, 106 et 92 pour la première version.
  Même foule contre Jeanzantest : 119, 102 et 92, contre 63, 58 et 64.
  Mêlée autour du héros, moyenne de cinq relevés par paire : 62 et 75, contre 61 et 61 pour Jeanzantest.
  Démon seul : 314 et 317, contre 331 et 339 pour la première version.
- [ ] La même chose avec six trolls à la masse et un grand troll.
- [ ] Le démon pendant ses quatre attaques.
- [ ] Si la foule ralentit : c'est sans doute le nombre d'os, 29 par gobelin au lieu de 12. Les doigts et les oreilles peuvent partir en premier.

## À essayer dans la partie

- [ ] La caméra contre un démon de 9 m : dès qu'il surgit, elle recule de 8 m et regarde plus haut, pour que son visage reste sous les barres du haut de l'écran. Est-ce confortable, ou trop loin du héros ? Les nombres à changer : `recul_m` et `leve_deg` de `combat.camera`, dans `assauts_demon.json`.
- [ ] Le démon sur son pont, dans la galerie et dans l'allée : ses ailes touchent-elles la roche ?
- [ ] Le rond de son épée, plus grand qu'avant (4,9 m au lieu de 3,8) : a-t-on le temps d'en sortir ?
- [ ] Le troll de porte devant la herse : sa masse part-elle au bon moment ?

## Pas lancé

- [ ] La liste complète des tests. Deux fichiers communs ont changé : `scripts/bdd/catalogue.gd` et `scripts/bdd/schemas/pnjs.schema.json`, pour le geste de parole du nain.
