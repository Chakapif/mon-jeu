# Les mines : le décor et les sons

Les choix de la personne, mis en forme le 30 décembre 2026.
**Tout est posé dans la carte des mines**, sauf ce qui est dit dans « Ce qui manque ».
Personne n'a encore écouté ces sons : ce qui reste à regarder et à écouter est dans [`TODO/mines-modeles-a-verifier-decor-et-sons.md`](../../TODO/mines-modeles-a-verifier-decor-et-sons.md).

## Où c'est

| Quoi | Dossier |
|---|---|
| Scènes prêtes à poser, avec leurs formes solides | `scenes/mines/decor/` |
| Modèles, images et matières | `assets/mines/decor/` |
| Sons | `assets/sons/mines/` |
| Musique du démon | `assets/musiques/mines/` |
| Le petit script des feux | `scripts/mines/decor/feu.gd` |
| Les outils qui ont tout fabriqué | `outils/mines_decor/` |

## Où c'est posé

| Quoi | Où dans la carte | Script |
|---|---|---|
| Cercueil, plaque vers la porte, marteau dessus | le tombeau (0, 28) | `scripts/mines/lieu_tombeau.gd` |
| Six piliers bleu et or de 13 m, quatre niches, autel, urnes, bougies, tapis, deux braseros en cage | la salle du tombeau | le même |
| Six piliers bleu et or de 26 m, le long de l'allée ; six colonnes antiques, derrière | la grande salle | `scripts/mines/lieu_salle.gd` |
| Deux gardiens et deux grandes vasques | de part et d'autre de la porte, dehors | le même |
| Le cadre de la porte, sur les deux faces du mur | (0, 0) | le même |
| Les deux battants : fermer, ouvrir, enfoncer, casser | (0, 0) | `scripts/mines/lieu_porte.gd` |
| Arches des galeries et du boyau, pierres à runes, rochers | les murs de la grande salle | `scripts/mines/lieu_salle.gd` |
| Pont du vide, vasques, braseros en coupe | la galerie du nord | `scripts/mines/lieu_galeries.gd` |
| Cadres, longs rails, un wagonnet de chaque sorte, tonneaux, jarres, outils, os, gravats | la galerie de l'est | le même |
| Quel fichier pour quel son | les mines seulement | `scripts/bdd/data/mondes/mines/sons_mines.json` |
| Caverne, gouttes, foule, cris, musique du démon | partout | `scripts/mines/lieu_sons.gd` |

- **La porte garde les règles de la herse** : seuls les ennemis s'y heurtent, elle tient aussi longtemps, le troll la casse d'un coup. Les battants ne sont qu'un dessin.
- **L'arche du nord est posée sur deux piles de 7 m** : le démon à venir a des ailes de 14,1 m à la marche. Rien au-dessous de 15 m sur son chemin, et `test_mines_lieu` le contrôle.
- **Une carte peut avoir ses sons** : un fichier `sons.json` ou `sons_*.json` dans son dossier remplace les communs, un par un (`scripts/sons.gd`). Les autres cartes n'en ont pas, rien n'y change.

## Les règles de pose

- En mètres, à la vraie taille : poser à l'échelle 1.
- Le milieu du bas est au point zéro, sauf les rails et la salle des rois (voir plus bas).
- La face regarde vers +Z, le sud.
- Tout ce qui est solide est sur la couche 1, le décor. Rien de solide au-dessus d'un passage.
- Une matière est partagée par toutes les pièces du même ensemble : la répéter ne coûte presque rien.
- Une scène quand la pièce est solide, le `.glb` seul quand on la traverse.

## Le décor

Tailles : largeur (x), hauteur (y), longueur (z).

### Le tombeau

