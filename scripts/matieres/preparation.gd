extends RefCounted
## =============================================================================
## preparation.gd — Les matières du jeu, fabriquées d'avance derrière l'écran de chargement
## =============================================================================
## Avec gl_compatibility, Godot fabrique le programme d'une matière à son premier dessin, et tout le jeu l'attend : une
## seconde environ sur une vieille carte, des dizaines de fois dans une première partie. Godot n'a pas de précompilation
## avec ce rendu ; sa documentation demande de montrer les matières pendant le chargement. C'est ce qui se fait ici, même
## pour ce qui n'existe pas encore (sorts, boss, autres mondes) : la liste (data/matieres_a_preparer.json, écrite par
## outils/fluidite/relever_matieres.gd) dit les interrupteurs de chaque matière, sans ses images.
##
## Chacune est dessinée une fois sur un petit carré, dans une vue à part de 32 pixels : ni la caméra, ni les lampes, ni le
## monde du joueur n'y touchent. Un carré par image tant que Godot fabrique : la barre avance, la fenêtre répond.
## Godot garde le résultat sur le disque : c'est long au premier lancement seulement (et après un changement de pilote
## graphique). Le temps est compté ; ce qui n'a pas pu se faire se fera au lancement suivant, dans l'ordre d'une partie.
## Au journal : « matieres ». Ce qui se fabrique encore en jeu s'y compte aussi (matieres_en_jeu.gd).

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")
const Ambiance := preload("res://scripts/matieres/ambiance_matiere.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const LISTE := "res://scripts/bdd/data/matieres_a_preparer.json"
const AU_PLUS := 32           # carrés par image quand Godot a tout en réserve ; un seul quand il fabrique
const PAR_RANG := 8
const VITE_MS := 40.0
const LENT_MS := 100.0
const DEVANT_M := 1.0
const NOM := "PreparationDesMatieres"

## Le temps que le joueur attend au plus : pour fabriquer, puis pour reprendre ce que Godot a déjà en réserve.
static var fabriquer_ms := 60000
static var reprendre_ms := 10000
## Ce qui est fait, pour cette carte graphique et cette version de Godot. Un test met le sien.
static var chemin_fait := "user://matieres_preparees.cfg"
static var chemin_liste := LISTE
## La mesure de l'avant et de l'après l'éteint (mesure_fluidite.gd).
static var eteinte := false

static var _gardees := {}  # fiche -> sa matière : tant qu'elle vit, son programme reste dans la carte graphique
static var _dessines := {} # programmes dessinés depuis le lancement : la carte rouverte ne les refait pas


## [param dire] : appelée avec (texte, part de 0 à 1). Renvoie {"faits", "repris", "restent", "ms", "pire_ms"}.
static func preparer(arbre: SceneTree, dire := Callable()) -> Dictionary:
	var debut := Time.get_ticks_msec()
	var bilan := {"faits": 0, "repris": 0, "restent": 0, "ms": 0, "pire_ms": 0}
	var journal := arbre.root.get_node("Debug")
	if eteinte:
		journal.noter("matieres", "préparation éteinte : tout se fabriquera en jeu")
		return bilan
	var liste := lire()
	if liste.is_empty():
		journal.noter("matieres", "pas de liste à préparer")
		return bilan
	var faites := _lire_ce_qui_est_fait()
	var premiere_fois := faites.is_empty()
	var neufs := []
	var connus := []
	for o: Array in liste["ordre"]:
		var programme := _programme(liste, o)
		if not _dessines.has(programme):
			(connus if faites.has(programme) else neufs).append([programme, o])
	var vue := _vue()
	arbre.root.add_child(vue)
	var mots := "matieres_premiere_fois" if premiere_fois else "matieres"
	var cours := {"liste": liste, "vue": vue, "dire": dire, "mots": mots, "faites": faites, "pire": 0.0, "images": 0}
	bilan["faits"] = await _dessiner(arbre, neufs, fabriquer_ms, cours)
	_retenir(faites)
	bilan["repris"] = await _dessiner(arbre, connus, reprendre_ms, cours)
	if is_instance_valid(vue):
		vue.queue_free()
	bilan["restent"] = neufs.size() - int(bilan["faits"])
	bilan["ms"] = Time.get_ticks_msec() - debut
	bilan["pire_ms"] = roundi(cours["pire"])
	journal.noter("matieres", "préparées d'avance%s : %d fabriquées sur %d, %d reprises de la réserve sur %d, %d restent pour le lancement suivant ; %d ms, %d images, la pire %d ms" % [
		" (premier lancement)" if premiere_fois else "", bilan["faits"], neufs.size(), bilan["repris"], connus.size(), bilan["restent"],
		bilan["ms"], cours["images"], bilan["pire_ms"]])
	return bilan


static func lire() -> Dictionary:
	if not FileAccess.file_exists(chemin_liste):
		return {}
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin_liste))
	return lu if lu is Dictionary and lu.get("ordre") is Array else {}


# Ce qui distingue un programme d'un autre. Le texte d'une matière à nous compte : changé, le programme est à refaire.
static func _programme(liste: Dictionary, o: Array) -> String:
	var fiche: Dictionary = liste["fiches"][int(o[0])]
	var cle := Fiche.cle(fiche)
	if fiche.has("s"):
		cle += FileAccess.get_md5(fiche["s"]) if FileAccess.file_exists(fiche["s"]) else ""
	return "%s %s %s" % [(cle + JSON.stringify(liste["ambiances"][int(o[1])], "", true)).md5_text(), o[2], int(o[3])]


