# Les mines : les personnages choisis

Les choix de la personne, mis en forme le 30 décembre 2026.
**Ils sont branchés dans la carte des mines**, sur la branche `chantier-mines-habillee-personnages`, jamais essayés par la personne.
Ce qui reste à regarder est dans [`TODO/mines-modeles-a-verifier-personnages.md`](../../TODO/mines-modeles-a-verifier-personnages.md).

## Où c'est

| Quoi | Dossier |
|---|---|
| Modèles, images et crédits | `assets/mines/personnages/` |
| Les outils qui ont tout fabriqué | `outils/mines_personnages/` |
| Le contrôle sans fenêtre | `outils/mines_personnages/verifier.gd` |

Le tout pèse 8 Mo.

## Les règles de pose

- Un personnage est un seul fichier `.glb` : c'est lui qu'on écrit dans la clé `modele` de sa fiche.
- En mètres, pieds à y = 0, face vers +Z, comme les autres créatures du jeu.
- La taille est donnée du sol au sommet du crâne, par l'os `Head_end`. Cornes, oreilles et ailes sont en plus.
- Les gestes qui se répètent sont déjà en boucle.
- La forme solide d'un ennemi vient de sa fiche, comme avant : rien à ajouter au modèle.
- Les armes sont dans le modèle : `porte` est vide dans l'habit. `equipement` reste dans la fiche, il décide de ce que le gobelin laisse en mourant.
- Les couleurs sont déjà bonnes : `teintes` à `["#ffffff"]` et `eclat` à 1.

## Qui remplace qui

| Première version | Nouveau modèle | Taille au crâne |
|---|---|---|
| `gobelin_des_mines` | `gobelin.glb`, à la massue | 1,42 m |
| `gobelin_rapide` | `gobelin.glb`, plus petit | 1,42 m |
| `gobelin_tetu` | `gobelin_chamane.glb`, avec son bâton | 1,42 m |
| `gobelin_archer`, et les deux sur les épaules du grand troll | `gobelin_archer.glb` | 1,45 m |
| `troll_des_mines`, le troll de porte | `troll_a_la_masse.glb` | 3,00 m |
| `grand_troll`, des montagnes | `vieux_troll.glb` | 5,20 m |
| `demon_des_mines` | `demon_des_profondeurs.glb` | 9,07 m |
| Brugnon le fossoyeur | `roi_nain.glb` | 1,50 m, 1,78 m avec les cornes de son casque |

L'habit remet déjà chaque ennemi à la taille voulue par le jeu.

**Quel troll où.**
Le troll à la masse va à la porte : il lève sa masse à deux mains et l'abat, on comprend qu'il casse la herse.
Le vieux troll va aux montagnes : il est voûté, énorme, il a une vraie course, et ses deux épaules portent les archers.

## Les gestes, noms exacts

L'allure est la vitesse où les pieds ne glissent pas, à la taille du tableau du dessus.

### `gobelin.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 1,97 s | attend |
| `Walk` | 1,00 s | marche, 1,3 m/s |
| `Run` | 0,80 s | court, 1,7 m/s |
| `Attack` | 0,67 s | coup de massue, touche à 0,45 s |
| `Attack2` | 0,63 s | un autre coup |
| `HitRecieve` | 0,53 s | encaisse |
| `Death` | 0,90 s | tombe |
| `SeRelever` | 1,53 s | se relève, en plus |
| `Jump` | 0,80 s | danse autour du héros tombé |

### `gobelin_chamane.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 1,63 s | attend |
| `Walk` | 1,20 s | marche, 0,7 m/s |
| `Run` | 0,80 s | court, 1,7 m/s, geste de son frère |
| `Attack` | 1,63 s | incante, son bâton en main |
| `HitRecieve` | 0,67 s | encaisse |
| `Death` | 0,90 s | tombe |
| `SeRelever` | 1,73 s | se relève, en plus |
| `Jump` | 2,03 s | danse, bâton levé |

### `gobelin_archer.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 1,60 s | attend |
| `Walk` | 1,00 s | marche, 0,95 m/s |
| `Run` | 0,67 s | court, 1,1 m/s, fabriqué |
| `Attack` | 0,67 s | tire |
| `HitRecieve` | 0,27 s | encaisse, fabriqué |
| `Death` | 0,80 s | tombe, fabriqué |
| `Jump` | 0,50 s | sautille, fabriqué |

Son vert vif est remplacé par les couleurs des deux autres : ils partagent la même image.
À la mort, l'envol commun à la foule (`ennemis_habit.gd`) s'ajoute à sa chute, comme pour les autres.

### `troll_a_la_masse.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 2,97 s | attend |
| `Idle_long` | 3,47 s | regarde autour de lui |
| `Walk` | 2,03 s | marche, 0,67 m/s |
| `Run` | 1,27 s | court, 4,2 m/s |
| `Attack` | 2,17 s | abat sa masse |
| `Attack_balaye` | 1,67 s | balaie de côté |
| `HitRecieve` | 0,93 s | encaisse |
| `Death` | 1,93 s | tombe |

