# MON JEU 3D — FICHIER DE CONTEXTE COMPLET (handoff IA)
Dernière mise à jour : 2026-12-26 (remis en accord avec `main` après les capacités, le contournement, les niveaux et les icônes)
Projet : `C:\Users\Bachibouzouk\mon-jeu` (Windows) — ouvert aussi depuis WSL en `/home/ghost/project/mon-jeu` (Claude Code), voir §17.
GitHub : https://github.com/Chakapif/mon-jeu (dépôt **public**, branche `main`)
Ce fichier est autonome : une autre IA peut le lire seule et continuer le projet.
Un ❓ signale un point qu'on n'a pas pu vérifier dans le dépôt.

---

## 0. MODE D'EMPLOI POUR L'IA QUI REPREND

- Réponds en **français**, simplement, à un **débutant**. Pas à pas, sans jargon inutile.
- Commence par `git status` (voir `AGENTS.md`).
- **Ne recrée rien**, **ne touche pas à ce qui est validé** sans demande explicite.
- Une petite étape à la fois : plan court, accord, puis code. Pas de commit avant que l'utilisateur ait testé.
- L'utilisateur valide chaque étape en lançant **F5 dans Godot**.
- Si un bug résiste après 2 essais : arrête-toi et explique.
- **Godot doit être fermé** pendant que tu écris sur disque (sinon un Ctrl+S dans Godot écrase tes fichiers).
- Les décisions de game design passent par les **issues** du dépôt, pas par le code.
- Ce fichier remplace tous les contextes précédents. Les tâches en attente sont dans `TODO.md`, les étapes dans `ROADMAP.md`.

---

## 1. RÉSUMÉ DU PROJET

