extends "res://scripts/butin_joueur.gd"
## =============================================================================
## objets_au_sol.gd — Jeter un objet du sac, et le ramasser
## =============================================================================
## Un objet glissé hors du sac et lâché dans le décor tombe devant le héros. Il se
## ramasse comme le butin d'un corps (F, clic droit bref) : tout cela vient de
## butin_joueur.gd, dont ce script hérite ; seul change ce qu'il y a à prendre.
##
## Se pose dans une carte (scenes/objets_au_sol.tscn) : sans lui, rien ne se jette.
## La liste des objets au sol est dans la sauvegarde (Sauvegarde.au_sol), écrite
## avec le sac : un objet est dans l'un ou dans l'autre, jamais dans les deux. Sa
## clé y reste entière (rareté, niveau). La mort efface ce qui est au sol.
##
## Réglages (data/reglages.json) : jeter_distance, jeter_chute_max, jeter_attente_s.

const ObjetAuSol := preload("res://scripts/objet_au_sol.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Calques := preload("res://scripts/calques.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")

const POITRINE := Vector3(0.0, 1.0, 0.0)  # d'où l'objet part
## Directions essayées autour du regard, puis plus près du héros.
const ANGLES := [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]
const PARTS_DE_DISTANCE := [1.0, 0.6]
const ECART := 0.6         # entre deux objets au sol, si possible
const PENTE_MAX := 0.75    # hauteur de la normale : au-delà de 41°, ça glisserait
const RAYON_LIBRE := 0.25
const COULEUR_REFUS := Color(1.0, 0.5, 0.4)
const IMAGES_AVANT_RELECTURE := 3  # le décor et le héros sont alors en place

var _sauvegarde: Node
var _affichage: FournisseurJoueur
var _zone: Control
var _question: ConfirmationDialog
var _a_confirmer: Array = []  # case et clé de l'objet légendaire ou divin
var _dernier_sol = null  # Vector3 : là où le héros a marché au sec
var _a_montrer: Array = []  # relus dans la sauvegarde, pas encore posés
var _images := 0
var _f_a_servi := false


func _ready() -> void:
	add_to_group("objets_au_sol")
	_joueur = get_tree().get_first_node_in_group("joueur")
	_ciblage = _joueur.get_node_or_null("Ciblage")
	_donnees = get_node("/root/Joueur")
	_sauvegarde = get_node("/root/Sauvegarde")
	_affichage = FournisseurJoueur.new(_donnees)
	_donnees.personnage.pv_change.connect(_sur_pv_change)
	_a_montrer = _sauvegarde.au_sol.duplicate()
	_creer_zone()
	_question = ConfirmationDialog.new()
	_question.ok_button_text = "Jeter"
	_question.cancel_button_text = "Garder"
	_question.confirmed.connect(func() -> void: jeter(_a_confirmer[0], _a_confirmer[1]))
	add_child(_question)


## --- Jeter ------------------------------------------------------------------

# Sous toute l'interface, et seulement pendant un glissement : ce qui est lâché
# ici n'est tombé sur aucune fenêtre. Ailleurs, Godot refuse et rien ne bouge.
func _creer_zone() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 0
	add_child(calque)
	_zone = Control.new()
	_zone.name = "ZoneJeter"
	_zone.visible = false
	calque.add_child(_zone)
	_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zone.set_drag_forwarding(Callable(), _peut_jeter, _lacher)


func _notification(quoi: int) -> void:
	if _zone != null and quoi in [NOTIFICATION_DRAG_BEGIN, NOTIFICATION_DRAG_END]:
		_zone.visible = quoi == NOTIFICATION_DRAG_BEGIN


# Du sac seulement : ni du coffre personnel, ni de la barre d'objets.
func _peut_jeter(_point: Vector2, donnees: Variant) -> bool:
	return donnees is Dictionary and donnees.get("inventaire") == _donnees.inventaire \
		and _donnees.personnage.est_vivant()


func _lacher(_point: Vector2, donnees: Variant) -> void:
	var rang: int = donnees["rang"]
	var cle: String = donnees["cle"]
	var rarete: String = Catalogue.obtenir_objet(cle).get("rarete", "")
	if rarete != Butin.LEGENDAIRE and not Catalogue.rarete_a_part(rarete):
		jeter(rang, cle)
		return
	_a_confirmer = [rang, cle]
	var dite: String = Catalogue.obtenir_rarete(rarete)["nom"].to_lower()
	_question.title = "Jeter un objet " + dite
	_question.dialog_text = "Jeter %s ?\nCet objet est %s." % [_affichage.montrer_objet(cle)["nom"], dite]
	_question.popup_centered.call_deferred()  # le glissement se termine d'abord


## Jette toute la pile de cette case du sac. Renvoie false si elle y reste.
func jeter(rang: int, cle: String) -> bool:
	var sac: Inventaire = _donnees.inventaire
	var piles := sac.cases()
	# Bu, vendu ou déplacé entre-temps : il n'y a plus rien à jeter.
	if rang < 0 or rang >= piles.size() or piles[rang].get("cle") != cle \
			or not _donnees.personnage.est_vivant():
		return false
	var objet := Catalogue.obtenir_objet(cle)
	if objet.is_empty() or objet.get("type", "") == Inventaire.TYPE_QUETE:
		message("Un objet de quête ne se jette pas" if not objet.is_empty()
			else "Objet inconnu : il reste dans ton sac", COULEUR_REFUS)
		return false
	if _donnees.est_une_longue_vue(cle) and not MaitreDuJeu.oui() and not Outils.est_en_trop(cle, sac):
		message("Ta longue-vue ne se jette pas", COULEUR_REFUS)
		return false
	var nom: String = _affichage.montrer_objet(cle)["nom"]
	var point = ou_poser()
	if point == null:
		message("Pas d'endroit sûr où poser : %s" % nom, COULEUR_REFUS)
		return false
	var fiche := {"cle": cle, "quantite": piles[rang]["quantite"], "position": [point.x, point.y, point.z]}
	# Au sol d'abord : quand le sac prévient, l'objet existe déjà une fois, et une seule.
	_sauvegarde.au_sol.append(fiche)
	sac.vider_case(rang)
	_montrer(fiche).lancer(_joueur.global_position + POITRINE, Catalogue.reglage("jeter_attente_s"))
	var loin := _joueur.global_position.distance_to(point) > Catalogue.reglage("jeter_distance") * 2.0
	message("Jeté : " + nom + (" (posé là où tu as marché en dernier)" if loin else ""))
	get_node("/root/Sons").jouer("objet_jete")
	var debug := get_node("/root/Debug")
	debug.noter_objet("jeté", cle, fiche["quantite"], "en " + debug.lieu(point))
	JournalObjets.noter({cle: int(fiche["quantite"])}, "au sol", JournalObjets.JETE, point)
	_sauvegarde.demander_sauvegarde()
	return true


## Un objet trouvé tombe de [param depuis] (un corps, un coffre) près du héros, qui
## n'a plus qu'à le ramasser. Renvoie false s'il n'y a pas d'endroit sûr.
func laisser(cle: String, depuis: Vector3) -> bool:
	var point = ou_poser()
	if point == null:
		return false
	var fiche := {"cle": cle, "quantite": 1, "position": [point.x, point.y, point.z]}
	_sauvegarde.au_sol.append(fiche)
	_montrer(fiche).lancer(depuis, Catalogue.reglage("jeter_attente_s"))
	return true


## Le sol sûr où poser un objet : devant le héros, sinon autour de lui, sinon à
## ses pieds, sinon là où il a marché en dernier (en vol, au bord du vide ou dans
## l'eau). null s'il n'y en a aucun.
func ou_poser() -> Variant:
	var ici := _joueur.global_position
	var regard: Vector3 = _joueur.get_node("Knight").global_basis.z
	regard = Vector3(regard.x, 0.0, regard.z).normalized()
	var serre = null
	for part: float in PARTS_DE_DISTANCE:
		for angle: float in ANGLES:
			var point := ici + regard.rotated(Vector3.UP, angle) * Catalogue.reglage("jeter_distance") * part
			# Rien entre le héros et lui : jamais derrière un mur.
			if not _rayon(ici + POITRINE, point + POITRINE, Calques.OBSTACLES).is_empty():
				continue
			var sol = _sol_sur(point)
			if sol == null:
				continue
			if _objets().all(func(o: Node3D) -> bool: return o.global_position.distance_to(sol) >= ECART):
				return sol
			if serre == null:
				serre = sol
	if serre == null:
		serre = _sol_sur(ici)
	if serre == null and _dernier_sol != null:
		serre = _sol_sur(_dernier_sol)
	return serre


# Le sol sous ce point, ou null : trop bas, trop en pente, dans l'eau ou encombré.
func _sol_sur(point: Vector3) -> Variant:
	var touche := _rayon(point + POITRINE, point + Vector3.DOWN * Catalogue.reglage("jeter_chute_max"), Calques.DECOR)
	if touche.is_empty() or touche["collider"] is CharacterBody3D or touche["normal"].y < PENTE_MAX \
			or touche["position"].y < PlaceDeCombat.NIVEAU_EAU + 0.1:
		return null
	var boule := SphereShape3D.new()
	boule.radius = RAYON_LIBRE
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boule
	demande.transform.origin = touche["position"] + Vector3.UP * (RAYON_LIBRE + 0.12)
	demande.collision_mask = Calques.OBSTACLES
	demande.exclude = [_joueur.get_rid()]
	var libre := _joueur.get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty()
	return touche["position"] if libre else null


func _rayon(de: Vector3, a: Vector3, masque: int) -> Dictionary:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(de, a, masque, [_joueur.get_rid()]))


