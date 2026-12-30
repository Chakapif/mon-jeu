# Butin sans hasard, et expérience (proposition, 30/12)

**Tout ce qui suit est un choix provisoire**, à trancher dans l'issue #9. Carte d'essai et grand siège seulement : la carte de jeu et Jeanzantest ne changent pas. L'histoire est celle de [`2026-12-30-la-ou-rien-ne-meurt.md`](./2026-12-30-la-ou-rien-ne-meurt.md) : dix-huit quêtes, quatre actes.

L'idée : **plus on avance, plus on s'équipe.** Rien n'est tiré au sort : chaque pièce a une source connue, toujours la même. Une quête, un lieu ou un boss donne sa pièce **la première fois que ce héros le réussit**. Une pièce gagnée se choisit en version **arme, arc ou magie** au moment où on la reçoit.

Seize emplacements sur la carte d'essai (`emplacements.json`, système `equipement_16`) : casque, cou, épaules, cape, torse, poignets, mains, ceinture, jambes, pieds, deux anneaux, deux bijoux, arme, bouclier. La longue-vue est à part.

Le niveau de la colonne est celui du héros quand il gagne la pièce. **Une pièce gagnée suit ensuite le niveau du héros qui la porte** (choix provisoire) : sans cela, un bleu du niveau 20 serait plus faible qu'un vert du niveau 45 (le niveau multiplie la force par 6,9 du niveau 1 au niveau 60, la couleur seulement par 2,2), et seule la couleur doit compter.

## 1. La table des 40 heures (bon joueur, morts comprises)

État : ✅ jouable dans `main` · 🔧 commencé · ✏️ à faire · **dure** : une version plus dure d'un combat qui existe, à régler. Les quêtes sont numérotées comme dans l'histoire. **Q** : la pièce s'écrit dans la fiche de la quête (agent `histoire`) ; **B** : elle est donnée par le boss ou le lieu (`sans_hasard` de `essai/butin.json`).

Gaspard et Roland meurent à la quête 11, Mélusine disparaît à la 14 : aucune pièce ne vient d'eux ensuite.

### Acte 1 : Les disparus — 0 à 6 h, niveaux 1 à 15 : du blanc puis du vert

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 0 h 00 | Départ | on se réveille avec une dague | arme (dague) | blanc | 1 | ✅ |
| 0 h 15 | 1. Trois tas d'os | Q | torse | blanc | 2 | ✅ |
| 0 h 20 | Chaque squelette, au début | B, ennemi ordinaire | son arme | blanc | 2 | ✅ |
| 0 h 40 | Un loup à sauver (à côté) | B | pieds | blanc | 3 | ✅ |
| 1 h 00 | 2. La porte : Roland grave ton nom | Q | casque | blanc | 5 | ✅ |
| 1 h 00 | 2. La porte : la vague tenue | Q | bouclier, **premier vert** | vert | 5 | ✅ |
| 2 h 00 | 3. Le village vide | Q | jambes | vert | 7 | 🔧 |
| 3 h 00 | 4. Le phare | Q | cape | vert | 9 | ✏️ |
| 3 h 30 | Le gobelin voleur (à côté) | B | mains | vert | 10 | ✅ |
| 4 h 30 | 5. Trois coups de cloche : la meilleure lame d'Isaure | Q | arme | vert | 12 | 🔧 |
| 4 h 30 | 5. Trois coups de cloche : l'anneau de sa sœur | Q | anneau 1 | vert | 12 | 🔧 |
| 5 h 45 | 6. L'église noire : le nécromancien | B | bijou 1 (grimoire) | vert | 15 | 🔧 |