Prototype de **monde 3D explorable**, style cartoon inspiré de WoW, **solo**, sous **Godot 4.8** avec **GDScript**. C'est un prototype pour trancher des questions de game design : la V1 sera réécrite en C++ avec Unreal Engine (voir `README.md`).
Modèles : **KayKit uniquement** (CC0), aucun modèle 3D généré. Icônes : [game-icons.net](https://game-icons.net) (CC BY 3.0, auteurs à citer, voir `assets/icones/CREDITS.md`). Code sous licence AGPLv3.

**Ce qui existe dans `main` :**
- Monde : terrain unique 500×500 avec **lac et rivière**, murs invisibles à ±245 m, chevalier animé, caméra 3e personne, forêts (50 arbres proches, 450 lointains), rochers et buissons sur les collines, château ×10.
- **Combat** : 4 capacités (touches 1 à 4 ou clic sur la case), 4 ennemis **squelettes** près du château (ils contournent les obstacles), expérience et niveaux (60 au maximum), points de vie, mana, régénération, mort et retour au spawn.
- **Interface** : barres de vie et de mana, barre de 4 capacités avec icônes, barre d'expérience, panneaux Journal, Sac et Profil.
- **Données** : catalogue JSON, modèle de personnage, inventaire, équipement, quêtes, sauvegarde (écrits, mais en partie pas encore utilisés par le jeu).

**Ce qui n'existe pas encore en jeu :** ramassage d'objets, PNJ, dialogue, quêtes jouables, sauvegarde automatique, menu, écran de crédits, sons, export.

Des tests automatiques sans fenêtre existent (❓ pas relancés pour cette mise à jour). D’après `TODO.md`, personne n'a encore **regardé** en jeu le combat, l'interface ni les ombres réduites.

**Touches** (table `[input]` de `project.godot`, codes physiques) :

| Touche | Effet |
|---|---|
| W / S | avancer dans le cap du héros / reculer sans se retourner, à 65 % de la vitesse |
| Q / E | pas chassé gauche / droite |
| A / D | tourner le héros, la caméra suit ; avec le clic droit maintenu : pas chassé |
| Maj (maintenue) | marcher au lieu de courir (2,5 m/s, provisoire, `vitesse_marche` du nœud Player) |
| Espace | sauter |
| Clic gauche maintenu | tourner la caméra autour du héros, qui garde son cap (n'attaque plus, issue #95) |
| Clic droit maintenu | tourner la caméra et le héros ensemble |
| Les deux boutons maintenus | avancer |
| Molette | zoom |
| B / C / J | sac / profil / journal |
| M | carte (bouton et signal prêts, la carte reste à faire) |
| 1 à 4 (ou clic sur la case) | lancer la capacité |
| Échap | fermer les panneaux |

`J`, `M` et `1`-`4` sont lus directement dans `scripts/hud.gd` (pas d'action dans la table). L'action `interagir` est déclarée **sans touche**. L'action `attaquer` (clic gauche) reste déclarée, mais plus rien ne la lit (issue #95).

---

## 2. ENVIRONNEMENT & OUTILS

Machine du game designer (❓ non vérifiable depuis le dépôt, informations du 2026-12-26) :
- Utilisateur `Bachibouzouk`, Windows, PowerShell 5.1, dossier `C:\Users\Bachibouzouk\mon-jeu`.
- Godot **4.8.stable**, Forward+, GPU AMD Radeon RX 9070 GRE. Exécutables (GUI et `_console.exe`) dans `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine...`.
- OpenCode 2.6.7 (agent **Build**, mode direct ; le plugin Swarm v1 n'est plus compatible). Ne pas faire `/update`.
- Modèles gratuits de secours si le quota s'épuise : MiMo-V2.5 Free, Nemotron 3 Ultra Free, Ling 3.0, et Big Pickle en dernier recours. Changer avec `/models`, ne pas utiliser de VPN.
- Raccourci Bureau `Mon jeu.cmd` qui ouvre OpenCode dans le projet.
- **Clavier suisse QWERTZ** : d'où les touches physiques.

Une seconde machine (WSL + Claude Code) est décrite au §17.

---

## 3. SCRIPTS POWERSHELL ❓ (dans `C:\Users\Bachibouzouk\outils\`, hors du dépôt)

| Commande | Effet |
|---|---|
| `etat` | état du projet (git, scènes, scripts, arbres, château) |
| `commit "message"` | `git add -A` puis commit (message automatique sans argument) |
| `godot` | lance Godot sur `mon-jeu` |
| `gtest` | Godot headless, `--quit-after 30`, filtre les erreurs |
| `clean` | supprime les `.tmp*` à la racine |

Les contrôles versionnés dans le dépôt sont décrits au §12.

---

## 4. MÉTHODE & RÈGLES D'OR

1. Une étape = un message : plan court, validation, puis code.
2. Godot fermé (sans Ctrl+S) pendant que l'IA écrit.
3. Commit avant et après chaque étape, `git push` après validation.
4. Ne pas toucher aux étapes validées.
5. Tester avec **F5** : 0 erreur rouge dans le panneau **Sortie**.
6. Les gros chantiers passent par une branche puis une pull request.

---

## 5. AVANCEMENT

### Étape 1 (monde de base) — terminée jusqu'à 1.8, plus 1.9.4

| Étape | Contenu | Commit |
|---|---|---|
| 1.1 | projet, sol, ciel, soleil | `be967d9` |
| 1.2 à 1.4 | chevalier, caméra 3e personne, saut et animations | `3a74a6d` |
| 1.5 / 1.6 | 6 décors, puis 50 arbres avec collisions | `10561ff`, `b29c232` |
| 1.7 | château ×10, donjon, tour, puits (chemin tenté puis retiré) | `23811ee`, `bbaa335`, `74a5851` |
| 1.8 | 450 arbres en MultiMesh, avec collisions (annule le « NE PAS FAIRE » de 1.8e) | `4d95884` |
| — | arbres ×2 | `ce7a5b0` |
| — | terrain unique 500×500 et murs invisibles (= 1.9.4) | `636a1e3` |

### Depuis, hors de l'ordre de la roadmap
- Lac et rivière (PR #6), puis berges de la gorge adoucies de 67° à 44° (PR #33, issue #34 : avis du game designer attendu).
- Rochers et buissons sur les collines (`scenes/decors_collines.tscn`), reposés après le lac.
- Pipeline de régénération du terrain, contrôles automatiques, outils de debug.
- Socle de données, interface, touches via la table d'entrées, ombres réduites.
- **Combat (étape 2.5)** : attaque, ennemis, mana, régénération, mort, retour au spawn ; puis ennemis en squelettes (PR #40 et #43).

### Petits points notés pour plus tard (non bloquants)
- Léger espace entre le chevalier et les murs du château, à l'intérieur.
- `Walking_A` ne se joue presque jamais : `vitesse = 10.0` dépasse toujours `SEUIL_COURSE = 3.0` (issue #2).
- La caméra se rapproche brusquement quand un tronc passe derrière le joueur (issue #3). Piste : mettre les arbres sur un calque de collision à part.
- Houppiers des 450 arbres interpénétrés à l'échelle ×2 : **assumé**, ne pas « corriger » sans demande.
- Le relief se voit-il bien ? ❓ (issue #4 toujours ouverte).

---

## 6. ROADMAP

La feuille de route est dans **`ROADMAP.md`** (l'ancienne copie qui était ici a été retirée, pour n'avoir qu'une seule version). Elle appartient au game designer.

---

## 7. ARBORESCENCE DU PROJET

```
mon-jeu/
├── project.godot          (table d'entrées, autoloads Debug, Joueur, Sauvegarde)
├── README.md, ROADMAP.md, TODO.md, AGENTS.md, MON_JEU_CONTEXT.md, LICENSE
├── scenes/
│   ├── main.tscn          (scène principale)
│   ├── player.tscn        (chevalier, caméra, composants de combat)
│   ├── ennemi.tscn        (un ennemi)
│   ├── hud.tscn           (interface)
│   ├── terrain.tscn + terrain_mesh.res, terrain_collision.res, terrain_eau.res
│   ├── chateau, decors, decors_forest, forest_far, decors_collines (.tscn)
│   └── bench.tscn         (mesure de performance)
├── scripts/               (jeu, interface, données, debug, test_*.gd)
│   └── bdd/               (catalogue.gd, data/*.json, études de stockage)
├── outils/                (terrain et vérifications)
├── scenarios/             (scénarios de pilotage, voir TODO.md)
├── docs/                  (compte rendu de mesure de performance)
└── assets/                (kaykit/ : adventurers, forest, medieval, skeletons, dungeon ; icones/)
```

Supprimés, ne pas les chercher : `scenes/collines.tscn`, `scenes/chemin.tscn`, `_tmp_terrain_A_gen.gd` (et sa copie `outils/terrain_A_gen.gd`), `_tmp_terrain_B_gen.gd`.

**Ne pas supprimer les fichiers `.gdignore`** des dossiers `fbx/`, `obj/`, `dae/` : sans eux Godot importe des centaines de fichiers inutiles.

---

## 8. ÉTAT DES FICHIERS CLÉS

### project.godot
Scène principale `scenes/main.tscn`, fenêtre 1280×720, section `[input]` (voir §1), autoloads `Debug`, `Joueur`, `Sauvegarde`. Pas de section `[rendering]` (Forward+ par défaut).

### scenes/main.tscn (script `main.gd`, qui branche l'interface sur le joueur)
```
Main
├── WorldEnvironment, Sun (ombres : 2 cascades, portée 70 m)
├── SpawnPoint (0,1,0)
├── Player (player.tscn)
├── Decors, DecorsForest, Chateau, ForestFar, DecorsCollines
├── Terrain (terrain.tscn)
├── Hud (hud.tscn)
└── Ennemis : BarbareGauche1/2, BarbareDroite1/2 (ce sont des squelettes)
```

### scenes/player.tscn
```
Player (CharacterBody3D, player.gd, capsule r=0.35 h=1.7)
├── Knight (Knight.glb)
├── AnimationPlayer
├── CameraPivot (camera_rig.gd) > PitchPivot > SpringArm3D (5 m) > Camera3D (fov 70)
├── StatsVitales (stats_vitales_joueur.gd)
├── Regeneration (regeneration.gd)
├── RetourAuSpawn (retour_au_spawn.gd)
├── CombatJoueur (combat_joueur.gd)
└── Progression (progression_joueur.gd)
```
- `player.gd` : vitesse 10 m/s (2,5 m/s avec Maj), saut 7.5, gravité 18. Animations `Idle_A`, `Walking_A`, `Running_A`, `Jump_Full_Short`. `Walking_Backwards` (marche arrière) vient des squelettes. Le héros a un **cap** (`cap`, `devant()`, `tourner()`) indépendant de la caméra. Seul le nœud `Knight` tourne : il suit le cap, sauf pendant une attaque, où il regarde l'ennemi. Le pas chassé ne l'oriente pas.
- `camera_rig.gd` : caméra et souris comme dans WoW. Pivot A/D (2,5 rad/s), zoom de 2 à 8 m, pitch de −60° à +20°, retour derrière le héros quand il se déplace (`vitesse_retour`, `douceur_retour`). L'appui est lu dans `_unhandled_input` (un clic sur l'interface ne tourne pas la caméra), le mouvement et le relâchement dans `_input`, pour que la souris ne reste jamais capturée. Tests : `scripts/test_camera_wow.gd`.

### Combat
- **Ressource : une seule, la « mana »** (issue #7), pas d'énergie pour l'instant.
- **Classe du joueur : « MJ »**, classe de test pour développeur : 100 PV, 1000 de mana (`scripts/bdd/data/classes.json`). Pas équilibrée.
- Clic gauche : frappe l'ennemi vivant le plus proche à portée et tourne le chevalier vers lui. Le coup coûte **10 de mana, même dans le vide** (`capacites.json`, « coup rapide »). Animation `1H_Melee_Attack_Chop`.
- **4 capacités** (touches 1 à 4 ou clic sur la case), aux valeurs **provisoires** (issue #8) :

| Capacité | Mana | Recharge | Effet |
|---|---|---|---|
| Coup rapide | 10 | 0,8 s | 25 de dégâts, portée 2,4 m |
| Coup puissant | 25 | 4 s | 50 de dégâts, portée 2,4 m |
| Dash | 15 | 3 s | avance de 4 m (`Dodge_Forward`) |
| Lancer de poignards | 20 | 2 s | 15 de dégâts, portée 12 m, un poignard |

- **Niveaux** (`niveaux.json`, **provisoire**, issue #47) : 60 au maximum, 50 d'expérience par ennemi tué, niveau 2 à 100. Les gains de PV, mana et dégâts sont à 0. Les 4 squelettes ne réapparaissent pas : en jeu on atteint au mieux le niveau 2.
- Régénération : après 5 s sans perdre de PV ni de mana, +5 PV et +5 mana par seconde.
- À 0 PV : retour au `SpawnPoint`, tout au maximum, rien de perdu. Les ennemis s'arrêtent sur place et gardent leurs PV.
- Ennemis (`ennemi.gd`, modèle `Skeleton_Warrior.glb`) : repos → poursuite → attaque, plus « touché » et « mort ». Un coup reçu annule leur coup en cours. Ils n'abandonnent jamais la poursuite. Ils contournent murs, arbres et décors grâce à une carte des chemins calculée à chaque lancement (`navigation_ennemis.gd`) ; l'eau n'est pas un obstacle.

Réglages provisoires (variables `@export`, issue #11) :

| | Squelette | Joueur |
|---|---|---|
| PV | 75 | 100 |
| Dégâts par coup | 6 | 25 |
| Temps entre deux coups | 1,6 s | 0,8 s |
| Délai avant l'impact | 0,6 s | 0,6 s |
| Portée | 1,6 m | 2,4 m |
| Vitesse | 7 m/s | 10 m/s |
| Repérage | 15 m | — |

Les animations de combat sont copiées par `animations_kaykit.gd` depuis les `.glb` du chevalier et de `Skeleton_Warrior.glb`.

### Interface (`hud.tscn`, `hud.gd`)
- En haut à gauche : barres de vie et de mana, branchées sur le joueur.
- Au-dessus de chaque ennemi : sa barre de vie (`barre_vie_ennemi.gd`), cachée à 0 PV.
- En bas au centre : 4 cases de capacités (numéro, icône, coût en mana ou recharge ; le nom est en info-bulle). Dessous, la barre d'expérience et le niveau (`barre_experience.gd`), pleine au niveau 60. Une montée de niveau affiche « Niveau N » pendant 2 s.
- En bas à droite : boutons Journal, Sac, Profil et Carte, avec leur icône. Carte et la touche M ferment le panneau ouvert et émettent `hud.carte_demandee` ; un panneau qui s'ouvre émet `hud.panneau_ouvert_change`. Sac et journal sont vides, l'équipement aussi. Le sac affichera l'icône de chaque objet, le nom en info-bulle.
- Les panneaux lisent l'autoload `Joueur` via `fournisseur_donnees_personnage_joueur.gd`.

### Données (`scripts/README_donnees.md`, `scripts/bdd/README.md`)
- **Catalogue** (`catalogue.gd`, JSON dans `scripts/bdd/data/`) : `classes.json`, `capacites.json` et `niveaux.json` servent au jeu ; `objets`, `sorts`, `pnjs`, `dialogues` (500, 100, 50, 200 entrées) sont des **données d'essai générées**, pas du contenu de jeu.
- **Modèle** : `personnage.gd` (PV, mana, classe, équipement, sorts), `joueur.gd` (+ inventaire et quêtes), `inventaire.gd`, `equipement.gd`, `carnet_sorts.gd`, `gestionnaire_quetes.gd`.
- **Sauvegarde** (`sauvegarde.gd`, `user://sauvegarde.json`, version 4, identifiants seulement) : testée, mais **le jeu ne l'appelle jamais**.

### scenes/terrain.tscn
`Sol` (maillage + collision, grille 201×201 tous les 2,5 m, x et z de −250 à +250), `Eau` (shader `scripts/eau.gdshader`, niveau −0,6 m, sans collision), `MursInvisibles` (4 murs à ±245 m, 120 m de haut). Lac autour de (100, −105), rivière vers le bord nord près de (190, −250). Montagnes sur les bords.

**Pour changer le terrain** : éditer `outils/terrain_modifications.json`, puis régénérer. La source de vérité est `outils/terrain_source.csv` + ce JSON. Mode d'emploi : `outils/README_terrain.md`.

### scenes/chateau.tscn (15 StaticBody3D)

**Enceinte 1.7a (12 StaticBody3D) — NE PAS TOUCHER :**
| Nœud | Position | Rot Y |
|---|---|---|
| Corner_NW | (60, 0, -30) | 180° |
| Corner_NE | (120, 0, -30) | 90° |
| Corner_SW | (60, 0, 30) | −90° |
| Corner_SE | (120, 0, 30) | 0° |
| Mur_Nord_1 | (80, 0, -30) | 0° |
| Mur_Nord_2 | (100, 0, -30) | 0° |
| Mur_Sud_1 | (80, 0, 30) | 0° |
| Mur_Sud_2 | (100, 0, 30) | 0° |
| Mur_Est_1 | (120, 0, -10) | 90° |
| Mur_Est_2 | (120, 0, 10) | 90° |
| Mur_Ouest | (60, 0, 10) | 90° |
| Porte_Ouest | (60, 0, -10) | 90° |

Dimensions ×10 : murs 20×11.52×5.34 m ; coins 13.78×11.52×13.78 m ; porte 20×11.52×5.34 m. Ouverture collision porte : **3.4 m** (z ∈ [−11.7, −8.3]). Emprise extérieure : **67.56 × 67.56 m** (x 56.22→123.78, z −33.78→33.78). Cour intérieure ≈ x ∈ [62.67, 117.33], z ∈ [−27.33, 27.33].

**Objets 1.7b (3 StaticBody3D) — NE PAS TOUCHER :**
| Nœud | Position | Dimensions | Mesh offset Y | Collision |
|---|---|---|---|---|
| Donjon (castle) | (105, 0, 0) | 18.05 × 25.33 × 18.52 m | 0.25685 | BoxShape3D 18.05×25.33×18.52, centre (0, 12.66, -0.24) |
| Tour_Guet (watchtower) | (70, 0, 16) | 9.71 × 19.78 × 17.13 m | 0.25685 | BoxShape3D 9.71×19.78×17.13, centre (0.08, 9.89, -0.23) |
| Puits (well) | (70, 0, -20) | 10.18 × 7.37 × 10.18 m | 0.01796 | CylinderShape3D r=5.09, h=7.37, centre (0, 3.68, 0) |

### Décors et forêts
- `decors.tscn` : 6 décors autour du spawn (2 arbres à l'échelle ×2, 2 rochers et 2 buissons).
- `decors_forest.tscn` : 50 arbres (`Tree_01`…`Tree_50`) avec collision, couronne d'environ 8 à 29 m, échelle ×2.
- `forest_far.tscn` : 6 `MultiMeshInstance3D` × 75 = **450 arbres** avec 450 `StaticBody3D` (`TreeFar_001`…`450`), couronne 30 à 80 m, échelles 2,00 à 2,74. Les maillages sont copiés dans la scène. **L'ordre du fichier fait la correspondance** arbre ↔ collision (piège 24).
- Zones interdites : aucun houppier dans x ∈ [51, 129] et z ∈ [−39, 39], couloir spawn → porte dégagé. 6 arbres ont été repoussés pour ça (`762d2ca`).
- `decors_collines.tscn` : 200 rochers et buissons en MultiMesh, **sans collision**. Un rocher reste volontairement à moitié dans l'eau (`f37b041`).

---

## 9. ASSETS KAYKIT

### Adventurers (`res://assets/kaykit/adventurers/`)
- `Characters/gltf/Knight.glb` — 0 animation, squelette `Rig_Medium` (23 os : root, hips, spine, chest, head, upperarm.l/r, lowerarm.l/r, wrist.l/r, hand.l/r, handslot.l/r, upperleg.l/r, lowerleg.l/r, foot.l/r, toes.l/r)
- Autres persos : Mage, Barbarian, Ranger, Rogue, Rogue_Hooded (même squelette)
- `Animations/gltf/Rig_Medium/Rig_Medium_General.glb` : Idle_A, Idle_B, Death_A/B, Hit_A/B, Interact, PickUp, Throw, Use_Item, Spawn_Air/Ground, T-Pose, Death_A_Pose, Death_B_Pose
- `Animations/gltf/Rig_Medium/Rig_Medium_MovementBasic.glb` : Walking_A/B/C, Running_A/B, Jump_Start, Jump_Idle, Jump_Land, Jump_Full_Short, Jump_Full_Long, T-Pose
- Armes : `Assets/gltf/*.gltf` (sword, bow, axe, shield…)
- Aucune animation d'attaque dans ce pack.

### Skeletons et Dungeon
- `kaykit/skeletons` : 4 squelettes et leurs animations (dont les attaques), utilisables sur le chevalier (voir `assets/README_assets.md`).
- `kaykit/dungeon` : modèles d'intérieur et de donjon, pas encore utilisés.
- Pack « KayKit Character Animations » : pas dans le dépôt (issue #8).

### Forest Nature Pack (`res://assets/kaykit/forest/Assets/gltf/`)
- Arbres : `Tree_1_A_Color1`, `Tree_2_A_Color1`, `Tree_3_A_Color1`, `Tree_4_A_Color1`, `Tree_Bare_1_A_Color1`, `Tree_Bare_2_A_Color1`
- Rochers : `Rock_1_A_Color1` (0.58 m), `Rock_2_A_Color1` (0.216 m), `Rock_3_A_Color1`
- Buissons : `Bush_1_A_Color1` (0.27 m), `Bush_2_A_Color1`, `Bush_3_A_Color1` (1.03 m), `Bush_4_A_Color1`
- Herbe : `Grass_1_A_Color1`, `Grass_2_A_Color1`
- Format `.gltf` (avec `.bin` et textures séparés)

### Medieval Builder Pack (`res://assets/kaykit/medieval/`)
- **`.gltf.glb`** = extension réelle `.glb`, Godot importe comme scène
- `Models/objects/gltf/` (30 objets) : `wall_straight`, `wall_corner`, `wall_gate`, `wall_gate_closed`, `watchtower`, `castle`, `well`, `house`, `mill`, `market`, `barracks`, `bridge`, `bridge_roofed`, `lumbermill`, `mine`, `watermill`, `archeryrange`, `farm_plot`, `forest`, `mountain`, `wall_hexCornerA/B`
- `Models/tiles/square/gltf/` (68 tuiles 2×2×1 m) : `square_forest`, `square_rock`, `square_sand`, `square_water`, `*_roadA–E`, `*_waterInnerCorner`, `*_waterOuterCorner`, `*_waterStraight`, variantes `_detail`, `_empty`, `_noSides`
- **Mesures natives (échelle 1) connues** : `wall_straight` 2×1.15×0.53 m (base Y=0), `wall_corner` 1.38×1.15×1.38 m, `wall_gate` 2×1.15×0.53 m, `castle` 1.81×2.53×1.85 m (base Y=−0.026), `watchtower` 0.97×1.98×1.71 m (base Y=−0.026), `well` 1.02×0.74×1.02 m (base Y=−0.002)
- **Bande beige de `roadB` ≈ 0.35 m** sur 2 m de large → sentier trop fin pour un usage "chemin"
- **Ne pas utiliser** : `obj`, `dae`, `fbx`, `tiles/hex`

### Warnings Godot à ignorer
`OBJ: Ambient light for material 'X' is ignored in PBR` — normaux (formats `.obj` non utilisés).

---

## 10. PIÈGES CONNUS & SOLUTIONS

1. **QWERTZ suisse** : utiliser les actions de la table d'entrées (`Input.is_action_pressed`), définies en codes physiques. Jamais `is_key_pressed`.
2. **KayKit orienté +Z** : `atan2(direction.x, direction.z)` OK. Si marche à reculons → `decalage_orientation = PI`.
3. **Animations séparées** : pas dans `Knight.glb` ; chargées depuis d'autres `.glb` et redirigées vers son `Skeleton3D`. Depuis les squelettes, retirer les pistes des os absents.
4. **SpringArm3D** : le joueur doit rester exclu (`add_excluded_object`, déjà fait).
5. **`Player` ne tourne jamais** : seul `Knight.rotation.y`. La direction de marche est `cap` dans `player.gd`, ni la caméra ni `Knight`.
6. **Godot fermé pendant que l'IA écrit** : sinon Ctrl+S sur onglet périmé écrase.
7. **Swarm / OpenCode v2** : le plugin ne charge plus, utiliser l'agent Build.
8. **Double dossier ZIP** : vérifier après extraction (Adventurers, Forest ; Medieval à plat).
9. **`.gltf.glb`** : extension réelle `.glb`, Godot importe comme scène.
10. **Git sans identité** (machine Windows ❓) : `git -c user.name=... -c user.email=... commit`, ou le script `commit`.
11. **Forêt jusqu'à 28.9 m du spawn** : château à 90 m (emprise x 56→124). **Ne pas déplacer le château sans vérifier.**
12. **Saut** : `player.gd` ne remet pas `velocity.y = 0` dans l'image où le saut démarre. Garder cet ordre.
13. **Scènes `.tscn`** : pas de rechargement auto dans Godot ; fermer/relancer après modification externe.
14. **Tuiles Medieval = 2×2 m, pas 4×4** : bande beige 0.35 m → pas un chemin.
15. **Échelle KayKit** : Adventurers et Medieval à échelles natives incompatibles (chevalier 2.54 m vs mur 1.15 m) → château scalé ×10.
16. **Il n'y a plus de sol 300×300** : le terrain fait 500×500 et les murs de 1.9.4 sont **déjà posés** à ±245.
17. **Ne pas ressortir les anciens générateurs `_tmp_terrain_*` de l'historique** : ils écraseraient le terrain actuel. Utiliser `outils/` (voir §8).
18. **OpenCode v2** : agent via `Tab`, ou `/agents`. Vérifier l'agent sélectionné en bas à gauche.
19. **`Free usage exceeded`** (OpenCode) : attendre ~01:00 heure suisse, changer de modèle ou faire à la main. Pas de VPN.
20. **Big Pickle** : quota ~5 messages, cooldown jusqu'à 24 h. À utiliser en dernier recours.
21. **`Transform3D` dans les `.tscn` se sérialise PAR LIGNES**, pas par colonnes : `(x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z, o.x, o.y, o.z)`. Écrire une matrice par colonnes donne une caméra qui regarde le ciel. Le `buffer` d'un MultiMesh suit la même logique : 12 floats par instance = 3 lignes de 4, donc `origine.y` est à l'indice **7**, pas 10.
22. **Une contrainte de placement doit porter sur le HOUPPIER, pas sur le centre.** Les zones interdites de 1.8a n'ont été testées que sur les centres ; après ×1.2 puis ×2, 7 houppiers étaient entrés dans la zone du château. Rayon de houppier = demi-emprise horizontale de l'AABB du modèle × échelle (1,33 à 5,11 m aujourd'hui).
23. **Le maillage d'un arbre descend SOUS son origine** (AABB `pos.y` = −0,26 à −0,37 à l'échelle 1, donc −0,52 à −1,01 m à l'échelle ×2). C'est pour ça que l'enfoncement de 0,25 m suffit sur les pentes : le tronc est enterré de 0,77 à 1,26 m alors que le dénivelé sur l'empreinte du tronc atteint au plus 0,61 m. **Ne pas « corriger » un faux problème de flottement sans mesurer l'AABB.**
24. **`forest_far.tscn` : MultiMesh et StaticBody3D doivent rester en phase.** La correspondance est l'ordre du fichier (instance *k* ↔ `TreeFar_{k+1:03d}`). Toute modification de position doit toucher les deux, sinon la collision ne sera plus là où l'arbre se voit.
25. **Ne pas supprimer les `.gdignore`** des dossiers `fbx/`, `obj/`, `dae/` : ils évitent l'import de 1097 fichiers inutiles et 694 warnings.
26. **Worktree neuf** : lancer `godot --headless --import --path .` avant toute mesure, sinon des scènes manquent au chargement.
27. **Génération du terrain stable** : deux lancements de `generer_terrain.gd` donnent des fichiers identiques. Un `git diff` après génération signale un vrai changement.
28. **Pente maximale 45°** : au-delà le joueur ne peut plus marcher. La rivière est déjà près de cette limite au coin nord.

---

## 11. HISTORIQUE DES DÉCISIONS

- **KayKit uniquement** (CC0) pour les modèles, par cohérence visuelle.
- **Clavier QWERTZ suisse** → touches physiques, aujourd'hui dans la table d'entrées : W/S, Q/E, A/D, B/C/J.
- **Pas de RPG** avant que le monde de base soit prêt (levé : le combat et l'interface sont là).
- **Swarm abandonné** (quota épuisé, plugin v1 incompatible v2) → Build + mode direct.
- **Forêt** : 50 `StaticBody3D`, puis 450 arbres en MultiMesh (faits).
- **Château** : enceinte modulaire walkable ×10 à x=90. **Donjon (105,0,0), Tour (70,0,16), Puits (70,0,-20)**.
- **Chemin visuel** : tenté puis retiré (bande beige 0.35 m trop fine, bande verte bleuâtre). `chemin.tscn` gardé non référencé, puis **supprimé le 2026-12-26** (`cef2c7e`, branche `chantier-nettoyage`).
- **4 arbres déplacés** en 1.7b (restent aux nouvelles positions).
- **Godot fermé** pendant écriture IA ; commits avant/après ; **git push après chaque commit validé**.
- **OpenCode 1.19.6 → 2.6.7** (le 2026-12-25) pour stabiliser l'accès aux modèles gratuits.
- **GitHub backup** : dépôt `Chakapif/mon-jeu` (privé à l’époque, public aujourd’hui), origin configuré, auth via navigateur (GCM), `git push` fonctionne.
- **1.8c fusionnée dans 1.8a** (zones interdites appliquées dès le départ, pas d'étape intermédiaire laide).
- **1.9.4 murs invisibles : FAITE.** Réalisée par effet de bord du commit `636a1e3` (terrain 500×500) plutôt que par un prompt dédié. Bornes **mesurées x, z ∈ [−245, +245]**, pas ±150 comme prévu initialement, pas ±250 (bord du maillage) non plus.
- **1.8e (collisions sur MultiMesh) : décision INVERSÉE le 2026-12-26.** Les 450 collisions ont été ajoutées (commit `4d95884`). L'ancienne consigne « NE PAS FAIRE » est caduque.
- **Terrain de collines** ajouté hors roadmap (`bc29e04`, `07a00f6`), en anneau pour ne toucher ni le spawn ni le château. **Remplacé par un terrain unique 500×500** (`636a1e3`) qui reprend ses hauteurs (via un fichier non versionné `_tmp_old_heights.json`) ; `collines.tscn` devenu orphelin puis **supprimé le 2026-12-26** (`2ec2390`, branche `chantier-nettoyage`).
- **Arbres ×1.2 puis ×2** (`4d95884`, `ce7a5b0`). Densité et interpénétration des houppiers **assumées**, validées en jeu. Les rochers et buissons restent à l'échelle 1.
- **Revue complète du 2026-12-26** (Claude Code sous WSL) : jeu lancé et testé pour de vrai, 0 erreur script. Corrections retenues : `.gdignore`, marge du château restaurée, docs resynchronisés. Points **écartés après vérification chiffrée** : les arbres ne flottent pas sur les pentes (0 sur 450), le couloir n'est pas obstrué (2,45 m de passage libre de chaque côté), le buisson n'est pas dans l'arbre.
- **Correction du 2026-12-26 (branche `chantier-docs`)** : la resynchronisation précédente (commit `9d0c8d1`) n'avait pas pris en compte le commit `636a1e3` (« terrain 500x500 »), pourtant antérieur. Affirmations fausses corrigées : sol plat 300×300 toujours actif (faux, supprimé), nœud `Ground` toujours présent (faux), `collines.tscn` toujours référencé (faux, orphelin), 1.9.4 encore à faire avec bornes ±150 (faux : déjà faite, à ±245), taille/lignes de `scenes/main.tscn` (faux : 49 lignes/2233 octets, pas 69/2991). `AGENTS.md` et `_tmp_terrain_A_gen.gd` (541 lignes, non rejouable sans `_tmp_old_heights.json`) signalés mais non traités (décisions renvoyées à l'utilisateur, voir §12).
- **Suite, le même jour (branche `chantier-nettoyage`)** : les deux décisions ci-dessus ont été tranchées. `collines.tscn` et `chemin.tscn` **supprimés** (`2ec2390`, `cef2c7e`). Le générateur de terrain a d'abord été déplacé vers `outils/terrain_A_gen.gd` (`d42ef4b`), puis **supprimé définitivement quelques minutes plus tard** (`4c4cea9`) une fois confirmé que `_tmp_old_heights.json` n'avait jamais existé dans l'historique git sous aucune forme, même comme blob orphelin. **Pour une future IA** : si on te dit que ce script a été « déplacé vers `outils/`, pas supprimé », vérifie `git log --all -- outils/terrain_A_gen.gd` avant de l'écrire — cette affirmation a été vraie pendant environ 5 minutes puis est devenue fausse.
- **Terrain** : source de vérité versionnée dans `outils/`, plus de script qui régénère tout.
- **Une seule ressource, la « mana »**, jusqu'aux vraies classes ; classe de test « MJ » (issue #7). La magie existera un jour.
- **4 cases de capacités** quel que soit le personnage (issues #7 et #8).
- **Icônes toutes faites** (game-icons.net) plutôt que dessinées.
- **Niveau maximum : 60.**
- **Ennemis** : des squelettes, avec l'attaque `1H_Melee_Attack_Chop`.
- **Données** : dictionnaires chargés depuis du JSON (`scripts/bdd/README.md`, `ECHELLE.md`).
- **Code sous AGPLv3** ; les modèles KayKit restent en CC0, les icônes en CC BY 3.0.

---

## 12. POINT DE REPRISE ET VÉRIFICATIONS

**Point de reprise** : partir de `main`. La liste à jour des tâches est dans `TODO.md` (d'abord : regarder en jeu le combat, l'interface, les ombres et les touches). Dans la roadmap, la première étape non finie est **1.9**.

### Vérifier sans lancer le jeu
```bash
outils/verifier.sh                                                  # import, scène, démarrage, tests, syntaxe, géométrie
godot --headless --path . --script res://outils/verifier_monde.gd    # géométrie seule, avec le détail
godot --headless --path . --script res://outils/verifier_terrain.gd  # terrain, avant toute régénération
```
`verifier.sh` lance tous les `test_*.gd` (dans `scripts/` et `scripts/bdd/` : combat, capacités, contournement, niveaux, barre d'expérience, données, catalogue). `GODOT_BIN=...` indique le binaire. Détails : `outils/README_verification.md`.

### Outils de debug
Inactifs sans `--debug` : journal, pilotage du jeu (`--agent-port=`, `--scenario=`) et banc d'essai (`--bench`). Voir `scripts/README_debug.md`. Les performances avec fenêtre n'ont jamais pu être mesurées (`docs/`).

### Avant de toucher à la forêt
Relire les pièges **21 à 25** du §10.

---

## 13. FICHIERS INTOUCHABLES (à ne pas modifier sans demande explicite)

- `project.godot`
- `scenes/player.tscn`, `scripts/player.gd`, `scripts/camera_rig.gd`
- `scenes/decors.tscn` et `scenes/decors_forest.tscn` (positions validées)
- Les 15 `StaticBody3D` de `scenes/chateau.tscn`
- `scenes/terrain.tscn` et les `terrain_*.res` (passer par `outils/`)
- `scenes/forest_far.tscn` : jamais une position sans le `TreeFar_*` correspondant
- Les `.gdignore` et les modèles KayKit
- `WorldEnvironment` et `Sun` de `main.tscn`

---

## 14. CHECKLIST AVANT DE RÉPONDRE OU DE CODER

- [ ] Français simple, pour un débutant ?
- [ ] `git status` fait, plan proposé et validé ?
- [ ] Rien de validé ni d'intouchable modifié sans demande ?
- [ ] Godot fermé avant d'écrire ? Test F5 proposé, avec ce qu'il faut regarder ?
- [ ] `outils/verifier.sh` vert ?
- [ ] Aucune décision de game design prise à la place du game designer ?

---

## 15. INCIDENT : quota gratuit OpenCode (2026-12-25)

Le quota de DeepSeek V4.1 Flash Free s'est épuisé en fin de session. Les solutions sont au piège 19 et au §2.

---

## 16. TENIR CE FICHIER À JOUR

Tout commit qui change une position, une échelle, une zone interdite, une touche, un réglage ou une décision doit mettre à jour ce fichier. Avant d'écrire une affirmation chiffrée, relire le `.tscn` ou le `.gd` concerné : deux mises à jour passées ont propagé des informations périmées (`9d0c8d1` avait raté le terrain 500×500).

---

## 17. ENVIRONNEMENT WSL + CLAUDE CODE (seconde machine)

Le projet est aussi ouvert depuis WSL en `/home/ghost/project/mon-jeu`, avec Claude Code.

- **Matériel** : Core i7-4810MQ (4c/8t, 2014), 8 Go de RAM, NVIDIA Quadro K2100M + Intel HD 4600.
- **Pas d'accélération GPU dans WSL** : le passthrough exige un pilote WDDM 2.9+, ces pilotes datent de ~2018. `/dev/dri/card0` est un `faux_driver`, le pilote Mesa d3d12 plante. → rendu **logiciel llvmpipe** uniquement.
- **Godot sous WSL** ❓ : binaire à récupérer depuis la release GitHub `4.8-stable` (`Godot_v4.8-stable_linux.x86_64`).
- **Perf mesurée** : ~9 fps en fenêtre 800×450 avec `scaling_3d_scale` à 0,75, moteur Compatibility. Jouable pour vérifier, pas pour juger le ressenti.
- **Lancer avec fenêtre** :
  ```bash
  DISPLAY=:0 <godot> --path <projet> res://scenes/main.tscn \
    --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy
  ```
- **Capturer des images sans toucher au projet** : `--write-movie <dossier>/f.png --fixed-fps 10 --quit-after N`.
- **Règle posée par l'utilisateur le 2026-12-26** : **ne pas relancer le jeu sans un « go » explicite** (ça monopolise la machine). Un run headless court pour valider un script ne compte pas.