| Pièce | À poser | Taille | Triangles | Remplace |
|---|---|---|---|---|
| Cercueil des rois sur ses deux marches | `scenes/mines/decor/cercueil_des_rois.tscn` | 4,8 x 2,5 x 6,6 m | 1 192 | la tombe de blocs, à la place `tombeau` (0, 28) |
| Salle des rois entière | `scenes/mines/decor/salle_des_rois.tscn` | 16,3 x 6,9 x 22,6 m | 13 829 | rien : elle est en plus |
| Marches du tombeau | `scenes/mines/decor/marches.tscn` | 3,8 x 2,0 x 2,2 m | 1 304 | rien |
| Niche gravée | `scenes/mines/decor/niche.tscn` | 2,9 x 3,7 x 1,0 m | 376 | les runes en barres sur les murs |
| Petit pilier | `scenes/mines/decor/petit_pilier.tscn` | 0,8 x 2,1 x 1,1 m | 364 | rien |
| Mur, sol, plinthe | `assets/mines/decor/mur_crypte.glb`, `sol_crypte.glb`, `plinthe.glb` | carreaux de 6,94 m | 2, 2 et 14 | rien |
| Tapis bleu | `assets/mines/decor/tapis.glb` | 2,6 x 11,8 m | 12 | rien |
| Trois bougies | `assets/mines/decor/bougies.glb` | 0,24 x 0,42 x 0,35 m | 294 | rien |

- Le socle a les mêmes marches que la tombe d'aujourd'hui (4,8 x 6,6 puis 3,8 x 5,6 m) : la foule l'entoure pareil.
- Le dessus est à 2,5 m au lieu de 2 m. Le marteau posé dessus est donc à remonter de 50 cm.
- La plaque d'or est au sud. Pour qu'elle regarde la porte, tourner de 180 degrés.
- La salle des rois a son point zéro **au milieu de son entrée** et s'étend vers le nord. Son estrade est à 1,74 m, ses pentes se montent. Elle n'a pas de plafond ni de quatrième mur.
- Bougies éteintes : cacher le nœud `Flammes`.
- Le drap et la bannière à tête de loup sont retirés. Toutes les écritures d'origine sont effacées et remplacées par douze signes à nous : montagne, gemme, pioche, marteau, porte, escalier, flamme, wagonnet, couronne, chope, maillon, sablier.

### Les colonnes et le gardien

| Pièce | À poser | Taille | Triangles | Remplace |
|---|---|---|---|---|
| Pilier bleu et or | `scenes/mines/decor/pilier_bleu.tscn` | 3,5 x 13 x 3,5 m | 998 | un des piliers de la salle du tombeau (x = ±15) |
| Le même, double | `scenes/mines/decor/pilier_bleu_haut.tscn` | 3,5 x 26 x 3,5 m | 1 996 | une des douze colonnes de la grande salle |
| Colonne antique | `scenes/mines/decor/colonne_antique.tscn` | 3,6 x 13 x 3,4 m | 3 000, puis 700 au loin | un des piliers de la salle du tombeau |
| La même, double | `scenes/mines/decor/colonne_antique_haute.tscn` | 3,6 x 26 x 3,4 m | 6 000, puis 1 400 au loin | une des douze colonnes |
| Gardien au marteau | `scenes/mines/decor/gardien.tscn` | 4,2 x 6,0 x 4,2 m | 946 | une statue, à x = ±9,6 |

- La colonne antique avait 12 272 triangles. Elle change de version à 45 m, toute seule.
- À x = ±16, l'allée du démon commence à 2 m du centre : la colonne et le pilier y tiennent.
- Gardien : le mettre à z = -2,1, le dos dans le mur, pour laisser l'allée libre. Les statues d'aujourd'hui font 9 m. Agrandi à 1,5, il fait 9 m aussi, mais 6,3 m de large.

### Les passages

