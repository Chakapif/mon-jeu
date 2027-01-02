# La foule qui presse, étape 1 : ce qui reste à voir et à lancer

Remplace `foule-etape-1-a-verifier.md`, écrit avant les corrections.

## Déjà contrôlé, sans fenêtre
- `foule` (132 contrôles), `foule_signes` (61), `danger` (61, pas modifié) et `mines_manches` (31) passent.
- Immobile, manche 5, 20 gobelins posés autour : mort en 2,3 s sans armure, 3,6 s en chevalier complet.
- Sauter dedans, touche 2 à 0,5 s, sortie à 1,5 s, quatre essais par case. Vie perdue en moyenne, manches 1, 5 et 10 :
  chevalier sans armure 43, 38 et 50 %, magicien sans armure 35, 41 et 46 %, chevalier complet 24, 21 et 28 %.
- D'un essai à l'autre, ce même saut varie beaucoup : de 20 à 78 % à la manche 10.
- Le robot, trois parties par style : 9 gagnées sur 9 à la manche 1, 9 sur 9 à la 2, 5 sur 9 à la 3 (3 morts, 1 pas finie).
  Les trois morts sont celles du chevalier, et le troll fait plus des trois quarts des dégâts.
- Ses parties d'essai : chevalier, elfe et magicien, touches 1 à 5 pleines, le nain propose la manche 1.

## À lancer au coucher
- [ ] La liste complète (`outils/verifier.sh`), et d'abord : `impact`, `combats_dynamiques`, `six_sorts`, `sorts`, `bulle`, `encaisse`, `vagues_chateau`, `assaut`, `elephant`, `elephant_de_vague`, `tireurs_de_vague`, `brute`, `herse`, `butin_trois_parts`, `reglages_cartes`, `donnees`.
- [ ] Les mines : `mines`, `mines_ennemis`, `mines_lieu`, `mines_demon`, `mines_partie`.
- [ ] Chaque classe et chaque mélange d'équipement aux manches 5 et 10.
- [ ] Les images par seconde avec une fenêtre, 72 gobelins, système éteint puis allumé : pas plus de 5 % d'écart.
- [ ] `ennemis_debout` : ceux qui frappent tous restent bien arrêtés, sinon le calcul coûte plus cher.

## À préparer avant l'essai
- [ ] Lancer avec `--carte=mines` et `--sauvegarde=` suivi du fichier sans la fin `_mines` : le jeu l'ajoute lui-même.
- [ ] Mourir efface tout : le héros se réveille sans tenue, donc sans ses touches 3, 4 et 5, et la foule ne l'agrippe plus. Remettre une copie neuve de la partie à chaque lancement.

## À regarder en jouant, le danger
- [ ] La foule fait-elle peur ? Chaque mort est-elle comprise ?
- [ ] Assez de gobelins ? 10, 25, 45, 62 puis 75 à la manche 5. La première est la plus mince : 4 au plus autour du robot.
- [ ] Un sort libère, mais n'écarte plus personne : leurs coups déjà partis arrivent. Trop dur ? Monter `agrippe.recul_par_un_sort_m` (2, comme avant : le saut ne coûte presque plus rien).
- [ ] L'elfe saute dedans presque sans rien perdre : 4 à 7 % en moyenne. Son Tir multiple touche toute la foule, et un ennemi touché perd son coup. À revoir quand sa Flèche explosive arrivera.
- [ ] Manche 3, le troll contre le chevalier : trop, ou le danger voulu ?
- [ ] Manche 4 : 50 gobelins pressés courent à 11 m/s, le héros à 10. Peut-on encore attirer la foule derrière soi ?
- [ ] Manches 5 et 10 : un coup de troll ou de grand troll tue souvent avant la foule.
- [ ] Le coup ultime n'arrive qu'au niveau 10, vers la manche 7 (calculé). Avant, on ne peut pas l'attendre pour sauter dedans.
- [ ] Agrippé sans aucun sort prêt : seul « AGRIPPÉ » s'affiche, rien ne dit que les sorts se rechargent. Faut-il un mot ?
- [ ] Dos au mur, il est agrippé mais jamais renversé : une cachette trop sûre ?
- [ ] Relevé dans le tombeau, les gobelins lui en veulent encore 6 s : cela soulage-t-il trop le tombeau ?
- [ ] Trois gobelins collés à la herse fermée peuvent l'agripper à travers.
- [ ] Le grand troll n'annonce plus sa charge sur un héros à terre. Sa charge commencée avant la chute, elle, empêche la chute.
- [ ] Les tambours s'emballent dès dix gobelins dans le tombeau : l'entend-on à la manche 1 ?
- [ ] Au tout début d'une vraie partie, sans tenue, la foule n'agrippe pas et ne renverse pas : elle frappe seulement plus fort.
- [ ] La fuite : un gobelin collé au flanc du tombeau hésite jusqu'à deux secondes avant de partir. Il le faisait déjà avant.

## À regarder et à écouter en jouant, les signes
- [ ] Libéré par un sort, la foule reste collée : voit-on qu'on est libre ? Seul le mot disparaît et les bras retombent.
- [ ] Les yeux rouges des gobelins, et ceux des archers sous leur casque : bien placés ? Trop gros ? (`grossis_m` dans `foule_yeux.gdshader`, `yeux` dans `assauts_ennemis.json`)
- [ ] Le cercle rouge, dessiné par-dessus la foule : se lit-il au milieu de trente gobelins ?
- [ ] Les bras tendus : pas de coude à l'envers.
- [ ] Le hurlement : assez fort, sans grésiller, casque et haut-parleurs. (`foule_hurle` dans `sons_mines.json`)
- [ ] La première alerte ne fige pas l'image : tout est dessiné une fois d'avance.
- [ ] Le héros frappé dix fois par seconde rejoue son geste « touché » sans arrêt : reste-t-il figé ?
