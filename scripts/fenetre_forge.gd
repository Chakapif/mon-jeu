extends "res://scripts/fenetre_metier.gd"
## =============================================================================
## fenetre_forge.gd — À l'enclume : la pièce à retremper, et ce qu'il faut
## =============================================================================
## Créée par enclume.gd. À gauche, ce que le héros porte ; à droite, la pièce avant et
## après, les matières, et « Forger ». La fenêtre se ferme alors et le geste commence
## (forgeron.gd, qui a toutes les règles).

const Butin := preload("res://scripts/butin.gd")

var enclume: Node3D
var forgeron: Node
var emplacement := ""


func _init() -> void:
	titre = "La forge"
	verbe = "Forger"
	id_metier = "forgeron"


# Celle qu'on peut forger tout de suite, sinon la première.
func _choisir_au_depart() -> void:
	var toutes: Array = forgeron.pieces()
	if emplacement in toutes:
		return
	var pretes := toutes.filter(func(e: String) -> bool: return forgeron.refus(e) == "")
	emplacement = "" if toutes.is_empty() else pretes[0] if not pretes.is_empty() else toutes[0]


func choisir(place: String) -> void:
	emplacement = place
	_rafraichir()


func agir() -> void:
	if forgeron.refus(emplacement) == "":
		fermer()
		forgeron.forger(emplacement, enclume.global_position)


func _remplir() -> void:
	for place: String in forgeron.pieces():
		_piece_portee(place)
	if liste.get_child_count() == 0:
		_mot(liste, "Tu ne portes rien qui se forge.", PALE)
	_montrer_la_piece()


func _piece_portee(place: String) -> void:
	var cle: String = _joueur.personnage.equipement.obtenir(place)
	var apparence := _donnees.montrer_objet(cle)
	_ligne(liste, Butin.nom(cle), Color(apparence["couleur"]), apparence["icone"], place == emplacement,
		choisir.bind(place)).set_meta("place", place)
	var prete: bool = forgeron.refus(place) == ""
	_mot(liste, "    prête à forger" if prete else "    " + _pourquoi(place), ASSEZ if prete else PALE)


# Dans la liste, seulement la sorte de refus : le détail est à droite.
func _pourquoi(place: String) -> String:
	var raison: String = forgeron.refus(place)
	return "il manque des matières" if raison.begins_with("Il manque") else raison.trim_suffix(".").to_lower()


func _montrer_la_piece() -> void:
	var une: Dictionary = {} if emplacement == "" else forgeron.recette(emplacement)
	bouton_agir.disabled = une.is_empty() or forgeron.refus(emplacement) != ""
	_raison.text = "" if emplacement == "" else forgeron.refus(emplacement)
	if une.is_empty():
		return
	var cle: String = _joueur.personnage.equipement.obtenir(emplacement)
	var neuve: String = forgeron.apres(cle, une)
	_piece("Maintenant", cle)
	_piece("Après la forge", neuve)
	_rubrique("Ce qu'il faut")
	for id: String in une["matieres"]:
		_matiere(id, int(une["matieres"][id]))


func _piece(quand: String, cle: String) -> void:
	_rubrique(quand)
	var apparence := _donnees.montrer_objet(cle)
	_mot(_detail, "%s (%s)" % [Butin.nom(cle), str(apparence["rarete"]).to_lower()], Color(apparence["couleur"]), TAILLE_TEXTE + 2)
	_mot(_detail, ", ".join(_donnees.effets_de(cle)), PALE)