| Pièce | À poser | Taille | Passage libre | Triangles | Remplace |
|---|---|---|---|---|---|
| Porte naine | `scenes/mines/decor/porte_naine.tscn` | 7,2 x 9,1 x 1,6 m | 4,1 x 5 m | 1 062 | le cadre de la porte (0, 0), et la herse si on le veut |
| Arche | `scenes/mines/decor/arche.tscn` | 10,4 x 8,1 x 4,2 m | 3,9 x 5,8 m | 1 134 | rien |
| Arche de galerie | `scenes/mines/decor/arche_de_galerie.tscn` | 22,2 x 12,3 x 3,8 m | 16 x 10 m | 1 980 | l'entrée des trois galeries |
| Arche de boyau | `scenes/mines/decor/arche_de_boyau.tscn` | 12,5 x 6,9 x 2,1 m | 9 x 5,6 m | 1 980 | l'entrée du boyau |
| Pont | `scenes/mines/decor/pont.tscn` | 5,9 x 3,5 x 20,3 m | chemin de 4,1 m | 440 | rien |
| Pont du vide | `scenes/mines/decor/pont_du_vide.tscn` | 14 x 2,5 x 29,4 m | chemin de 9,8 m | 440 | le pont plat de la galerie du nord (z de -104 à -76) |

- Le pont du vide monte de 1,8 m au milieu, sous la limite de 1,9 m où le jeu croit qu'on est « monté sur la roche ». Il est plus long que le trou d'1,4 m : le centrer à z = -90.
- Sur un pont, les ennemis suivent-ils la bosse ? À essayer avec de vrais ennemis, c'est dans la liste à vérifier.

**La porte, pour l'ouvrir et la casser.** Sous `Modele` :

- `Cadre` et `Tympan` (les planches au-dessus de 5 m, et la poutre) ne bougent pas.
- `BattantGauche` et `BattantDroit` ont leur point zéro sur leur gond. Ouvrir : `rotation:y` de 0 à 95 degrés à gauche, à -95 à droite. Ils s'ouvrent alors vers le nord, l'autre signe ouvre vers le sud.
- Chaque battant a un `Corps` solide qui tourne avec lui.
- Chaque planche, ferrure et poignée est un nœud à part, avec son point zéro au milieu : `PlancheG1` à `PlancheG4`, `FerrureG1`, `FerrureG2`, `PoigneeG1`, et les mêmes avec `D`. Casser : les faire voler une par une avec un tween, comme `_tomber_en_morceaux()` de `scripts/herse.gd` le fait des barreaux, et couper `Corps/Forme`.

### Les feux

| Pièce | À poser | Taille | Triangles | Remplace |
|---|---|---|---|---|
| Grande vasque | `scenes/mines/decor/vasque.tscn` | 1,2 x 2,0 x 1,2 m | 1 265 | `assets/chateau_nord/objets/brasero.glb` |
| Brasero en cage | `scenes/mines/decor/brasero_cage.tscn` | 1,1 x 1,9 x 1,1 m | 1 853 | le même |
| Brasero en coupe | `scenes/mines/decor/brasero_coupe.tscn` | 1,1 x 1,8 x 1,1 m | 1 795 | le même |

- Leur nœud `Feu` est la torche du jeu (`scenes/effets/flamme_torche.tscn`), une `OmniLight3D`.
- Pour l'arrivée du démon : ajouter ce `Feu` à `lieu.torches`. `lieu.gd` baisse la lumière puis la cache, et les braises se cachent avec. Les charbons noirs restent.

### La mine

L'écart entre les rails est de **1 m pour les trois ensembles** : tout wagonnet roule sur tout rail. Les rails provisoires sont écartés de 1,6 m.