Ne pas lui donner de `taille_m` dans sa fiche : ses jambes sont pliées dans la pose de base, il s'enfoncerait de 22 cm.
Sa taille vient de l'habit, comme aujourd'hui.

### `vieux_troll.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 2,37 s | attend |
| `Menace` | 2,97 s | menace |
| `Walk` | 1,20 s | marche, 2,7 m/s |
| `Run`, `charge` | 0,60 s | court, 5,1 m/s |
| `sonne` | 1,60 s | étourdi, fabriqué |
| `Attack` | 1,20 s | les deux mains au sol |
| `Attack_gauche`, `Attack_droite`, `Attack_pied` | 1,20 s | une main, l'autre, le pied |
| `HitRecieve`, `HitRecieve_dos` | 0,60 s | encaisse, de face ou de dos |
| `Death` | 2,40 s | tombe |
| `Tourne_gauche`, `Tourne_droite` | 1,20 s | tournent vraiment son corps |

Il est passé de 23 066 à 10 019 triangles, de 459 à 54 os, et de 32 à 1,7 Mo.
Ses os ont été comparés un par un à l'original, tous les deux ouverts dans Godot : 3,5 cm d'écart au plus, pour 5,2 m de haut.
Un seul geste est changé exprès : dans `Attack`, ses mains s'arrêtent au sol au lieu de s'enfoncer de 47 cm.

### `demon_des_profondeurs.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Repos` | 2,20 s | respire, ailes ouvertes |
| `Marche` | 2,80 s | marche, 3,5 m/s, ailes à demi repliées |
| `Ecrase` | 2,57 s | lève l'épée et l'abat, elle touche le sol à 1,3 s |
| `Touche` | 1,80 s | encaisse |
| `Mort` | 6,67 s | tombe à genoux, puis sur le ventre, puis ses ailes s'étalent sur le sol |
| `Surgit` | 3,60 s | sort de terre, se redresse, ouvre ses ailes, fabriqué |
| `Rage` | 3,33 s | se ramasse et rugit : bon pour la moitié de sa vie |
| `Menace` | 3,17 s | bras et ailes grands ouverts |
| `SautAvant`, `SautArriere` | 2,50 s et 2,17 s | sautent de 19 m et de 10 m |
| `GrandSaut`, `GrandSautArriere` | 2,03 s et 2,10 s | sautent de 52 m et de 39 m |
| `EsquiveGauche` | 1,97 s | roule de 13 m |
| `DemiTour` | 2,77 s | finit vraiment tourné de l'autre côté |

Les sauts et l'esquive sont joués sur place : c'est au code d'avancer le corps.
Les six premiers portent les noms que le démon provisoire utilise déjà.

### `roi_nain.glb`

| Geste | Durée | Ce que c'est |
|---|---|---|
| `Idle` | 2,40 s | attend |
| `Walk` | 1,00 s | marche, 1 m/s |
| `Attack` | 0,67 s | coup de marteau |
| `Parler` | 2,40 s | la tête acquiesce, la barbe remue, le marteau appuie ses mots, fabriqué |
| `Death` | 0,80 s | tombe raide sur le dos, le marteau en l'air, fabriqué |

Il ne meurt pas : `Death` sert quand il fait le mort devant les gobelins.

## Le démon, en détail

- **Sa taille.** Le héros fait 2,27 m au crâne, mesuré dans le jeu avec sa tenue de guerrier. Le démon en fait quatre fois plus : 9,07 m. Avec les cornes, 9,7 m.
- **Sa clé `taille_m`** : écrire **12,6**. Le jeu mesure la boîte entière, ailes comprises. Avec 12,6, il garde exactement sa taille.
- **Sa peau** est peinte par nous : pierre noire craquelée, lave dans les fissures, yeux de braise.
- **Sa lave vivante.** `infernal_feu.gd` marche tel quel. Dans sa fiche, l'image du feu devient `demon_des_profondeurs_lave.webp` et les points de flamme `demon_des_profondeurs_flammes.json`.
- **Ses ailes** : une aile de l'autre démon, et son miroir. L'auteur n'avait pas mis d'os dans les nervures : elles en ont, donc elles battent et se replient.
- **Son épée** suit l'os `Epee`. **Son fouet** est enroulé à la hanche gauche : c'est le maillage `Laniere`, à cacher quand il s'en servira.

