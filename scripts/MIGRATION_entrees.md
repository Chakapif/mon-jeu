# Proposition de migration — vers la disposition « WoW » (pas chassé + pivot caméra)

`scripts/player.gd` et `scripts/camera_rig.gd` sont validés en jeu et classés
intouchables : **aucun des deux n'est modifié**. Ce document décrit, extrait
par extrait, la migration que l'on pourrait appliquer aux deux, et
`scripts/MIGRATION_entrees.patch` (généré avec `git diff`, touche les deux
fichiers) permet de l'appliquer ou de la refuser d'un coup :

```bash
git apply --check scripts/MIGRATION_entrees.patch   # vérifier avant d'appliquer
git apply scripts/MIGRATION_entrees.patch            # appliquer
git checkout -- scripts/player.gd scripts/camera_rig.gd   # revenir en arrière
```

## Disposition visée (définitive, confirmée par l'utilisateur)

| Touche | Action            | Effet |
|--------|--------------------|-------|
| `W`    | `avancer`           | avance dans l'axe caméra, oriente le chevalier |
| `S`    | `reculer`           | recule dans l'axe caméra, oriente le chevalier |
| `Q`    | `pas_gauche`        | pas chassé latéral gauche, **n'oriente PAS** le chevalier |
| `E`    | `pas_droite`        | pas chassé latéral droite, **n'oriente PAS** le chevalier |
| `A`    | `pivoter_gauche`    | pivote la **caméra** (yaw), pas le personnage directement |
| `D`    | `pivoter_droite`    | pivote la **caméra** (yaw), pas le personnage directement |
| `Espace` | `sauter`          | inchangé |
| `Échap`  | `pause`           | inchangé |
| Clic gauche | `attaquer`     | inchangé |
| `B`    | `inventaire`        | remplace `I` |
| `C`    | `profil`            | nouveau, profil/équipement du personnage |

Point d'attention : la disposition transmise ne précise **aucune touche pour
« interagir »** (qui était sur `E`, désormais pris par `pas_droite`).
L'action `interagir` est donc déclarée dans `project.godot` mais **sans
événement associé** (`InputMap.has_action("interagir")` est vrai,
`action_get_events("interagir")` est vide) — prête à recevoir une touche dès
que l'utilisateur en choisit une (ex. `F`, `G`, libres dans cette disposition).
❓ **Question ouverte pour l'utilisateur.**

## Pourquoi ça touche `camera_rig.gd` et pas seulement `player.gd`

Pivoter avec `A`/`D` doit tourner la **caméra** (comme si on faisait glisser
la souris en maintenant le clic droit), pas le personnage. C'est
`camera_rig.gd` (nœud `CameraPivot`) qui porte `rotation.y`, pas `player.gd`.
Le pas chassé, lui, reste entièrement dans `player.gd` : il déplace le corps
sans jamais toucher à `knight.rotation.y`, alors qu'aujourd'hui **toute**
direction de déplacement réoriente le chevalier.

---

## `scripts/player.gd`

### Extrait 1 — en-tête / commentaire

Avant :

```gdscript
## Touches physiques (clavier suisse QWERTZ) :
##   KEY_W = position W (touche Z du QWERTZ)  -> avancer
##   KEY_S = position S                        -> reculer
##   KEY_A = position A                        -> gauche
##   KEY_D = position D                        -> droite
##   KEY_SPACE = barre espace                  -> sauter
```

Après :

```gdscript
## Actions de la table d'entrées (project.godot [input], codes physiques,
## donc indépendantes de la disposition clavier QWERTZ/QWERTY) :
##   "avancer" / "reculer"                -> axe avant/arrière (W/S), oriente le chevalier
##   "pas_gauche" / "pas_droite"          -> pas chassé latéral (Q/E), N'oriente PAS le chevalier
##   "sauter"                              -> barre espace
## Le pivot clavier (A/D, "pivoter_gauche"/"pivoter_droite") ne concerne pas
## ce script : il tourne la caméra, voir camera_rig.gd.
```

### Extrait 2 — déclaration de `_espace_precedent`

Avant :

```gdscript
var _espace_precedent := false      # pour détecter le front montant de KEY_SPACE
var _animation_courante := ""       # évite de relancer la même animation
```

Après :

```gdscript
var _animation_courante := ""       # évite de relancer la même animation
```

Disparaît entièrement : variable maison pour détecter le front montant de la
touche espace. `Input.is_action_just_pressed` fait ça nativement.

