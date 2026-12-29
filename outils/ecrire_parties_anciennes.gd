extends SceneTree
## =============================================================================
## ecrire_parties_anciennes.gd — Les fausses parties de scripts/parties_d_essai/
## =============================================================================
## Déjà fait, à ne pas rejouer sur le jeu d'aujourd'hui : ces parties doivent venir
## d'un jeu d'AVANT les caractéristiques, quand les objets n'avaient pas de tendance
## (format 5). Joué sur la version 74965ef83 de main :
##   godot --headless --path . -s res://outils/ecrire_parties_anciennes.gd
## Deux héros inventés, niveau 60, tout en épique, donnés et équipés par les fonctions
## du jeu. Les tests test_ancienne_partie_*.gd les relisent et combattent avec.

const Butin := preload("res://scripts/butin.gd")
const DOSSIER := "res://scripts/parties_d_essai/"
const HEROS := {"archer": ["arc", "epee"], "bretteur": ["epee", "arc"]}  # l'arme en main, celle du sac
const PIECES := ["ecu", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme", "grimoire"]


func _initialize() -> void:
	_ecrire.call_deferred()


func _ecrire() -> void:
	Catalogue.choisir_reglages("essai")
	if Catalogue.systeme_actif("caracteristiques"):
		push_error("Ce jeu a déjà les caractéristiques : ses parties ne sont plus anciennes")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var joueur := root.get_node("Joueur")
	var sauvegarde := root.get_node("Sauvegarde")
	for nom: String in HEROS:
		joueur.reinitialiser()
		joueur.personnage.gagner_niveaux(59)
		for id: String in [HEROS[nom][0]] + PIECES:
			var cle := Butin.au_niveau(joueur, id, "epique")
			joueur.inventaire.ajouter(cle)
			if not joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], cle):
				push_error("%s : pas équipé" % cle)
		joueur.inventaire.ajouter(Butin.au_niveau(joueur, HEROS[nom][1], "epique"))
		joueur.inventaire.ajouter(Butin.au_niveau(joueur, "hache", "rare"))
		joueur.inventaire.ajouter("potion_vie", 3)
		joueur.personnage.restaurer_tout()
		sauvegarde.chemin = "%savant_tendances_%s.json" % [DOSSIER, nom]
		print("%s : %s, porte %s" % [nom, sauvegarde.sauvegarder(Vector3(0.0, 1.0, 0.0), joueur),
			joueur.personnage.equipement.vers_dictionnaire()])
	quit()
