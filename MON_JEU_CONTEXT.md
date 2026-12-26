# MON JEU 3D — FICHIER DE CONTEXTE COMPLET (handoff IA)
Dernière mise à jour : 2026-12-26
Projet : `C:\Users\Bachibouzouk\mon-jeu` (Windows + OpenCode) — ouvert aussi depuis WSL en `/home/ghost/project/mon-jeu` (Claude Code), voir §17.
GitHub : https://github.com/Chakapif/mon-jeu (privé, sync via origin/main)
Ce fichier est autonome : une autre IA peut le lire seule et continuer le projet.

---

## 0. MODE D'EMPLOI POUR L'IA QUI REPREND

- Réponds en **français**, simplement, à un **débutant**.
- Sois précis, pas à pas, sans jargon inutile.
- **Ne recrée rien**, **ne touche pas aux étapes validées** sans demande explicite.
- Avant d'écrire du code : explique, demande confirmation, attends.
- Économise les tokens : une petite étape à la fois, validation avant la suivante.
- **Mode direct** dans les prompts : « aucun outil Swarm, pas de save_plan, declare_scope, coder, reviewer, test_engineer, critic ».
- L'utilisateur valide chaque étape en lançant **F5 dans Godot**.
- Si un bug résiste après 2 essais : arrête-toi et explique.
- **Godot doit être fermé** pendant que tu écris sur disque (sinon un Ctrl+S dans Godot écrase tes fichiers).
- **Ne fais JAMAIS `/update` ni `/connect`** dans OpenCode.
- Ce fichier remplace tous les contextes précédents.

---

## 1. RÉSUMÉ DU PROJET

Prototype de **monde 3D explorable**, style cartoon inspiré de WoW, **solo**, sous **Godot 4.8** avec **GDScript**.
Assets : **KayKit uniquement** (CC0), aucun modèle 3D généré.
Contrôles : **W/A/S/D** (touches physiques), **Espace** = saut, **clic droit maintenu** = tourner caméra, **molette** = zoomer.
**Pas de systèmes RPG** (inventaire, combat, quêtes) pour l'instant.
L'**étape 1 est terminée jusqu'à 1.8 incluse** : sol 300×300, chevalier animé, caméra 3e personne, 50 arbres proches, château ×10 (enceinte + donjon + tour + puits), **forêt dense de 450 arbres en MultiMesh avec collisions**, **relief de collines**. Tous les arbres sont à l'échelle **×2**. Prochaine étape : **1.9** (finitions du monde).

---

## 2. ENVIRONNEMENT & OUTILS

- Utilisateur : `Bachibouzouk`
- GitHub : `Chakapif` — dépôt `https://github.com/Chakapif/mon-jeu` (**privé**, synchronisé, `origin/main`)
- Windows, PowerShell 5.1
- Dossier projet : `C:\Users\Bachibouzouk\mon-jeu` (git branche `main`, `origin/main` à jour)
- Godot : **4.8.stable**, Vulkan 1.4.367, Forward+, GPU AMD Radeon RX 9070 GRE
- Exécutable Godot GUI : `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe`
- Exécutable Godot console (headless) : `...\Godot_v4.8-stable_win64_console.exe`
- **OpenCode : 2.6.7** (mis à jour depuis 1.19.6 le 2026-12-25 — NE PLUS `/update`)
- Agent principal : **Build** (DeepSeek V4.1 Flash 1214 Free)
- **Swarm ne fonctionne probablement plus** (plugin v1 incompatible OpenCode v2). Donc **Architect n'existe probablement plus** → utiliser **Build** uniquement. À vérifier via `/agents` ou `Tab`.
- Raccourci Bureau `Mon jeu.cmd` :
  ```bat
  @echo off
  cd /d "%USERPROFILE%\mon-jeu"
  if not exist .git git init
  opencode
  ```
- **Clavier suisse QWERTZ** : utiliser `Input.is_physical_key_pressed(KEY_W/A/S/D)` et `KEY_SPACE`. JAMAIS `is_key_pressed(KEY_Z/Q/S/D)`.

### Identité git
Git n'a pas d'identité configurée. Utiliser `git -c user.name="opencode-swarm" -c user.email="swarm@localhost" commit ...` (ou le script `commit`).

### Authentification GitHub
Git Credential Manager (via navigateur, OAuth) a mémorisé le token. `git push` fonctionne sans rien retaper. Un PAT classic avec scope `repo` a été créé à un moment mais non copié ; l'auth navigateur suffit.

