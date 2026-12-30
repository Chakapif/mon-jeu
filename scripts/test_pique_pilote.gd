extends "res://scripts/test_planeur.gd"
## =============================================================================
## test_pique_pilote.gd — Le piqué refait comme un joueur (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pique_pilote.gd
## Grand tremplin du départ, aucune touche du clavier : le regard baissé par la vraie
## entrée de la souris (boutons et mouvements envoyés à Input), comme un joueur.
## Chaque façon de tenir la souris est essayée.

const NOM_DU_TREMPLIN := "grand tremplin près du départ"
const PIXELS_PAR_PAS := 12.0

var _tremplin: Area3D


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	await _ouvrir("essai")
	for t in get_nodes_in_group("tremplin"):
		if t.nom == NOM_DU_TREMPLIN:
			_tremplin = t
	_verifier(_tremplin != null and _vol._vif != null, "carte d'essai : le grand tremplin et le pilotage au regard")
	for boutons in [[MOUSE_BUTTON_RIGHT], [MOUSE_BUTTON_LEFT], [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]]:
		await _voler_a_la_souris(boutons, 45.0)
	var fichier: String = _journal._chemin_fichier
	print("\n-- Journal du vol --")
	for ligne in FileAccess.get_file_as_string(fichier).split("\n", false):
		if "[vol]" in ligne or "[tremplin]" in ligne:
			print("  ", ligne)
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _nom(boutons: Array) -> String:
	return " et ".join(boutons.map(func(b: int) -> String: return "clic gauche" if b == MOUSE_BUTTON_LEFT else "clic droit"))


func _souris(bouton: int, appuye: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = appuye
	clic.position = root.get_final_transform() * Vector2(640, 300)
	Input.parse_input_event(clic)
	await process_frame


# Le regard descend de [param degres] : la souris glisse vers le bas, pas à pas.
func _glisser_vers_le_bas(degres: float) -> void:
	var rig = _joueur.camera_rig
	var pixels := deg_to_rad(degres) / rig.sensibilite + Catalogue.reglage("souris_seuil_rotation_px")
	while pixels > 0.0:
		var pas := minf(pixels, PIXELS_PAR_PAS)
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * Vector2(640, 300)
		mouvement.relative = root.get_final_transform().basis_xform(Vector2(0.0, pas))
		Input.parse_input_event(mouvement)
		pixels -= pas
		await process_frame


func _etat() -> String:
	var vif = _vol._vif
	return "regard %.0f° (lu par le vol %.0f°), demande %.2f, %.1f m/s vers le bas, %.1f m/s en avant, jauge %.0f %%, hauteur %.1f m" % [
		rad_to_deg(_joueur.camera_rig.pitch_pivot.rotation.x), vif._regard, vif.demande("zone_planeur"),
		-_joueur.velocity.y, Vector2(_joueur.velocity.x, _joueur.velocity.z).length(), _vol.jauge() * 100.0,
		_joueur.global_position.y]


## Grand tremplin, puis le regard [param degres] plus bas que la vue de départ avec
## [param boutons] tenus, deux secondes ; puis relâché, jusqu'au sol.
func _voler_a_la_souris(boutons: Array, degres: float) -> void:
	print("\n-- Grand tremplin, regard baissé au %s --" % _nom(boutons))
	_vol.arreter()
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	_joueur.global_position = _tremplin.global_position + Vector3(0.0, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	_verifier(await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.PLANE, 8.0), "décollé, monté, il plane")
	var haut := _joueur.global_position.y
	await _images(30)
	print("  au départ : ", _etat())
	var vitesse_avant := _joueur.velocity.length()
	for b in boutons:
		await _souris(b, true)
	await _glisser_vers_le_bas(degres)
	print("  regard baissé : ", _etat())
	var plus_vite := 0.0
	for i in 120:
		await physics_frame
		plus_vite = maxf(plus_vite, _joueur.velocity.length())
		if i % 30 == 29:
			print("  %.1f s : %s" % [(i + 1) / 60.0, _etat()])
	_verifier(plus_vite >= 2.0 * vitesse_avant and _vol.jauge() > 0.3,
		"%s : en 2 s, la vitesse passe de %.0f à %.0f m/s, jauge à %.0f %%" % [
		_nom(boutons), vitesse_avant, plus_vite, _vol.jauge() * 100.0])
	for b in boutons:
		await _souris(b, false)
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.SOL, 30.0)
	print("  posé : %.1f m sous le haut du saut" % (haut - _joueur.global_position.y))
	await _images(60)