### Acte 2 : La couronne — 6 à 18 h, niveaux 15 à 35 : le reste du vert, puis du bleu

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 6 h 30 | Isaure et Thibault | achat ou forge, recette affichée | ceinture, pieds | vert | 16 | ✅ (stock à rendre fixe) |
| 7 h 00 | Île volante 1 (à côté) | B, son gardien | épaules | vert | 17 | ✅ |
| 7 h 30 | Île volante 2 (à côté) | B | poignets | vert | 18 | ✅ |
| 8 h 00 | Île volante 3 (à côté) | B | anneau 2 | vert | 19 | ✅ |
| 8 h 30 | La vieille bête (à côté) | B, l'éléphant | cou | vert | 19 | 🔧 |
| 8 h 45 | Île volante 4 (à côté) | B | bijou 2 | vert | 20 | ✅ |
| 9 h 00 | 7. Le cercle des orages | B | torse, **premier bleu** | bleu | 20 | ✅ |
| 11 h 00 | 8. Le chien de la porte : Garm | B | bouclier (la main gauche) | bleu | 24 | ✅ |
| 13 h 00 | 9. Le roi sans couronne | B | casque | bleu | 27 | ✅ |
| 15 h 00 | 10. Les dix vagues : la dixième | Q | arme | bleu | 30 | 🔧 |
| 16 h 00 | 10. Les sept bûchers allumés | Q | cape | bleu | 31 | ✅ |
| 17 h 30 | 11. La nuit du grand siège : le coffre de l'aube | B | jambes | bleu | 34 | ✅ (à rendre fixe) |
| 17 h 30 | 11. Le seigneur draugr abattu | B | ceinture | bleu | 34 | ✅ |

Le débutant s'arrête ici au plus tard : la nuit du siège demande du bleu et de l'adresse.

### Acte 3 : La serrure — 18 à 36 h, niveaux 35 à 60 : du bleu, et un violet par grand combat

Seize grands combats, seize violets, un par emplacement. Les combats de l'acte 2 (orages, Garm, tumulus, siège) et de l'acte 1 (navire, église) donnent un bleu ou un vert la première fois ; **leur violet vient de leur version la plus dure**, ouverte à l'acte 3. Vers 26 h, le bon joueur est surtout en bleu (onze bleus, cinq violets).

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 18 h 30 | 12. Le visiteur | Q | — (le Sorcier ouvre les portails) | — | 35 | ✏️ |
| 19 h 00 | Ton fantôme (à côté) | B | épaules | bleu | 36 | ✅ |
| 19 h 30 | Le portail de Benkei : la plaine | B, ses gardes | cou | bleu | 37 | 🔧 |
| 20 h 00 | **Benkei** | B | arme | **violet 1** | 38 | 🔧 |
| 20 h 45 | Le portail de Garlon : la Terre Gaste | B, ses gardes | poignets | bleu | 39 | 🔧 |
| 21 h 15 | **Garlon** | B | jambes | violet 2 | 40 | 🔧 |
| 22 h 00 | Le portail de Talos : le Labyrinthe | B, ses gardes | mains | bleu | 41 | ✏️ |
| 22 h 30 | **Talos** | B | pieds | violet 3 | 42 | ✏️ |
| 23 h 30 | 13. La dame du lac : les infernaux | B | anneau 1 | bleu | 43 | ✅ |
| 23 h 30 | 13. Mélusine, avant le lac | Q | bijou 1 (son grimoire) | bleu | 43 | ✏️ |
| 24 h 00 | **13. Cethiel** | B | cape | violet 4 | 44 | ✅ |
| 24 h 30 | 13. Aldric, après le lac | Q | bijou 2 | bleu | 45 | ✏️ |
| 25 h 00 | Les géants des vagues (à côté) | B | anneau 2 | bleu | 45 | ✅ |
| 25 h 30 | **14. Vorndrak** | B | torse | violet 5 | 46 | ✅ |
| 26 h 00 | 15. Celle qui attendait | Q | — | — | 47 | ✏️ |
| 27 h 00 | **Les tombes des géants** (à côté) | B | ceinture | violet 6 | 49 | 🔧 |
| 27 h 45 | **Le cercle des orages, dure** | B | épaules | violet 7 | 50 | dure |
| 28 h 30 | **Garm, dure** | B | cou | violet 8 | 51 | dure |
| 29 h 15 | **Le roi sans couronne, dure** | B | casque | violet 9 | 52 | dure |
| 30 h 00 | **Le seigneur draugr, dure** : la gorge reprise | B | poignets | violet 10 | 53 | dure |
| 30 h 45 | **L'église noire, dure** | B | bijou 1 | violet 11 | 54 | dure (🔧) |
| 31 h 30 | **Le navire fantôme, dure** | B | anneau 1 | violet 12 | 55 | dure (🔧) |
| 32 h 15 | **Humbaba**, la forêt de cèdres (portail, à côté) | B | bouclier | violet 13 | 56 | ✏️ |
| 33 h 00 | **Naneferkaptah**, la tombe du Livre (portail, à côté) | B | bijou 2 | violet 14 | 57 | ✏️ |
| 34 h 00 | **Le Passeur** (portail, à côté) | B | anneau 2 | violet 15 | 58 | ✏️ |
| 35 h 00 | **Popiel**, l'île de l'Immortel (portail, à côté) | B | mains | violet 16 | 59 | ✏️ |

