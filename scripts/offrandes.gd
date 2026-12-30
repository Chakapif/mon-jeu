extends "res://scripts/butin_joueur.gd"
## =============================================================================
## offrandes.gd — Des équipements posés côte à côte : on en prend un, les autres s'en vont
## =============================================================================
## Créé par main.gd avant reveil.gd, qui pose les trois du réveil. F ou un clic droit bref
## prend le plus proche, un seul à la fois. Tout cela vient de butin_joueur.gd, comme pour
## objets_au_sol.gd ; seul change ce qu'il y a à prendre.
##
## Rien n'entre dans Sauvegarde.au_sol : celui qui pose sait s'il doit reposer à la
## réouverture, et c'est lui qui donne les objets quand il reçoit « prise ».

## Un choix est pris. Les autres de la même [param fiche] ne sont déjà plus là.
signal prise(fiche: Dictionary, choix: Dictionary)

const ObjetAuSol := preload("res://scripts/objet_au_sol.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const Calques := preload("res://scripts/calques.gd")

const RAYON := 3.0      # du centre à chaque choix
const ECART := 2.2      # entre deux choix voisins
const PORTEE := 2.5     # entre le héros et ce qu'il prend
const DERRIERE := 0.5   # entre deux objets d'un même choix

var _affichage: FournisseurJoueur
var _fiches: Array[Dictionary] = []
var _f_a_servi := false


func _ready() -> void:
	name = "Offrandes"
	_joueur = get_tree().get_first_node_in_group("joueur")
	_ciblage = _joueur.get_node_or_null("Ciblage")
	_donnees = get_node("/root/Joueur")
	_affichage = FournisseurJoueur.new(_donnees)


## --- Poser ------------------------------------------------------------------

## Pose les choix en arc, au nord du centre, de gauche à droite. [param fiche] :
## {"cle": qui les pose, "centre": Vector3, "choix": [{"nom", "objets": clés du catalogue}]}.
func poser(fiche: Dictionary) -> void:
	_fiches.append(fiche)
	var choix: Array = fiche["choix"]
	var pas := 2.0 * asin(ECART / (2.0 * RAYON))
	for rang in choix.size():
		var sens := Vector3.FORWARD.rotated(Vector3.UP, ((choix.size() - 1) / 2.0 - rang) * pas)
		_montrer(fiche, choix[rang], _au_sol(fiche["centre"] + sens * RAYON))


## Les fiches encore au sol, telles qu'on les a données à poser().
func posees() -> Array[Dictionary]:
	return _fiches.duplicate()


## Retire tout, sans rien donner.
func ranger() -> void:
	for fiche in posees():
		_retirer(fiche)


# Le premier objet porte le signe et se ramasse ; les autres du même choix sont derrière.
func _montrer(fiche: Dictionary, choix: Dictionary, point: Vector3) -> void:
	var objets: Array = choix["objets"]
	var noms := " et ".join(objets.map(func(cle: String) -> String: return _affichage.montrer_objet(cle)["nom"]))
	var vue := _objet(objets[0], noms)
	vue.set_meta("fiche", fiche)
	vue.set_meta("choix", choix)
	add_child(vue)
	vue.global_position = point
	SigneButin.nommer(vue, choix["nom"], Catalogue.obtenir_objet(objets[0])["rarete"])
	for rang in range(1, objets.size()):
		var autre := _objet(objets[rang], "")
		vue.add_child(autre)
		autre.position = Vector3.FORWARD * DERRIERE * rang
	vue.poser()


# Hors du groupe des objets jetés : ceux-là sont dans la sauvegarde.
func _objet(cle: String, nom: String) -> ObjetAuSol:
	var objet := ObjetAuSol.new({"cle": cle, "quantite": 1}, _affichage.montrer_objet(cle).merged({"nom": nom}, true))
	objet.remove_from_group("objets_jetes")
	return objet


func _au_sol(point: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN * 5.0, Calques.DECOR, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(rayon).get("position", point)


func _retirer(fiche: Dictionary) -> void:
	_fiches.erase(fiche)
	for vue in _corps_marques():
		if is_same(vue.get_meta("fiche"), fiche):
			remove_child(vue)
			vue.queue_free()


## --- Prendre (le reste vient de butin_joueur.gd) ----------------------------

## Prend ce choix : les autres disparaissent, puis « prise » part. Renvoie false s'il reste.
func prendre(objet: Node3D) -> bool:
	if not _donnees.personnage.est_vivant():
		return false
	if not a_portee(objet):
		message("Trop loin pour ramasser")
		return false
	var fiche: Dictionary = objet.get_meta("fiche")
	var choix: Dictionary = objet.get_meta("choix")
	_retirer(fiche)
	get_node("/root/Sons").jouer("butin")
	prise.emit(fiche, choix)
	return true


func fouiller(objet: Node3D) -> bool:
	return prendre(objet)


func a_portee(objet: Node3D) -> bool:
	return _distance(objet) <= PORTEE


# Bien plus petit que pour un corps : un clic pour tourner la vue ne choisit pas à sa place.
func _rayon_de_fouille(_a_portee_du_heros: bool) -> float:
	return float(Catalogue.reglages_butin()["rayon_clic_vise_pixels"])


func message(texte: String, couleur := Color.WHITE) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, couleur)


func _corps_marques() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is ObjetAuSol)


func _le_plus_proche() -> Node3D:
	var proches := _corps_marques().filter(a_portee)
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	return null if proches.is_empty() else proches[0]


# F n'en prend qu'un : lui seul le dit. Avec les textes du clic droit, c'est celui du curseur.
func _garder_un_texte(proches: Array) -> void:
	if Catalogue.systeme_actif(ToucheFouiller.SYSTEME_TEXTES):
		super(proches)
		return
	var choisi := _le_plus_proche()
	for vue in proches:
		if vue != choisi:
			SigneButin.taire(vue)


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		var objet := _le_plus_proche()
		_f_a_servi = objet != null and prendre(objet)


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# F a déjà servi ci-dessus ; reste le clic droit.
func _unhandled_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		super(evenement)
