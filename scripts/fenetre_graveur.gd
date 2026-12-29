extends "res://scripts/fenetre_metier.gd"
## =============================================================================
## fenetre_graveur.gd — À la pierre : quel geste du héros, quel élément
## =============================================================================
## Créée par pierre_a_graver.gd. À gauche, les gestes et la rune qu'ils portent ; à
## droite, les éléments, ce qu'ils font et ce qu'il faut. « Graver » ferme la fenêtre et
## la rune s'allume (graveur.gd). Elle n'est jamais dessinée ici : on l'apprend en la
## refaisant.

const Runes := preload("res://scripts/runes.gd")

var pierre: Node3D
var graveur: Node
var mouvement := "dash"
var element := "givre"


func _init() -> void:
	titre = "La pierre à graver"
	verbe = "Graver"
	id_metier = "graveur"


func choisir(quel_geste: String, quel_element: String) -> void:
	mouvement = quel_geste
	element = quel_element
	_rafraichir()


func agir() -> void:
	if graveur.refus(mouvement, element) == "":
		fermer()
		graveur.graver(mouvement, element, pierre.global_position)


func _remplir() -> void:
	var reglages: Dictionary = graveur.reglages
	var portees := Runes.lire(self)
	for id: String in reglages["gestes"]:
		_ligne(liste, reglages["gestes"][id]["nom"], PanneauMetier.TITRE, "", id == mouvement, choisir.bind(id, element))
		var une: Dictionary = portees.get(id, {})
		if une.is_empty():
			_mot(liste, "    sans rune : " + str(reglages["gestes"][id]["quand"]), PALE)
		else:
			var fiche: Dictionary = reglages["elements"][une["element"]]
			_mot(liste, "    rune de %s%s" % [str(fiche["nom"]).to_lower(), ", pure" if une["pure"] else ""], Color(str(fiche["couleur"])))
	_rubrique("L'élément")
	for id: String in reglages["elements"]:
		var fiche: Dictionary = reglages["elements"][id]
		_ligne(_detail, fiche["nom"], Color(str(fiche["couleur"])), "", id == element, choisir.bind(mouvement, id))
	var choisi: Dictionary = reglages["elements"][element]
	_mot(_detail, "%s %s" % [reglages["gestes"][mouvement]["phrase"], choisi["phrase"]], PALE)
	_mot(_detail, "Sans faute, la rune est pure : %s." % choisi["phrase_pure"], PALE)
	_rubrique("Ce qu'il faut")
	for id: String in choisi["matieres"]:
		_matiere(id, int(choisi["matieres"][id]))
	bouton_agir.disabled = graveur.refus(mouvement, element) != ""
	_raison.text = graveur.refus(mouvement, element)
	var effacee: String = graveur.effacerait(mouvement)
	if effacee != "" and _raison.text == "":
		_raison.text = "Elle effacera la rune de ton geste « %s »." % str(reglages["gestes"][effacee]["nom"]).to_lower()
