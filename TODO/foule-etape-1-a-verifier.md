# La foule qui presse, étape 1 : à vérifier avant la fusion

## Déjà contrôlé
- Sans fenêtre : `foule`, `mines_manches` et `danger` (pas modifié) passent.
- Encerclé, immobile, sans armure, la foule seule : mort en 3,0 s à la manche 1 (10 gobelins), 2,3 s à la 5 (20), 2,1 s à la 10 (30). Avant : 9,1 s, 5,3 s et 3,1 s.
- Trente gobelins tiennent dans 1,6 m autour du héros.

## À lancer au coucher
- [ ] La liste complète (`outils/verifier.sh`), et d'abord : `six_sorts`, `sorts`, `bulle`, `encaisse`, `vagues_chateau`, `assaut`, `tireurs_de_vague`, `elephant_de_vague`, `butin_trois_parts`, `reglages_cartes`, `donnees`.
- [ ] Les mines : `mines`, `mines_ennemis`, `mines_lieu`, `mines_demon`, `mines_partie`.
- [ ] Le robot débutant aux manches 1, 2 et 3. Il ne gagnait déjà la 3 que 8 fois sur 18.
- [ ] Chaque classe et chaque mélange d'équipement aux manches 5 et 10.
- [ ] Les images par seconde avec une fenêtre, 72 gobelins, système éteint puis allumé : pas plus de 5 % d'écart.
- [ ] `ennemis_debout` : ceux qui frappent tous restent bien arrêtés, sinon le calcul coûte plus cher.

## À regarder en jouant
- [ ] Au tout début, sans tenue, le héros n'a que ses touches 1 et 2. La foule ne l'agrippe donc pas et ne le renverse pas, elle frappe seulement plus fort.
- [ ] Une touche de 2 à 6 donne environ une seconde sans coup, car ceux qui collent reculent de 2 m. Trop facile ? Baisser `agrippe.recul_m`.
- [ ] Immobile face à une foule qui arrive d'un seul côté, on meurt souvent avant d'être renversé : le cercle n'a pas le temps de se fermer.
- [ ] À l'intérieur du tombeau, derrière la herse fermée : trois gobelins collés à la grille peuvent-ils agripper le héros à travers ?
- [ ] La fuite : un gobelin collé au flanc du tombeau hésite jusqu'à deux secondes avant de partir. Il le faisait déjà avant.