| Pièce | À poser | Taille | Triangles |
|---|---|---|---|
| Wagonnet de la mine | `scenes/mines/decor/wagonnet_mine.tscn` | 1,5 x 1,8 x 2,6 m | 596 |
| Wagonnet rouillé | `scenes/mines/decor/wagonnet_rouille.tscn` | 1,2 x 1,4 x 1,7 m | 2 399 |
| Rails de la mine : droit, courbe, aiguillage, croisement | `assets/mines/decor/rail_mine_*.glb` | carreau de 3 m | 152 à 1 016 |
| Longs rails : droit, abîmé, décalé | `assets/mines/decor/rail_droit.glb`, `rail_abime.glb`, `rail_decale.glb` | 6,67 m de long | 376 à 452 |
| Virages | `assets/mines/decor/rail_petit_virage.glb`, `rail_grand_virage.glb` | 3,33 et 6,67 m de rayon | 376 et 568 |
| Rails qui montent | `assets/mines/decor/rail_cote.glb`, `rail_cote_abimee.glb`, `rail_virage_en_cote.glb` | 1,67 m de montée | 416 à 568 |
| Cadre de tunnel | `scenes/mines/decor/cadre_de_mine.tscn` | 15,6 x 6,4 m, passage 13 x 5,7 m | 120 |
| Pioche, pelle, marteau | `assets/mines/decor/pioche.glb`, `pelle.glb`, `marteau.glb` | 1,1 à 1,5 m de haut | 142 à 184 |
| Jarres et tonneau | `scenes/mines/decor/jarre_ronde.tscn`, `jarre_haute.tscn`, `tonneau.tscn` | 0,9 à 1 m de haut | 268 à 520 |
| Seau | `assets/mines/decor/seau.glb` | 0,5 m de haut | 236 |
| Barrière | `scenes/mines/decor/barriere.tscn` | 2,3 x 1,3 m | 48 |

- Ils remplacent `assets/mines/lieu/wagonnet.glb`, les rails en boîtes, les cadres de tunnel et les caisses.
- Les longs rails partent du point zéro et vont vers +Z. Les suivants se posent à leur bout.
- Un wagonnet sur des rails se pose à 15 cm de haut.
- Wagonnet rouillé, gestes de l'`AnimationPlayer` : `rouler` (1,7 s, tourne sans fin), `roue_crevee` (1,0 s), `demonter` (1,9 s, les morceaux s'écartent et restent en l'air : le cacher à la fin).
- Wagonnet de la mine, pas de geste : tourner `RouesAvant` et `RouesArriere` autour de leur axe x.

### Les pierres, les os et les débris

| Pièce | À poser | Taille | Triangles | Remplace |
|---|---|---|---|---|
| Pierre dressée à runes | `scenes/mines/decor/pierre_dressee.tscn` | 1,3 x 3,2 x 1,1 m | 2 128 | les runes en barres |
| Tas d'os | `assets/mines/decor/tas_d_os.glb` | 1,1 x 0,5 x 1,0 m | 560 | rien |
| Gravats, gravats de bois | `assets/mines/decor/gravats.glb`, `gravats_de_bois.glb` | 1,4 et 1,3 m de large | 144 et 108 | les gravats KayKit |
| Rochers | `scenes/mines/decor/rochers.tscn`, `rochers_hauts.tscn`, `roche_1.tscn` à `roche_3.tscn` | 1,4 à 2,4 m de large | 34 à 364 | les gravats KayKit |
| Urnes | `scenes/mines/decor/urne_ronde.tscn`, `urne_carree.tscn` | 0,6 x 0,84 m | 230 et 218 | rien |
| Autel | `scenes/mines/decor/autel.tscn` | 2,3 x 1,1 x 1,4 m | 166 | rien |

- Les gravats et les os se traversent : ils ne gênent pas la foule.

## Les sons

Tous en `.ogg`. Ils ont été mesurés, jamais écoutés.

- **Événement** : une voie, ses 400 ms les plus fortes à -16 dB, départ au plus 15 ms après l'appel, sauf un élan qui monte.
- **Boucle** (son nom finit par `_boucle`) : -22 dB en moyenne, réglée pour tourner sans fin.
- **Musique** : -13 dB, comme la musique de combat du jeu.

Dossier `assets/sons/mines/` :

