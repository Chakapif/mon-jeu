# Socle de données (inventaire, personnage, équipement, sorts, quêtes, sauvegarde)

Ce document décrit les scripts posés AVANT l'inventaire (2.1), les PNJ (2.2), le
dialogue (2.3), la première quête (2.4) et le combat (2.5), pour que la
sauvegarde (2.6) n'oblige personne à tout reprendre. Il sert aussi de
**contrat** pour l'interface graphique (lue par un autre agent en parallèle) :
ce que chaque script expose ici est l'API à utiliser depuis l'UI.

`Joueur` et `Sauvegarde` sont enregistrés en autoload : voir la section
[Enregistrement en autoload](#enregistrement-en-autoload-fait).

## Vue d'ensemble

```
Joueur (joueur.gd, à autoloader sous le nom "Joueur")
├── personnage : Personnage ─────────┐
│                                    │  Personnage est GÉNÉRIQUE : un futur
├── inventaire : Inventaire          │  PNJ en aura un aussi (section PNJ).
└── quetes : GestionnaireQuetes      │
                                     │
Personnage (personnage.gd)          │
├── identité : nom, niveau, classe  ◄┘
├── stats vitales : PV, mana (avec signaux de changement)
├── equipement : Equipement
└── sorts : CarnetSorts

Sauvegarde (sauvegarde.gd, à autoloader sous le nom "Sauvegarde")
└── sauvegarder(position, Joueur) / charger(Joueur) → user://sauvegarde.json
```

**Pourquoi Personnage et Joueur sont séparés, sans héritage :** l'identité,
les PV/mana, l'équipement et les sorts sont communs à n'importe quel
personnage (joueur ou PNJ). L'inventaire (sac à objets) et la progression
de quêtes n'ont de sens que pour le joueur. Plutôt que de faire hériter
Joueur de Personnage (hiérarchie), `joueur.gd` **compose** un `Personnage`
(accessible via `joueur.personnage`) et y ajoute ses deux champs propres.
Un futur PNJ fera exactement pareil dans son propre script, sans toucher
à `personnage.gd`.

## Une seule ressource : la mana

En dehors des points de vie, il n'y a **que la mana**. Toutes les classes y
piochent, guerrier compris. Il n'y a volontairement pas de barre ni de champ
« énergie » : ne pas en ajouter.

## Classes de personnage

Une classe est une **entrée de données**, dans
`scripts/bdd/data/classes.json` : `id`, `nom`, `description`,
`points_de_vie`, `mana`, `capacites` (identifiants de
`scripts/bdd/data/capacites.json`, 4 au plus tiennent dans la barre). Pour
ajouter « guerrier » ou « mage », ajouter une entrée : aucun code à changer.

La seule classe aujourd'hui est **`mj`** (maître du jeu). C'est une classe de
mise au point pour le développeur, pas un équilibrage : 100 PV, 1000 de mana,
les quatre capacités.

## Niveaux et expérience

La table `scripts/bdd/data/niveaux.json` a une ligne par niveau ; **le niveau
maximum est le nombre de lignes**. `seuil` est l'expérience totale depuis le
niveau 1, `gain_pv` / `gain_mana` / `gain_degats` ce qu'on reçoit en atteignant
le niveau (0 pour l'instant). Courbe et expérience donnée par les ennemis : **provisoires**.

`Personnage` garde l'expérience acquise dans le niveau en cours :

- `ajouter_experience(montant)`, `obtenir_experience()`,
  `obtenir_experience_requise()` (0 au maximum).
- Signaux `experience_change(experience, requise)`, `experience_gagnee(montant)`,
  `niveau_monte(niveau)`.

`progression_joueur.gd` (nœud `Progression` de `player.tscn`) donne, à la mort
d'un ennemi, les `niveaux_donnes` et l'`experience_donnee` de son entrée de PNJ,
et ajoute le cumul des `gain_degats` à `CombatJoueur.bonus_degats` (frappes et
poignards). Mourir ne fait rien perdre.

`gagner_niveaux(nombre)` monte directement de niveaux, avec les mêmes signaux et
gains que l'expérience. **Provisoire** : un squelette donne 1 niveau et revient
après 60 s, pour tester vite.

## Quêtes et dialogue

Une quête est une **entrée de données** dans `scripts/bdd/data/quetes.json` :
`titre`, `description`, `donneur` (identifiant d'un PNJ amical), `objectif`
(`type` : seul `"tuer"` existe ; `cible` : la `famille` des victimes dans
`pnjs.json` ; `quantite` ; `libelle`), `recompense` (`niveaux`, `experience`) et
les quatre `textes` (`proposition`, `en_cours`, `a_rendre`, `terminee`). Une
quête de plus du même genre ne demande aucune ligne de code.

- Situations : `a_donner` → `en_cours` → `a_rendre` → `terminee`
  (`Joueur.quetes.situation(id)`). Seules les morts **après** acceptation
  comptent. L'avancement est dans les quêtes déjà sauvegardées.
- `repetable` : une fois rendue, la quête revient aussitôt à `a_donner` et
  repart de zéro (texte `proposition_suivante` s'il existe).
  `nombre_rendues(id)` et le signal `quete_rendue(id, nombre)` servent à ce qui
  dépendra des quêtes rendues (réputation, plus tard).
- PNJ à qui parler : `scenes/pnj_amical.tscn` + son `id_pnj` (`attitude`
  `"amical"`). Groupe `pnj_amicaux`, `etat_quete()` renvoie `"a_donner"`,
  `"a_rendre"` ou `""` (« ! » et « ? » au-dessus de sa tête).
- `scenes/dialogue.tscn` : **clic droit bref** sur le PNJ, à moins de 4 m
  (maintenu ou avec mouvement, le clic droit reste celui de la caméra).

Nom, textes, position et récompense de la première quête : **provisoires**.

## Régénération (`regeneration.gd`)

Nœud `Regeneration` de `scenes/player.tscn`. Après **5 secondes** sans
attaquer ni subir de dégâts, PV et mana remontent de **5 par seconde**. Toute
baisse des PV ou de la mana relance l'attente (dash compris, puisqu'il coûte de
la mana). Une attaque gratuite doit appeler `signaler_combat()`.

## Mort et retour (`retour_au_spawn.gd`)

Nœud `RetourAuSpawn` de `scenes/player.tscn`. À 0 PV, le joueur revient au
`SpawnPoint`, PV et mana au maximum, sans rien perdre et sans écran de fin.

## Les scripts, un par un

### `inventaire.gd` → classe globale `Inventaire` (`extends RefCounted`)

Sac d'objets générique (identifiant → quantité). On range des identifiants du
catalogue (`obj_0001`), jamais des noms : le nom se demande à
`Catalogue.obtenir_objet(id)` au moment de l'affichage.

- `ajouter(id_objet: String, quantite: int = 1) -> bool` — refuse (et renvoie
  `false`) si `quantite <= 0`.
- `retirer(id_objet: String, quantite: int = 1) -> bool` — refuse si
  `quantite <= 0` OU s'il n'y a pas assez en stock.
- `compter(id_objet: String) -> int` — 0 si l'objet n'existe pas.
- `possede(id_objet: String, quantite: int = 1) -> bool` — la question qu'une
  quête doit poser (« as-tu 3 champignons ? »), sans connaître le stockage.
- `vider() -> void`
- `vers_dictionnaire() -> Dictionary` / `charger_dictionnaire(donnees) -> void`
  — pour la sauvegarde.

### `equipement.gd` → classe globale `Equipement` (`extends RefCounted`)

Mémorise ce qui est équipé dans chaque emplacement. **Ne connaît aucun
inventaire** (un PNJ n'en a pas forcément) : c'est du pur rangement.

- `const EMPLACEMENTS := ["arme", "bouclier", "casque", "torse"]`
- `equiper_objet(emplacement: String, id_objet: String) -> bool` — écrase
  l'ancien contenu de l'emplacement s'il y en avait un (il est perdu si on
  ne l'a pas récupéré avant avec `retirer_objet`).
- `retirer_objet(emplacement: String) -> String` — vide l'emplacement et
  renvoie ce qui y était équipé (`""` si vide).
- `obtenir(emplacement: String) -> String`
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`

### `sort.gd` → classe globale `Sort` (`extends RefCounted`)

Un sort, ou « capacité » : `id`, `nom`, `cout_mana`, `delai_recharge`, `type`
(`"physique"` par défaut, ou `"magique"`). Ne se lance pas tout
seul (ça viendra avec le combat, 2.5) ; c'est juste la donnée.

- `Sort.new(id, nom, cout_mana, delai_recharge, type)`
- `vers_dictionnaire()` / `Sort.depuis_dictionnaire(donnees)` (méthode
  statique).

### `carnet_sorts.gd` → classe globale `CarnetSorts` (`extends RefCounted`)

Sorts connus + barre de 4 emplacements.

- `apprendre_sort(sort: Sort) -> void`
- `connait(id_sort: String) -> bool`
- `obtenir_sort(id_sort: String) -> Sort` (ou `null`)
- `obtenir_sorts_connus() -> Array` (des `Sort`, pour un futur menu)
- `placer_dans_barre(emplacement: int, id_sort: String) -> bool` — refuse
  si l'emplacement est hors de `[0, 3]`, si le sort n'est pas connu, ou
  **si ce sort occupe déjà un autre emplacement** (jamais deux fois dans
  la barre).
- `retirer_de_la_barre(emplacement: int) -> void`
- `obtenir_barre() -> Array` — 4 entrées, `""` = case vide.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)` — seuls les
  identifiants et la barre sont gardés ; au chargement, le reste est relu dans
  `Catalogue`. Un identifiant disparu est ignoré avec un avertissement.

### `etat_quete.gd` → classe globale `EtatQuete` (`extends RefCounted`)

L'avancement d'UNE quête : `id`, `nombre_etapes`, `etape_actuelle`,
`statut` (`EtatQuete.Statut.NON_COMMENCEE / EN_COURS / TERMINEE`) et
**`recompense_donnee: bool`**, un champ séparé exprès.

- `commencer() -> void`, `avancer_etape() -> void` (passe automatiquement
  à `TERMINEE` sur la dernière étape), `est_terminee() -> bool`.
- `donner_recompense() -> bool` — **seule porte d'entrée** pour donner la
  récompense : renvoie `true` la première fois (c'est à l'appelant de
  donner la récompense à ce moment-là), `false` ensuite (déjà donnée, ou
  quête pas terminée). Aucune autre vérification à faire ailleurs dans le
  jeu : si cette méthode a renvoyé `true` une fois, elle ne le fera plus.
- `vers_dictionnaire()` / `EtatQuete.depuis_dictionnaire(donnees)`.

### `gestionnaire_quetes.gd` → classe globale `GestionnaireQuetes` (`extends RefCounted`)

Range toutes les quêtes du joueur par identifiant.

- `enregistrer_quete(id_quete: String, nombre_etapes: int = 1) -> EtatQuete`
- `obtenir_quete(id_quete: String) -> EtatQuete` (ou `null` si jamais
  enregistrée)
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`

### `personnage.gd` → classe globale `Personnage` (`extends RefCounted`)

**Modèle générique**, réutilisable pour le joueur ET un futur PNJ.
Plusieurs `Personnage` existeront en même temps (un par PNJ) : ce n'est
**pas** un singleton/autoload.

- `Personnage.new(nom := "Personnage", niveau := 1, pv_max := 20, mana_max := 10)`
- Identité : `obtenir_nom() / definir_nom(nom)`,
  `obtenir_niveau() / definir_niveau(niveau)`.
- PV : `obtenir_pv()`, `obtenir_pv_max()`, `definir_pv(valeur)` (absolu,
  borné à `[0, pv_max]`), `modifier_pv(delta)` (relatif — dégâts si
  négatif, soin si positif), `definir_pv_max(valeur)`, `est_vivant()`.
- `Personnage.depuis_classe(nom, id_classe)` : valeurs et capacités de la
  classe. `obtenir_classe()`, `restaurer_tout()`.
- `depenser_mana(cout) -> bool` : ce qu'une attaque doit appeler ; refuse s'il
  n'y a pas assez de mana.
- Mana : les mêmes méthodes (`obtenir_mana`, `definir_mana`,
  `modifier_mana`, `definir_mana_max`), bornée à `[0, mana_max]`.
- Signaux, émis à chaque changement (pour que l'interface s'abonne au lieu
  d'interroger le modèle à chaque frame) :
  `nom_change(nom)`, `niveau_change(niveau)`, `pv_change(pv, pv_max)`,
  `mana_change(mana, mana_max)`.
- `equipement : Equipement` et `sorts : CarnetSorts` — accès direct,
  déjà créés par `_init()`.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`.

**Important pour l'interface** : ne modifiez jamais `_points_de_vie` *etc.*
de l'extérieur (ils sont privés, préfixés `_`). Passez toujours par
`modifier_pv()` / `definir_pv()` *etc.*, qui garantissent les bornes
`[0, max]` et émettent le signal correspondant.

### `joueur.gd` (`extends Node`, PAS de `class_name`, candidat autoload "Joueur")

Le joueur = un `Personnage` + ce qui lui est propre.

- `personnage : Personnage`, `inventaire : Inventaire`,
  `quetes : GestionnaireQuetes` — accès direct.
- `equiper(emplacement: String, id_objet: String) -> bool` — **c'est ici**
  qu'est garantie la règle « équiper sort l'objet de l'inventaire » :
  refuse si l'objet n'est pas dans l'inventaire ; si l'emplacement était
  déjà occupé, l'ancien objet retourne dans l'inventaire avant.
- `desequiper(emplacement: String) -> bool` — rend l'objet à l'inventaire.
- `vers_dictionnaire()` / `charger_dictionnaire(donnees)`.

Pas de `class_name` **volontairement** : ce script est destiné à devenir
l'autoload "Joueur". Si on lui donnait aussi un `class_name Joueur`, Godot
aurait deux symboles globaux nommés "Joueur" en conflit dès que l'autoload
serait enregistré. En attendant l'autoload, on l'utilise via :

```gdscript
const Joueur := preload("res://scripts/joueur.gd")
var joueur := Joueur.new()
```

### `sauvegarde.gd` (`extends Node`, PAS de `class_name`, candidat autoload "Sauvegarde")

- `sauvegarder(position: Vector3, joueur: Joueur) -> bool`
- `charger(joueur: Joueur) -> Dictionary` — remplit `joueur` et renvoie
  `{"existe": bool, "reussite": bool, "raison": String, "position": Vector3}`.
  `raison` vaut `"aucune_sauvegarde"`, `"fichier_illisible"`,
  `"json_invalide"`, `"version_incompatible"` ou `"structure_invalide"`
  quand `reussite` est faux — jamais de plantage, quel que soit l'état du
  fichier.
- `const VERSION_SAUVEGARDE := 4` (les versions 1 à 3 se relisent encore et sont converties au chargement ; avant la 3, niveau gardé, expérience à 0 ; avant la 4, les noms d'objets deviennent des identifiants, un nom introuvable est retiré et écrit dans les journaux), `const CHEMIN_SAUVEGARDE := "user://sauvegarde.json"`.
- `var chemin` : le fichier utilisé, `CHEMIN_SAUVEGARDE` par défaut. Un test doit
  le changer avant tout accès, pour ne pas toucher à la partie du joueur.

Écriture **atomique** : `sauvegarder()` écrit d'abord dans
`<chemin>.tmp`, puis renomme ce fichier en
`sauvegarde.json`. Une coupure de courant pendant l'écriture laisse soit
l'ancienne sauvegarde intacte, soit le `.tmp` à moitié écrit — jamais la
sauvegarde finale corrompue.

#### Format du fichier

```json
{
	"version": 4,
	"position": { "x": 12.5, "y": 0.0, "z": -8.25 },
	"joueur": {
		"personnage": {
			"nom": "Alaric",
			"niveau": 4,
			"experience": 120,
			"classe": "mj",
			"points_de_vie": 25,
			"points_de_vie_max": 30,
			"mana": 12,
			"mana_max": 15,
			"equipement": { "casque": "obj_0001" },
			"sorts": {
				"connus": ["coup_rapide", "dash"],
				"barre": ["coup_rapide", "dash", "", ""]
			}
		},
		"inventaire": { "obj_0002": 3 },
		"quetes": {
			"trouver_champignons": { "id": "trouver_champignons", "nombre_etapes": 3, "etape_actuelle": 3, "statut": 2, "recompense_donnee": true }
		}
	}
}
```

`version` est vérifié en premier au chargement : si elle n'est pas comprise
entre `VERSION_MINIMALE` et `VERSION_SAUVEGARDE`, la sauvegarde est refusée proprement
(`raison = "version_incompatible"`) plutôt que lue à l'aveugle. Le jour où
le format change, incrémenter `VERSION_SAUVEGARDE` et écrire la migration
à cet endroit précis de `charger()`.

## Enregistrement en autoload (fait)

Ces deux lignes sont dans la section `[autoload]` de `project.godot` :

```
[autoload]

Joueur="*res://scripts/joueur.gd"
Sauvegarde="*res://scripts/sauvegarde.gd"
```

Rien d'autre ne doit être autoloadé : `Inventaire`, `Equipement`, `Sort`,
`CarnetSorts`, `EtatQuete`, `GestionnaireQuetes` et `Personnage` sont des
**types** (ils ont un `class_name`), utilisables partout dans le projet
sans import ni autoload, avec `NomDeLaClasse.new(...)`. Une fois les
autoloads posés, le code du jeu accède aux données via `Joueur.personnage.obtenir_pv()`,
`Joueur.inventaire.ajouter(...)`, `Sauvegarde.sauvegarder(position_du_joueur, Joueur)`, etc.,
depuis n'importe quel script, sans `preload`.

## Les PNJ (`pnj.gd`, `ennemi.gd`)

Un PNJ est décrit par une entrée de `scripts/bdd/data/pnjs.json` (voir
`scripts/bdd/README.md`, « Ajouter un monstre »). Sa scène ne reçoit que son
identifiant.

- `pnj.gd` (`scenes/pnj.tscn`) : base commune — modèle, animations,
  `Personnage`. Groupe `pnj`.
- `ennemi.gd` (`scenes/ennemi.tscn`) : ajoute le combat. Groupe `ennemis`.
  À plus de `distance_abandon` mètres de son poste (50 pour le squelette), ou
  quand le joueur meurt, il rentre ; frappé pendant le retour, il ne répond pas
  et retrouve ses PV à 5 m du poste (**provisoire**).
- `reapparition.gd` : fait disparaître le corps puis revenir un nouvel ennemi au
  poste de départ, quand le joueur est à 10 m ou plus.

Comme `joueur.gd`, ils **composent** un `Personnage` au lieu d'en hériter.

**Ce que la sauvegarde ne garde pas** : `sauvegarde.gd` ne sérialise que
le `Joueur`, pas les PNJ. Un PNJ repart de son gabarit (ses stats de
départ écrites dans `pnjs.json`) à chaque lancement du jeu, il n'est pas
persisté. Si un jour il faut mémoriser qu'un PNJ précis est mort, ou
qu'un dialogue a déjà été vu, ce sera une entrée simple ajoutée au JSON
de sauvegarde (ex. `"monde": {"pnj_morts": ["gobelin_pont"]}`), pas une
sérialisation complète de chaque PNJ.

## Lancer les tests

```bash
godot --headless -s res://scripts/test_donnees.gd
```

(remplacer `godot` par le chemin du binaire si besoin). Affiche `[OK]`/`[ECHEC]`
pour chaque vérification et un bilan `X / Y tests réussis` à la fin ; sort
avec le code 1 si un test a échoué, 0 sinon. Les lignes `WARNING`/`ERROR`
qui apparaissent au milieu de la sortie sont **attendues** : ce sont les
cas volontairement invalides testés (quantité négative, emplacement
inconnu, JSON corrompu...), qui doivent être refusés proprement — pas des
échecs.

Ce fichier reste dans le dépôt : c'est le seul moyen de vérifier ce socle
sans interface graphique.

## Squelettes variés et bulle (`ennemi.gd`, `bulle_ennemis.gd`)

Dans `pnjs.json`, un ennemi peut porter des objets (`equipement`) et tirer
(`attaque`, mêmes clés qu'une capacité « projectile », plus `distance_min`).
Les postes viennent de `main.tscn` et de `postes_ennemis.json`, calculé par
`outils/placer_ennemis.gd` (réglages : `placement_ennemis.json`). Seuls les
ennemis proches existent dans la scène (`bulle_monde.gd`). Tout est provisoire.

## Boss, créatures neutres, étourdissement

- **Neutre** (`"attitude": "neutre"` dans `pnjs.json`) : ne se bat que si on le
  blesse, et redevient calme en rentrant. `est_neutre()` dit s'il l'est encore.
- **Boss** (`"rang": "boss"`, réglages sous la clé `"boss"`) : `scripts/boss.gd`,
  scène `scenes/boss.tscn`. Sa ronde est la propriété `circuit` de la scène qui
  le pose (vide : il reste sur place). `scenes/essais/boss_dragon.tscn` le pose
  autour du lac ; elle est écrite par `outils/tracer_circuit_boss.gd`.
- **Étourdissement** : `Etourdissement.appliquer(joueur, secondes)`
  (`scripts/etourdissement.gd`), pour toute attaque ou sort.
- **Dangers communs** : `scripts/effets_danger.gd` (zones au sol, poussière,
  flammes) et `CombatJoueur.tuer()` (mort en un coup).
