# L'esquive parfaite dans le combat final : à brancher plus tard

Écrit, relu, jamais lancé. Le jeu ne lit pas ce dossier : ce sont des changements prêts à appliquer, un fichier par adversaire, en attendant que leurs combats soient dans `main`.

Le but : un dash au tout dernier moment y rend aussi le prochain sort immédiat ([#476](https://github.com/Chakapif/mon-jeu/pull/476)). Aucune règle des combats ne change.

## Mettre en place

Une fois #476 et la PR du combat dans `main` : nouvelle branche depuis `main`, puis `git cherry-pick f87e4a62e 2261d4a25` (le Griffon, et les coups que le dash traverse), puis `git apply -C1 <fichier>` (`-C1` : deux lignes voisines ont changé avec le Ver réaliste, #515).

| Fichier | Après la PR | Écrit sur |
|---|---|---|
| `1-sorcier.patch` | #486 | `cb0e39244` |
| `2-ver.patch` | #482, puis #515 | `5e45076cb` |
| `3-kraken.patch` | #466 | `59878190e` |
| `4-phenix.patch` | #458 | `ceda6fd7b` |
| `5-foudre.patch` | #485 | `5c7008628` |

Un fichier appliqué se supprime d'ici ; le dossier disparaît avec le dernier.

## Ce qui ne compte pas, exprès

- Le cercle à sauter du Sorcier : c'est le saut qui l'évite, pas le dash.
- Les obstacles rouges de la Foudre et du Kraken : le dash y sert à passer.
- Se jeter dans le jet du cœur du Ver quand il coule déjà : il se juge une fois, quand il arrive.
- Les coups qui se parent.

## À tester

1. `scripts/test_coups_d_adresse.gd` : trois vérifications de plus, pour un coup que le dash traverse.
2. `scripts/test_boss_final_air.gd -- seulement=dernier_moment`, puis le test entier.
3. Les tests de chaque combat : aucune règle ne doit avoir bougé.
4. À écrire avec chaque combat : un dash au dernier moment contre un de ses coups. Fait pour le Griffon seulement.
5. La durée de chaque combat avec et sans `esquive_parfaite`, avec un pilote qui attend le dernier moment. S'il raccourcit, c'est la vie de l'adversaire qui monte, pas l'esquive qui faiblit.