func _physics_process(_delta: float) -> void:
	_images += 1
	# Un objet attend d'être reposé près du héros : son sol se cherche tout de suite.
	var presse := _dernier_sol == null and not _a_montrer.is_empty()
	if _joueur.is_on_floor() and (_images % 10 == 0 or presse):
		var sol = _sol_sur(_joueur.global_position)
		if sol != null:
			_dernier_sol = sol
	if _images >= IMAGES_AVANT_RELECTURE and not _a_montrer.is_empty():
		_a_montrer = _a_montrer.filter(func(fiche: Dictionary) -> bool: return not _reposer(fiche))


# Un objet relu retrouve sa place. Si le sol n'y est plus (carte changée, île pas
# encore sortie), il se pose près du héros. Renvoie false tant que c'est impossible.
func _reposer(fiche: Dictionary) -> bool:
	# Absent du catalogue : il reste dans la sauvegarde, sans se montrer.
	if Catalogue.obtenir_objet(fiche["cle"]).is_empty():
		return true
	var p: Array = fiche["position"]
	var sol = _sol_sur(Vector3(p[0], p[1], p[2]))
	if sol == null:
		if _dernier_sol == null:
			return false
		sol = ou_poser()
		if sol == null:
			return false
		var debug := get_node("/root/Debug")
		debug.noter_objet("reposé", fiche["cle"], fiche["quantite"], "plus de sol là où il était, %s ; près du héros, %s" % [
			debug.lieu(Vector3(p[0], p[1], p[2])), debug.lieu(sol)])
	fiche["position"] = [sol.x, sol.y, sol.z]
	_montrer(fiche).poser()
	return true


