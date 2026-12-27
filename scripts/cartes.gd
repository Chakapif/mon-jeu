extends RefCounted
## =============================================================================
## cartes.gd — Les cartes du jeu : scène, texte d'accueil et fichier de sauvegarde
## =============================================================================
## La CARTE DE JEU (scenes/main.tscn) appartient au game designer. La CARTE
## D'ESSAI (scenes/essai.tscn) hérite d'elle et reçoit ce qu'on veut essayer
## (scenes/essais/LISEZMOI.md). Chacune a sa sauvegarde.

const ACCUEIL := "res://scenes/accueil.tscn"

## La partie déjà commencée (sauvegarde.json) reste celle de la carte d'essai.
const CARTES := {
	"jeu": {
		"nom": "Carte de jeu",
		"explication": "Le jeu tel qu'il est : rien n'y entre sans l'accord du game designer.",
		"scene": "res://scenes/main.tscn",
		"sauvegarde": "user://sauvegarde_jeu.json",
		"suffixe": "_jeu",  # ajouté au fichier de --sauvegarde=
		"reglages": "",     # sous-dossier de scripts/bdd/data/ appliqué par-dessus
		"abri": false,      # true : sa partie ne peut pas être perdue (voir sauvegarde.gd)
	},
	"essai": {
		"nom": "Carte d'essai",
		"explication": "Le même monde, avec en plus les idées qu'on essaie.",
		"scene": "res://scenes/essai.tscn",
		"sauvegarde": "user://sauvegarde.json",
		"suffixe": "",
		"reglages": "essai",
		"abri": true,
	},
}
