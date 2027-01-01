# La bourse, la vie en gris, le château réparé, le château qui souffre : à vérifier avant la fusion

Les tests tournent sans image : personne n'a encore vu ni entendu ces changements.

## À regarder en jeu, sur Jeanzantest

- [ ] Le choix après une vague : « Une bourse d'or, 1 or ». Prend-on encore l'amélioration ou le bisou de temps en temps ?
- [ ] Dans une grosse foule, la barre grise : les coups s'additionnent tant qu'ils se suivent à moins de 0,8 s.
  Le nombre peut donc dépasser la vie du héros s'il boit une potion en plein combat. Est-ce gênant ?
- [ ] Chez Gaspard, à droite de la bourse : le bouton « Réparer le château : 60 % à 85 %, 1 or ». Le voit-on tout de suite ?
- [ ] Répare-t-on le château de temps en temps, sans que ce soit à chaque vague ?

### Le château qui souffre (#749)

Pour tout voir vite : `/vague 5`, laisser entrer la foule, puis `/chateau 50` et `/chateau 20`.

- [ ] Les squelettes autour du donjon : comprend-on d'un coup d'œil qu'ils le cassent ?
- [ ] En s'approchant à 20 m, ils lâchent le mur et se jettent sur le héros. Est-ce toujours aussi bon de sauter dedans ?
- [ ] Le bruit sourd (`mur_frappe`) : assez fort depuis la porte, pas pénible quand ils sont soixante ?
- [ ] Les éclats de pierre : assez gros pour se voir de 20 m ?
- [ ] La fumée sous 60 %, les flammes sous 30 % : bien placées sur le donjon, visibles de dehors, de jour comme de nuit ?
- [ ] Quitter la partie pendant qu'ils frappent le donjon, puis la rouvrir : sont-ils toujours au pied du mur ?
- [ ] Les flammes de la terrasse ne brûlent pas le héros qui y monte. Est-ce gênant ?
- [ ] « 12 squelettes dans la cour ! », en rouge à droite du mot « Château » : lisible en plein combat ?
- [ ] « Le château est tombé. La partie est finie. » : croit-on encore à un coup invisible ?
- [ ] Les images par seconde avec l'image : seul le calcul est mesuré, pas le dessin.
  Avec 72 squelettes au pied du donjon, sans fenêtre : 131 images par seconde avec comme sans ces ajouts.

## À la réunion avec la carte des mines

- Les deux branches ajoutent `Assaut.mot()` et la clé `mots` d'`assauts.json` : garder une seule fonction, et mettre les deux listes ensemble.
- `mots` des mines remplace la liste entière. Il lui faut en plus : `partie_finie`, `dedans_un`, `dedans`,
  et `noms` avec ses familles d'ennemis (`gobelin`, `troll`) et `autres`. `tombe` y est déjà.
- `siege` : mettre le tombeau dans `centre`. Avec `"rangs": 0`, les gobelins gardent leurs places à eux,
  et seuls les éclats et le bruit viennent d'ici. Sans cette clé, ils chercheraient le donjon de Jeanzantest.
- `abime` : `"actif": false`, ou les points de fumée et de feu du tombeau. Sans cela, un feu brûlerait dans le vide.

## À lancer au coucher

- [ ] `test_herse.gd` et `test_reparation_du_chateau.gd` : la route de la foule et la barre du château ont changé, pas relancés depuis.
- [ ] `test_partie_neuve.gd` et `test_restart.gd` :
  une donnée de plus dans la partie écrite (les crans du prix), pas relancés depuis.
- [ ] `test_ecran_cartes.gd`, `test_marchand.gd`, `test_blancs_en_or.gd` et `test_petits_nombres.gd` : voisins, pas relancés.
- [ ] La liste complète des tests.
- [ ] À la réunion avec la carte des mines : si elle allume `assauts`, le bouton de Gaspard y parlera d'un château.
  `"actif": false` dans la clé `reparation` d'`assauts.json` l'éteint.

## Réglages

- `scripts/bdd/data/styles.json`, `maelle`, `or` : la bourse, en cuivre (10000 = 1 or).
- `scripts/bdd/data/assauts.json`, `reparation` : la part de vie rendue, le prix, et par combien il monte.
- `scripts/bdd/data/assauts.json`, `siege` : la place du donjon, l'écart entre deux ennemis au mur, l'attente entre deux bruits.
- `scripts/bdd/data/assauts.json`, `abime` : à quelle vie il fume et brûle, et où.
- `scripts/bdd/data/assauts.json`, `mots` : ce qui est écrit sur la barre et à la chute.
- `scripts/bdd/data/degats_recus.json` : la durée du gris, la même sur toutes les cartes.

## L'or gagné, mesuré le 30/12

400 parties tirées au sort, tous les corps fouillés et tout l'équipement revendu, en argent (100 = 1 or) :

| Vague | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Hors bourse | 9 | 13 | 20 | 25 | 34 | 61 |
| Avec la bourse | 109 | 113 | 120 | 125 | 134 | 161 |

La bourse paie donc une réparation ou un objet vert par vague. Sans jamais la prendre, une seule réparation vers la vague 5.

Depuis cette mesure, « D'autres cartes » coûte 2 or, puis 4, puis le double, et revient à 2 or au choix suivant (avant : 5 pièces d'argent).
C'est le même argent. Un seul appui prend environ l'or de deux vagues, bourses comprises : il ne reste alors ni réparation ni objet vert.
À compter avant de décider d'un prix.
