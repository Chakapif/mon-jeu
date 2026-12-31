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

const ACCUEIL := "res://scenes/accueil.tscn"

## La partie déjà commencée (sauvegarde.json) reste celle de la carte d'essai.
static var CARTES := _avec_les_mondes({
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
	# Branche alpha : la base vide de la future carte (scripts/grand_monde/grand_monde.gd). Aucune
	# partie n'y est lue ni écrite : le fichier ci-dessous n'existe jamais.
	"grand_monde": {
		"nom": "Grand monde (alpha)",
		"explication": "La future carte de l'alpha : un sol nu pour l'instant, à remplir depuis le centre.",
		"scene": "res://scenes/grand_monde/grand_monde.tscn",
		"sauvegarde": "user://sauvegarde_grand_monde.json",
		"suffixe": "_grand_monde",
		"reglages": "grand_monde/reglages",
	},
})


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


## Une carte vient de sortir de l'arbre : rien n'en reste, ni réglages ni partie. Le même
## chemin pour l'accueil et pour le train (voyage.gd).
static func quitter(arbre: SceneTree) -> void:
	Catalogue.choisir_reglages("")  # avant que le Joueur redevienne neuf
	arbre.root.get_node("Sauvegarde").fermer_carte()