### Acte 4 : Le Néant — 36 à 40 h, niveau 60

| Heure | Étape | Source | Pièce | Couleur | Niveau | État |
|---|---|---|---|---|---|---|
| 36 h 00 | Niveau 60 | | | | 60 | |
| 38 h 00 | 16. Les cinq prisonniers | — | — | — | 60 | ✅ |
| 39 h 00 | 17. Morvan | le coffre du Néant | l'arme du Néant | légendaire | 60 | ✅ |
| 40 h 00 | 18. Le Nord s'endort | — | — | — | 60 | ✏️ |

À côté de l'histoire (lieux, portails, tombes des géants) : quelques pièces de plus, et **deux légendaires cachés**, annoncés nulle part, avec un seul indice chacun (à placer quand ces lieux existeront). Un légendaire a son nom à lui, une lumière et un son à lui.

## 2. Le temps que le jeu remplit aujourd'hui

Estimé pour un bon joueur qui découvre (essais ratés compris), d'après la vie des boss en secondes (`tient_s`) et les durées écrites dans les données. **À mesurer ensuite avec les pilotes.**

| Acte | Voulu | Ce qui est jouable | Temps rempli | Trou |
|---|---|---|---|---|
| 1 | 6 h | quêtes 1 et 2, le loup, le gobelin, les premières vagues | environ 1 h | **5 h** |
| 2 | 12 h | orages, Garm, tumulus, vagues et sept feux, grand siège, quatre îles, l'éléphant | environ 3 h | **9 h** |
| 3 | 18 h | Cethiel et ses infernaux, Vorndrak, ton fantôme | environ 1 h 30 | **16 h 30** |
| 4 | 4 h | les cinq plateformes (mannequins en partie), Morvan | environ 1 h 30 | **2 h 30** |
| Total | 40 h | | **environ 7 h** | **33 h** |

**Aujourd'hui, l'expérience** : la règle « un niveau par squelette » est encore active (`niveaux_donnes` dans `pnjs.json` : un squelette 1 niveau, chevalier mort 3, golem et infernal 4, Cethiel et Vorndrak 3). Le niveau 60 se prend en **quelques dizaines de squelettes, moins d'une demi-heure**. La table des niveaux (`niveaux.json`, 177 000 points pour le niveau 60) ne sert presque pas.

### Feuille de route : ce qu'il faut construire, dans l'ordre

1. Les quêtes de l'acte 1 qui manquent : le village (3), le phare (4), le navire (5), l'église (6). Elles portent les six premières heures.
2. Le lien des quêtes de l'acte 2 (10 : les dix vagues et les feux en une seule quête).
3. Les trois portails du visiteur (12) : Benkei et Garlon (commencés), Talos.
4. Les versions dures : orages, Garm, tumulus, la gorge reprise, l'église, le navire. Des réglages plus durs et un moment de l'histoire pour les ouvrir, pas de nouveaux combats.
5. Les tombes des géants, puis les quatre portails à côté : Humbaba, Naneferkaptah, le Passeur, Popiel.
6. Les quêtes sans combat (15, 18) et les gardes des portails.

## 3. Expérience

- Plus aucun niveau donné par un ennemi sur la carte d'essai : `niveaux_donnes` à 0 dans `essai/pnjs.json`.
- L'essentiel vient des **quêtes** (environ 60 %) et de la **première victoire** de chaque combat (environ 30 %). Les ennemis ordinaires : le reste.
- Chaque zone a un niveau fixe (acte 1 : 1 à 15, acte 2 : 15 à 35, acte 3 : 35 à 60). Un ennemi rapporte de moins en moins quand le héros dépasse son niveau : plus rien à dix niveaux d'écart. Tuer cent fois les mêmes ne sert à rien.
- Une mort coûte ce qu'elle coûte déjà.