# Par paquets de la même ambiance et des mêmes lampes, sans dépasser [param limite_ms] : on n'en commence plus un quand
# le plus long déjà vu ferait déborder. Renvoie combien sont dessinés, dans l'ordre.
static func _dessiner(arbre: SceneTree, a_faire: Array, limite_ms: int, cours: Dictionary) -> int:
	var debut := Time.get_ticks_msec()
	var par_image := 1
	var fait := 0
	var pire := 0.0
	while fait < a_faire.size() and is_instance_valid(cours["vue"]):
		var ecoule := float(Time.get_ticks_msec() - debut)
		if ecoule + pire > limite_ms:
			break
		if cours["dire"].is_valid():
			cours["dire"].call(Mots.dire(cours["mots"], [fait + 1, a_faire.size()]), clampf(maxf(float(fait) / a_faire.size(), ecoule / limite_ms), 0.0, 1.0))
		var genre: Array = a_faire[fait][1]
		var carres: Array[Node] = []
		var pris := 0
		_eclairer(cours, int(genre[1]), str(genre[2]))
		while pris < par_image and fait + pris < a_faire.size():
			var o: Array = a_faire[fait + pris][1]
			if o[1] != genre[1] or o[2] != genre[2]:
				break
			var carre := _carre(cours["liste"]["fiches"][int(o[0])], int(o[3]) == 1)
			if carre != null:
				cours["vue"].add_child(carre)
				@warning_ignore("integer_division")
				carre.position = Vector3(0.1 * (pris % PAR_RANG) - 0.35, 0.1 * (pris / PAR_RANG) - 0.15, -DEVANT_M)
				carres.append(carre)
			pris += 1
		var avant := Time.get_ticks_usec()
		await arbre.process_frame  # dessinés
		var ms := (Time.get_ticks_usec() - avant) / 1000.0
		for carre in carres:
			if is_instance_valid(carre):
				carre.free()
		for i in pris:
			_dessines[a_faire[fait + i][0]] = true
			cours["faites"][a_faire[fait + i][0]] = true
		fait += pris
		pire = maxf(pire, ms)
		cours["images"] += 1
		cours["pire"] = maxf(cours["pire"], ms)
		par_image = mini(par_image * 2, AU_PLUS) if ms < VITE_MS else maxi(par_image / 2, 1) if ms > LENT_MS else par_image
	return fait


# Une matière par fiche, gardée en vie : sinon Godot jette le programme avec elle.
static func _carre(fiche: Dictionary, en_nombre: bool) -> GeometryInstance3D:
	var carre := Fiche.carre(fiche, en_nombre)
	if carre != null and carre.material_override != null:
		var cle := Fiche.cle(fiche)
		if _gardees.has(cle):
			carre.material_override = _gardees[cle]
		else:
			_gardees[cle] = carre.material_override
	return carre


static func _vue() -> SubViewport:
	var vue := SubViewport.new()
	vue.name = NOM
	vue.size = Vector2i(32, 32)
	vue.own_world_3d = true
	vue.positional_shadow_atlas_size = 256  # sans elle, une lampe à ombre compte comme sans ombre
	vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vue.process_mode = Node.PROCESS_MODE_ALWAYS
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 75.0
	vue.add_child(camera)
	camera.current = true
	var lampes := Ambiance.lampes_du_coin()
	for lettre: String in lampes:
		lampes[lettre].name = "Lampe_" + lettre + ("o" if lettre == lettre.to_upper() else "")
		vue.add_child(lampes[lettre])
	vue.set_meta("lampes", lampes)
	return vue


# L'ambiance et les lampes d'un paquet ; rien ne change si c'étaient déjà celles-là.
static func _eclairer(cours: Dictionary, ambiance: int, lampes: String) -> void:
	var vue: SubViewport = cours["vue"]
	if cours.get("ambiance", -1) != ambiance:
		cours["ambiance"] = ambiance
		for soleil in vue.find_children("*", "DirectionalLight3D", false, false):
			soleil.free()
		var voulue: Dictionary = cours["liste"]["ambiances"][ambiance]
		vue.get_node("Camera").environment = Ambiance.environnement(voulue)
		for soleil in Ambiance.soleils(voulue):
			vue.add_child(soleil)
	var coin: Dictionary = vue.get_meta("lampes")
	for lettre: String in coin:
		coin[lettre].visible = lettre in lampes


# Un pilote ou un Godot changé refait tout.
static func _machine() -> String:
	return "%s, %s, Godot %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), Engine.get_version_info()["string"]]


static func _lire_ce_qui_est_fait() -> Dictionary:
	var fichier := ConfigFile.new()
	if fichier.load(chemin_fait) != OK:
		return {}
	var lu = fichier.get_value("matieres", _machine(), {})
	return lu if lu is Dictionary else {}


static func _retenir(faites: Dictionary) -> void:
	var fichier := ConfigFile.new()
	fichier.set_value("matieres", _machine(), faites)
	fichier.save(chemin_fait)