| Où | Place libre | Ailes | Ça passe ? |
|---|---|---|---|
| Allée entre les colonnes | 28 m | 18,3 m au repos, 9,9 m à la marche, 19,4 m au plus | oui |
| Son pont, x de -14 à 14 | 28 m | 13,5 m quand il surgit | oui |
| Galerie du nord | 16 m | 9,9 m à la marche | oui, s'il ne s'y arrête pas |
| Pont du vide du nouveau décor | 9,8 m entre des murets de 2,5 m | 9,9 m, à partir de 4,8 m de haut | oui, au-dessus des murets |
| Arche des galeries du nouveau décor | 16 m, mais 10 m de haut | montent à 14,1 m à la marche | **non**, elles traversent la pierre |

## Ce que pèse une foule de 72

Mesuré sans fenêtre, tous affichés en entier, sans les versions lointaines que Godot prépare.
Les appels de dessin sont comptés sans les ombres.

| Modèle | Triangles | Os | Matières et appels |
|---|---|---|---|
| `gobelin` | 119 664 | 2 088 | 1 matière, 72 appels |
| `gobelin_chamane` | 174 240 | 2 088 | 1 matière, 72 appels |
| `gobelin_archer` | 87 984 | 1 080 | 1 matière, 72 appels |
| `troll_a_la_masse` | 578 232 | 5 184 | 2 matières, 144 appels |
| `vieux_troll` | 721 368 | 3 888 | 1 matière, 72 appels |
| `demon_des_profondeurs` | 1 456 272 | 6 264 | 5 matières, 360 appels |
| Gobelin de la première version, sans ses armes | 209 664 | 864 | 1 matière, 72 appels |

Les nouveaux gobelins ont moins de triangles que l'ancien, mais plus d'os : 29 au lieu de 12.
Le démon est seul : 20 226 triangles, 87 os, 5 matières.
Le temps de calcul n'est pas fiable sans fenêtre : il faut le mesurer à l'écran.

## Comment c'est branché

- **`pnjs_en_plus_ennemis.json`** : `modele`, les noms de gestes sans le début `EnemyArmature|EnemyArmature|EnemyArmature|`. `equipement` est gardé.
- **`assauts_ennemis.json`, `habits`** : `porte` à vide, `teintes` blanches, `eclat` à 1, et ces `durees_s`, pour que les pieds ne glissent pas :

| Fiche | `durees_s` |
|---|---|
| `gobelin_des_mines` | `Run` 0,42, `Attack` 0,9 |
| `gobelin_rapide` | `Run` 0,33, `Attack` 0,9 |
| `gobelin_tetu` | `Run` 0,49, `Attack` 1,2 |
| `gobelin_archer` | `Run` 0,35, `Attack` 0,45 |
| `troll_des_mines` | `Walk` 0,54, `Attack` 1,6 |
| `grand_troll` | `Walk` 1,2, `charge` 0,6, `Attack` 1,2, `sonne` 1,6 |

- **`grand_troll`** : `foulees_m_s` devient marche 2,74 et charge 5,14. Il joue ses propres gestes `charge` et `sonne`.
- **Places des deux archers** sur les épaules (`places_m`) : mesurées sur le modèle, puis regardées à l'écran.
- **`pnjs_en_plus_demon.json`** : `modele`, `taille_m` 12,6, l'image du feu et les points de flamme.
- **Corps solide du démon** : `corps_m` 2,0.
- **Son épée** : sa lame couvre le sol de 0,6 à 6,4 m devant lui. Le rond annoncé, qui est aussi ce qui blesse, a son milieu à 5 m et 4,9 m de rayon.
- **La caméra** recule de 8 m et regarde 15 degrés plus haut dès qu'il surgit, à moins de 75 m. Elle revient quand il a fini de tomber (`combat.camera`, dans `assauts_demon.json`).
- **`pnjs.json`, le nain** : `modele`, `Idle`, et la nouvelle clé `animations.parler`, vide partout ailleurs.
- **Fluidité** : `ennemis_debout` est allumé pour la mine seule. Le même combat avec et sans donne la même place et le même geste à chaque pas.

## Ce qui manque

- **Un vrai fouet.** Le modèle est enroulé et sans os, il ne peut pas claquer. Le plus simple : une lanière de feu fabriquée par le code, un ruban d'une vingtaine de points entre la main gauche (`Main_G`) et la cible, avec les flammes et les sons de fouet déjà prêts. Pendant le coup, on cache `Laniere`.
- **Un geste de fouet** pour le bras gauche : aucun des treize ne convient tout à fait. `Menace` est le plus proche.
- **L'arche des galeries** est trop basse pour lui : la monter à 15 m, ou ne pas la poser sur son chemin.
- **Le chamane ne lance pas de sort** : aucun ennemi des mines n'en lance aujourd'hui.
- **La course de l'archer** glisse un peu : ses jambes sont très courtes.
- **Un écran de crédits** : le jeu n'en a pas encore, et neuf de ces dix modèles demandent d'être cités dans le jeu distribué.
- **Dire le nom du jeu à Timsblends**, l'auteur du vieux troll : il le demande poliment.
