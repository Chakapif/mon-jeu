# L'esquive parfaite dans le combat final : à brancher plus tard

Écrit, relu, jamais lancé. Le jeu ne lit pas ce dossier : ce sont des changements prêts à appliquer, un fichier par adversaire, en attendant que leurs combats soient dans `main`.

Le but : un dash au tout dernier moment y rend aussi le prochain sort immédiat ([#600](https://github.com/Chakapif/mon-jeu/pull/600), dans `main` depuis le 29/12). Aucune règle des combats ne change.

## Mettre en place

Partir de cette branche, `chantier-esquive-parfaite-esprits-3`, reposée sur `main`. Elle contient déjà le Griffon tel qu'il est dans `main`, et les coups que le dash traverse. Puis, pour chaque combat entré dans `main` : `git apply -C1 <fichier>` (`-C1` : une ou deux lignes voisines ont pu changer).

| Fichier | Après la PR | Vérifié sur |
|---|---|---|
| `1-sorcier.patch` | #486 | `cb0e39244` |
| `2-ver.patch` | #597 seule | `244f44900` |
| `2-ver-598.patch` | #597, puis #598 (à la place du précédent) | `0276aba91` |
| `3-kraken.patch` | #585 | `40e2d3b0d` |
| `4-phenix.patch` | #586 | `52c831e44` |
| `5-foudre.patch` | #555 | `cb57fe1be` |
| `6-griffon-587.patch` | #587, à la place du commit « Griffon » de cette branche pour `frappe.gd` ; garder son test | `4d636c6da` |

« Vérifié » veut dire : le changement s'applique et le code se lit sans erreur de syntaxe. Aucun n'a été lancé dans le jeu.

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
