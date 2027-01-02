# Les mines, le lieu : à vérifier avant la fusion

Contrôle léger déjà fait : `test_mines_lieu`, `test_mines`, `test_reglages_cartes` et `test_monde` passent. Manche 7 : les 71 premiers ennemis, le plus qu'il y ait à la fois, sont tous dans le tombeau en 70 s, aucun coincé ni tombé. Les 36 suivants n'ont pas été vus, car personne ne tuait les premiers. Mesuré une fois, avant de baisser le palier et de reculer les statues.

## Tests à passer

- [ ] Après la réunion des quatre branches : `mines_lieu`, `mines`, `cartes`, puis la liste complète (`outils/verifier.sh`).
- [ ] « edge errors » de la carte des chemins au lancement : 11 avertissements vus sur la première version. Sans effet vu en manche.

## À regarder en jeu

- [ ] La lumière : les photos sont lisibles, mais personne n'a encore combattu dedans. Réglages : `FORCE` et `PORTEE_M` dans `scripts/mines/lieu.gd`, lumière ambiante dans `scenes/mondes/mines.tscn`.
- [ ] Les torches éteintes, avec le démon : se voit-on assez ?
- [ ] La caméra contre les murs, sous les balcons et dans les tunnels.
- [ ] Sauter des tribunes (3,5 m) et des balcons (3,2 m) dans la foule : bonne hauteur ? Les gobelins y montent par l'escalier : est-ce qu'ils y viennent bien ?
- [ ] Tomber du pont : on revient au milieu du pont, sans rien perdre. Pousser un gobelin dedans : il meurt, son corps revient au bord.
- [x] La fluidité avec 72 gobelins et 51 torches, en 1920 par 1080 : mesurée le 30/12, voir « Fluidité » dans `mines-a-verifier.md`.
- [ ] Le démon dans la salle : passe-t-il bien entre les statues et les tribunes ? L'allée promise (x de -14 à 14, z de -66 à -4) est libre.

## Pour plus tard

- [x] De vrais modèles pour les statues de nains, la tombe, les colonnes, les arches, le pont et la porte.
- [x] Le bruit de la caverne, des torches qui s'éteignent, de l'eau qui goutte.
- [ ] Les balcons, les tribunes et le grand escalier sont encore en blocs.
