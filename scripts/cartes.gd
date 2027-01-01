extends RefCounted
## =============================================================================
## cartes.gd — Les cartes du jeu : scène, texte d'accueil et fichier de sauvegarde
## =============================================================================
## La CARTE DE JEU (scenes/main.tscn) appartient au game designer. La CARTE
## D'ESSAI (scenes/essai.tscn) hérite d'elle et reçoit ce qu'on veut essayer
## (scenes/essais/LISEZMOI.md). JEANZANTEST (scenes/jeanzantest.tscn) hérite de la
## carte d'essai et y ajoute les styles du game designer (#239). Chacune a sa
## sauvegarde.
## Une carte faite avec des données (scripts/bdd/data/mondes/LISEZMOI.md) ne s'écrit
## pas ici : le bloc « carte » de son monde.json l'ajoute à la liste.

const Monde := preload("res://scripts/monde/monde.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const LecturesGardees := preload("res://scripts/lectures_gardees.gd")

const ACCUEIL := "res://scenes/accueil.tscn"

## La partie déjà commencée (sauvegarde.json) reste celle de la carte d'essai.
## Dans la version des joueurs, leurs noms et leurs textes sont ceux de joueurs.json.
static var CARTES := VersionJoueurs.cartes(_avec_les_mondes({
	"jeu": {
		"nom": "Carte de jeu",
		"explication": "Le jeu tel qu'il est : rien n'y entre sans l'accord du game designer.",
		"scene": "res://scenes/main.tscn",
		"sauvegarde": "user://sauvegarde_jeu.json",
		"suffixe": "_jeu",  # ajouté au fichier de --sauvegarde=
		"reglages": "",     # sous-dossiers de scripts/bdd/data/ appliqués par-dessus, "a+b" : a puis b
	},
	"essai": {
		"nom": "Carte d'essai",
		"explication": "Le même monde, avec en plus les idées qu'on essaie.",
		"scene": "res://scenes/essai.tscn",
		"sauvegarde": "user://sauvegarde.json",
		"suffixe": "",
		"reglages": "essai",
	},
	"jeanzantest": {
		"nom": "Jeanzantest",
		"explication": "La carte d'essai, avec le chevalier, l'elfe et le mage.",
		"scene": "res://scenes/jeanzantest.tscn",
		"sauvegarde": "user://sauvegarde_jeanzantest.json",
		"suffixe": "_jeanzantest",
		"reglages": "essai+jeanzantest",
	},
}))


static func _avec_les_mondes(cartes: Dictionary) -> Dictionary:
	for nom in Monde.liste():
		var carte: Dictionary = Monde.reglages(nom).get("carte", {})
		if carte.is_empty():
			continue  # un monde atteint par un portail, pas une carte
		cartes[nom] = {
			"nom": carte["nom"],
			"explication": carte["explication"],
			"scene": "res://scenes/mondes/%s.tscn" % nom,
			"sauvegarde": "user://sauvegarde_%s.json" % carte.get("sauvegarde", nom),
			"suffixe": "_" + String(carte.get("sauvegarde", nom)),
			"reglages": carte.get("comme", "essai") + "+" + Monde.PREFIXE + nom,
			"menu": carte.get("menu", true),
		}
	return cartes


## Passe à une autre scène, ou rouvre la même : le seul chemin pour quitter une carte. Seul,
## change_scene_to_file() garde l'ancienne une image de plus, hors de l'arbre : ce qui y attend l'image
## suivante (await) reprend alors sans arbre, get_tree() est null, et le jeu exporté plante. Ici elle est
## rendue tout de suite et ses attentes tombent avec elle. Différé : le bouton cliqué est souvent dedans.
static func aller(arbre: SceneTree, chemin: String) -> void:
	_aller.call_deferred(arbre, chemin)


static func _aller(arbre: SceneTree, chemin: String) -> void:
	var Passage: GDScript = load("res://scripts/passage_de_carte.gd")
	if Passage.en_route(arbre):
		arbre.root.get_node("Debug").noter("chargement", "passage : %s demandée, ignorée : un changement de carte est déjà en route" % chemin.get_file().get_basename())
		return
	# Lire la carte fige l'image : l'écran est dessiné avant, et la carte quittée ne bouge plus derrière.
	var passage: CanvasLayer = Passage.couvrir(arbre)
	var en_pause := arbre.paused
	if passage != null:
		arbre.paused = true
		await passage.montre
	LecturesGardees.ecouter(chemin)
	var scene := load(chemin) as PackedScene  # avant de rendre l'ancienne : ce qu'elles partagent reste lu
	arbre.paused = en_pause
	if scene == null:
		push_error("cartes.gd : %s ne se lit pas, on reste où l'on est" % chemin)
		if passage != null:
			passage.renoncer()
		return
	arbre.unload_current_scene()
	arbre.change_scene_to_packed(scene)


## Une carte vient de sortir de l'arbre : rien n'en reste, ni réglages ni partie. Le même
## chemin pour l'accueil et pour le train (voyage.gd).
static func quitter(arbre: SceneTree) -> void:
	Catalogue.choisir_reglages("")  # avant que le Joueur redevienne neuf
	arbre.root.get_node("Sauvegarde").fermer_carte()
