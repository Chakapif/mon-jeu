extends "res://scripts/butin_joueur.gd"
## =============================================================================
## offrandes.gd — Des équipements posés côte à côte : on en prend un, les autres s'en vont
## =============================================================================
## Créé par main.gd. reveil.gd y pose les trois du réveil, epreuves.gd ce que laisse le
## gardien d'un coin. F ou un clic droit bref prend le plus proche, un seul à la fois. Tout
## cela vient de butin_joueur.gd, comme pour objets_au_sol.gd ; seul change ce qu'il y a à
## prendre. Avec un corps à portée, F le fouille d'abord, et prend l'objet à l'appui suivant.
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
const TOMBER_S := 1.5   # venus d'un corps, ils ne se prennent pas tout de suite

var _affichage: FournisseurJoueur
var _fiches: Array[Dictionary] = []
var _f_a_servi := false
var _essayes := []  # ceux que le dernier F a fouillés (identifiants) ; sac plein, ils sont encore là


func _ready() -> void:
	name = "Offrandes"
	_joueur = get_tree().get_first_node_in_group("joueur")
	_ciblage = _joueur.get_node_or_null("Ciblage")
	_donnees = get_node("/root/Joueur")
	_affichage = FournisseurJoueur.new(_donnees)


## --- Poser ------------------------------------------------------------------

## Pose les choix en arc, au nord du centre, de gauche à droite. [param fiche] :
## {"cle": qui les pose, "centre": Vector3, "choix": [{"nom", "objets": clés du catalogue}]}.
## Et si besoin : "depuis", le corps d'où ils tombent ; "accepte", appelée avec le choix que
## le héros veut prendre, qui répond faux s'il doit rester là ; "groupe", où entre un des
## choix tant qu'ils sont là, avec "nom_sur_la_carte" (vue_carte.gd).
func poser(fiche: Dictionary) -> void:
	_fiches.append(fiche)
	var choix: Array = fiche["choix"]
	var ou := places(fiche["centre"], choix.size())
	for rang in choix.size():
		_montrer(fiche, choix[rang], _au_sol(ou[rang]))
	if fiche.has("groupe"):
		_vues()[-1].set_meta("nom_sur_la_carte", fiche["nom_sur_la_carte"])
		_vues()[-1].add_to_group(fiche["groupe"])


## Où va chacun des [param combien] choix autour de [param centre], sans regarder le sol.
static func places(centre: Vector3, combien: int) -> Array[Vector3]:
	var liste: Array[Vector3] = []
	var pas := 2.0 * asin(ECART / (2.0 * RAYON))
	for rang in combien:
		liste.append(centre + Vector3.FORWARD.rotated(Vector3.UP, ((combien - 1) / 2.0 - rang) * pas) * RAYON)
	return liste


## Les fiches encore au sol, telles qu'on les a données à poser().
func posees() -> Array[Dictionary]:
	return _fiches.duplicate()


## Retire les choix de [param fiche], sans rien donner.
func retirer(fiche: Dictionary) -> void:
	_fiches.assign(_fiches.filter(func(posee: Dictionary) -> bool: return not is_same(posee, fiche)))
	for vue in _vues():
		if is_same(vue.get_meta("fiche"), fiche):
			remove_child(vue)
			vue.queue_free()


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
	if fiche.has("depuis"):
		vue.lancer(fiche["depuis"], TOMBER_S)
	else:
		vue.poser()


# Hors du groupe des objets jetés : ceux-là sont dans la sauvegarde.
func _objet(cle: String, nom: String) -> ObjetAuSol:
	var objet := ObjetAuSol.new({"cle": cle, "quantite": 1}, _affichage.montrer_objet(cle).merged({"nom": nom}, true), "choisir")
	objet.remove_from_group("objets_jetes")
	return objet


func _au_sol(point: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN * 5.0, Calques.DECOR, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(rayon).get("position", point)


## --- Prendre (le reste vient de butin_joueur.gd) ----------------------------

## Prend ce choix : les autres disparaissent, puis « prise » part. Renvoie false s'il reste.
func prendre(objet: Node3D) -> bool:
	if not _donnees.personnage.est_vivant():
		return false
	if not a_portee(objet):
		message("Trop loin pour choisir")
		return false
	var fiche: Dictionary = objet.get_meta("fiche")
	var choix: Dictionary = objet.get_meta("choix")
	if fiche.has("accepte") and not fiche["accepte"].call(choix):
		return false
	retirer(fiche)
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


func _vues() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is ObjetAuSol)


func _corps_marques() -> Array:
	return _vues().filter(func(o: ObjetAuSol) -> bool: return o.pret)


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
		var corps := ToucheFouiller.corps_a_portee(self).map(func(c: Node3D) -> int: return c.get_instance_id())
		var d_abord := corps.any(func(id: int) -> bool: return id not in _essayes)
		_essayes = corps
		var objet := null if d_abord else _le_plus_proche()
		_f_a_servi = objet != null
		if _f_a_servi:
			prendre(objet)


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# F a déjà servi ci-dessus ; reste le clic droit.
func _unhandled_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		super(evenement)