| Famille | Fichiers | Durée | Remplace |
|---|---|---|---|
| Tambour géant | `tambour_geant_coup`, `tambour_geant_annonce`, `tambour_geant_boucle` | 1,5, 5,8 et 14,6 s | `coup` : l'événement `tambour` ; `annonce` : `tambour_annonce` |
| Quatre gros tambours | `tambours_annonce`, `tambours_loin_boucle` | 5,5 et 46,1 s | au choix, `tambour_annonce` |
| Gobelins | `gobelins_cri_1` à `6`, `gobelins_foule_boucle` | 1,4 à 2,4 s, 22 s | les voix des gobelins |
| Troll | `troll_grognement_1` à `6`, `troll_grognement_court_1` et `2`, `troll_voix_1` à `3` | 0,9 à 3,5 s | `coup_annonce` du troll |
| Démon | `demon_rugissement_1` à `4`, `demon_rugissement_long` | 1,9 à 5,9 s | l'événement `rugissement` du démon |
| Souffle de feu | `demon_feu_1` à `4` | 4,2 à 4,3 s | `boule_de_feu` du démon |
| Bélier | `porte_belier_1` à `5`, `porte_coup_1` à `5` | 0,6 à 1,6 s | `coups_a_la_porte`, et `herse_coup` |
| La porte casse | `porte_brisee` | 2,7 s | `herse_casse`, si la porte remplace la herse |
| Feu | `feu_crepitement_boucle`, `feu_grondement_boucle`, `feu_rafale` | 10,4, 20 et 2,4 s | rien ; `feu_rafale` quand les torches s'éteignent |
| Caverne | `caverne_grondement_boucle`, `caverne_vraie_boucle`, `caverne_goutte_1` à `6` | 5,9 s, 1 min, 0,7 à 0,9 s | rien : la mine est muette |
| Fouet | `fouet_claquement`, `fouet_sec`, `fouet_serie_1` à `5`, `fouet_tournoie` | 0,7 à 1,1 s, 5,1 s | `coup_annonce` et `choc` du démon |

Musique : `assets/musiques/mines/demon_boucle.ogg`, 2 min 04. C'est exactement 88 mesures de « Clash Defiant », sans raccord en plein milieu d'une mesure.

- Dans `scripts/bdd/data/sons.json`, mettre toutes les variantes dans `fichiers` : le jeu en tire une au hasard.
- Les sons provisoires étaient rejoués plus graves et poussés de 4 à 8 dB. Avec ceux-ci, partir de `"ton": 1.0` et `"volume_db": 0`.
- Les ambiances se règlent ensuite plus bas que les coups. Pour `caverne_vraie_boucle`, commencer à -8 dB : l'enregistrement était très faible, son souffle est remonté avec lui, puis atténué.

## Ce qui manque

- Pas posés, faute de place prévue : la salle des rois entière, les marches du tombeau, le petit pilier, la petite arche, le petit pont, la barrière, les rails courbes et en pente. La salle des rois ferait un nouveau passage : à décider avec la personne.
- Pas branchés : `tambour_geant_boucle`, `tambours_loin_boucle` et `fouet_tournoie`.
- Le gardien fait 6 m. Les statues de blocs en faisaient 9.
- Le démon de feu, les gobelins, le troll et le nain sont faits par d'autres.
- Le démon : pas de bruit de pas ni de cri de mort choisi. `demon_rugissement_long` peut servir de cri de mort.
- Le jeu n'a pas d'écran de crédits (`TODO.md`, « Écran de crédits »). Les auteurs en CC-BY sont dans `assets/CREDITS.md`, `assets/mines/decor/CREDITS.md` et les `License.txt`. **Avant de distribuer le jeu, il faudra les citer dedans.**

## Refaire une pièce

- Modèles : `outils/mines_decor/fabriquer.py`, avec un nom de groupe pour ne refaire que lui.
- Scènes et réglages d'import : `outils/mines_decor/scenes.py`.
- Sons : `outils/mines_decor/sons.py`, avec un nom de son pour ne refaire que lui.
- Contrôle sans fenêtre : `godot --headless --path . -s res://outils/mines_decor/verifier.gd`.
