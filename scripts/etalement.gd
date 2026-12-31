extends RefCounted
## =============================================================================
## etalement.gd — Les premières images de la carte, étalées : un gros travail par image
## =============================================================================
## Plusieurs systèmes attendent deux images de physique (le sol a alors sa collision), puis posent
## d'un coup ce qu'ils ont : éléphants, lieux, village... Tous tombaient dans la même image, qui
## gelait plusieurs secondes. Chacun demande ici son tour : un seul par image, derrière l'écran de
## chargement, qui attend qu'il n'en reste plus (prechauffage.gd).
##     await Etalement.son_tour(self, "éléphants")   # à la place de deux « await physics_frame »
##     if not is_inside_tree(): return
## Sans fenêtre (tests, --headless), rien ne change : deux images de physique, et c'est tout.
## Au journal (« ouverture ») : qui passe, à quelle image, et ce qu'a pris le tour d'avant.

## L'image (Engine.get_process_frames) du dernier tour donné.
static var _image_donnee := -1
static var _dernier := ""
static var _depuis := 0
static var _en_attente := 0
static var _distribue := 0
static var _servi := 0
## Pour un test sans fenêtre.
static var meme_sans_fenetre := false


static func actif() -> bool:
	return DisplayServer.get_name() != "headless" or meme_sans_fenetre


## Attend [param physiques] images de physique, puis son tour : dans l'ordre d'arrivée, une image où
## personne d'autre n'a eu le sien.
static func son_tour(qui: Node, nom: String, physiques := 2) -> void:
	var arbre := qui.get_tree()
	_en_attente += 1
	for i in physiques:
		await arbre.physics_frame
	if not actif():
		_en_attente -= 1
		return
	# Chacun dans l'ordre où il est arrivé : un lieu avant ce qui se pose dedans.
	var ticket := _distribue
	_distribue += 1
	while ticket != _servi or Engine.get_process_frames() == _image_donnee:
		await arbre.physics_frame
	_servi += 1
	_en_attente -= 1
	var maintenant := Time.get_ticks_msec()
	var journal := arbre.root.get_node_or_null("Debug")
	if journal != null:
		var avant := "" if _dernier == "" else ", %s avait pris son image il y a %d ms" % [_dernier, maintenant - _depuis]
		journal.noter("ouverture", "étalement : %s à l'image %d, %d en attente%s" % [
			nom, Engine.get_process_frames(), _en_attente, avant])
	_image_donnee = Engine.get_process_frames()
	_dernier = nom
	_depuis = maintenant


## Combien attendent encore leur tour : l'écran de chargement reste tant qu'il y en a.
static func en_attente() -> int:
	return _en_attente
