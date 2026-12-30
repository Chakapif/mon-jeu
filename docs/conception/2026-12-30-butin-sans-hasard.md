# Butin sans hasard, et expérience (proposition, 30/12)

**Tout ce qui suit est un choix provisoire**, à trancher dans l'issue #9. Carte d'essai et grand siège seulement : la carte de jeu et Jeanzantest ne changent pas.

L'idée : **plus on avance, plus on s'équipe.** Rien n'est tiré au sort : chaque pièce a une source connue, toujours la même. Une quête, un lieu ou un boss donne sa pièce **la première fois que ce héros le réussit**. Une pièce gagnée se choisit en version **arme, arc ou magie** au moment où on la reçoit.

Seize emplacements sur la carte d'essai (`emplacements.json`, système `equipement_16`) : casque, cou, épaules, cape, torse, poignets, mains, ceinture, jambes, pieds, deux anneaux, deux bijoux, arme, bouclier. La longue-vue est à part.

## 1. La table des 40 heures (bon joueur, morts comprises)

Légende de l'état : **existe** (jouable sur la carte d'essai), **chantier** (une branche existe, pas encore dans le jeu), **à fabriquer** (rien n'existe encore), **à régler** (existe, il faut une version plus dure).

Le niveau de la colonne est celui du héros quand il gagne la pièce. **Une pièce gagnée suit ensuite le niveau du héros qui la porte** (choix provisoire) : sans cela, un bleu du niveau 20 serait plus faible qu'un vert du niveau 45 (le niveau multiplie la force par 6,9 du niveau 1 au niveau 60, la couleur seulement par 2,2), et seule la couleur doit compter.

### Acte 1 — de 0 à 6 h, niveaux 1 à 15 : du blanc puis du vert

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 0 h 00 | Départ | cadeaux de départ (arc, arbalète, pioche, hache) | outils et armes de tir | blanc | 1 | existe |
| 0 h 10 | Les premiers os | quête de Maëlle, trois squelettes | torse | blanc | 2 | existe |
| 0 h 20 | Chaque squelette | ennemi ordinaire : son arme blanche, au début | arme | blanc | 2 | existe (à rendre fixe) |
| 0 h 30 | Un loup à sauver | lieu, trois squelettes | pieds | blanc | 3 | existe |
| 1 h 00 | Dix squelettes | quête de Maëlle | arme, **première pièce verte** | vert | 5 | existe |
| 1 h 30 | Première vague repoussée | quête des vagues | bouclier | vert | 6 | existe |
| 2 h 00 | Le premier feu d'alarme | lieu des feux, les deux gardes | casque | vert | 8 | existe |
| 2 h 45 | Les coffres du château | coffres placés à la main, une fois | ceinture | blanc | 9 | existe (à rendre fixe) |
| 3 h 30 | Le gobelin voleur | petit boss | mains | vert | 10 | existe |
| 4 h 30 | Les sept feux allumés | lieu des feux, en entier | cape | vert | 12 | existe |
| 5 h 15 | Bois et pierre pour la maison | quête des métiers | jambes | vert | 13 | à fabriquer |
| 6 h 00 | **Fin de l'acte 1** : la vague 10 et le sorcier au lac | quête des vagues | épaules | vert | 15 | existe (quête à fabriquer) |

### Acte 2 — de 6 à 18 h, niveaux 15 à 35 : le reste du vert, puis du bleu

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 7 h 00 | Première île volante | gardien de l'île | poignets | vert | 17 | existe |
| 7 h 45 | Deuxième île | gardien de l'île | cou | vert | 18 | existe |
| 8 h 15 | Chez Isaure et Thibault | achat ou forge, recette affichée | torse, pieds, ceinture, bijou 2 | vert | 18 | existe (stock à rendre fixe) |
| 8 h 30 | Troisième île | gardien de l'île | anneau 1 | vert | 19 | existe |
| 9 h 00 | Quatrième île | gardien de l'île | arme, **premier bleu** | bleu | 20 | existe |
| 10 h 00 | Le nécromancien | vague 14 | bijou 1 | vert | 22 | existe |
| 11 h 00 | L'éléphant de guerre | petit boss | anneau 2 | vert | 24 | existe |
| 12 h 00 | Les coffres des tours du dôme | quatre coffres placés, une fois | bouclier | bleu | 26 | existe (à rendre fixe) |
| 13 h 00 | La vague 20 | quête des vagues | casque | bleu | 28 | existe (quête à fabriquer) |
| 14 h 00 | Mélusine l'enchanteresse | quête | bijou 1 | bleu | 29 | à fabriquer |
| 15 h 00 | La mine de Gaspard | quête | anneau 1 | bleu | 30 | à fabriquer |
| 16 h 00 | La Forteresse du Nord, les remparts | quête de défense | torse | bleu | 32 | à fabriquer (le lieu existe) |
| 17 h 00 | Préparer le siège : feux, défenseurs | grand siège, avant la nuit | — | — | 33 | existe |
| 18 h 00 | **Fin de l'acte 2** : la nuit du grand siège tenue | le coffre de l'aube, une pièce fixe | jambes | bleu | 35 | existe (à rendre fixe) |

Le débutant s'arrête ici au plus tard : la nuit du siège demande du bleu et de l'adresse.

### Acte 3 — de 18 à 40 h, niveaux 35 à 60 : du bleu, et un violet par grand combat

Entre les grands combats, les petits boss en route finissent le bleu (vers 26 h, le bon joueur est surtout en bleu). Les grands combats sont espacés d'environ 1 h 20 : trajet, essais ratés et morts compris.

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 19 h 00 | Les gardes du tumulus | petits boss | cape | bleu | 36 | existe |
| 20 h 00 | **Le cercle des orages** | grand combat | torse | **violet n° 1** | 38 | existe |
| 20 h 40 | Le garde des feux, retour | petit boss | épaules | bleu | 39 | à régler |
| 21 h 20 | **Le roi du tumulus** | grand combat | casque | violet n° 2 | 40 | existe |
| 22 h 00 | Le gobelin chef | petit boss | mains | bleu | 41 | à fabriquer |
| 22 h 40 | **Garm** | grand combat | cou | violet n° 3 | 42 | existe |
| 23 h 20 | Coffre caché du lac | coffre placé | ceinture | bleu | 43 | à fabriquer |
| 24 h 00 | **Cethiel** | grand combat | arme | violet n° 4 | 45 | existe |
| 24 h 40 | Les géants des vagues | petit boss | poignets | bleu | 46 | existe |
| 25 h 20 | **Vorndrak** (ouvre le portail de Sauron) | grand combat | cape | violet n° 5 | 47 | existe |
| 26 h 00 | Les trois chevaliers maudits | petit boss | pieds, anneau 2, bijou 2 | bleu | 48 | à fabriquer |
| 26 h 40 | **Le seigneur draugr** : la deuxième nuit du siège, sans feux | grand combat | épaules | violet n° 6 | 49 | à régler |
| 28 h 00 | **Les tombes des géants**, version la plus dure | grand combat | ceinture | violet n° 7 | 51 | à fabriquer |
| 29 h 20 | **L'église noire**, version la plus dure | grand combat | bijou 1 | violet n° 8 | 52 | chantier |
| 30 h 40 | **Le navire fantôme**, version la plus dure | grand combat | anneau 1 | violet n° 9 | 53 | chantier |
| 32 h 00 | **Benkei**, la plaine des mille sabres | portail | mains | violet n° 10 | 54 | chantier |
| 33 h 20 | **Garlon**, la Terre Gaste | portail | jambes | violet n° 11 | 55 | chantier (essai en cours) |
| 34 h 40 | **Talos**, le Labyrinthe | portail | pieds | violet n° 12 | 56 | à fabriquer |
| 36 h 00 | **Humbaba**, la forêt de cèdres | portail | bouclier | violet n° 13 | 57 | à fabriquer |
| 37 h 00 | **Naneferkaptah**, la tombe du Livre | portail | bijou 2 | violet n° 14 | 58 | à fabriquer |
| 38 h 00 | **Le Passeur** | portail | anneau 2 | violet n° 15 | 59 | à fabriquer |
| 39 h 00 | **Popiel**, l'île de l'Immortel | portail | poignets | violet n° 16 | 60 | à fabriquer (en réserve) |
| 40 h 00 | **Sauron battu** | coffre du Néant | l'arme du Néant | légendaire | 60 | existe |

À côté de l'histoire (lieux, portails, tombes des géants) : quelques pièces de plus, et **deux légendaires cachés**, annoncés nulle part, avec un seul indice chacun (à placer quand ces lieux existeront). Un légendaire a son nom à lui, une lumière et un son à lui.

## 2. Le temps que le jeu remplit aujourd'hui

Estimé pour un bon joueur qui découvre (essais ratés compris), d'après la vie des boss en secondes (`tient_s`) et les durées écrites dans les données. **À mesurer ensuite avec les pilotes.**

| Acte | Voulu | Ce qui existe | Temps rempli | Trou |
|---|---|---|---|---|
| 1 | 6 h | premiers os, dix squelettes, loup, vagues 1 à 10, feux d'alarme, gobelin, coffres, bois et construction | environ 1 h 45 | **4 h 15** |
| 2 | 12 h | quatre îles volantes, nécromancien, éléphant, vagues 11 à 20, tours du dôme, grand siège (préparation et nuit de 12 min) | environ 2 h 30 | **9 h 30** |
| 3 | 22 h | orages, tumulus, Garm, Cethiel, Vorndrak, Sauron (deux à trois essais chacun) | environ 4 h | **18 h** |
| Total | 40 h | | **environ 8 h** | **32 h** |

Il manque surtout **des quêtes** dans les actes 1 et 2 (aujourd'hui trois quêtes en tout : premiers os, vagues, dix squelettes), et **onze grands combats** dans l'acte 3.

**Aujourd'hui, l'expérience** : la règle « un niveau par squelette » est encore active (`niveaux_donnes` dans `pnjs.json` : un squelette 1 niveau, chevalier mort 3, golem et infernal 4, Cethiel et Vorndrak 3). Le niveau 60 se prend en **quelques dizaines de squelettes, moins d'une demi-heure**. La table des niveaux (`niveaux.json`, 177 000 points pour le niveau 60) ne sert presque pas.

### Feuille de route : ce qu'il faut construire, dans l'ordre

1. Les quêtes de l'acte 1 (fin d'acte à la vague 10, quête des métiers) : elles portent les six premières heures.
2. Les quêtes de l'acte 2 (Mélusine, la mine, les remparts, la vague 20).
3. Les versions dures qui existent presque : la deuxième nuit du siège (seigneur draugr), le garde des feux.
4. Les combats en chantier : église noire, navire fantôme, Benkei, Garlon.
5. Les combats à fabriquer : tombes des géants, Talos, Humbaba, Naneferkaptah, le Passeur, Popiel.
6. Les petits boss de l'acte 3 : gobelin chef, trois chevaliers maudits, coffre caché du lac.

## 3. Expérience (proposition)

- `niveaux_donnes` passe à 0 sur la carte d'essai : plus de niveau par ennemi.
- L'essentiel vient des **quêtes** (environ 60 %) et de la **première victoire** de chaque combat (environ 30 %). Les ennemis ordinaires : le reste.
- Chaque zone a un niveau fixe (acte 1 : 1 à 15, acte 2 : 15 à 35, acte 3 : 35 à 60). Un ennemi rapporte de moins en moins quand le héros dépasse son niveau : plus rien à dix niveaux d'écart. Tuer cent fois les mêmes ne sert à rien.
- Une mort coûte ce qu'elle coûte déjà.

### Pierres d'expérience

Trois tailles (valeurs provisoires) : petite 500, moyenne 5 000, grande 25 000 points. 99 par case. S'en servir donne leurs points au héros, sans dépasser le niveau 60. Sources fixes : un coffre 1 petite, un lieu 1 moyenne, un grand combat 1 grande, à chaque première victoire du héros. Au niveau 60, l'expérience en trop devient des pierres. **Du niveau 1 au niveau 60 : 7 grandes et 2 moyennes, deux cases.**

## 4. La mort, et recommencer

- Une mort fait perdre l'équipement, sauf ce qui est au coffre.
- **« La première fois » veut dire une fois par héros.** Le nouveau héros peut regagner chaque pièce là où il l'a gagnée avant. Le même héros ne la regagne jamais deux fois.
- **Se rééquiper après une pièce unique perdue** : refaire le combat qui la donne, avec le nouveau héros. C'est la règle la plus simple, et la mort n'est pas gratuite : chaque pièce coûte un combat gagné.
- Pour préparer plusieurs essais, on range au coffre ce qu'on ne porte pas : chaque héros peut regagner les mêmes pièces, donc mettre un double de côté.

### Calculs (joueur qui connaît tout)

| Préparer un essai contre Sauron | Ce qu'il refait | Temps |
|---|---|---|
| en bleu | les seize sources de bleu des actes 2 et 3, avec le vert gardé au coffre, et les pierres pour le niveau 60 | environ 2 h (16 × 5 min de combat + 3 min de trajet) |
| en violet | les seize grands combats, avec le bleu gardé au coffre | environ 3 h 30 (16 × 8 min de combat + 5 min de trajet) |

- **Une case d'essai** : 16 pièces, 2 cases de pierres, 7 cases de potions et d'objets = **25 cases, un onglet du coffre**. Le coffre de 100 cases (quatre onglets) tient **quatre essais complets**.
- **Le portail de Sauron se referme à la mort.** Le nouveau héros doit **battre Vorndrak de nouveau** pour le rouvrir (comme aujourd'hui : le portail vient après la victoire sur le dragon volant). Il y regagne au passage le violet de Vorndrak.

## 5. Sauron (à mesurer)

Le combat final n'a qu'un taux validé : **tout en violet, le bon joueur gagne trois fois sur cinq.** Les chances en vert, en bleu et à moitié violet sont à mesurer avec le pilote du combat (`scripts/boss_final/sorcier/pilote.gd`) avant de toucher à quoi que ce soit ; seul l'équipement se règle, pas le combat. C'est la prochaine étape.

## Proposition courte pour l'issue #9

> **Butin sans hasard (carte d'essai et grand siège, provisoire).** Plus aucun tirage : chaque quête, lieu et boss donne sa pièce, toujours la même, la première fois que le héros le réussit, en version arme, arc ou magie au choix. Acte 1 blanc puis vert, acte 2 vert puis bleu, acte 3 un violet par grand combat : seize grands combats, seize violets, un par emplacement. Fin : l'arme du Néant. Deux légendaires cachés hors de l'histoire. Coffres fixes ouverts une fois, marchands à stock fixe (vert chez Isaure et Thibault). L'expérience vient des quêtes et des premières victoires, plus des ennemis répétés. Durée visée : 40 h pour un bon joueur. Aujourd'hui le jeu en remplit environ 8 : il manque surtout des quêtes (actes 1 et 2) et onze grands combats (acte 3). Table complète : `docs/conception/2026-12-30-butin-sans-hasard.md`.