### Extrait 3 — saut + gravité

Avant :

```gdscript
var espace := Input.is_physical_key_pressed(KEY_SPACE)
if is_on_floor():
    if espace and not _espace_precedent:
        velocity.y = force_saut
    else:
        velocity.y = 0.0
else:
    velocity.y -= gravite * delta
_espace_precedent = espace
```

Après :

```gdscript
if is_on_floor():
    if Input.is_action_just_pressed("sauter"):
        velocity.y = force_saut
    else:
        velocity.y = 0.0
else:
    velocity.y -= gravite * delta
```

### Extrait 4 — lecture des entrées de déplacement (le cœur du changement)

Avant (ZQSD à plat, une seule direction, qui oriente toujours le chevalier) :

```gdscript
# --- 2) Lecture des touches ZQSD (positions physiques) ----------------
var input_x := 0.0
if Input.is_physical_key_pressed(KEY_D):
    input_x += 1.0
if Input.is_physical_key_pressed(KEY_A):
    input_x -= 1.0

var input_y := 0.0
if Input.is_physical_key_pressed(KEY_W):
    input_y += 1.0
if Input.is_physical_key_pressed(KEY_S):
    input_y -= 1.0
...
# --- 4) Direction de déplacement relative à la caméra -----------------
var direction := right * input_x + forward * input_y
if direction.length_squared() > 0.0:
    direction = direction.normalized()
...
# --- 6) Orientation du chevalier (Knight uniquement) ------------------
if direction.length_squared() > 0.0:
    var cible := atan2(direction.x, direction.z) + decalage_orientation
    knight.rotation.y = lerp_angle(
        knight.rotation.y, cible, clampf(vitesse_rotation * delta, 0.0, 1.0)
    )
```

