# Les quatre coups : à vérifier avant la fusion

Sur Jeanzantest : quatre coups de la touche 1 qui touchent allument les touches 2 et 4.
Les tests tournent sans image : personne n'a encore vu les points, le cercle ni la touche qui brille.
La branche ne se donne pas à essayer avant la fin de l'étape 4.
D'ici là, la vie des ennemis n'est pas remontée : le jeu est trop facile.

## Étape 1, la règle commune : à regarder en jeu, sur Jeanzantest

- [ ] Les quatre points au-dessus des touches : on les voit en plein combat, sans les chercher ?
- [ ] Le quatrième coup : comprend-on tout de suite que les touches 2 et 4 viennent de s'allumer ?
- [ ] Le cercle sur la case : lisible en petit, par-dessus l'icône, et on sent les 6 s passer ?
- [ ] Préparer trois points, attirer la foule, sauter dedans, allumer au quatrième : le geste se fait-il sans réfléchir ?
- [ ] La touche allumée part pendant un coup simple, juste après qu'il a porté.
- [ ] À l'épée, 6 s d'attente pour le Coup brutal éteint. À la dague 3,6 s, à la hache 9,6 s : l'arme change ce temps.
- [ ] L'info-bulle des touches 2 et 4 : la ligne « Allumée » se comprend.
- [ ] La carte violette « Trois coups » : son texte tient dans la carte, et trois points s'affichent au lieu de quatre.
- [ ] Avec un bouclier, la touche restée allumée se remarque.
- [ ] Le Tourbillon allumé n'a pas de dégâts à doubler : il part tout de suite, c'est tout, en attendant le Rocher de feu.
- [ ] Un gros coup enlève tout ce qu'il vaut dès la vague 4, et Luthien n'annonce plus d'os ensorcelés.

## À lancer au coucher

- [ ] La liste complète des tests.
- [ ] Dedans, `test_premiere_amelioration`, `test_cartes_personnage` : une carte de plus dans le tirage.
- [ ] Dedans, `test_couleur_des_armes`, `test_vagues_solides`, `test_elephant_de_vague`, `test_sortie_de_terre` : plus de limite de 65 % par coup.
- [ ] `test_pouvoirs` : « les météores touchent le dragon à 12 m du sol » est rouge depuis que le dragon de l'île se pose, avant les quatre coups.
- [ ] `test_magicien` : le Baiser de dragon qui touche le dragon vert à 25 m en vol est rouge aussi avant les quatre coups.
- [ ] `test_six_sorts` : deux rouges sur la jauge du coup ultime, à l'arme blanche. Les dégâts doublés la remplissent plus vite : contre Cethiel, 55 s pour l'elfe au lieu de 67 à l'arc et 63 à l'arbalète, contre un dragon 11 s à l'arc et 8,5 s à l'arbalète au lieu de 17 et 15. À régler avec la force, à l'étape 4, puis corriger la phrase sur la jauge dans `MON_JEU_CONTEXT.md`.
- [ ] À la réunion avec la carte des mines : elle ne reçoit rien, `quatre_coups` y reste éteint. Vérifier que son Coup brutal se charge toujours en quatre coups et que sa limite par coup est toujours là (`os_ensorceles` dans `assauts_ennemis.json`).

## Réglages

`quatre_coups` dans `scripts/bdd/data/styles.json` : `coups`, `duree_s`, `degats_en_plus`, `part_d_etourdissement`, `reste_allumee`, `part_d_armure`.
L'attente du Coup brutal éteint : `scripts/bdd/data/jeanzantest/capacites.json`.