func _montrer(fiche: Dictionary) -> ObjetAuSol:
	var objet := ObjetAuSol.new(fiche, _affichage.montrer_objet(fiche["cle"]))
	add_child(objet)
	var p: Array = fiche["position"]
	objet.global_position = Vector3(p[0], p[1], p[2])
	return objet


# La mort efface ce qui est au sol, même si on l'y a mis juste avant.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_question.hide()
	_a_montrer.clear()
	for fiche: Dictionary in _sauvegarde.au_sol:
		get_node("/root/Debug").noter_objet("perdu", fiche["cle"], fiche["quantite"], "resté au sol")
	_sauvegarde.au_sol.clear()
	for objet in _objets():
		objet.free()


## --- Ramasser (le reste vient de butin_joueur.gd) ---------------------------

func _objets() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is ObjetAuSol)


func _corps_marques() -> Array:
	return _objets().filter(func(o: ObjetAuSol) -> bool: return o.pret)


func message(texte: String, couleur := Color.WHITE) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, couleur)


func _shortcut_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		return
	var proches := _corps_marques().filter(a_portee)
	for objet in proches:
		fouiller(objet)
	_f_a_servi = not proches.is_empty()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# F a déjà servi ci-dessus ; reste le clic droit.
func _unhandled_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		super(evenement)


## Reprend l'objet, avec sa clé entière. Renvoie false s'il reste au sol.
func fouiller(objet: Node3D) -> bool:
	if not _donnees.personnage.est_vivant():
		return false
	if not a_portee(objet):
		message("Trop loin pour ramasser")
		return false
	var fiche: Dictionary = objet.fiche
	var apparence := _affichage.montrer_objet(fiche["cle"])
	if not _donnees.inventaire.peut_recevoir(fiche["cle"], fiche["quantite"]):
		message("Sac plein : %s reste au sol" % apparence["nom"], COULEUR_REFUS)
		return false
	var debug := get_node("/root/Debug")
	var ou: String = debug.lieu(objet.global_position)
	_sauvegarde.au_sol.erase(fiche)
	remove_child(objet)
	objet.queue_free()
	_donnees.inventaire.ramasser(fiche["cle"], fiche["quantite"])
	debug.noter_objet("ramassé", fiche["cle"], fiche["quantite"], "au sol en " + ou)
	JournalObjets.noter({fiche["cle"]: int(fiche["quantite"])}, "repris au sol")
	message("Ramassé : %s" % apparence["nom"], Color(apparence["couleur"]))
	get_node("/root/Sons").jouer("butin")
	_sauvegarde.demander_sauvegarde()
	return true
