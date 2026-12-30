# La bourse de Luthien, la vie perdue en gris, le château réparé : à vérifier avant la fusion

Les tests tournent sans image : personne n'a encore vu ces trois changements à l'écran.

## À regarder en jeu, sur Jeanzantest

- [ ] Le choix après une vague : « Une bourse d'or, 1 or ». Prend-on encore l'amélioration ou le bisou de temps en temps ?
- [ ] Dans une grosse foule, la barre grise : les coups s'additionnent tant qu'ils se suivent à moins de 0,8 s.
  Le nombre peut donc dépasser la vie du héros s'il boit une potion en plein combat. Est-ce gênant ?
- [ ] Chez Gaspard, à droite de la bourse : le bouton « Réparer le château : 60 % à 85 %, 1 or ». Le voit-on tout de suite ?
- [ ] Répare-t-on le château de temps en temps, sans que ce soit à chaque vague ?

## À lancer au coucher

- [ ] `test_vagues_chateau.gd`, `test_quitter_la_vague.gd`, `test_partie_neuve.gd` et `test_restart.gd` :
  une donnée de plus dans la partie écrite (les crans du prix), pas relancés depuis.
- [ ] `test_ecran_cartes.gd`, `test_marchand.gd`, `test_blancs_en_or.gd` et `test_petits_nombres.gd` : voisins, pas relancés.
- [ ] La liste complète des tests.
- [ ] À la réunion avec la carte des mines : si elle allume `assauts`, le bouton de Gaspard y parlera d'un château.
  `"actif": false` dans la clé `reparation` d'`assauts.json` l'éteint.

## Réglages

- `scripts/bdd/data/styles.json`, `maelle`, `or` : la bourse, en cuivre (10000 = 1 or).
- `scripts/bdd/data/assauts.json`, `reparation` : la part de vie rendue, le prix, et par combien il monte.
- `scripts/bdd/data/degats_recus.json` : la durée du gris, la même sur toutes les cartes.

## L'or gagné, mesuré le 30/12

400 parties tirées au sort, tous les corps fouillés et tout l'équipement revendu, en argent (100 = 1 or) :

| Vague | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Hors bourse | 9 | 13 | 20 | 25 | 34 | 61 |
| Avec la bourse | 109 | 113 | 120 | 125 | 134 | 161 |

La bourse paie donc une réparation ou un objet vert par vague. Sans jamais la prendre, une seule réparation vers la vague 5.
