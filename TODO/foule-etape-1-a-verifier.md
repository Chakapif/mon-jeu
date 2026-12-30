# La foule qui presse, étape 1 : à vérifier avant la fusion

Remplacé par `foule-a-verifier.md` : des réglages ont changé depuis.

## Déjà contrôlé
- Sans fenêtre : `foule`, `mines_manches` et `danger` (pas modifié) passent.
- Encerclé, immobile, sans armure, la foule seule : mort en 3,0 s à la manche 1 (10 gobelins), 2,3 s à la 5 (20), 2,1 s à la 10 (30). Avant : 9,1 s, 5,3 s et 3,1 s.
- Trente gobelins tiennent dans 1,6 m autour du héros.
- Les signes : `foule_signes` passe (60 contrôles). Rien n'a été vu ni entendu dans le jeu : le test sait ce qui est montré, où et quand, pas si c'est beau.
- Le hurlement, mesuré sur les fichiers : 14 à 19 dB au-dessus du reste pendant qu'il sonne.
- Sans fenêtre, 72 gobelins autour du héros : 15,5 ms de calcul par image éteint, 15,0 allumé (trois essais chacun, médianes). Le dessin n'y est pas.

## À lancer au coucher
- [ ] La liste complète (`outils/verifier.sh`), et d'abord : `impact`, `combats_dynamiques`, `six_sorts`, `sorts`, `bulle`, `encaisse`, `vagues_chateau`, `assaut`, `tireurs_de_vague`, `elephant_de_vague`, `butin_trois_parts`, `reglages_cartes`, `donnees`.
- [ ] Les mines : `mines`, `mines_ennemis`, `mines_lieu`, `mines_demon`, `mines_partie`.
- [ ] Le robot débutant aux manches 1, 2 et 3. Il ne gagnait déjà la 3 que 8 fois sur 18.
- [ ] Chaque classe et chaque mélange d'équipement aux manches 5 et 10.
- [ ] Les images par seconde avec une fenêtre, 72 gobelins, système éteint puis allumé : pas plus de 5 % d'écart.
- [ ] `ennemis_debout` : ceux qui frappent tous restent bien arrêtés, sinon le calcul coûte plus cher.

## À regarder et à écouter en jouant, les signes
- [ ] Les yeux rouges des gobelins, et ceux des archers sous leur casque : bien placés ? Trop gros ? (`grossis_m` dans `foule_yeux.gdshader`, `yeux` dans `assauts_ennemis.json`)
- [ ] Le cercle rouge, dessiné par-dessus la foule : se lit-il au milieu de trente gobelins ?
- [ ] Les bras tendus : pas de coude à l'envers.
- [ ] Le hurlement : assez fort, sans grésiller, casque et haut-parleurs. (`foule_hurle` dans `sons_mines.json`)
- [ ] La première alerte ne fige pas l'image : tout est dessiné une fois d'avance.
- [ ] Le héros frappé dix fois par seconde rejoue son geste « touché » sans arrêt : reste-t-il figé ?

## À regarder en jouant
- [ ] Au tout début, sans tenue, le héros n'a que ses touches 1 et 2. La foule ne l'agrippe donc pas et ne le renverse pas, elle frappe seulement plus fort.
- [ ] Une touche de 2 à 6 donne environ une seconde sans coup, car ceux qui collent reculent de 2 m. Trop facile ? Baisser `agrippe.recul_m`.
- [ ] Immobile face à une foule qui arrive d'un seul côté, on meurt souvent avant d'être renversé : le cercle n'a pas le temps de se fermer.
- [ ] À l'intérieur du tombeau, derrière la herse fermée : trois gobelins collés à la grille peuvent-ils agripper le héros à travers ?
- [ ] La fuite : un gobelin collé au flanc du tombeau hésite jusqu'à deux secondes avant de partir. Il le faisait déjà avant.
