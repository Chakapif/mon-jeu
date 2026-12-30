# Les mines, les personnages : à vérifier

Tout a été contrôlé sans fenêtre : chaque geste joue, os par os, et les pieds touchent le sol.
Des images ont été faites avec Blender, mais **aucune avec Godot**.
La note : [`docs/conception/2026-12-30-mines-modeles-personnages.md`](../docs/conception/2026-12-30-mines-modeles-personnages.md).

## À regarder dans Godot

- [ ] Les couleurs dans le noir de la mine : distingue-t-on les gobelins entre eux, et du décor ?
- [ ] La peau du démon avec sa lave vivante : trop de feu, ou pas assez ? Voit-on ses yeux depuis le sol ?
- [ ] Ses 72 points de flamme : bien répartis, à la bonne taille pour 9 m ?
- [ ] Ses ailes : le battement au repos, le repli à la marche et à la mort, sans pli bizarre.
- [ ] Son épée dans sa main pendant tous ses gestes, et le coup qui touche dans le rond dessiné au sol.
- [ ] Son corps au sol : la fouille reste-t-elle facile sous les ailes ?
- [ ] Les poils blancs du troll à la masse : bords propres de près et de loin.
- [ ] Le vieux troll : les deux archers bien posés sur ses épaules.
- [ ] Le roi nain qui parle, à côté du cercueil.
- [ ] Les versions lointaines que Godot prépare tout seul : un corps ne doit pas se trouer.

## À mesurer à l'écran

- [ ] 72 gobelins mélangés autour du héros, fenêtre de 1280 x 720 sans limite d'images. La première version : 176 images par seconde en moyenne, 77 dans les pires moments.
- [ ] La même chose avec six trolls à la masse et un grand troll.
- [ ] Le démon seul, puis avec ses 72 flammes et ses quatre attaques.
- [ ] Si la foule ralentit : c'est sans doute le nombre d'os, 29 par gobelin au lieu de 12. Les doigts et les oreilles peuvent partir en premier.

## À essayer dans la partie

- [ ] La caméra contre un démon de 9 m : le voit-on en entier au combat ? Sinon, 3 fois le héros est le strict minimum demandé : `taille_m` 9,45 au lieu de 12,6.
- [ ] Le démon sur son pont, dans la galerie et dans l'allée : ses ailes touchent-elles la roche ?
- [ ] La taille du rond et de la chaleur autour de lui, réglés pour 7 m.
- [ ] Le troll de porte devant la herse : sa masse part-elle au bon moment ?

## Pas lancé

- [ ] La liste complète des tests : aucun fichier du jeu n'a changé.
