extends SceneTree
## =============================================================================
## test_longue_vue_siege.gd — La longue-vue au grand siège : la nuit s'arrête, puis repart au même point
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_longue_vue_siege.gd
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _clic_droit(enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = enfonce
	Input.parse_input_event(clic)
	Input.flush_buffered_events()


# Tout ce qui avance pendant la nuit.
func _etat(nuit: Node3D) -> Dictionary:
	return {"heure": nuit.heure, "armée": nuit.armee.front, "pas de l'armée": nuit.armee.horloge(), "pluie": nuit.ciel._horloge,
		"échelle": nuit.postes[1]._temps, "angle de l'échelle": nuit.postes[1]._angle, "bélier": nuit.belier._z, "coup de bélier": nuit.belier._temps,
		"ennemis": nuit.vivants().map(func(e: Node3D) -> Vector3: return e.global_position)}


func _differences(a: Dictionary, b: Dictionary) -> Array:
	return a.keys().filter(func(quoi: String) -> bool: return a[quoi] != b[quoi])


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 60 * 60:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	await _images(120)
	var nuit: Node3D = current_scene.nuit
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var donnees: Node = root.get_node("Joueur")
	_verifier(donnees.inventaire.compter("longue_vue") == 1, "elle est dans le sac dès le départ")
	var vue: CanvasLayer = current_scene.get_node_or_null("LongueVue")
	var vol: Node = heros.get_node_or_null("VolMJ")
	if vue == null or vol == null:
		_verifier(false, "la longue-vue est posée sur la carte")
		quit(1)
		return
	donnees.equiper("longue_vue", "longue_vue")
	donnees.tenir_la_longue_vue(true)
	await _images(3)
	_verifier(vol.tenue, "à sa place, puis prise en main")

	print("-- Viser arrête la nuit --")
	nuit._passer(nuit.Acte.BELIER)
	nuit.heure = 241.0
	nuit._attente_echelle = 100000.0
	nuit.armee.avancer(46.0, 60.0)
	nuit.postes[1].dresser(4)
	await _images(60 * 16)
	_verifier(not nuit.vivants().is_empty() and nuit.belier.la(), "l'assaut est en cours : %d ennemi(s), bélier en route" % nuit.vivants().size())
	_clic_droit(true)
	vue.ouvrir()
	await _images(2)
	_verifier(vue.est_ouverte() and paused, "la visée est ouverte, le jeu en pause")
	var avant := _etat(nuit)
	await _images(60 * 5)
	var restes := _differences(avant, _etat(nuit))
	_verifier(vue.est_ouverte() and restes.is_empty(), "cinq secondes à regarder : rien n'a bougé %s" % [restes])
	vue.zoomer(200.0)
	var grossi: float = pow(vue.reglages["pas_zoom"], vue._cran)
	_verifier(grossi <= 8.01 and grossi > 4.0, "elle grossit %.1f fois au plus : les soldats du fond restent des silhouettes" % grossi)
	vue.zoomer(-200.0)
	await _images(3)
	_verifier(vue.camera.global_position.distance_to(heros.global_position) < 200.0, "et recule sans perdre la forteresse de vue (%.0f m)" % vue.camera.global_position.distance_to(heros.global_position))
	_clic_droit(false)
	vue.fermer()
	_verifier(not paused and nuit.heure == avant["heure"], "refermée : la nuit reprend à la même seconde (%.2f)" % nuit.heure)
	await _images(60)
	_verifier(absf(nuit.heure - avant["heure"] - 1.0) < 0.1 and nuit.en_cours(), "une seconde plus tard, il s'est passé une seconde")

	print("-- Voler --")
	vol.allumer()
	await physics_frame
	_verifier(vol.actif(), "elle fait voler")
	for ou: Vector3 in [Vector3(0, 200, -300), Vector3(300, 5, 20), Vector3(-300, 10, 400)]:
		heros.global_position = ou
		for i in 3:
			await physics_frame
		var ici := heros.global_position
		_verifier(absf(ici.x) <= 46.01 and ici.y <= 32.01 and ici.z >= -14.01 and ici.z <= 118.01, "on reste sur la carte : de %s à %s" % [ou, ici.round()])
	heros.global_position = Vector3(0, 12, 24)
	vol.eteindre()
	for i in 60 * 6:
		await physics_frame
	_verifier(not vol.actif() and heros.is_on_floor() and donnees.personnage.est_vivant(), "rangée, il retombe debout dans la cour (%s)" % heros.global_position.round())
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
