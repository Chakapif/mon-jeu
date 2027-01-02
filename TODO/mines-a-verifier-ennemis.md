# Les mines, les ennemis : à vérifier avant la fusion

## Déjà contrôlé
- `scripts/test_mines_ennemis.gd` et `scripts/test_mines.gd` passent.
- 72 gobelins autour du héros, fenêtre de 1280 x 720 sans limite d'images : 176 images par seconde en moyenne, 77 dans les pires moments. Même mesure avec 72 squelettes sur Jeanzantest : 92 et 54, mais son décor est aussi bien plus grand.

## À lancer au coucher
- La liste complète des tests, surtout Jeanzantest : `test_brute.gd`, `test_elephant_de_vague.gd`, `test_tireurs_de_vague.gd`, `test_herse.gd`.
- Les images par seconde dans les manches 9 et 10 entières, avec trolls, grand troll, archers et sorts.
- Une partie des mines quittée puis reprise avec un grand troll vivant : lui et ses deux archers doivent revenir.

## À regarder en jouant
- Le rideau rouge du troll : assez visible sans cacher la foule ?
- La charge du grand troll dans la grande salle : assez de place pour l'esquiver ?
- Dans le noir, l'archer et le têtu se distinguent-ils des autres gobelins ?
- Les corps qui s'envolent : assez drôles, ou trop ?

## Fait à la réunion
- Les gobelins pressés dans les manches 2, 4, 5, 7, 8, 9 et 10, et le bruit d'arbalète des archers.

## Reste
- Un son de mort de gobelin : l'actuel est un bruit d'os.
