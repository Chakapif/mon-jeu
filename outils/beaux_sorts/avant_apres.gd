extends SceneTree
## Une planche par effet, pour comparer l'avant et l'après au même cadrage, dans la vraie
## carte d'essai : trois lignes (jour de près, jour à distance de jeu, nuit à distance de jeu),
## cinq instants par ligne. « Nuit » : la lumière de la carte baissée pour la photo seulement.
## Il faut un écran (réel ou virtuel) : outils/beaux_sorts/avant_apres.sh le trouve.
##   godot --path . --fixed-fps 60 --resolution 1280x720 --audio-driver Dummy \
##         -s res://outils/beaux_sorts/avant_apres.gd -- <dossier> explosion,foudre
## Effets connus : explosion, explosion_ennemie, foudre, niveau, bouclier, meteores.

const Signes := preload("res://scripts/signes/signes.gd")
const LIEU := Vector3(-96, 0, -48)  # une plaine dégagée (photos.gd)
const DEVANT := Vector3(0, 0, -8)   # là où tombe l'effet, devant le héros
const CASE := Vector2i(480, 270)
## Images (à 60 par seconde) après le départ de l'effet.
const INSTANTS := {
	"explosion": [3, 10, 20, 45, 200],
	"explosion_ennemie": [3, 10, 20, 45, 200],
	"foudre": [1, 4, 10, 30, 150],
	"niveau": [10, 30, 55, 80, 100],
	"bouclier": [4, 15, 40, 120, 132],  # l'avant-dernière : un coup vient de porter ; la dernière : il vient de finir
	"meteores": [2, 30, 90, 200, 260],  # la dernière : il s'éteint
}
## L'image où l'effet finit, pour ceux qu'on arrête soi-même.
const ARRET := {"bouclier": 121, "meteores": 201}
## Combien d'images attendre après la dernière photo : rien ne doit rester.
const FIN := {"explosion": 260, "explosion_ennemie": 260, "foudre": 160, "niveau": 30, "bouclier": 60, "meteores": 200}

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _dossier := ""
var _ici := LIEU
var _soleils := {}
var _ambiances := {}
var _cercle: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := OS.get_cmdline_user_args()
	_dossier = demandes[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	var effets := String(demandes[1]).split(",") if demandes.size() > 1 else PackedStringArray(["explosion"])
	root.disable_3d = true
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "meteores_boss", "terminal", "dragonnets"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	_carte = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	_joueur = _carte.get_node("Player")
	await _attendre(30)
	_preparer()
	await _attendre(30)
	print("PRET, beaux_sorts : ", get_first_node_in_group("beaux_sorts") != null)
	for demande: String in effets:
		var effet := demande.get_slice("@", 0)
		if effet == "meteores":
			_taille_du_feu(demande.get_slice("@", 1) if "@" in demande else "")
		if effet == "bouclier":
			_version_du_bouclier(demande.get_slice("@", 1) if "@" in demande else "")
		if not INSTANTS.has(effet):
			print("[ECHEC] effet inconnu : ", effet)
			continue
		var lignes := []
		for ligne in ["jour_pres", "jour_loin", "nuit_loin"]:
			_lumiere(ligne.begins_with("nuit"))
			_cadrer(effet, ligne)
			await _attendre(10)
			lignes.append(await _jouer(effet, ligne, demande))
		_reunir(demande, lignes)
	print("PHOTOS FINIES")
	quit()


func _preparer() -> void:
	for e in get_nodes_in_group("ennemis") + get_nodes_in_group("boss"):
		if is_instance_valid(e):
			e.free()
	# Un dragon passait devant la moitié des images.
	for n in _carte.find_children("*", "Node3D", true, false):
		if is_instance_valid(n) and "dragon" in n.scene_file_path:
			n.free()
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	if _carte.has_node("BulleEnnemis"):
		_carte.get_node("BulleEnnemis").set_physics_process(false)
	_ici = _sol(LIEU)
	_joueur.global_position = _ici
	_joueur.velocity = Vector3.ZERO
	_joueur.look_at(_ici + DEVANT + Vector3(0, 0.0001, 0))
	_joueur.reset_physics_interpolation()
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_carte.add_child(_cam)
	_cam.make_current()
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for soleil: DirectionalLight3D in _carte.find_children("*", "DirectionalLight3D", true, false):
		_soleils[soleil] = [soleil.light_energy, soleil.light_color]
	for air: WorldEnvironment in _carte.find_children("*", "WorldEnvironment", true, false):
		_ambiances[air] = [air.environment.ambient_light_energy, air.environment.background_energy_multiplier]


# La carte d'essai garde la même heure : la nuit ne vaut que pour la photo.
func _lumiere(nuit: bool) -> void:
	for soleil: DirectionalLight3D in _soleils:
		soleil.light_energy = _soleils[soleil][0] * (0.08 if nuit else 1.0)
		soleil.light_color = _soleils[soleil][1].lerp(Color(0.55, 0.65, 1.0), 0.7 if nuit else 0.0)
	for air: WorldEnvironment in _ambiances:
		air.environment.ambient_light_energy = _ambiances[air][0] * (0.18 if nuit else 1.0)
		air.environment.background_energy_multiplier = _ambiances[air][1] * (0.15 if nuit else 1.0)


func _cadrer(effet: String, ligne: String) -> void:
	var sur_lui := effet in ["niveau", "bouclier"]
	var but := _ici + (Vector3(0, 1.1, 0) if sur_lui else DEVANT + Vector3(0, 0.6, 0))
	if ligne.ends_with("pres"):
		var oeil := but + (Vector3(1.6, 0.6, 3.2) if sur_lui else Vector3(2.6, 1.6, 4.6))
		if effet == "meteores":
			oeil = but + Vector3(5.0, 4.5, 9.5)
		_cam.fov = 50.0
		_cam.look_at_from_position(oeil, but)
	else:
		# Derrière le héros, comme la caméra du jeu.
		_cam.fov = 70.0
		_cam.look_at_from_position(_ici + Vector3(0.0, 3.4, 5.2), _ici + Vector3(0, 1.0, -4.0))


# « meteores@G » : la taille de feu G (sorts_heros.json, « meteores », « tailles »), pour la photo.
var _meteores_du_jeu := {}
func _taille_du_feu(nom: String) -> void:
	var r: Dictionary = _effets_heros().sorts["meteores"]
	if _meteores_du_jeu.is_empty():
		_meteores_du_jeu = r.duplicate(true)
	r.merge(_meteores_du_jeu, true)
	if nom != "":
		r.merge(_meteores_du_jeu["tailles"][nom], true)
	print("feu du cercle « %s » : flamme_m %s" % [nom, r["flamme_m"]])


# « bouclier@N » : la version N (sorts_heros.json, « bouclier », « versions »), pour la photo.
var _bouclier_du_jeu := {}
func _version_du_bouclier(nom: String) -> void:
	var r: Dictionary = _effets_heros().sorts["bouclier"]
	if _bouclier_du_jeu.is_empty():
		_bouclier_du_jeu = r.duplicate(true)
	r.merge(_bouclier_du_jeu, true)
	if nom != "":
		r.merge(_bouclier_du_jeu["versions"][nom], true)
	print("bouclier « %s »" % nom)


func _jouer(effet: String, ligne: String, demande := "") -> Array:
	var beaux := get_first_node_in_group("beaux_sorts")
	var centre := _sol(_ici + DEVANT)
	match effet:
		"explosion":
			beaux.exploser(_carte, centre + Vector3.UP * 0.4, 2.5, "joueur")
		"explosion_ennemie":
			beaux.exploser(_carte, centre + Vector3.UP * 0.4, 2.5, "ennemi")
		"foudre":
			beaux.frapper(_carte, _ici + Vector3(0.3, 1.5, -0.4), centre, "joueur")
		"niveau":
			var scene := Signes.scene_de_niveau(self, preload("res://scenes/effets/montee_niveau.tscn"))
			print("niveau : ", scene.resource_path)
			_joueur.add_child(scene.instantiate())
		"bouclier":
			_sorts_talents().bulle_levee.emit()
		"meteores":
			_cercle = _effets_heros().cercler_de_feu(_carte, centre, 7.0)
	var noms := []
	var deja := 0
	for i in INSTANTS[effet].size():
		var image: int = INSTANTS[effet][i]
		if COUP.has(effet) and image >= COUP[effet] and deja < COUP[effet]:
			await _attendre(COUP[effet] - deja)
			deja = COUP[effet]
			_sorts_talents().bulle_touchee.emit()
		if ARRET.has(effet) and image >= ARRET[effet] and deja < ARRET[effet]:
			await _attendre(ARRET[effet] - deja)
			deja = ARRET[effet]
			_arreter(effet)
		await _attendre(image - deja)
		deja = image
		var nom := "%s_%s_%d" % [demande if demande != "" else effet, ligne, i + 1]
		await _photo(nom)
		noms.append(nom)
	await _attendre(FIN[effet])
	var restes := 0
	for n in _carte.get_children():
		if String(n.name).begins_with("Bel") or n.name == &"BouclierMagique" or (n == _cercle and n.is_inside_tree()):
			restes += 1
	print("%s %s : %d effet(s) encore là après la fin" % [effet, ligne, restes])
	return noms


## L'image où un coup frappe l'effet, pour ceux qui encaissent.
const COUP := {"bouclier": 110}


func _arreter(effet: String) -> void:
	if effet == "bouclier":
		_sorts_talents().bulle_finie.emit(false)
	elif effet == "meteores":
		_effets_heros().eteindre_le_cercle(_cercle)


func _sorts_talents() -> Node:
	for n in _joueur.find_children("*", "", true, false):
		if n.has_signal("bulle_levee"):
			return n
	print("[ECHEC] pas de sorts de talents sur le héros (système arbre_talents ?)")
	return null


func _effets_heros() -> Node:
	return preload("res://scripts/sorts_heros/effets_sorts_heros.gd").de(_carte)


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3.UP * 30, lieu + Vector3.DOWN * 40, 1, [_joueur.get_rid()])
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _photo(nom: String) -> void:
	root.disable_3d = false
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dossier.path_join(nom + ".png"))
	root.disable_3d = true
	print("PHOTO ", nom)


# Une planche par effet : une ligne par lumière, un instant par colonne.
func _reunir(effet: String, lignes: Array) -> void:
	var planche := Image.create_empty(CASE.x * 5, CASE.y * lignes.size(), false, Image.FORMAT_RGB8)
	for l in lignes.size():
		for c in lignes[l].size():
			var case := Image.load_from_file(_dossier.path_join(lignes[l][c] + ".png"))
			if case == null:
				print("[ECHEC] photo absente : ", lignes[l][c])
				continue
			case.convert(Image.FORMAT_RGB8)
			case.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
			planche.blit_rect(case, Rect2i(Vector2i.ZERO, CASE), Vector2i(c * CASE.x, l * CASE.y))
	planche.save_jpg(_dossier.path_join("planche-%s.jpg" % effet), 0.88)
	print("PLANCHE ", effet)
