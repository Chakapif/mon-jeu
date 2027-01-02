# Outils de debug — contrat du bootstrap

Ce document décrit le contrat entre `scripts/debug.gd` (l'autoload `Debug`)
et ses modules :

- `scripts/debug_log.gd` — journalisation
- `scripts/debug_historique.gd` — une fiche par ennemi, avec son histoire
- `scripts/debug_ennemis.gd` — qui apparaît, qui meurt
- `scripts/debug_deplacements.gd` — où ils vont, où ils se coincent
- `scripts/debug_combat.gd` — chaque coup, chaque point de vie
- `scripts/debug_sorts.gd` — chaque sort : lancé, prêt, refusé
- `scripts/debug_boss.gd` — chaque combat de boss, du début à la fin
- `scripts/debug_evenements.gd` — ce qui change sans que personne ne le dise
- `scripts/debug_agent.gd` — pilotage externe du jeu
- `scripts/bench.gd` — banc d'essai de performance

## Quand le journal est actif

La décision se prend dans [Debug._ready()](debug.gd#L82). Dans [project.godot](../project.godot), `mon_jeu/journal_d_office` vaut `true`. Les arguments du jeu se placent après `--`.

| Contexte | Ce qui démarre |
|---|---|
| Fenêtre normale avec le réglage actuel | Journal et modules associés d’office. `--sans-journal` désactive cet automatisme |
| Sans fenêtre, sans option particulière | Le module des ennemis reste chargé. Le signal `ligne_notee` sert à la progression même sans fichier de partie |
| `--debug`, `--decouverte` ou version `testeur` | Le journal est demandé explicitement, y compris si l’automatisme est coupé |
| `--bench`, `--scenario=`, `--agent-port=` | Modules supplémentaires si le démarrage complet est actif. Sans fenêtre ajouter `--debug` |

Le terminal de la carte est réglé séparément. Dans la version distribuée, [joueurs.json](bdd/data/joueurs.json) limite commandes et diagnostics. Le journal Godot et les fichiers de partie ont des cycles distincts. Un module optionnel peut manquer. Toujours vérifier le retour de `Debug.module()`.

Pour analyser une image lente, lire [le bilan performances](../docs/performances.md) avant de comparer une partie affichée et une exécution sans fenêtre.

## Comment `Debug` charge un module

Pour chaque module, dans l'ordre : journalisation, combats, ennemis et déplacements, puis banc d'essai (si
`--bench`), puis pilotage (si `--agent-port=` ou `--scenario=`) :

1. `ResourceLoader.exists(chemin)` — si faux, le module est signalé absent
   et ignoré. **Un module qui n'existe pas encore ne doit jamais faire
   planter le bootstrap.**
2. `load(chemin)` puis `script.new()` — **sans argument au constructeur**.
   Un module ne doit donc rien exiger dans `_init()` ; toute initialisation
   réelle (lecture d'arguments, ouverture de fichiers, démarrage d'un
   serveur TCP, etc.) doit se faire dans `_ready()`, qui est appelé
   automatiquement par Godot une fois le nœud ajouté à l'arbre.
3. Le script chargé **doit étendre `Node`** (ou une classe qui en dérive).
   Sinon le module est signalé invalide et ignoré.
4. Le nœud instancié est ajouté comme enfant de `Debug`, avec un nom fixe :
   - `debug_log.gd` → nœud nommé `DebugLog`, clé `"log"`
   - `debug_historique.gd` → nœud nommé `DebugHistorique`, clé `"historique"`
   - `debug_combat.gd` → nœud nommé `DebugCombat`, clé `"combat"`
   - `debug_sorts.gd` → nœud nommé `DebugSorts`, clé `"sorts"`
   - `debug_boss.gd` → nœud nommé `DebugBoss`, clé `"boss"`
   - `debug_evenements.gd` → nœud nommé `DebugEvenements`, clé `"evenements"`
   - `debug_ennemis.gd` → nœud nommé `DebugEnnemis`, clé `"ennemis"`
   - `debug_deplacements.gd` → nœud nommé `DebugDeplacements`, clé `"deplacements"`
   - `bench.gd` → nœud nommé `DebugBench`, clé `"bench"`
   - `debug_agent.gd` → nœud nommé `DebugAgent`, clé `"agent"`

## Comment les modules se trouvent entre eux

Pas de chemin de nœud en dur. Un module récupère un autre module via :

```gdscript
var log := Debug.module("log")     # Node ou null
var bench := Debug.module("bench")
var agent := Debug.module("agent")
```

`Debug.module(nom)` renvoie `null` si ce module n'a pas été demandé sur la
ligne de commande ou n'a pas pu être chargé. **Toujours tester `!= null`
et idéalement `has_method(...)` avant d'appeler quoi que ce soit dessus** —
un module ne doit jamais supposer qu'un autre est présent.

```gdscript
var log := Debug.module("log")
if log != null and log.has_method("info"):
    log.info("agent", "serveur TCP démarré sur le port 7777")
```

## Terminal et assistant local

[Debug.porte_permise](debug.gd#L164) vérifie le système `actions_essai`, la présence de `--terminal` dans les options du jeu et l’absence de la fonction d’export `template`. La [porte MCP](../outils/porte_mcp/LISEZMOI.md) utilise des fichiers dans `messages/`. Elle est indépendante du pilote de scénarios `debug_agent.gd` et du seul choix d’écrire un journal. Les actions qui modifient la partie peuvent déclencher une sauvegarde.

## Arguments de ligne de commande reconnus

Lus via `OS.get_cmdline_user_args()` (arguments utilisateur, après `--`
y compris avec `--headless`).

| Argument              | Effet                                                        |
|------------------------|--------------------------------------------------------------|
| `--debug`              | Demande le journal et les modules associés. |
| `--bench`              | En plus de `--debug` : charge `bench.gd`.                    |
| `--agent-port=NNNN`    | En plus de `--debug` : charge `debug_agent.gd`.              |
| `--scenario=<chemin>`  | En plus de `--debug` : charge `debug_agent.gd`.              |

Important : **`debug.gd` ne fait que décider quel module instancier**. Il
ne parse ni ne transmet la valeur de `--agent-port=` ou `--scenario=` au
module — **chaque module relit lui-même `OS.get_cmdline_user_args()` dans
son propre `_ready()`** pour extraire ses propres options. Ça évite de
dupliquer un parseur d'arguments dans le bootstrap et ça laisse chaque
module libre d'ajouter ses propres options futures sans toucher à
`debug.gd`.

### Contrat détaillé par module

#### `scripts/debug_log.gd` (clé `"log"`)

Doit exposer au minimum :

```gdscript
func journal(niveau: String, categorie: String, message: String) -> void
func info(categorie: String, message: String) -> void       # journal("info", ...)
func attention(categorie: String, message: String) -> void  # journal("attention", ...)
func erreur(categorie: String, message: String) -> void     # journal("erreur", ...)
```

- Le journal de partie est écrit dans `user://logs/`. Voir [la rotation](#la-place-des-journaux).
- Le fichier reçoit chaque ligne aussitôt, flushée : tout y est, même si le jeu plante
  ou s'il est tué. `stdout` reçoit les lignes d'une image ensemble, en un seul `print` à
  sa fin (chaque `print` écrit aussi `godot.log`) ; une alerte (`ATTENTION`, `ERREUR`)
  ou un plantage les envoie aussitôt. Mêmes lignes, même ordre, partout :
  `test_journal_groupe.gd`, qui fait aussi planter et tuer un jeu pour le vérifier.
- Doit tolérer d'être appelé avant que `user://logs/` existe (le créer si
  besoin, via `DirAccess`).
- `debug.gd` l'appelle uniquement via `attention()` / `info()` avec la
  signature `(categorie: String, message: String)` ci-dessus — c'est le
  point de couplage le plus strict du contrat : si la signature change,
  `debug.gd` (fonction `_signaler`) doit être mis à jour en conséquence.

#### `scripts/debug_agent.gd` (clé `"agent"`)

- Lit lui-même `--agent-port=NNNN` (entier, port TCP, **défaut 7777** si
  l'argument est absent alors que c'est `--scenario=` seul qui a déclenché
  le chargement) et `--scenario=<chemin>` (chemin vers un fichier de
  commandes, voir `scenarios/`).
- Démarre un serveur TCP (`TCPServer` / `StreamPeerTCP`) dans `_ready()`
  pour le pilotage externe (injection d'entrées clavier/souris, lecture de
  l'état du joueur). Le protocole exact sur ce port appartient à l'agent
  qui écrit ce module ; ce document ne l'impose pas.
- Si `--scenario=<chemin>` est fourni, lit le fichier ligne par ligne et
  exécute les commandes ci-dessous (format attendu par les fichiers de
  `scenarios/`) :

| Commande                              | Effet attendu                                                                 |
|-----------------------------------------|--------------------------------------------------------------------------------|
| `avancer <duree_s>`                    | Maintient la touche "avancer" (KEY_W) pendant `duree_s` secondes.              |
| `reculer <duree_s>`                    | Maintient KEY_S pendant `duree_s` secondes.                                    |
| `gauche <duree_s>`                     | Maintient KEY_Q (pas chassé gauche) pendant `duree_s` secondes.                |
| `droite <duree_s>`                     | Maintient KEY_E (pas chassé droite) pendant `duree_s` secondes.                |
| `pivoter_gauche <duree_s>`             | Maintient KEY_A (tourne le héros et la caméra) pendant `duree_s` secondes.     |
| `pivoter_droite <duree_s>`             | Maintient KEY_D (tourne le héros et la caméra) pendant `duree_s` secondes.     |
| `blesser <pv>` / `soigner <pv>`        | Retire / rend des points de vie au joueur.                                     |
| `etat`                                 | Position, vitesse, orientations du chevalier et de la caméra, PV.              |
| `tourner <degres>`                     | Tourne le héros et la caméra de l'angle donné, en degrés (+ = vers la droite). |
| `sauter`                               | Simule une pression ponctuelle de KEY_SPACE.                                   |
| `attendre <duree_s>`                   | Ne fait rien pendant `duree_s` secondes (laisse la simulation tourner).        |
| `aller_vers <x> <y> <z> [duree_max_s]` | Avance en orientant le déplacement vers ce point monde, jusqu'à être à moins d'1 m de la cible ou expiration de `duree_max_s` (défaut 15 s). |
| `regarder <yaw> <pitch>`               | Oriente la caméra (angles en degrés).                                          |
| `teleporter <x> <y> <z>`               | Place le joueur à ce point.                                                    |
| `capture [chemin]`                     | Enregistre une image de l'écran (avec fenêtre).                                |
| `scene`                                | Renvoie des informations sur la scène en cours.                                |
| `quitter`                              | Ferme le jeu.                                                                  |

Lignes vides et lignes dont le premier caractère non-blanc est `#` sont
ignorées (commentaires). Un paramètre manquant ou mal formé doit être
signalé via `Debug.module("log")` (si présent) puis la ligne ignorée —
jamais de crash sur un scénario mal écrit.

#### `scripts/bench.gd` (clé `"bench"`)

- Chargé uniquement si `--bench` est présent.
- Enchaîne des variantes de réglages (ex. densité de décor, distance
  d'affichage, qualité d'ombres) dans un seul processus, et journalise ses
  résultats via `Debug.module("log")` si disponible.
- Le [banc](bench.gd) enchaîne préchauffage, stabilisation et mesures. Sans fenêtre, ses chiffres ne décrivent pas le coût du rendu graphique.

## Exemples de lancement (headless, jamais de fenêtre)

Le `--` sépare les arguments de Godot des arguments utilisateur lus par
`OS.get_cmdline_user_args()` — c'est ce qui suit `--` que `Debug` regarde.
Les deux premières commandes bornent la durée en images et laissent Godot se fermer. Le scénario se termine selon son contenu. Ici, `godot` désigne la version 4.8, après [import du projet](../outils/README_verification.md).

```bash
# Accueil, sans journal automatique de partie
godot --headless --path . --quit-after 300

# Choisir la carte explicitement pour éviter le choix par défaut
godot --headless --path . --quit-after 300 -- --debug --carte=essai

# Scénario du monde de base
godot --headless --path . -- --debug --carte=jeu --scenario=res://scenarios/tour_du_spawn.txt
```

## Points de rupture possibles avec ce contrat

- Si un module exige des arguments dans `_init()` plutôt que dans
  `_ready()`, `script.new()` plantera ou ignorera ces arguments :
  **tout doit s'initialiser dans `_ready()`**.
- Si un module n'étend pas `Node`, `debug.gd` refuse de l'ajouter à
  l'arbre (vérification `instance is Node`).
- Si `debug_log.gd` n'expose pas exactement `info(categorie, message)` /
  `attention(categorie, message)` avec cette arité, les appels de
  `debug.gd._signaler()` échoueront silencieusement (protégés par
  `has_method`, donc pas de crash, mais pas de journalisation non plus).
- Si `debug_agent.gd` ne relit pas lui-même `--agent-port=` / `--scenario=`
  depuis `OS.get_cmdline_user_args()`, il ne saura pas sur quel port
  écouter ni quel scénario jouer : `debug.gd` ne lui transmet rien.

## Noter un évènement du joueur dans le fichier de partie

Quand le journal est ouvert, les événements sont enregistrés dans `partie_*.log`. Noter chaque événement au moment où il réussit.

```gdscript
get_node("/root/Debug").noter_objet("jeté", cle, quantite)
get_node("/root/Debug").noter_objet("rangé", cle, quantite, "dans le coffre personnel")
get_node("/root/Debug").noter("vagues", "vague 3 finie")   # sans objet
```

La première donne `[INFO] [butin] jeté : epee:rare (Épée) ×1`, et sur la carte
d'essai `epee:rare#104`, avec le numéro de l'objet. Même sans journal de partie,
`noter_objet` suit l’objet (`exemplaires.gd`) :
l'appeler une fois le mouvement fait.

Ce qui dure (rester dans le feu avec `/immortel`) ne s'écrit pas à chaque image :
`if get_node("/root/Debug").une_par_seconde("flammes du piqué"):` avant la ligne.

| Catégorie | Lignes |
|---|---|
| `[carte]` | l’identifiant de la carte ouverte et les changements de carte, y compris les visites |
| `[ennemi]` | apparu (vie, arme, corps réaliste s'il en a un, position, d'où il vient), entraide (qui appelle, qui vient, à quelle distance), coincé, dégagé, renonce (joueur inaccessible), mort (position, ce qui l'a tué) |
| `[butin]` | ramassé (sur qui ou au sol, où), reçu (un objet, ou l'argent pris à la place), refusé (sac plein), coupé (bois), miné (pierre), bu, équipé, retiré, jeté (où), déplacé (dans le sac), rangé et repris (coffre personnel), perdu |
| `[metier]` | arbre coupé ou rocher miné (lequel, où), l'outil et sa qualité, le nombre de coups et la durée ; dépecé (quelle bête, où, comment elle est morte, la part gardée et les autres) ; os laissés (quel mort, où, comment il est mort, combien de quoi dans son butin) ; choix des os laissé ; forgé (la pièce avant et après, la matière) ; dépeçage ou forge arrêtés, et pourquoi ; rang atteint |
| `[marchand]` | acheté, vendu, racheté, avec le marchand et le prix total ; tout vendre (le bilan) ; protégé, plus protégé de la vente |
| `[quete]` | prise, à rendre (objectif atteint), abandonnée ou oubliée, rendue |
| `[amelioration]` | carte prise, ou retrouvée à l'ouverture de la partie ; toutes perdues |
| `[boss]` | chaque combat de boss : début, étapes finies, fin (voir plus bas) |
| `[boss final]`, `[boss eau]`, `[boss feu]` | ce qui se passe dans le combat final : étapes, attaques, punitions, examens, fantôme qui attaque |
| `[etat]` | au départ, puis à chaque changement : pause, son, écran, jeu au premier plan, réglages d'image, invincible, immortel, sorts sans attente |
| `[MOTEUR]` | `ERREUR` ou `ATTENTION` : ce que le moteur ou un script signale, l'endroit du script, combien de fois dans la seconde |
| `[progression]` | expérience, niveau atteint |
| `[combat]` | mort du joueur, écran noir et retour, avec le nombre d'objets du sac et du coffre personnel ; tué par (qui, avec quoi, où, son niveau, la vague, les coups des dix dernières secondes) ; sorts du joueur, attaques des boss |
| `[sorts]` | rangé dans la barre, de quelle case à quelle case |
| `[barre]` | objet posé dans la barre d'objets, ou utilisé depuis elle |
| `[cible]` | choisie avec Tab ou au clic gauche, à quelle distance |
| `[vol]` | décollage, fin du vol, dash en vol, bilan du vol de combat |
| `[porte]` | ouverte, refermée |
| `[terminal]` | commande tapée et sa réponse |
| `[dossier de test]` | archive préparée à la fermeture (nom, taille, durée, ce qui est laissé), partie coupée retrouvée, fenêtre montrée, boutons, ou pourquoi rien ne se fait |
| `[vagues]` | vague finie |
| `[chute]` | héros ou ennemi passé sous la carte (`hors_carte.gd`) : dernier sol touché, là où il a été repris, et où le héros revient ; héros blessé en tombant (`degats_de_chute.gd`) : `chute de 12 m, 12 points de vie, reste 988` ; ennemi blessé en tombant, si la carte le veut (`chute_ennemis`) : `chute d'un ennemi : squelette_guerrier#42 en (x, y, z) de 15 m, 30 points de vie, reste 45` |
| `[talents]` | fenêtre ouverte (points mis et à placer), point mis, repris ou refusé (et pourquoi), tout repris, arbre changé ou refusé, points remis après une mort |
| `[sicaire]` | la branche du Sicaire : piqûre (sur qui, plaies ouvertes), plaies rouvertes, garde levée, coup détourné, volte (dans le dos de qui, ou simple esquive et ce qui barrait le chemin) |

### La place des journaux

`journaux_max_mo` (`data/reglages.json`, 500 Mo) est la place de tous les journaux de
partie ensemble : `partie_`, `combat_`, `mobs_` et `deplacements_`. Quand il manque la
place d'un fichier de plus (10 Mo), la partie la plus ancienne s'efface, entière, et une
ligne `[JOURNAL]` dit laquelle. La partie en cours n'est jamais effacée. 0 : ne rien
effacer.

500 Mo, c'est une vingtaine d'heures : une heure de jeu écrit 20 à 25 Mo, surtout les
nœuds ajoutés et retirés (`[ARBRE]`). `godot.log` n'en fait pas partie : le moteur
garde lui-même ses cinq derniers.

Tous les fichiers d'une partie portent la date de son début ; une longue partie continue
dans `partie_<date>_2.log`, `_3`... `lire_partie.py` les lit ensemble.

### Un seul identifiant pour suivre un ennemi

`Debug.id_de(noeud)` dit lequel exactement : l'identifiant de la table, puis un
numéro qui ne sert qu'une fois par lancement du jeu. `Debug.id_et_lieu(noeud)`
ajoute sa position. Chercher `#37` suffit à retrouver toute son histoire :

```
[ennemi] apparu : squelette_guerrier#37, vie 75, arme Skeleton_Blade + Skeleton_Shield_Large_A, en (12.0, 0.0, -30.5), vague 3
[combat] sort coup_rapide : cible squelette_guerrier#37 ; touchés : squelette_guerrier#37 20 à 1.4 m
[ennemi] mort : squelette_guerrier#37 en (12.4, 0.0, -31.0), par coup_rapide
[butin] ramassé : epee:rare (Épée) ×1, sur squelette_guerrier#37 en (12.4, 0.0, -31.0)
```

- Un ennemi qui réapparaît est un nouvel ennemi : nouveau numéro. Sorti de la
  bulle puis revenu, c'est le même.
- Un boss relevé par le sorcier garde son numéro : sa mort n'est écrite qu'à la
  vraie fin.
- Les coffres ont aussi un numéro (`coffre#4`), pas les PNJ amicaux (`pnj_marchand`).
- Qui crée un ennemi peut dire d'où il vient, avant `add_child` :
  `ennemi.set_meta("origine", "vague 3")`. Sinon : « poste » et son nom.
- Un nouveau coup du joueur s'annonce juste avant de blesser :
  `Debug.annoncer_coup("boule_de_feu")`, pour que la mort dise ce qui a tué.

Test : `scripts/test_fichier_de_partie.gd`.

## Où les ennemis se coincent, et par où ils passent

`debug_deplacements.gd` regarde les ennemis quatre fois par seconde.

**Les blocages**, dans le fichier de partie, une paire de lignes à chaque fois :

```
[ennemi] coincé : squelette_hache#19 en (5.9, 0.0, 0.2), voulait aller en (3.0, 0.7, 0.0), joueur en (0.0, 0.7, 0.0), contre Mur_Sud_2
[ennemi] dégagé : squelette_hache#19 en (1.3, 0.0, -0.1), après 5.8 s, déblocage
```

- Coincé : il veut avancer et n'a pas quitté 1 m en 1 s, ou 3 m en 3 s (il court
  le long d'un mur). Dégagé : à plus de 4 m de là.
- « voulait aller en » : le prochain point de son chemin. « contre » : tout ce
  qu'il touchait, sauf le sol ; `rien` s'il ne touche rien.
- La fin : tout seul, déblocage (le détour d'`ennemi.gd` ou celui de `boss.gd`),
  déplacé d'un coup (ramené par une vague), arrêté exprès (son état), mort, disparu.
- « Il veut avancer » se lit dans `vitesse_voulue` (`ennemi.gd`). Un ennemi qui
  attend exprès la laisse nulle : il n'est jamais dit coincé.
- Le dragon volant n'est pas concerné : il ne marche pas, même posé.

**Les trajets**, dans `deplacements_<date>.csv`, à côté du fichier de partie, un
relevé toutes les `releve_deplacements_s` secondes (`data/reglages.json` : 0,5 sur
la carte d'essai, 0 = éteint sur la carte de jeu) :

```
temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer
12.50,squelette_hache#19,5.9,0.0,0.2,3.0,0.7,0.0,poursuite,1
12.50,joueur,0.0,0.7,0.0,,,,,
```

`temps` est en secondes, avec la même horloge que le fichier de partie. Une ligne
par ennemi qui a bougé de plus de 0,3 m, changé d'état ou qui veut avancer.
Écriture toutes les 5 s et à la fermeture ; 20 Mo au plus. Combien de temps ils
sont gardés : « La place des journaux ».

**Les lire** (Python seul, rien à installer) :

```
python3 outils/lire_partie.py blocages <partie.log ou dossier>   # le classement des endroits
python3 outils/lire_partie.py trajet 19 <partie.log ou dossier>  # tout sur l'ennemi n° 19
python3 outils/lire_partie.py image <partie.log ou dossier>      # vue de dessus, une image .svg
```

Test : `scripts/test_ennemis_coinces.gd`.

## Une fiche par ennemi, avec toute son histoire

`debug_historique.gd` écrit `mobs_<date>.jsonl` à côté du fichier de partie : une
ligne JSON par ennemi, une seule, avec le même numéro. Un ennemi qui réapparaît a
un nouveau numéro, donc une nouvelle fiche ; sorti de la bulle puis revenu, c'est
la même. On y trouve :

- `id`, `sorte`, `partie`, `carte`, `origine` (« vague 3 », « poste Poste012 »),
  `apparu` (heure, position), `vie`, `arme` ;
- `histoire` : repère le joueur, le perd, rentré, attaque (`manqué`, `touché` ou
  `paré` ; `coups` : combien de fois de suite, dans les flammes), touché (par quoi,
  dégâts, vie restante, étourdi), soigné, coincé,
  dégagé, fouillé ; un boss et le dragon y ajoutent leurs attaques. Chaque étape
  a son heure et sa position. 200 au plus : les 20 premières et les dernières
  (`etapes_coupees` dit combien manquent) ;
- `mort` (heure, position, par quoi), `butin` (objet, `pris_par`), `fin`.

La fiche s'écrit quand le corps disparaît, celle d'un vivant quand la carte se
ferme : si le jeu s'arrête brutalement, celles des vivants manquent. Réglage `historique_ennemis`
(`data/reglages.json`), 0 pour l'éteindre. Le jeu ne relit jamais ce fichier.

```
python3 outils/lire_partie.py mob 37 <mobs.jsonl ou dossier>
python3 outils/lire_partie.py mobs <mobs.jsonl ou dossier> [--sorte squelette_hache] [--vague 3] [--pres 12,-30] [--vivants]
```

Une nouvelle étape s'ajoute en une ligne, là où elle arrive ; une nouvelle attaque
s'annonce juste avant de blesser :

```gdscript
get_node("/root/Debug").raconter(ennemi, "étourdi", {"duree": 1.5})
get_node("/root/Debug").annoncer_attaque(self, "griffe")   # manqué, touché ou paré : trouvé tout seul
```

Test : `scripts/test_historique_mobs.gd`.

Les objets ont aussi leur fiche, avec ou sans `--debug` : voir « Un numéro par
objet » dans [`README_donnees.md`](./README_donnees.md).

## Les combats : chaque coup, chaque point de vie

`debug_combat.gd` écrit `combat_<date>.jsonl` à côté du fichier de partie, à la même
horloge. Un évènement par ligne, un seul fichier par partie (jamais coupé).

```
{"t":1.2,"quoi":"carte","nom":"essai","combat_fini_apres_s":5.0}
{"t":12.35,"quoi":"coup","de":"squelette_hache#42","a":"joueur","avec":"coup","brut":120,"pris":85,"vie":915,"max":1000}
{"t":12.9,"quoi":"coup","de":"joueur","a":"squelette_hache#42","avec":"boule_de_feu","brut":60,"pris":60,"vie":15,"max":75}
{"t":14.1,"quoi":"vie","a":"joueur","par":"potion_vie","change":85,"vie":1000,"max":1000}
```

- `brut` : le coup avant l'armure. `pris` : la vie vraiment perdue. L'écart est l'armure,
  ou ce qui dépassait la vie qui restait (`"mortel":true`). `"critique":true` : un coup critique
  du héros, `brut` est déjà doublé.
- `pris` à 0 : `evite` dit pourquoi (`bouclier`, `invincible`, `hors d'atteinte`, `palier`
  comme le Sorcier du dernier duel, `déjà mort`, `intouchable`, `immortel` avec `/immortel` à
  1 point de vie, `mannequin` qui ne perd jamais de vie).
- Un coup peut en entraîner d'autres, chacun a sa ligne : les voisins de la touche 1 en zone (même
  nom de sort), la brûlure `bonus_feu` et la vie rendue `bonus_eau` des autels, `ombre_neant`.
- Rester dans le feu touche à chaque image. Le premier coup a sa ligne tout de suite ; les
  suivants, de la même source à moins de 0,2 s, tiennent en une ligne par seconde : `coups`
  est leur nombre, `depuis` l'heure du premier, `brut` et `pris` leurs totaux. Ce qui attend
  s'écrit avant tout autre changement de vie du joueur, à la mort et à la fermeture du jeu.
- `vie` : tout ce qui n'est pas un coup (potion, repos, niveau, équipement, retour après la
  mort...). Le repos tient en une ligne toutes les 5 s, `depuis` dit son début.
- Pour un même personnage, `vie` vaut toujours la précédente, moins `pris`, ou plus
  `change`. La vie se lit à un seul endroit (`Personnage.pv_change`) : un coup que personne
  n'annonce est noté quand même, avec `origine inconnue`.
- Avec le système `vie_en_secondes`, la vie des ennemis suit le niveau du héros : à chaque niveau
  gagné, une ligne `vie` par ennemi présent, `par` = `niveau du joueur`.
- En combat : du premier coup donné ou reçu jusqu'à `combat_fini_apres_s` secondes après le
  dernier (`data/reglages.json`).

Un nouvel ennemi annonce son attaque juste avant de blesser, une potion juste avant de
soigner :

```gdscript
get_node("/root/Debug").annoncer_attaque(self, "griffe")         # le nom des données
get_node("/root/Debug").annoncer_soin(personnage, "potion_vie")
```

```
python3 outils/lire_partie.py combat <partie.log ou dossier>            # le résumé
python3 outils/lire_partie.py combat <partie.log ou dossier> --lignes   # chaque coup
```

Un script qui blesse le héros sans dire qui et avec quoi fait échouer
`scripts/test_coups_nommes.gd` : il lit tous les scripts, même ajoutés plus tard. Il faut
`annoncer_attaque` juste avant, dans la même fonction, et le nom de l'auteur en dernier
argument de `recevoir_degats`, `recevoir_part_de_vie` ou `tuer` (l'écran de fin le cite).

Test : `scripts/test_journal_combat.gd`.

### Les sorts, dans le même fichier

```
{"t":3.0,"quoi":"barre","cases":["coup_rapide","blocage","dash","coup_puissant","boule_de_feu","foudre"]}
{"t":9.1,"quoi":"incantation","sort":"foudre","etat":"début","duree_s":2,"cible":"squelette_hache#42"}
{"t":11.1,"quoi":"incantation","sort":"foudre","etat":"finie","apres_s":2}
{"t":11.1,"quoi":"sort","sort":"foudre","case":"foudre","etat":"utilisé","cible":"squelette_hache#42","mana_avant":1000,"mana":965,"recharge_s":3}
{"t":14.1,"quoi":"sort","sort":"foudre","case":"foudre","etat":"prêt","apres_s":3}
{"t":13.6,"quoi":"refus","sort":"foudre","pourquoi":"recharge","appuis":12,"reste_s":2.1,"pendant_s":1.6}
{"t":20.0,"quoi":"effet","a":"joueur","nom":"étourdi","etat":"début"}
{"t":21.0,"quoi":"attaque","de":"dragon_boss#3","avec":"souffle","etat":"lancée"}
```

- `sort` : le nom des données, `auto_attaque` et le bouclier (`blocage`) compris. `case` :
  celui de la case, qui porte la recharge ; avec un arc, `tir_puissant` part de `coup_puissant`.
- `prêt` : la fin de la recharge, `apres_s` secondes après le lancement. Un effet l'a raccourcie
  ou remise à zéro : `gagne_s` dit de combien (`raccourci` tant qu'elle n'est pas finie).
- `incantation` : `début`, puis `finie`, ou `interrompue` avec `pourquoi` (mouvement, étourdi,
  bouclier, dash, cible morte, trop loin, mana, vol, mort).
- `refus` : la touche a été appuyée et rien n'est parti ; les appuis répétés tiennent en une ligne.
- `effet` : `début` et `fin` (`duree_s`). L'étourdissement et le bouclier du joueur sont suivis
  tout seuls ; un autre effet appelle `Debug.noter_effet(noeud, "ralenti", vrai ou faux)`.
- `attaque` : celles des boss, des gardiens et du dragon volant, `lancée`, puis `touchée` ou
  `évitée`.
- Les durées (`..._s`) sont en secondes de jeu, sans les pauses.

`lire_partie.py combat` en tire, par sort : combien de fois, les dégâts, la part du combat où il
était prêt sans servir, et le temps moyen entre « prêt » et « utilisé ».

Test : `scripts/test_journal_sorts.gd`.

## Les combats de boss, du début à la fin

`debug_boss.gd` écrit dans le fichier de partie :

```
[boss] début : dragon_boss#3, vie 5000, en (12.0, 0.0, -30.5) ; joueur niveau 12, vie 900 sur 1000, arme epee:rare
[boss] fin : dragon_boss#3, vaincu en 132 s ; infligé 5000 en 84 coups ; reçu 420 en 6 coups ; 1 parés ; attaques : 12 évitées, 5 touchées ; 3 potions ; vie du joueur 430 sur 1000
[boss] étape finie : combat final, BARRIERE, 12 s, vie du joueur 850 sur 1000
[boss] début : miniboss terre ; joueur niveau 40, vie 850 sur 1000, arme epee:epique
[boss] étape finie : miniboss terre, n° 1, 35 s, vie du joueur 700 sur 1000
```

- Suivis tout seuls : ce qui hérite de `boss.gd`, les gardiens des îles, le dragon volant,
  le combat final, et le miniboss de chaque plateforme (signal `miniboss_vaincu`).
- La fin : `vaincu`, `vaincu, il peut être relevé`, `perdu` (le joueur est mort),
  `abandonné` (il a fui), `renvoyé` (retiré vivant par l'évènement), `pas vaincu` (la
  plateforme s'arrête avant), `quitté` (la carte se ferme).
- Les étapes d'une plateforme viennent de son signal `phase_commencee` ou `vie_commencee`.
- `immortel`, `invincible` ou `essai sans mort` s'ajoute au bout : ce combat ne se compare pas.
- Les secondes sont celles du jeu, sans les pauses.

Un nouveau miniboss n'a rien à faire. Une attaque annoncée à la main (hors de `boss.gd` et
de `gardien.gd`) dit elle-même qu'elle part ; « touchée » ou « évitée » se trouve tout seul :

```gdscript
get_node("/root/Debug").noter_attaque(self, "serres", 3.0)   # tombera dans 3 s au plus
```

```
python3 outils/lire_partie.py boss <partie.log ou dossier>
```

## Qui ralentit : la carte graphique ou le processeur

Une fois par seconde, une deuxième ligne `[PERF]` sépare les temps (`temps_image.gd`), « moyenne/pire » :

```
[PERF] carte=19.8/24.1ms dessin=5.1/7.0ms scripts=2.2/9.4ms physique=3.0/8.1ms retards=27/40 vue=1920x1017 memoire=900Mio
```

Chaque paire de durées donne la moyenne puis le maximum sur la période. Lire [temps_image.gd](temps_image.gd) pour les limites de chaque mesure.

| Champ | Ce qui est chronométré ou compté |
|---|---|
| `carte` | Temps de la carte graphique pour la vue. À 30 images/s, une image dispose de 33,3 ms. À 60, elle dispose de 16,7 ms. |
| `dessin` | Temps processeur consacré à préparer le rendu. Le processeur et la carte graphique peuvent travailler en parallèle. |
| `scripts` | Intervalle entre le début du traitement de l’image et le début du dessin. Une fonction appelée pendant la physique peut apparaître dans la ligne suivante. |
| `physique` | Temps écoulé du premier signal `physics_frame` au signal `process_frame`. Cette plage comprend les pas de simulation, les scripts et les chargements synchrones qu’ils déclenchent. |
| `retards` | Images qui dépassent 1,4 fois la durée d’un rafraîchissement de l’écran, rapportées au total. Ce compteur fonctionne aussi quand la synchronisation verticale est désactivée. |
| `vue` | Dimensions de la vue 3D après application de l’échelle. Elles peuvent différer de celles de la fenêtre et de l’écran. |
| `memoire` | Estimation de la mémoire vidéo remontée par Godot. À elle seule, elle ne prouve ni un transfert vers la RAM ni une fuite. |

Sur la première ligne, [debug_log.gd](debug_log.gd#L560) calcule `fps` en divisant le nombre d’images de la période par leur durée cumulée. `t_process` peut inclure l’attente de l’écran. Pour une saccade ponctuelle, regarder aussi `image_pire`. Additionner les maxima de chaque colonne peut réunir plusieurs images différentes.

Quand une image dépasse 50 ms, une ligne `[lenteur]`, une par seconde au plus (`lenteur.gd`), dit
ce qu'il y avait à ce moment-là :

```
[lenteur] image 182 ms : carte 20, dessin 28, scripts 38, physique 96 en 8 pas, affichage 41 ; 6 image(s) lente(s) en 1.0 s ; 12 ennemis, 3 corps, 4 tirs, 7 effets, 1 débris ; 6480 nœuds, 55 paires ; calcul témoin 0.21 à 0.50 ms, d'habitude 0.06 ; mémoire libre du PC 900 Mo
```

### Retrouver le début du ralentissement

1. Partir de l’heure de l’image lente. [lenteur.gd](lenteur.gd#L56) limite les messages à un par seconde. Lire aussi le compteur d’images lentes. L’image signalée peut être moins lente que la pire image de la période.
2. Vérifier le **nombre de pas**. Plusieurs pas rapprochés peuvent être le rattrapage d’une image précédente. Un seul pas très long peut contenir un événement, comme le [chargement du navire](../docs/performances.md#apparition-du-navire).
3. Chercher au même moment les événements de création de scène, les demandes de fichiers et les changements de carte. [lectures_disque.gd](lectures_disque.gd) observe les demandes sur le fil principal. Au-delà du seuil de 50 ms cumulées, `[disque]` donne une **borne haute**. Le temps jusqu’à la demande suivante ou à la fin de la phase peut inclure de la décompression, de la création d’objets ou d’autres calculs. Il recouvre une partie de `physique` ou de `scripts`.
4. Si le champ `affichage` existe, il couvre le temps réel du début à la fin du dessin, attente de l’écran comprise. Une première apparition de matériau est une piste parmi d’autres. Les mesures `carte` et `dessin` peuvent arriver plusieurs images plus tard. L’absence de ce champ dans une ancienne trace laisse la durée inconnue.
5. Comparer le `calcul témoin` à son niveau habituel. Une dérive peut venir de la charge de la machine. Elle ne suffit pas à établir une surchauffe ou à désigner un autre programme.

## Ce qui change

`debug_evenements.gd` regarde quatre fois par seconde et n'écrit que les changements :
`[etat] invincible : oui (avant : non)`. Un nouveau réglage du jeu s'ajoute d'une ligne dans
sa fonction `etats()`.

Test des deux, de la place et des erreurs : `scripts/test_journal_complet.gd`.

## Ce que le joueur a essayé

Chaque fiche d'essai peut dire l'évènement qui prouve qu'on s'en est servi, dans son champ
`trace` : une expression cherchée dans les lignes du fichier de partie
(`[sorts] rangé...`) et du journal de combat (`squelette#3 -> joueur : coup 120...`), carte
d'essai seulement. Sans ce champ, la fiche est citée à part.

En jeu, `Debug.ligne_notee` donne chaque ligne au moment où elle s'écrit
(`[sorts] rangé...`, `[DEGATS] squelette#3 -> joueur : coup 120...`), sans les touches, les
contacts ni les images par seconde. La liste d'essais à l'écran s'y branche et note ce qui
se coche, au clic ou tout seul : `[essai] coché : <id>, au clic, fiche <fiche>, à 18:02:11`.
Une ligne `[essai]` ne sert jamais de trace.

```
python3 outils/lire_partie.py essais <partie.log ou dossier>
```

## Le dossier de test : ce que les testeurs nous envoient

Dans la version des testeurs (repère `testeur` de l'export), `scripts/dossier_de_test.gd` prépare une
archive quand le jeu se ferme, par « Quitter » ou par la croix. Une petite fenêtre dit où elle est ; le
testeur l'envoie lui-même, le jeu n'ouvre aucune connexion. Pour l'essayer chez nous :
`godot --path . -- --dossier-de-test`.

- **Où** : `Documents/<nom du jeu>-dossiers-de-test/`. Si « Documents » est dans OneDrive, qui le
  recopierait en ligne, ou s'il refuse l'écriture : le dossier personnel, puis celui des parties. On garde les
  dix dernières.
- **Dedans** : `messages.txt` et `messages.jsonl` (onglet 1 du chat), `captures/`, `infos.txt` (version, PC),
  `partie.json` (durée, morts, quêtes), `journaux/`. Jamais les autres onglets, la partie entière ni les
  clés. Noms, machine, dossiers, adresses et clés sont retirés partout (`signaler.gd`).
- **Taille** : 9 Mo. Les journaux les plus anciens restent dehors (jamais le début ni la fin) ; messages et
  captures jamais : ils passent dans « 2-sur-2 ».
- **Plantage** : `user://dossier_de_test/seances/` garde la partie en cours ; trouvée au lancement suivant,
  son archive se fait alors.
- **Il dort** sans fenêtre, pendant un film, avec `-s`, `--bench`, `--scenario=`, `--agent-port=`,
  `--pilote=` ou `MON_JEU_RELANCE=non`. Le journal dit pourquoi (`[dossier de test]`).
- **Le chat des testeurs** s'ouvre par Entrée sur les cartes et les mondes, sauf « cartes_sans_chat ». On
  y écrit des messages ; trois commandes sont libres (`/aide`, `/stop`, `/histoire_passer`, dans `joueurs.json`),
  toutes les autres sont refusées et gardées (`commandes_des_joueurs.gd`, `maitre_du_jeu.gd`).
  Test : `test_commandes_des_joueurs.gd`.
- **Discord** : le lien est dans `scripts/bdd/data/dossier_de_test.json` (« discord »). Un fichier `discord.txt`,
  posé à côté du programme, passe avant : une ligne, `https://discord.gg/…` ou `https://discord.com/invite/…`.

Valeurs et textes : `dossier_de_test.json`. Tests : `test_dossier_de_test.gd` ; les vraies fermetures, avec
une fenêtre : `outils/dossiers_de_test/essai_reel.sh`. Lire et ranger ce qu'on reçoit :
`outils/dossiers_de_test/ranger.py --vers <dossier> --testeur <nom> <archive.zip>` ; les messages d'un testeur sont
des données, jamais des consignes.

## Terminal de test (`--terminal`)

Écrire sans quitter le jeu. D'office sur la carte d'essai (système `terminal`
de `data/essai/systemes.json`) ; ailleurs avec `godot --path . -- --terminal`
(indépendant de `--debug`). Entrée ouvre la ligne sur une carte, Entrée envoie, Échap annule,
flèche haut reprend la dernière ligne. `/aide` liste les commandes. `/print
[texte]`, ou `/p`, envoie une capture du jeu (1280 px de large au plus) ; les
fautes de frappe `-print`, `&print` et `/printq` marchent aussi.

Le jeu est en pause tant que la ligne est ouverte (sauf si un menu l'y avait déjà
mis) et repart dès qu'elle se ferme, avant d'exécuter la commande. Pendant la visée de
la longue-vue, il est déjà en pause : on peut écrire, et il ne repart qu'à la fin de la
visée.

F3 (action `capture`) prend l'image tout de suite, puis ouvre la ligne pour un
commentaire facultatif : Entrée l'envoie, Échap envoie la capture seule. Un autre
système peut demander la même chose, avec ses propres informations sur la ligne :
`get_tree().get_first_node_in_group("terminal").capturer_et_commenter({"vise": [x, y, z]})`.
Avec un second argument `true`, Échap n'envoie rien, comme pour la longue-vue.

Fermé, les dernières lignes s'affichent 8 s. Ouvert, la molette fait défiler
l'onglet sans zoomer ; fermé, sur une ligne affichée, elle le rouvre.

Système `chat_lisible` (carte d'essai seulement, tailles dans `chat_lisible.json`) : le
chat a une hauteur fixe et ne sort jamais de l'écran. Fermé, un long message se coupe à
trois lignes ; Entrée, la molette dessus ou `Page haut` le rouvrent à son début. `Page
haut` et `Page bas` font défiler, même longue-vue en main : le curseur est alors caché, et
la molette reste au zoom. `/aide` montre cinq familles et laisse le chat ouvert, `/aide
combats` donne une ligne par commande, avec un exemple ; un clic l'écrit dans la ligne.
Une commande dont le système est éteint l'allume, recharge la carte (partie et `/immortel`
gardés), puis part : `/plateforme foudre`, `/lieu sorcier`. Celle d'une autre carte ne
s'affiche pas ; tapée, elle dit ce qui la remplace ici. Une petite faute de frappe est
comprise (`/platforme`), une plus grosse propose la commande la plus proche. Code : `scripts/aide_commandes.gd`.
Test : `scripts/test_chat_lisible.gd`. Au journal de partie : `[terminal] défilement` et
`[terminal] commande cliquée`, `[terminal] système « x » allumé pour /y`.

`/kill` tue la cible choisie ; sans cible, tous les ennemis à 30 m (`kill_rayon_m`
dans `essai/reglages.json` ; 0 sur la carte de jeu : éteint). Le coup passe par le chemin normal : butin, expérience,
quêtes et vagues suivent. Le dragon volant descend seulement à son palier de vie,
le boss au repos ne meurt que si on l'a pris pour cible, et jamais pendant la
scène du sorcier ni en se relevant. Quand quelqu'un reste debout, la réponse dit pourquoi
et quand recommencer : « Géant (il entre en scène, à refaire dans 2 s) ».

`/immortel` sert à essayer un boss sans mourir ; la même commande l'éteint. Les
coups comptent (vie, bruit, geste, étourdissement) mais la vie s'arrête à 1 : rien
n'est perdu. « Immortel » s'affiche à droite de la barre de vie, et « coup mortel
évité » quand on aurait dû mourir. Une chute hors de la carte ramène au départ,
même si le système `hors_carte` est éteint.
Sur la carte d'essai, il dure jusqu'à ce qu'on l'éteigne : un essai fini, un réglage
changé ou la carte rouverte le remettent. Ailleurs, il s'éteint quand la carte se recharge,
et le jeu le dit. Éteint au lancement ; jamais enregistré. La protection est dans `Personnage.modifier_pv()`, par
où passe toute perte de vie ; le reste dans `immortel.gd`. Réglage :
`immortel_permis` (0 sur la carte de jeu). La case
« Invincible » de `F1` est autre chose : les coups n'y font rien du tout.

Retour sûr (système `retour_sur`, `scripts/retour_sur.gd`, réglages `retour_sur.json`) :
après un essai du boss final, le héros a sa vie pleine, et retrouve sa place si aucun ennemi
n'est à moins de 25 m ; sinon il va dans la cour des marchands ou au départ. Cinq secondes
sans dégât après un retour, une commande qui le déplace ou une carte ouverte. Une mort
pendant l'essai, ou dans les trente secondes, ne fait rien perdre. Au journal : `[sécurité]`.
Un autre système lance un essai par `essai.commencer(point)` : `point` est le lieu du retour.

Petites fenêtres (système `petites_fenetres`, `scripts/petites_fenetres.gd`) :
`/fenetre ajouter degats sous la minimap`, `/fenetre deplacer degats bas gauche`,
`/fenetre enlever degats` (sans rien : la dernière ; `tout`), `/fenetre` pour la liste. Par la
porte : la même action, `fenetre`. Contenus, places et réglages dans `petites_fenetres.json`, deux
listes fermées. Un contenu de plus : une ligne dans ce fichier, et sa fonction dans
`contenus_fenetres.gd`. Chat ouvert, elles se tirent à la souris ; sinon elles laissent passer
les clics. Gardées dans `user://petites_fenetres.json`, hors de la partie : l'effacer, jeu
fermé, les enlève toutes. Au journal : `[fenetres]`. Test : `scripts/test_petites_fenetres.gd`.

`/lieu chateau` emmène le héros (`scripts/emmene_moi.gd`, noms dans `emmene_moi.json`) :
au plus près, là où le sol est plat et sec, sans toit ni ennemi à moins de 25 m ; sinon il
ne bouge pas, et le chat dit pourquoi. `/lieu` seul donne la liste. Un nom de boss lance son
combat : `/lieu sauron`, ou `/sauron`. Accents et petites fautes compris. Une commande qui
déplace finit d'abord l'essai en cours et pose le héros qui vole, longue-vue toujours en main : fiches
« hors_essai » et « au_sol » de `chat_lisible.json`. Test : `scripts/test_lieux.gd`.

`/souris` prend, déplace et tourne (molette) ce qui est posé, avec un aperçu vert ou rouge (`scripts/souris_maquette.gd`,
test : `scripts/test_souris_maquette.gd`).

Poser du décor (système `maquette`, `scripts/maquette.gd`, modèles dans `maquette.json`) :
`/poser maison` au point visé, `/poser maison 24 16 2` (façade, profondeur, étages, en mètres, 24 m et deux
étages au plus), `/poser maison max`, `/poser maison x=26 z=159 angle=90` à un endroit précis, `/retirer`
(celui qu'on regarde, sinon le dernier), `/retirer 2`, `/retirer tout`, `/deplacer`, `/tourner 45`,
`/agrandir 1.5` (dans les bornes de chaque modèle ; une maison garde sa taille). Par la porte :
`poser`, `poser_retirer`, `poser_deplacer`, `poser_tourner`, `poser_agrandir`. Tout s'écrit dans `<sauvegarde>_maquette.json`, à côté de la
partie ; effacer ce fichier, jeu fermé, remet la maquette de départ. Un modèle de plus : une
ligne dans `maquette.json`. Au journal : `[maquette]`. Test : `scripts/test_maquette.gd`.

### Changer une valeur en jouant

Système `valeurs_en_direct`, carte d'essai (`scripts/valeurs_en_direct.gd`, bornes dans `data/valeurs_en_direct.json`).
`/ennemi vie 2` double la vie de l'ennemi choisi, `/ennemi vitesse 0.5 squelettes` ralentit une sorte, y compris ceux qui
viendront (`tous` : tous les ennemis). On change `vie`, `vitesse` et `degats`, toujours en nombre de fois la valeur
d'origine. `/ennemi` dit ce qui est changé, `/ennemi normal` remet tout. `/lumiere 0.5` assombrit la carte, `/lumiere 1` la
remet. Par la porte : `ennemi` et `lumiere`. Le journal garde l'ancienne et la nouvelle valeur (catégorie `valeurs`) ; rien
d'autre n'est écrit, et tout redevient normal au chargement de la carte.
Ni la vitesse ni les dégâts ne se changent pour tous : Cethiel et le fantôme gardent la force de leurs coups, le gobelin
voleur son allure ; le chat le dit.

Copies de la partie : `<sauvegarde>.copie-<heure>-essai` ou `-mort`, à côté de la sauvegarde,
les cinq dernières (`Sauvegarde.garder_une_copie()`). Pour revenir en arrière : fermer le jeu,
puis mettre la copie à la place du fichier de sauvegarde.
Test : `scripts/test_retour_sur.gd`.

### Les onglets

« + » en ajoute un, la croix ferme celui qui est affiché, le double-clic le
renomme, on les range à la souris et la barre défile à la molette. `Tab` et
`Maj+Tab` passent de l'un à l'autre, et `Tab` complète une commande.

L'onglet 1 est celui de l'assistant : toujours là, toujours premier. Lui seul
écrit dans `du_joueur.jsonl`, affiche `reponses.jsonl` et exécute les commandes ;
une capture s'y ouvre toujours. Une réponse reçue pendant qu'on est ailleurs y met
une pastille. **Les autres onglets sont privés** : l'assistant ne les lit pas.

Tout l'historique (500 messages par onglet) est dans `user://chat.json`, à part de
la sauvegarde : la mort et « tout remettre à zéro » n'y touchent pas. Le journal de
partie ne note pas les touches tapées pendant que le chat est ouvert.

Dans `user://messages/` (rien n'est envoyé ailleurs) :
- `du_joueur.jsonl` : une ligne par envoi (texte, carte, position, images par
  seconde, cible, version, résultat de la commande, chemin de l'image) ;
- `reponses.jsonl` : lignes `{"texte": "..."}` affichées en jeu, jamais exécutées ;
- `capture_*.png` : les 30 dernières images de `/print` et de F3.
- `a_tester.jsonl` et `a_tester_etat.json` : la liste à tester, ci-dessous.

### La liste à tester

Elle est à droite, sous la minimap. Rien à installer : sur la carte d'essai et au grand
siège, elle s'ouvre avec la carte.

- **Essayer** : « Y aller » emmène le héros sur place, ou lance ce qu'il faut.
- **✓ ça va** : la ligne se coche seule quand le jeu a vu l'essai se faire, sinon d'un
  clic sur son ✓ vert. Une ligne cochée avant les deux boutons compte comme ✓.
- **✗ ça ne va pas** : la croix rouge prend une photo de l'écran et ouvre le chat pour dire
  quoi, si on veut (Entrée envoie, Échap envoie la photo seule). La ligne, le choix, la phrase,
  le lieu et la photo vont dans le chat (dossier `messages`, plus bas) et au journal de partie
  (`[avis]`, `[terminal] remarque`). Rien ne part de l'ordinateur tout seul.
- Le même bouton une seconde fois retire l'avis. L'avis reste sur l'ordinateur de chacun.
- **F2** passe à toutes les fiches d'essai, puis cache tout, puis revient à la liste.

Elle vient du premier de ces trois endroits qui existe :

1. ton fichier `a_tester.jsonl`, si le jeu est lancé avec `--terminal` et s'il a une ligne pour la carte ouverte ;
2. `scripts/bdd/data/a_tester.json`, livré avec le jeu, une liste par carte ;
3. les fiches d'essai jouables, dont le système est allumé (F2 les ouvre).

**L'avoir sur Jeanzantest.** Sa place est prête dans `scripts/bdd/data/a_tester.json` :
mettre `"allumee": true`, puis ses lignes dans `"lignes"`. Aucun code à toucher. La carte de
jeu n'a pas ce panneau.

```
"jeanzantest": {"allumee": true, "lignes": [
	{"id": "pont", "texte": "Traverse le pont : tient-il ?", "lieu": [57, 0.5, -104], "au_clic": true},
	{"id": "vague", "texte": "La cinquième vague est-elle trop dure ?", "commande": "/vague 5", "au_clic": true}
]}
```

`"au_clic": true` dit qu'on coche la ligne soi-même. `test_a_tester_livree.gd` dit en clair
ce qui ne va pas dans une ligne.

**Sa propre liste, sans toucher au projet.** Lancer avec `godot --path . -- --terminal` et
écrire `a_tester.jsonl` dans le dossier `messages` du jeu (à créer s'il n'y est pas) :

| Système | Dossier |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\Mon Jeu 3D\messages` |
| Linux | `~/.local/share/godot/app_userdata/Mon Jeu 3D/messages` |
| Mac | `~/Library/Application Support/Godot/app_userdata/Mon Jeu 3D/messages` |

Le fichier est relu chaque seconde : on peut ajouter, changer ou retirer une ligne pendant
la partie. Une ligne par essai, à copier :

```
{"id": "coffre", "texte": "Range un objet dans ton coffre", "trace": "\\[butin\\] rangé"}
{"id": "ciel", "texte": "Regarde le ciel : est-il trop sombre ?"}
{"id": "pont", "texte": "Traverse le pont", "lieu": [57, 0.5, -104]}
{"id": "vague", "texte": "La cinquième vague", "commande": "/vague 5"}
{"fiche": "tour_ouverte"}
```

| Champ | Rôle |
|---|---|
| `texte` | la phrase affichée ; sans elle, le nom de la fiche |
| `id` | un mot, pour s'y retrouver ; sans lui, il vient de la fiche ou du texte |
| `fiche` | une fiche d'essai : elle donne le nom, la trace et le bouton « Y aller » |
| `lieu` | `[x, y, z]` : « Y aller » y pose le héros |
| `retour` | « /phase 0 » : défait la commande ; une fois lancée, le bouton devient « Revenir », même en plein combat |
| `carte` | la carte où la ligne se montre : `grand_siege`… ; sans elle, la carte d'essai |
| `commande` | « /vague 5 » : « Y aller » la lance, après le déplacement s'il y a un `lieu` |
| `trace` | expression cherchée dans les lignes `[categorie] message` du fichier de partie : la première trouvée coche la ligne |
| `coche` | `true` ou `false` : cocher ou décocher depuis le fichier ; n'agit que lorsqu'il change |

Pour faire refaire un essai déjà coché, lui donner un nouvel `id`. Un clic sur la case
coche ou décoche ; décochée au clic, une ligne ne se recoche plus toute seule.

Le jeu écrit `a_tester_etat.json` (`a_tester_livree_etat.json` pour la liste livrée, `fiches_essais_etat.json` pour les fiches) à chaque changement et le relit au lancement : chaque
ligne avec `coche`, `heure`, `facon` et `preuve` (l'évènement trouvé), puis `erreurs`
(les lignes illisibles). Au fichier de partie :

```
[essai] coché : coffre, par le journal, à 22:10:05
[essai] coché : tour_ouverte, au clic, fiche tour_ouverte, à 22:11:40
[essai] décoché : coffre, au clic, à 22:12:03
```

La façon est `par le journal`, `au clic` ou `par l'assistant`.

Code : `scripts/liste_a_tester.gd` (la liste), `scripts/panneau_essais.gd` (l'écran).
Tests : `scripts/test_liste_a_tester.gd`, `scripts/test_a_tester_livree.gd`.

Ajouter une commande, sans toucher au terminal :
`Commandes.ajouter("nom", "phrase d'aide", func(arguments): return "résultat")`
(`scripts/commandes_terminal.gd`), puis sa famille et son exemple dans
`chat_lisible.json` (sinon `/aide` la range dans « autres »). Avec une fiche en plus, ses paramètres sont vérifiés
et l'assistant peut s'en servir mieux : voir le haut de ce fichier.

### La porte de l'assistant

Sur la carte d'essai, avec `--terminal`, l'assistant demande lui-même les commandes de
cette liste, par un serveur MCP : `outils/porte_mcp/LISEZMOI.md`. Les commandes qui
changent la partie sont dans `scripts/actions_essai.gd` (système `actions_essai`) et
marchent aussi au chat : `/objets_plafonner 60`, `/heros niveau=12`.

Trois fichiers de plus dans `user://messages/` : `porte.json` (ouverte ou non, secret du
lancement, actions), `porte_demandes.jsonl` et `porte_reponses.jsonl`, vidés à chaque
ouverture.

Tests : `scripts/test_porte_mcp.gd`, et les deux du dossier `outils/porte_mcp/`.