### Modèles gratuits (OpenCode Zen) — fallback si DeepSeek épuisé
Par ordre de préférence :
- **MiMo-V2.5 Free** (`opencode/mimo-v2.5-free`) — 1M contexte, bon raisonnement
- **Nemotron 3 Ultra Free** — raisonnement, 1M contexte
- **Ling 3.0 Flash Fin Free** — raisonnement
- **Big Pickle** (`opencode/big-pickle`) — 72% SWE-bench, **quota TRÈS bas (~5 messages, cooldown jusqu'à 24 h)** — à utiliser avec parcimonie
- **Nemotron 3.5 Lightning Free**, **Muse Spark 1.3 Contributor Free**, **Jev 1.13 Free**

Chaque modèle a son **propre quota** (utiliser MiMo ne consomme pas DeepSeek).

### Free limit reached — comportement à connaître
DeepSeek V4.1 Flash Free a un quota gratuit qui s'épuise. Symptôme : `Free usage exceeded, subscribe to Go [retrying in Xm]`.
- Le compteur affiché est **peu fiable** (peut bouger dans le temps)
- **Ne pas utiliser de VPN** pour contourner (contraire CGU, blocages IP possibles)
- Réinitialisation attendue ~minuit UTC (**01:00 heure suisse**)
- Solution immédiate : `/models` → autre modèle gratuit, ou faire la modif à la main si triviale

---

## 3. SCRIPTS POWERSHELL (installés dans `C:\Users\Bachibouzouk\outils\`)

Ajoutés au profil PowerShell (`$PROFILE`) avec marqueur `# >>> mon-jeu outils >>>`. **Fonctionnent dans un PowerShell hors OpenCode** :

| Commande | Effet |
|---|---|
| `etat` | État complet : git, scènes, scripts, arbres, château, refs chemin, `.tmp*` |
| `commit "message"` | `git add -A` + commit avec message + affiche derniers commits |
| `commit` (sans arg) | Commit avec message auto (`checkpoint YYYY-MM-DD HH:mm`) |
| `godot` | Lance Godot sur `mon-jeu` |
| `gtest` | Godot headless `--quit-after 30` + filtre erreurs |
| `clean` | Supprime les `.tmp*` à la racine du projet |

**Routine** : après chaque commit validé → `git push` (2 sec, protège le travail sur GitHub).

Scripts sources lisibles dans `C:\Users\Bachibouzouk\outils\*.ps1`.

---

## 4. MÉTHODE & RÈGLES D'OR

1. **Une étape = un message**. L'IA propose un plan court, l'utilisateur valide, puis l'IA code.
2. **Godot fermé pendant que l'IA écrit sur disque**. Sinon un Ctrl+S sur onglet périmé écrase les fichiers.
3. **Commit git avant et après** chaque étape (`commit "..."`), puis `git push`.
4. **`/new`** dans OpenCode entre les grosses étapes (économie de contexte).
5. **Agent Build uniquement** (Swarm v1 ne charge plus en OpenCode v2, Architect probablement absent).
6. **Ne pas relancer Reviewer / Test_engineer** (obsolète + quota épuisé de toute façon).
7. Ne pas toucher aux étapes validées.
8. Toujours tester avec **F5** et vérifier le panneau **Sortie** (0 erreur rouge).
9. Si quota DeepSeek épuisé : changer de modèle (`/models`), ou attendre (~01:00 heure suisse), ou faire à la main si trivial.
10. **Fermer Godot sans Ctrl+S** avant de laisser l'IA écrire.

---

## 5. AVANCEMENT — ÉTAPE 1 (monde de base) TERMINÉE

- ✅ **1.1** — Projet + sol plat. `project.godot`, `main.tscn` (sol vert + collision, ciel procédural, soleil ombres). Commit `be967d9`.
- ✅ **1.2** — Chevalier KayKit + déplacement. `Knight.glb` dans `player.tscn`, `CharacterBody3D` + capsule (r=0.35, h=1.7, Y=0.85), W/A/S/D physique, gravité. Instancié dans `main.tscn` à (0,1,0).
- ✅ **1.3** — Caméra 3e personne. `CameraPivot > PitchPivot > SpringArm3D > Camera3D` sous `Player`. Ancienne caméra fixe supprimée. Clic droit = capture + orbite (yaw libre, pitch −60°/+20°), relâché = souris visible. Molette = zoom 2.0–8.0 (pas 0.5). Déplacement relatif caméra.
- ✅ **1.4** — Saut + animations. `KEY_SPACE` (front montant, pas de double saut, `force_saut = 7.5`, gravité 18.0). Animations `Idle_A`, `Walking_A`, `Running_A`, `Jump_Full_Short` chargées depuis les `.glb` séparés et redirigées vers le `Skeleton3D` de Knight via un `AnimationPlayer` (`root_node = ../Knight`). Commit `3a74a6d`.
- ✅ **1.5** — 6 décors KayKit Forest (`decors.tscn`) autour du spawn. Commit `10561ff`.
- ✅ **1.6** — Forêt de 50 arbres (`decors_forest.tscn`) dans une couronne 8.4–28.9 m du spawn, 6 variétés, collisions capsule partagée. Commit `b29c232`.
- ✅ **1.7a (v1)** — Enceinte médiévale ×1 rejetée (murs 1.15 m, sautables, chevalier 2.54 m → traversait la porte). Commit `7f05a5d`.
- ✅ **1.7a (v2, ×10)** — Enceinte ×10 centrée (90, 0, 0), sol agrandi 300×300, murs 11.52 m non sautables, ouverture porte ~3.4 m collision. Commit `23811ee`.
- ✅ **1.7b+c** — Donjon (castle), tour de guet (watchtower), puits (well) ×10 dans la cour. Chemin visuel tenté (31 tuiles roadB de (0,0,0) à (60,0,-10)) mais rejeté (bande beige 0.35 m trop étroite, bande verte bleuâtre, ligne droite sans intérêt). 4 arbres déplacés pour laisser passer le chemin. Commit `bbaa335`.
- ✅ **1.7c** — Retrait du chemin (nœud Chemin + ext_resource supprimés de `main.tscn`). Fichier `chemin.tscn` **conservé sur disque** mais non référencé. Les 4 arbres restent déplacés. Commit `74a5851`.

- ✅ **1.8a+b** — Forêt dense `scenes/forest_far.tscn` : 6 `MultiMeshInstance3D` (un par modèle) × 75 = **450 arbres**, couronne 30–80 m, graine fixe, zones interdites (château + couloir) appliquées aux centres. Commits `3aa2038` puis `e80b7f4`.
- ✅ **1.8c** — **Décision inversée** : des collisions ont finalement été ajoutées sur la forêt lointaine (450 `StaticBody3D` + `CollisionShape3D`, capsule partagée r=0.4 h=3.5 à y=1.75), en même temps qu'un passage des arbres à ×1.2. Commit `4d95884`. La roadmap disait « 1.8e : NE PAS FAIRE » — cette consigne est **caduque**.
- ✅ **Terrain** — `scenes/collines.tscn` (hors roadmap initiale) : `ArrayMesh` de 7162 faces + `ConcavePolygonShape3D`, **anneau** démarrant à 37,2 m du spawn, excluant totalement la zone du château, hauteurs 0 → 10,67 m, pentes ≤ 34,1° (donc toutes franchissables). Bord intérieur à y = −0,05 : raccord invisible avec le sol plat. Les 313 arbres lointains concernés ont été reposés dessus (y = hauteur du terrain − 0,25 m). Commits `bc29e04` puis `07a00f6`.
- ✅ **Arbres ×2** — Toute la végétation passée à l'échelle ×2 : les 450 arbres lointains (avec leurs 450 collisions), les 50 arbres de `decors_forest.tscn` et les 2 arbres de `decors.tscn`. Échelles finales 2,00–2,74. Commit `ce7a5b0`.
- ✅ **Revue + corrections** (branche `fix/revue-post-terrain`) — `.gdignore` sur les 15 dossiers fbx/obj/dae ; 7 arbres repoussés pour restaurer la marge de 5 m autour du château ; ce fichier remis à jour.

**ÉTAT ACTUEL : étape 1.8 et terrain validés en jeu (test F5 réel : 0 erreur script, 326 m parcourus, aucune chute hors carte).**

### Petits points notés pour plus tard (non bloquants)
- Léger espace entre le chevalier et les murs du château de l'intérieur (à revoir en passe finitions, pas critique).
- `chemin.tscn` conservé pour un éventuel retour (bande beige simple, option B mentionnée en 1.7c).
- **`Walking_A` ne se joue jamais vraiment.** `vitesse = 5.0` est toujours au-dessus de `SEUIL_COURSE = 3.0`, donc le chevalier est en `Running_A` dès qu'il bouge. Les rares `Walking_A` observés en jeu viennent d'un ralentissement par collision. À trancher en 2.x : soit une touche « marcher » (Maj), soit la suppression du seuil.
- **Le `SpringArm3D` de la caméra heurte les 500 troncs** (`collision_mask = 1`, comme le sol). En forêt dense la caméra se rapproche brusquement dès qu'un tronc passe derrière le joueur. Correction propre le jour où ça gêne : mettre les arbres sur un calque de collision dédié et le retirer du masque du `SpringArm3D`.
- **Houppiers interpénétrés.** À l'échelle ×2 le rayon de houppier vaut 1,33 à 5,11 m alors que la génération visait ~1 m : 402 arbres sur 450 chevauchent leur voisin (recouvrement médian 2,6 m). C'est **assumé** — la densité a été validée en jeu. Ne pas « corriger » sans demande explicite.
- **Le monde se lit comme un diorama.** Vu d'en haut, tout le contenu tient dans un disque de ~80 m au milieu d'une dalle plate de 300×300, dont le bord se découpe sur le ciel. Les collines (±10 m sur 200 m, **même couleur que le sol**) ne se voient presque pas. À traiter en 1.9.

---

## 6. ROADMAP DÉTAILLÉE

### Routine à chaque étape (validée)
1. `commit "avant étape X"` (si modifs en attente)
2. Demander à l'IA un **plan court** (sans code)
3. Fermer Godot, laisser l'IA écrire
4. Rouvrir Godot, **F5**, vérifier 0 erreur rouge dans Sortie
5. Si OK : `commit "étape X validée"` + `git push`
6. Après 2 essais ratés : s'arrêter et comprendre

### Étape 1.8 — La forêt dense (450 arbres) — ✅ **TERMINÉE**

Ce qui a réellement été fait, qui diffère du plan :
- **1.8a+b** ✅ — 6 MultiMesh × 75 = 450 arbres, couronne 30–80 m, `transform_format = TRANSFORM_3D`, valeurs figées dans le `.tscn`. **Mais les zones interdites n'ont été testées que sur les centres** — corrigé depuis (cf. piège 22).
- **1.8c** ✅ — zones interdites fusionnées dans 1.8a comme prévu ; le numéro `1.8c` a ensuite été réutilisé pour le commit qui a ajouté les collisions et le passage à ×1.2.
- **1.8d** ✅ — variété de rotation et d'échelle, **mais l'échelle finale est 2,00–2,74**, pas 0,85–1,15 : décision « arbres x2 » du 2026-12-26.
- **1.8e** ❌→✅ — « NE PAS FAIRE » **annulé** : 450 `StaticBody3D` ont été ajoutés (commit `4d95884`).

Test F5 réel (2026-12-26) : forêt visible, aucun arbre dans le château, porte accessible, 0 erreur script, 326 m parcourus sans chute.

### Étape 1.9 — Finitions du monde
1. Placer rochers + buissons dans la forêt
2. Ajouter de l'herbe décorative en MultiMesh
3. Refaire éventuellement le chemin en bandes plates beiges (BoxMesh 3×0.05×3 m, Y=0.01, sans collision)
4. **Murs invisibles aux bords du sol** — **bornes exactes : x ∈ [−150, +150], z ∈ [−150, +150]** (sol 300×300 centré origine). À préciser dans le prompt sinon Build risque d'utiliser les bornes de l'ancien sol 200×200 (−100/+100) et on tomberait à 110 m.

Terminé quand : on peut faire le tour du monde sans tomber ni voir de défaut gênant. Une retouche par commit.

### Étape 2.1 — Inventaire simple
1. Liste d'objets dans un script séparé (nom + quantité)
2. Panneau ouvert/fermé avec touche **I**
3. Poser un objet dans le monde, ramasser avec **E**
4. Jouer l'animation `PickUp`

### Étape 2.2 — Premier PNJ
1. `npc.tscn` avec `Mage.glb`
2. Animation `Idle_A` + collision
3. Placé près de la porte du château
4. Zone qui affiche « E : parler » à proximité

### Étape 2.3 — Dialogue
1. Boîte de texte sur E, phrases suivantes sur E, fermer à la fin
2. Bloquer le déplacement pendant le dialogue
3. Plus tard : deux réponses possibles

### Étape 2.4 — Première quête
1. Mage demande de trouver 3 objets
2. Comptage via inventaire, progression à l'écran
3. Retour au Mage pour récompense (une seule fois)

### Étape 2.5 — Combat de base (découper absolument)
1. PV joueur + barre à l'écran
2. Ennemi immobile avec PV
3. Attaque clic gauche (vérifier quelle animation d'attaque existe)
4. Dégâts, animations `Hit_A` et `Death_A`
5. Ennemi poursuit et attaque le joueur
6. Mort joueur et retour au spawn

Animations disponibles dans `Rig_Medium_General.glb` : `Hit_A`, `Hit_B`, `Death_A`, `Death_B`, `Hit_A`, `Interact`, `PickUp`, `Throw`, `Use_Item`, `Idle_A/B`, `Spawn_Air/Ground`, `T-Pose`, `Death_A_Pose`, `Death_B_Pose`.

### Étape 2.6 — Sauvegarde
1. Position, PV, inventaire, état quête dans `user://`
2. Charger au démarrage
3. Prévoir le cas « pas de sauvegarde »

### Étape 3 — Menu et sons
1. Menu principal (Jouer, Quitter)
2. Menu pause (Échap)
3. Sons de pas/ramassage/attaque (licence vérifiée)
4. Musique d'ambiance + réglage volume

### Étape 4 — Export jouable
1. Installer modèles d'exportation Godot 4.8
2. Exporter Windows dans `build/`
3. Tester sans Godot
4. Faire essayer à un proche

### Quelle IA pour quoi (indicatif)
| Tâche | IA |
|---|---|
| Plan d'une grosse étape | DeepSeek V4.1 (via Build, mode direct) |
| Code sur plusieurs fichiers | DeepSeek V4.1 via Build |
| Explication ou petite retouche | MiMo-V2.5 Free, Nemotron 3 Ultra, Ling 3.0 |
| Fallback si DeepSeek épuisé | MiMo, Nemotron, Big Pickle (dernier recours) |

---

## 7. ARBORESCENCE DU PROJET

```
C:\Users\Bachibouzouk\mon-jeu\
├── project.godot
├── .gitignore                  (ignore .godot/ et build/)
├── MON_JEU_CONTEXT.md          (ce fichier — à créer s'il n'existe pas)
├── ROADMAP.md                  (feuille de route de Claude — à créer s'il n'existe pas)
├── scenes/
│   ├── main.tscn               (scène principale)
│   ├── player.tscn             (chevalier + caméra 3e)
│   ├── decors.tscn             (6 décors 1.5)
│   ├── decors_forest.tscn      (50 arbres 1.6, 4 déplacés 1.7b, ×2 depuis ce7a5b0)
│   ├── chateau.tscn            (enceinte ×10 + donjon + tour + puits)
│   ├── forest_far.tscn         (450 arbres MultiMesh + 450 StaticBody3D — 447 Ko)
│   ├── collines.tscn           (relief ArrayMesh + collision concave — 626 Ko)
│   └── chemin.tscn             (31 tuiles roadB — NON RÉFÉRENCÉ, gardé pour plus tard)
├── scripts/
│   ├── player.gd               (218 lignes)
│   ├── camera_rig.gd           (84 lignes)
│   └── *.uid (générés par Godot)
└── assets/
    └── kaykit/
        ├── adventurers/
        │   ├── Animations/gltf/Rig_Medium/
        │   │   ├── Rig_Medium_General.glb
        │   │   └── Rig_Medium_MovementBasic.glb
        │   ├── Assets/gltf/                (armes, boucliers)
        │   ├── Characters/gltf/
        │   │   ├── Knight.glb              <-- utilisé
        │   │   ├── Mage.glb                <-- pour PNJ 2.2
        │   │   ├── Barbarian.glb
        │   │   ├── Ranger.glb
        │   │   ├── Rogue.glb
        │   │   └── Rogue_Hooded.glb
        │   ├── Samples/
        │   └── Textures/
        ├── forest/
        │   ├── Assets/gltf/                (arbres, rochers, buissons, herbe)
        │   ├── Samples/
        │   └── Textures/
        └── medieval/
            ├── Models/
            │   ├── objects/gltf/           (30 objets, .gltf.glb = .glb réel)
            │   └── tiles/square/gltf/      (68 tuiles carrées 2×2×1 m)
            └── Textures/
```

**Note assets** : chaque dossier `fbx/`, `obj/` et `dae/` contient un fichier **`.gdignore` vide** (15 au total). Le projet n'utilise que les `.gltf`/`.glb` ; ces 1097 fichiers restent sur disque et dans git mais ne sont plus importés par Godot. Gain mesuré : 694 warnings → 0, 3076 → 1120 fichiers importés, cache `.godot` 75 → 35 Mo, import complet en 17 s. **Ne pas supprimer ces `.gdignore`.**

---

## 8. ÉTAT EXACT DES FICHIERS CLÉS

### project.godot
- `config_version=5`, `config/name="Mon Jeu 3D"`, `run/main_scene="res://scenes/main.tscn"`, viewport 1280×720.
- **Il n'y a PAS de section `[rendering]`** (une version précédente de ce fichier l'affirmait à tort) : Godot utilise donc Forward+ par défaut. Il n'y a pas non plus de section `[input]` — toutes les entrées sont lues en touches physiques dans le code (choix QWERTZ, voir piège 1).

### scenes/main.tscn (69 lignes, 2991 octets)
```
Main (Node3D)
├── WorldEnvironment (ciel procédural)
├── Sun (DirectionalLight3D, ombres)
├── Ground (StaticBody3D)
│   ├── GroundMesh (BoxMesh 300×1×300, y=-0.5)     ← agrandi de 200 à 300 en 1.7a
│   └── GroundCollision (BoxShape3D 300×1×300, y=-0.5)
├── SpawnPoint (Marker3D, (0,1,0))
├── Player (instance player.tscn, (0,1,0))
├── Decors (instance decors.tscn)
├── DecorsForest (instance decors_forest.tscn)
└── Chateau (instance chateau.tscn)
```
Puis, ajoutés depuis : `ForestFar` (instance `forest_far.tscn`) et `Collines` (instance `collines.tscn`).
Plus de Camera3D directement sous Main. **Plus de référence à `chemin.tscn`** (retirée en 1.7c).

### scenes/player.tscn (35 lignes, 1565 octets)
```
Player (CharacterBody3D, script player.gd)
├── Knight (instance Knight.glb)
├── Collision (CollisionShape3D, CapsuleShape3D r=0.35 h=1.7, Y=0.85)
├── AnimationPlayer (root_node = NodePath("../Knight"))
└── CameraPivot (Node3D, Y=1.3, script camera_rig.gd)
    └── PitchPivot (Node3D, rotation X initiale -20°)
        └── SpringArm3D (spring_length=5.0, collision_mask=1)
            └── Camera3D (current=true, fov=70)
```

### scenes/chateau.tscn (221 lignes, 9919 octets, 55 nœuds, 15 StaticBody3D)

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

### scenes/decors.tscn (86 lignes, 3700 octets)
6 décors 1.5, **positions inchangées** :
- Tree_1_A (-7, 0, -4) — Tree_3_A (6, 0, -6) → **échelle ×2 depuis `ce7a5b0`**
- Rock_1_A (4.5, 0, 3.5) — Rock_2_A (-5, 0, 4) (mesh scale ×3) → échelle ×1, inchangés
- Bush_1_A (3.2, 0, -4.5) (mesh scale ×2.5) — Bush_3_A (-5.5, 0, 1) → échelle ×1, inchangés
- Conséquence assumée : `Bush_1_A` se retrouve **sous le houppier** de `Tree_3_A` (3,18 m de distance, troncs à 0,80 m de rayon — aucune interpénétration réelle).

### scenes/decors_forest.tscn (464 lignes, 21028 octets, 50 arbres)
- 50 arbres `Tree_01`…`Tree_50`, `StaticBody3D` avec `Mesh` (instance .gltf) + `Collision` (CapsuleShape3D partagée radius=0.4, height=3.5, centrée Y=1.75).
- **Échelle ×2 depuis `ce7a5b0`** (la capsule partagée suit l'échelle du nœud parent, elle reste donc proportionnée au tronc).
- 32 arbres couronne 8–18 m, 18 couronne 18–30 m. Distance min au spawn 8.41 m, max 28.90 m.
- 6 modèles : Tree_1_A ×9, Tree_2_A ×9, Tree_3_A ×8, Tree_4_A ×8, Tree_Bare_1_A ×8, Tree_Bare_2_A ×8.
- **4 arbres déplacés en 1.7b** (positions actuelles à conserver) :
  - Tree_08 : (9.29, -0.24) → **(8.29, -5.74)**
  - Tree_21 : (17.48, -2.56) → **(25.98, -0.06)**
  - Tree_22 : (14.27, -3.79) → **(10.77, -11.29)**
  - Tree_34 : (24.35, -3.94) → **(27.85, -8.94)**

### scenes/forest_far.tscn (3453 lignes, 447 Ko, 450 arbres)
- 6 `MultiMeshInstance3D` (`Arbres_Tree1`…`Arbres_TreeBare2`), un par modèle, **75 instances chacun**, `transform_format = 1` (= TRANSFORM_3D).
- **Les maillages sont copiés dans la scène** (12 `ArrayMesh` : 6 meshes + 6 shadow meshes), ils ne référencent pas les `.gltf`. Un changement d'asset ne se propagera donc pas ; et toute retouche d'échelle réécrit tout le fichier.
- **450 `StaticBody3D`** `TreeFar_001`…`TreeFar_450` avec la même capsule partagée (r=0.4, h=3.5, y=1.75). **L'ordre du fichier fait la correspondance** : `TreeFar_001`…`_075` ↔ MultiMesh 1, `_076`…`_150` ↔ MultiMesh 2, etc. **Toute modification doit tenir les deux en phase.**
- Couronne **30,3 → 80,0 m** du spawn. Échelles **2,00 à 2,74**. Rayons de houppier 1,33 à 5,11 m.
- Zones interdites : aucun houppier dans x ∈ [51, 129] ∧ z ∈ [-39, 39] (marge minimale au mur du château : **5,28 m**) ; aucun tronc à moins de 4 m de l'axe spawn → porte.
- Les arbres posés sur le relief sont à **y = hauteur du terrain − 0,25 m** ; les autres à y = 0.

### scenes/collines.tscn (29 lignes, 626 Ko)
- `Collines` (`StaticBody3D`) → `Mesh` (`ArrayMesh` 7162 faces, matériau `Terrain_Collines`, même albédo que le sol : `Color(0.38, 0.66, 0.35)`) + `Collision` (`ConcavePolygonShape3D`).
- **Forme en anneau** : rien avant 37,2 m du spawn, rien dans la zone du château. Emprise x ∈ [−117,5 ; 75], z ∈ [−110 ; 112,5] — donc **plus petite que le sol 300×300**, d'où une bande plate à l'est du château et sur les bords.
- Hauteurs 0 → 10,67 m, bord intérieur à y = −0,05 (sous le sol plat : raccord invisible).
- Pentes : médiane 12°, max **34,1°** → **aucune face au-dessus de 45°**, tout est franchissable par le `CharacterBody3D`.

### scenes/chemin.tscn (98 lignes, 5691 octets) — **NON RÉFÉRENCÉ**
Créé en 1.7b, retiré de `main.tscn` en 1.7c. 31 tuiles `square_forest_roadB.gltf.glb` du spawn (0,0,0) à la porte (~59.18, -9.86), Y=-0.88 (pour route Beige à Y=+0.02 et herbe à Y=+0.12), rotation Y ≈ 99.462°. **Ne pas l'instancier** (problème visuel). Conservé pour éventuel retour.

### scripts/player.gd (218 lignes, étape 1.4)
Points clés :
- Constantes : `ANIMATIONS_GENERAL = preload(Rig_Medium_General.glb)`, `ANIMATIONS_MOVEMENT = preload(Rig_Medium_MovementBasic.glb)`
- `ANIM_IDLE = "kaykit/Idle_A"`, `ANIM_MARCHE = "kaykit/Walking_A"`, `ANIM_COURSE = "kaykit/Running_A"`, `ANIM_SAUT = "kaykit/Jump_Full_Short"`, `SEUIL_COURSE = 3.0`
- Exports : `vitesse = 5.0`, `gravite = 18.0`, `force_saut = 7.5`, `vitesse_rotation = 12.0`, `decalage_orientation = 0.0`
- Saut : `var espace := Input.is_physical_key_pressed(KEY_SPACE)`, front montant via `_espace_precedent`, pas de double saut :
  ```gdscript
  if is_on_floor():
      if espace and not _espace_precedent:
          velocity.y = force_saut
      else:
          velocity.y = 0.0
  else:
      velocity.y -= gravite * delta
  _espace_precedent = espace
  ```
- Déplacement relatif caméra : `camera.global_basis`, `forward = -cam_basis.z` (Y=0, normalized), `right = cam_basis.x` (Y=0, normalized)
- Orientation : `knight.rotation.y = lerp_angle(...)` vers `atan2(direction.x, direction.z) + decalage_orientation`. **`Player` reste à rotation (0,0,0).**
- Animations : `_charger_animations_kaykit()` duplique les Animation des `.glb` séparés, redirige les pistes vers `Skeleton3D` de Knight via `get_concatenated_subnames()`, les ajoute à l'AnimationPlayer sous `kaykit/`. Machine d'état :
  ```gdscript
  if not is_on_floor() or velocity.y > 0.0:
      anim_voulue = ANIM_SAUT
  elif vitesse_horizontale > 0.1:
      anim_voulue = ANIM_COURSE if vitesse_horizontale > SEUIL_COURSE else ANIM_MARCHE
  ```
  Sinon `ANIM_IDLE`. Ne relance que si nom différent (`_animation_courante`).

### scripts/camera_rig.gd (84 lignes, étape 1.3)
- Sur `CameraPivot`. Exports : `sensibilite = 0.003`, `pitch_min_deg = -60.0`, `pitch_max_deg = 20.0`, `zoom_min = 2.0`, `zoom_max = 8.0`, `zoom_pas = 0.5`
- `_ready()` : `Input.mouse_mode = MOUSE_MODE_VISIBLE`, `spring_arm.add_excluded_object(Player.get_rid())`
- `_unhandled_input` : clic droit → MOUSE_MODE_CAPTURED/VISIBLE. Molette → zoom. MouseMotion (si capturé) → yaw sur CameraPivot, pitch sur PitchPivot avec clamp.
- `_exit_tree()` et `NOTIFICATION_WM_WINDOW_FOCUS_OUT` → MOUSE_MODE_VISIBLE

---

## 9. ASSETS KAYKIT

### Adventurers (`res://assets/kaykit/adventurers/`)
- `Characters/gltf/Knight.glb` — 0 animation, squelette `Rig_Medium` (23 os : root, hips, spine, chest, head, upperarm.l/r, lowerarm.l/r, wrist.l/r, hand.l/r, handslot.l/r, upperleg.l/r, lowerleg.l/r, foot.l/r, toes.l/r)
- Autres persos : Mage, Barbarian, Ranger, Rogue, Rogue_Hooded (même squelette)
- `Animations/gltf/Rig_Medium/Rig_Medium_General.glb` : Idle_A, Idle_B, Death_A/B, Hit_A/B, Interact, PickUp, Throw, Use_Item, Spawn_Air/Ground, T-Pose, Death_A_Pose, Death_B_Pose
- `Animations/gltf/Rig_Medium/Rig_Medium_MovementBasic.glb` : Walking_A/B/C, Running_A/B, Jump_Start, Jump_Idle, Jump_Land, Jump_Full_Short, Jump_Full_Long, T-Pose
- Armes : `Assets/gltf/*.gltf` (sword, bow, axe, shield…)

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

1. **QWERTZ suisse** : toujours `is_physical_key_pressed(KEY_W/A/S/D)` + `KEY_SPACE`. Jamais `is_key_pressed(KEY_Z/Q)`.
2. **KayKit orienté +Z** : `atan2(direction.x, direction.z)` OK. Si marche à reculons → `decalage_orientation = PI`.
3. **Animations séparées** : pas dans `Knight.glb` ; chargées depuis `Rig_Medium_*.glb` et redirigées vers `Skeleton3D` de Knight.
4. **SpringArm3D** : `add_excluded_object(Player)` obligatoire (déjà fait).
5. **`Player` ne tourne jamais** : seul `Knight.rotation.y`.
6. **Godot fermé pendant que l'IA écrit** : sinon Ctrl+S sur onglet périmé écrase.
7. **Swarm/OpenCode v2** : plugin v1 ne charge plus → Architect probablement indisponible → utiliser Build.
8. **Double dossier ZIP** : vérifier après extraction (Adventurers, Forest ; Medieval à plat).
9. **`.gltf.glb`** : extension réelle `.glb`, Godot importe comme scène.
10. **Git sans identité** : utiliser `git -c user.name=... -c user.email=... commit` ou script `commit "msg"`.
11. **Forêt jusqu'à 28.9 m du spawn** : château à 90 m (emprise x 56→124). **Ne pas déplacer le château sans vérifier.**
12. **Saut** : ne pas remettre `velocity.y = 0` dans la frame du saut (front montant `_espace_precedent`).
13. **Scènes `.tscn`** : pas de rechargement auto dans Godot ; fermer/relancer après modification externe.
14. **Tuiles Medieval = 2×2 m, pas 4×4** : bande beige 0.35 m → pas un chemin.
15. **Échelle KayKit** : Adventurers et Medieval à échelles natives incompatibles (chevalier 2.54 m vs mur 1.15 m) → château scalé ×10.
16. **Sol 300×300** : couvre le château à x=90. **Bornes exactes : x ∈ [−150, +150], z ∈ [−150, +150].**
17. **MON_JEU_CONTEXT.md et ROADMAP.md ne sont pas encore sur disque** — à créer avant toute revue externe.
18. **OpenCode v2** : agent via `Tab`, ou `/agents`. Vérifier l'agent sélectionné en bas à gauche.
19. **`Free usage exceeded`** : ne pas utiliser de VPN (CGU) ; attendre ~01:00 heure suisse, ou changer de modèle, ou faire à la main.
20. **Big Pickle** : quota ~5 messages, cooldown jusqu'à 24 h. À utiliser en dernier recours.
21. **`Transform3D` dans les `.tscn` se sérialise PAR LIGNES**, pas par colonnes : `(x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z, o.x, o.y, o.z)`. Écrire une matrice par colonnes donne une caméra qui regarde le ciel. Le `buffer` d'un MultiMesh suit la même logique : 12 floats par instance = 3 lignes de 4, donc `origine.y` est à l'indice **7**, pas 10.
22. **Une contrainte de placement doit porter sur le HOUPPIER, pas sur le centre.** Les zones interdites de 1.8a n'ont été testées que sur les centres ; après ×1.2 puis ×2, 7 houppiers étaient entrés dans la zone du château. Rayon de houppier = demi-emprise horizontale de l'AABB du modèle × échelle (1,33 à 5,11 m aujourd'hui).
23. **Le maillage d'un arbre descend SOUS son origine** (AABB `pos.y` = −0,26 à −0,37 à l'échelle 1, donc −0,52 à −1,01 m à l'échelle ×2). C'est pour ça que l'enfoncement de 0,25 m suffit sur les pentes : le tronc est enterré de 0,77 à 1,26 m alors que le dénivelé sur l'empreinte du tronc atteint au plus 0,61 m. **Ne pas « corriger » un faux problème de flottement sans mesurer l'AABB.**
24. **`forest_far.tscn` : MultiMesh et StaticBody3D doivent rester en phase.** La correspondance est l'ordre du fichier (instance *k* ↔ `TreeFar_{k+1:03d}`). Toute modification de position doit toucher les deux, sinon la collision ne sera plus là où l'arbre se voit.
25. **Ne pas supprimer les `.gdignore`** des dossiers `fbx/`, `obj/`, `dae/` : ils évitent l'import de 1097 fichiers inutiles et 694 warnings.

---

## 11. HISTORIQUE DES DÉCISIONS

- **KayKit uniquement** (CC0) pour cohérence visuelle.
- **Clavier QWERTZ suisse** → touches physiques W/A/S/D + Espace.
- **Pas de RPG** avant que le monde de base soit prêt.
- **Swarm abandonné** (quota épuisé, plugin v1 incompatible v2) → Build + mode direct.
- **Forêt** : 50 StaticBody3D (fait). ×10 MultiMesh en 1.8 (à venir).
- **Château** : enceinte modulaire walkable ×10 à x=90. **Donjon (105,0,0), Tour (70,0,16), Puits (70,0,-20)**.
- **Chemin visuel** : tenté puis retiré (bande beige 0.35 m trop fine, bande verte bleuâtre). `chemin.tscn` gardé non référencé.
- **4 arbres déplacés** en 1.7b (restent aux nouvelles positions).
- **Godot fermé** pendant écriture IA ; commits avant/après ; **git push après chaque commit validé**.
- **OpenCode 1.19.6 → 2.6.7** (le 2026-12-25) pour stabiliser l'accès aux modèles gratuits.
- **GitHub backup** : dépôt privé `Chakapif/mon-jeu`, origin configuré, auth via navigateur (GCM), `git push` fonctionne.
- **1.8c fusionnée dans 1.8a** (zones interdites appliquées dès le départ, pas d'étape intermédiaire laide).
- **1.9.4 murs invisibles** : bornes **x ∈ [−150, +150], z ∈ [−150, +150]** à préciser dans le prompt.
- **1.8e (collisions sur MultiMesh) : décision INVERSÉE le 2026-12-26.** Les 450 collisions ont été ajoutées (commit `4d95884`). L'ancienne consigne « NE PAS FAIRE » est caduque.
- **Terrain de collines** ajouté hors roadmap (`bc29e04`, `07a00f6`), en anneau pour ne toucher ni le spawn ni le château.
- **Arbres ×1.2 puis ×2** (`4d95884`, `ce7a5b0`). Densité et interpénétration des houppiers **assumées**, validées en jeu. Les rochers et buissons restent à l'échelle 1.
- **Revue complète du 2026-12-26** (Claude Code sous WSL) : jeu lancé et testé pour de vrai, 0 erreur script. Corrections retenues : `.gdignore`, marge du château restaurée, docs resynchronisés. Points **écartés après vérification chiffrée** : les arbres ne flottent pas sur les pentes (0 sur 450), le couloir n'est pas obstrué (2,45 m de passage libre de chaque côté), le buisson n'est pas dans l'arbre.

---

## 12. POINT DE REPRISE IMMÉDIAT

**Branche `fix/revue-post-terrain`** (3 commits de corrections) partant de `ce7a5b0`. `main` reste à `ce7a5b0`.

### Prochaine action : **étape 1.9 — finitions du monde**

Dans l'ordre conseillé, une retouche par commit :

1. **1.9.4 d'abord (murs invisibles)** — c'est le seul point qui casse réellement l'expérience : rien n'empêche de marcher jusqu'au bord de la dalle. **Bornes exactes : x ∈ [−150, +150], z ∈ [−150, +150]** (sol 300×300 centré à l'origine — surtout pas ±100, qui viendrait de l'ancien sol 200×200).
2. **Faire exister le relief.** Les collines sont de la même couleur que le sol et ne se voient pas. Piste la moins coûteuse : donner au matériau `Terrain_Collines` une teinte légèrement différente du sol, ou poser rochers et buissons dessus (1.9.1).
3. **Rochers et buissons dans la forêt** (1.9.1), **herbe en MultiMesh** (1.9.2).
4. **Chemin** (1.9.3) — optionnel, cf. l'échec de 1.7b.

### Avant de coder quoi que ce soit sur la forêt

Relire les pièges **21 à 25** du §10. Les trois quarts des problèmes de 1.8 viennent de contraintes testées sur les centres au lieu des houppiers, et de la synchronisation MultiMesh ↔ StaticBody3D.

### Vérifier sans lancer le jeu

```bash
godot --headless --path <projet> --import     # doit donner 0 warning, 0 erreur
godot --headless --path <projet> --quit-after 120   # doit ne rien afficher
```

## 13. FICHIERS INTOUCHABLES (à ne JAMAIS modifier sans demande explicite)

- `project.godot`
- `scenes/player.tscn`, `scripts/player.gd`, `scripts/camera_rig.gd`
- `scenes/decors.tscn` (6 décors 1.5) — **positions** finales ; l'échelle des 2 arbres est passée à ×2 en `ce7a5b0`
- `scenes/decors_forest.tscn` (50 arbres 1.6, **positions finales** incluant les 4 arbres déplacés ; échelle ×2 depuis `ce7a5b0`)
- Les 15 `StaticBody3D` de `scenes/chateau.tscn` (12 enceinte 1.7a + Donjon + Tour_Guet + Puits)
- `scenes/collines.tscn` (relief validé en jeu)
- `scenes/forest_far.tscn` — ne jamais toucher une position sans mettre à jour **à la fois** le buffer MultiMesh et le `TreeFar_*` correspondant
- Les 15 `.gdignore` des dossiers `fbx/`, `obj/`, `dae/`
- Tous les `.glb` et `.gltf.glb` des assets KayKit
- `scenes/chemin.tscn` (sur disque, non référencé — à conserver)
- `project.godot`, `WorldEnvironment`, `Sun`, `Ground` (sauf en 1.9.4 pour les murs invisibles, avec les bornes exactes)

---

## 14. CHECKLIST POUR L'IA AVANT DE RÉPONDRE / CODER

- [ ] Ai-je lu tout ce fichier ?
- [ ] Est-ce que je réponds en français, simplement, à un débutant ?
- [ ] Est-ce que je respecte les étapes validées (1.1 à 1.7c) ?
- [ ] Est-ce que je ne touche pas aux fichiers listés comme intouchables ?
- [ ] Est-ce que je demande confirmation avant d'écrire ?
- [ ] Est-ce que je rappelle à l'utilisateur de **fermer Godot** avant que j'écrive ?
- [ ] Est-ce que je propose un **test F5** clair et une checklist ?
- [ ] Est-ce que j'évite les outils Swarm ?
- [ ] Est-ce que j'utilise les **touches physiques QWERTZ** ?
- [ ] Est-ce que j'ai précisé « mode direct, aucun outil Swarm » dans mon plan si je vais coder ?
- [ ] Si je propose un plan : est-ce que je précise qu'il faut valider avant que je code ?
- [ ] Pour 1.9.4 (murs invisibles) : ai-je précisé les bornes x ∈ [−150, +150], z ∈ [−150, +150] ?
- [ ] Pour 1.8a : ai-je bien fusionné les zones interdites (1.8c) et **PAS** ajouté de collision MultiMesh ?
- [ ] Pour 1.8e : ai-je bien noté de **NE PAS LA FAIRE** ?

---

## 15. INCIDENT RÉCENT : Free limit reached OpenCode (2026-12-25)

- DeepSeek V4.1 Flash Free a épuisé son quota gratuit en fin de session (message `Free usage exceeded, subscribe to Go [retrying in ~58m]`).
- Retry automatique long, compteur peu fiable.
- **Ne pas utiliser de VPN** (contraire CGU + blocages IP).
- Solutions : changer de modèle gratuit (`/models`), attendre ~01:00 heure suisse, faire la modif à la main si triviale.
- **Alternative Big Pickle** : 72% SWE-bench mais quota ~5 messages / cooldown 24 h → à réserver aux modifications triviales.
- **MiMo-V2.5 Free / Nemotron 3 Ultra Free** : bons pour planification, 1M contexte, quota séparé.

---

## 16. ÉTAT DES DOCS — FAIT

`MON_JEU_CONTEXT.md` et `ROADMAP.md` sont **sur disque et dans git** depuis le commit `a1de109` (2026-12-26). L'ancienne consigne « à créer par copier-coller » est caduque.

**Règle** : tout commit qui change une position, une échelle, une zone interdite ou une décision doit mettre à jour ce fichier dans la foulée. C'est ce qui a manqué entre `a1de109` et `ce7a5b0` — quatre affirmations étaient devenues fausses.

---

## 17. ENVIRONNEMENT WSL + CLAUDE CODE (seconde machine)

Le projet est aussi ouvert depuis WSL en `/home/ghost/project/mon-jeu`, avec Claude Code.

- **Matériel** : Core i7-4810MQ (4c/8t, 2014), 8 Go de RAM, NVIDIA Quadro K2100M + Intel HD 4600.
- **Pas d'accélération GPU dans WSL** : le passthrough exige un pilote WDDM 2.9+, ces pilotes datent de ~2018. `/dev/dri/card0` est un `faux_driver`, le pilote Mesa d3d12 plante. → rendu **logiciel llvmpipe** uniquement.
- **Godot n'est installé ni sous WSL ni sous Windows sur cette machine.** Binaire récupéré au besoin depuis la release GitHub `4.8-stable` (`Godot_v4.8-stable_linux.x86_64`).
- **Perf mesurée** : ~9 fps en fenêtre 800×450 avec `scaling_3d_scale` à 0,75, moteur Compatibility. Jouable pour vérifier, pas pour juger le ressenti.
- **Lancer avec fenêtre** :
  ```bash
  DISPLAY=:0 <godot> --path <projet> res://scenes/main.tscn \
    --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy
  ```
- **Capturer des images sans toucher au projet** : `--write-movie <dossier>/f.png --fixed-fps 10 --quit-after N`.
- **Règle posée par l'utilisateur le 2026-12-26** : **ne pas relancer le jeu sans un « go » explicite** (ça monopolise la machine). Un run headless court pour valider un script ne compte pas.
