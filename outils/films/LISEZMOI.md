# Filmer le jeu

Une commande, et le jeu joue tout seul une scène que tu as écrite, puis te rend une vidéo. C'est utile pour montrer une nouveauté, juger un combat ou garder une trace.

Le [lanceur](project.godot) est un projet Godot indépendant du [jeu](../../project.godot). Un avertissement de l’import principal qui ignore ce sous-projet est attendu. Ouvrir le projet racine pour travailler sur les scènes du jeu. Le dossier des outils est exclu de la [version joueurs](../livraison/README.md).

## Ton premier film

Il faut Godot 4.8, et avoir ouvert le projet une fois dans Godot. Dans un terminal, depuis le dossier du projet :

```
godot --headless --path outils/films -s filmer.gd -- premier_film
```

- Remplace `godot` par le chemin de ton Godot s'il n'est pas reconnu. Sous Windows, prends le fichier qui finit par `_console.exe` : lui seul écrit dans le terminal. Sur Mac, c'est en général `/Applications/Godot.app/Contents/MacOS/Godot`.
- Une fenêtre du jeu s'ouvre. **Ne la réduis pas**, et laisse-la se fermer seule. Tu peux travailler à côté : clique d'abord ailleurs, pour garder ton clavier. Ta souris reste libre.
- Le tournage dure plus longtemps que la vidéo : chaque image est calculée jusqu'au bout. Une vieille machine donne donc une vidéo fluide, mais plus lentement.
- La vidéo et son journal vont dans `outils/films/videos/`. Ce dossier reste sur ta machine : git l'ignore.
- **Ta sauvegarde ne risque rien** : le jeu filmé reçoit des données neuves, effacées à la fin.

Les films fournis :

| Nom | Ce qu'il montre |
|---|---|
| `premier_film` | le héros marche jusqu'au marchand ; à recopier pour commencer |
| `chateau` | l'attaque du château sur Jeanzantest : la vague 1, la vague 7, le château qui tombe |
| `elephant` | trois charges de l'éléphant de guerre |
| `griffon`, `kraken`, `phenix`, `ver`, `foudre` | le combat entier contre un esprit, joué par son pilote |

### Avec ou sans ffmpeg

L'enregistrement est celui de Godot. **Sans rien d'autre**, tu obtiens un fichier `.ogv` entier, avec le chargement en noir au début. VLC le lit.