### Pierres d'expérience

Trois tailles (valeurs provisoires, `objets.json`) : petite 100, moyenne 1 000, grande 5 000 points. 99 par case, un vrai modèle (`scenes/pierre_experience.tscn`). S'en servir donne leurs points au héros, sans dépasser le niveau 60 ; au niveau 60, elle reste dans le sac. Sources fixes (`sans_hasard` de `essai/butin.json`) : un coffre 1 petite, un petit boss 1 moyenne, un grand combat 1 grande, à la première victoire du héros. **Au niveau 60, l'expérience en trop devient des pierres**, à garder au coffre. Du niveau 1 au niveau 60 : 35 grandes et 2 moyennes, deux cases.

## 4. La mort, et recommencer

- Une mort fait perdre l'équipement, sauf ce qui est au coffre.
- **« La première fois » veut dire une fois par héros.** Le nouveau héros peut regagner chaque pièce là où il l'a gagnée avant. Le même héros ne la regagne jamais deux fois.
- **Se rééquiper après une pièce unique perdue** : refaire le combat qui la donne, avec le nouveau héros. C'est la règle la plus simple, et la mort n'est pas gratuite : chaque pièce coûte un combat gagné.
- Pour préparer plusieurs essais, on range au coffre ce qu'on ne porte pas : chaque héros peut regagner les mêmes pièces, donc mettre un double de côté.

### Calculs (joueur qui connaît tout)

| Préparer un essai contre Sauron | Ce qu'il refait | Temps |
|---|---|---|
| en bleu | les seize sources de bleu des actes 2 et 3 (orages, Garm, tumulus, dix vagues, feux, siège, fantôme, gardes des portails, infernaux…), avec le vert gardé au coffre, et les pierres pour le niveau 60 | **environ 2 h**, jamais moins (voulu) |
| en violet | les seize grands combats, avec le bleu gardé au coffre | environ 3 h 30 (16 × 8 min de combat + 5 min de trajet) |

- **Un essai complet** : 16 pièces, 2 cases de pierres, 7 cases de potions et d'objets = **25 cases, un onglet du coffre**. Le coffre de 100 cases (quatre onglets) tient **quatre essais complets**.
- **Le portail de Sauron se referme à la mort.** Le nouveau héros doit **battre Vorndrak de nouveau** pour le rouvrir (le portail vient après la victoire sur le dragon volant). Il y regagne au passage le violet de Vorndrak.

## 5. Sauron (mesures en cours)

Le seul taux validé : **tout en violet, le bon joueur gagne trois fois sur cinq.** Les chances en vert, en bleu et à moitié violet se mesurent avec le pilote du combat (`test_boss_final_sorcier_pilote.gd`, option `couleur=`), avant de toucher à quoi que ce soit ; seul l'équipement se règle, pas le combat.

## Proposition courte pour l'issue #9

> **Butin sans hasard (carte d'essai et grand siège, provisoire).** Plus aucun tirage : chaque quête, lieu et boss donne sa pièce, toujours la même, la première fois que le héros le réussit, en version arme, arc ou magie au choix. Acte 1 blanc puis vert, acte 2 vert puis bleu, acte 3 un violet par grand combat : seize grands combats, seize violets, un par emplacement (les combats des actes 1 et 2 donnent le leur dans une version plus dure). Fin : l'arme du Néant. Deux légendaires cachés hors de l'histoire. Coffres fixes ouverts une fois, marchands à stock fixe (vert chez Isaure et Thibault). L'expérience vient des quêtes et des premières victoires, plus des ennemis répétés ; au niveau 60, elle devient des pierres d'expérience. Durée visée : 40 h pour un bon joueur. Aujourd'hui le jeu en remplit environ 7 : il manque surtout les quêtes de l'acte 1, les portails et les versions dures de l'acte 3. Table complète : `docs/conception/2026-12-30-butin-sans-hasard.md`.