Après (deux axes distincts : un qui oriente, un qui n'oriente pas) :

```gdscript
# --- 2) Lecture des actions de déplacement (table d'entrées) ----------
# input_avant : axe avant/arrière (W/S) -> oriente le chevalier.
# input_lateral : pas chassé (Q/E) -> déplace SANS orienter le chevalier.
var input_avant := Input.get_axis("reculer", "avancer")
var input_lateral := Input.get_axis("pas_gauche", "pas_droite")
...
# --- 4) Direction de déplacement relative à la caméra -----------------
# direction_face : composante avant/arrière SEULE, sert uniquement à
# orienter le chevalier (point 6). Le pas chassé n'y participe jamais.
var direction_face := forward * input_avant
if direction_face.length_squared() > 0.0:
    direction_face = direction_face.normalized()

# direction : mouvement complet (avant/arrière + latéral), normalisé
# pour ne pas aller plus vite en diagonale.
var direction := forward * input_avant + right * input_lateral
if direction.length_squared() > 0.0:
    direction = direction.normalized()
...
# --- 6) Orientation du chevalier (Knight uniquement) ------------------
# Pilotée UNIQUEMENT par direction_face : un pas chassé pur (Q ou E
# seul) laisse knight.rotation.y strictement inchangé.
if direction_face.length_squared() > 0.0:
    var cible := atan2(direction_face.x, direction_face.z) + decalage_orientation
    knight.rotation.y = lerp_angle(
        knight.rotation.y, cible, clampf(vitesse_rotation * delta, 0.0, 1.0)
    )
```

`velocity.x`/`velocity.z` (point 5) restent calculés à partir de `direction`
(le mouvement complet) — inchangé dans sa forme, seule la source de
`direction` change.

---

## `scripts/camera_rig.gd`

### Extrait 1 — en-tête / commentaire et réglage exporté

Avant :

```gdscript
## Commandes :
##   - Clic droit MAINTENU   : capture la souris + rotation yaw/pitch
##   - Clic droit RELÂCHÉ    : libère la souris (MOUSE_MODE_VISIBLE)
##   - Molette HAUT / BAS    : zoom (spring_length borné entre 2.0 et 8.0)
```

Après :

```gdscript
## Commandes :
##   - Clic droit MAINTENU   : capture la souris + rotation yaw/pitch
##   - Clic droit RELÂCHÉ    : libère la souris (MOUSE_MODE_VISIBLE)
##   - Molette HAUT / BAS    : zoom (spring_length borné entre 2.0 et 8.0)
##   - A / D ("pivoter_gauche"/"pivoter_droite") : pivot yaw au clavier,
##     continu tant que la touche est maintenue, actif EN MÊME TEMPS que
##     le clic droit (les deux pilotent rotation.y, voir _process)
```

Et un nouveau réglage exporté (visible dans l'Inspecteur, comme demandé) :

```gdscript
@export var vitesse_pivot_clavier: float = 2.5  # radians/s, pivot A/D ("pivoter_*")
```

### Extrait 2 — nouvelle fonction `_process`

Ajout (rien de supprimé) :

```gdscript
func _process(delta: float) -> void:
    # Pivot clavier (A/D) : fait tourner tout le rig en yaw, comme un
    # glissement de souris en continu. Indépendant du clic droit : les
    # deux s'additionnent sur rotation.y s'ils sont utilisés ensemble.
    var pivot := Input.get_axis("pivoter_gauche", "pivoter_droite")
    if pivot != 0.0:
        rotation.y -= pivot * vitesse_pivot_clavier * delta
```

Le signe (`-=`) reproduit celui déjà utilisé pour la souris
(`rotation.y -= motion.relative.x * sensibilite`) : `pivoter_droite`
tourne la caméra dans le même sens qu'un glissement de souris vers la
droite. `_unhandled_input` (clic droit, molette, pitch souris) n'est **pas
modifié**.

---

## Ce qui se passe quand on combine les entrées (à valider en jeu — ressenti, pas calcul)

C'est la partie qui ne se tranche pas sur le papier. Voici précisément ce
que fait le patch dans chaque cas, pour que l'utilisateur puisse juger en
testant :

**1) Pas chassé + pivot clavier en même temps (`Q`/`E` + `A`/`D`)**
`pas_gauche`/`pas_droite` recalculent `right` à partir de
`camera.global_basis` **à chaque frame physique**, et `A`/`D` font tourner
cette même caméra en continu. Résultat : en maintenant `Q` pendant qu'on
pivote avec `D`, le personnage glisse latéralement le long d'un axe qui
tourne avec la caméra — visuellement, une glissade qui suit un arc plutôt
qu'une ligne droite, sans que `knight.rotation.y` ne bouge d'un iota
(le chevalier garde son orientation figée pendant toute la manœuvre).
C'est cohérent avec le fait que `avancer`/`reculer` sont déjà relatifs à la
caméra en continu, mais ça peut surprendre à l'essai.

**2) Pas chassé + reculer (`Q`/`E` + `S`)**
`direction_face` ne contient que la composante `reculer` : le chevalier
s'oriente donc **comme s'il reculait seul** (il se retourne pour faire face
à l'opposé de la caméra, comportement déjà existant aujourd'hui pour
`reculer`). Mais le déplacement réel (`direction`, point 5) combine recul +
latéral : le corps glisse en diagonale arrière alors que l'orientation du
chevalier, elle, ne suit que l'axe avant/arrière. Concrètement : le
chevalier recule « de travers » en gardant le dos tourné dans la direction
du recul pur, sans jamais se tourner vers le côté où il glisse.

**3) Pivot clavier pendant qu'on tient le clic droit (`A`/`D` + clic droit maintenu)**
Les deux écritures sur `rotation.y` sont indépendantes et s'additionnent
dans la même frame : le mouvement de souris (`_unhandled_input`, piloté par
`motion.relative.x`) et le pivot clavier (`_process`, piloté par
`Input.get_axis`) ne s'excluent pas. Tenir le clic droit et appuyer sur `A`
ou `D` fait donc pivoter la caméra **plus vite** (les deux vitesses
s'ajoutent), et le pitch (inclinaison haut/bas) à la souris continue de
fonctionner sans interférence. Zoom à la molette et capture/libération de
la souris au clic droit : strictement inchangés.

## Ce qui NE change PAS

- `move_and_slide`, la gravité, les animations, le chargement KayKit :
  intacts dans `player.gd`.
- Le zoom à la molette, la capture souris au clic droit, le pitch à la
  souris : intacts dans `camera_rig.gd`.
- Le comportement clavier au sens « quelle touche physique fait quoi » :
  les actions utilisent les mêmes `physical_keycode` que les touches visées
  (voir preuve chiffrée dans le rapport de la tâche) — comportement QWERTZ
  suisse strictement préservé.

## Pour appliquer ou refuser

```bash
git apply --check scripts/MIGRATION_entrees.patch
git apply scripts/MIGRATION_entrees.patch
# Pour revenir en arrière après application :
git checkout -- scripts/player.gd scripts/camera_rig.gd
```