Avec [ffmpeg](https://ffmpeg.org) installé, l'outil le trouve seul : il retire le chargement et les attentes, rend un `.mp4`, et sort une image toutes les 4 secondes pour relire le film d'un coup d'œil. S'il n'est pas trouvé, donne son chemin : `--ffmpeg=chemin`.

### Réunir plusieurs films

Avec ffmpeg, `outils/films/montage.sh esprits griffon="1. Le Griffon" kraken="2. Le Kraken"` colle ces deux vidéos, un titre de 3 secondes avant chacune, sans perte.

### Les options

Elles s'ajoutent après le nom du film.

| Option | Effet |
|---|---|
| `--essai` | joue le scénario sans fenêtre ni vidéo, pour vérifier qu'il va au bout |
| `--taille=1920x1080` | taille de l'image (1280x720 sinon) |
| `--ips=60` | images par seconde (30 sinon) |
| `--compatibilite` | pour une vieille carte graphique |
| `--duree-max=3000` | arrête le tournage après tant de secondes (1500 sinon) |
| `--montrer` | écrit la commande de Godot sans la lancer |

## Écrire un film

Un film est un fichier de `outils/films/scenarios/`. Voici `premier_film.gd` en entier :

```gdscript
extends "res://outils/films/film.gd"


func raconter() -> void:
	var gaspard: Node3D = carte.get_node("Pnjs/Gaspard")
	titrer("Mon premier film", "Le héros va voir le marchand")
	await pilote.aller(self, gaspard.global_position, 3.0, 30.0)
	textes.annoncer("Gaspard", "Un marchand, dans la cour du château.", "Clic droit sur lui.")
	camera.suivre(gaspard, 5.0)
	await secondes(6.0)
```

Recopie-le sous un autre nom, change `raconter()`, puis lance ce nom. Mets `await` devant tout ce qui prend du temps.

Pour choisir la carte ou préparer le héros avant la première image :

```gdscript
const Heros := preload("res://outils/films/heros_film.gd")

func quelle_carte() -> String:
	return "jeanzantest"      # ou "jeu", ou "essai" (si tu n'écris rien)

func preparer() -> void:
	Heros.preparer(donnees, 10, "rare", ["epee", "ecu", "casque", "cuirasse"])
	placer(Vector3(54, 0, -10), Vector3(40, 0, -8))      # où il est, ce qu'il regarde
```

### Poser un pilote

`pilote` fait marcher le héros avec les touches du jeu. Il contourne les arbres et les murs, et se dégage s'il n'avance plus.

- Aller quelque part : `await pilote.aller(self, but, 1.5, 12.0)`, soit à 1,5 m près, en 12 secondes au plus.
- Se battre : une petite fonction appelée à chaque instant. Il avance tant qu'il est loin, puis il frappe.

```gdscript
var ennemi: Node3D

func _se_battre() -> void:
	if ennemi.distance_bord(joueur.global_position) > 2.0:
		pilote.vers(ennemi.global_position)
		return
	pilote.regarder(ennemi.global_position)
	joueur.get_node("CombatJoueur").lancer("coup_simple")
```

Dans `raconter()`, choisis l'ennemi, puis laisse le pilote se battre jusqu'à ce qu'il tombe, 30 secondes au plus :

```gdscript
ennemi = get_nodes_in_group("ennemis")[0]
await attendre(func() -> bool: return not ennemi.est_vivant(), 30.0, _se_battre)
pilote.arreter()
```

À la fin, le journal dit combien de temps le pilote est resté coincé. Vise moins de 2 %. `chateau.gd` montre un pilote plus complet.

Les esprits ont déjà le leur, dans `scripts/boss_final/<élément>/pilote_*.gd`. Pour les filmer, pars de `griffon.gd` : sa base, `combat_esprit.gd`, prépare le héros, ouvre l'arène et s'arrête à l'autel. Il ne reste qu'à nommer le pilote et à écrire les petits textes.

### Ajouter un texte

```gdscript
textes.annoncer("Charge", "Il fonce sur 14 mètres.", "Pas de côté, dès que tu la vois.")
```

Trois morceaux : **ce que c'est, ce que ça fait, ce qu'il faut faire**. Le texte reste 5,5 secondes dans le coin, pendant que l'action continue. Les fois suivantes, seul le nom passe.

### La caméra d'observateur

- `camera.suivre(ennemi)` : elle marche devant lui et évite les troncs.
- `camera.fixe(de, vers, 7.0, ennemi)` : elle glisse d'un point à un autre en 7 secondes, tournée vers lui.
- `camera.rendre()` : la vue du joueur revient.

L'écran dit alors « vue d'observateur », pour qu'on ne la confonde pas avec le jeu.

### Changer de scène

`await fondu(1.0)` passe au noir et `await fondu(0.0)` en revient. Entre les deux, `couper(true)` puis `couper(false)` retirent une attente du film, si tu as ffmpeg.

## Un film qu'on a envie de regarder

- **Jamais d'arrêt sur image**, même pour laisser lire un texte.
- **Des scènes longues** et peu de coupes, avec un fondu court entre elles.
- **Un petit texte par nouvelle attaque**, dans un coin, jamais sur le héros ni sur l'ennemi.
- **La vue du joueur d'abord**, pour juger un combat. La caméra d'observateur sert à montrer un geste ou un décor.
- **Ne rien cacher** : une vie changée, un niveau donné ou une vague sautée s'écrit à l'écran.
- **Regarder les images avant de montrer le film** : le héros est-il caché, la caméra est-elle dans un mur ?
- **Cite les auteurs.** Un modèle en CC-BY se cite sous chaque image ou film publié où on le voit : les noms sont dans `assets/CREDITS.md`.

## Si ça rate

Le lanceur recopie les lignes `[ECHEC]` et les erreurs. Le reste est dans le journal, à côté de la vidéo.

- « Ouvre d'abord le projet une fois dans Godot » : les modèles et les images ne sont pas encore importés.
- « Le scénario n'est pas allé au bout » : une erreur l'a arrêté, ou la fenêtre a été fermée.
- Le film s'arrête vers 15 minutes avec ffmpeg : l'AVI de Godot ne dépasse pas 4 Go. Fais-en deux films.
