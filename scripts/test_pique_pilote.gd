extends "res://scripts/test_planeur.gd"
## =============================================================================
## test_pique_pilote.gd — Le piqué du planeur, refait comme un joueur (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pique_pilote.gd
## Aucune commande de test : la souris passe par Input (boutons et mouvements), les
## touches par les actions, et l'on part des vrais tremplins et du vrai canon.
##   1. le vol du joueur : grand tremplin, regard baissé à la souris, sans touche ;
##   2. en plein ciel : regard à 45° vers le bas pendant 2 s, puis X tenu 2 s ;
##   3. partout où l'on plane : chaque tremplin ordinaire de la carte, et le canon.

const NOM_DU_TREMPLIN := "grand tremplin près du départ"
const PIXELS_PAR_PAS := 40.0  # un geste vif : 350 pixels en moins d'un dixième de seconde
const REGARD := -45.0      # degrés : 45° vers le bas
const AU_REPOS := -20.0    # la vue de départ
## Assez haut pour deux secondes de plein piqué, sous le plafond du monde (vers 198 m).
const CIEL := Vector3(-60.0, 185.0, 40.0)

var _tremplin: Area3D


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	await _ouvrir("essai")
	_tremplin = _scene.get_node("Essais/Tremplin")
	_verifier(_tremplin.nom == NOM_DU_TREMPLIN and _vol._vif != null, "carte d'essai : le grand tremplin et le pilotage au regard")
	for boutons in [[MOUSE_BUTTON_RIGHT], [MOUSE_BUTTON_LEFT], [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]]:
		await _vol_du_joueur(boutons)
	await _sans_bouton()
	await _tester_en_plein_ciel()
	await _tester_partout()
	var fichier: String = _journal._chemin_fichier
	print("\n-- Journal du vol --")
	for ligne in FileAccess.get_file_as_string(fichier).split("\n", false):
		if "[vol]" in ligne or "[tremplin]" in ligne or "[canon]" in ligne:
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


func _regard() -> float:
	return rad_to_deg(_joueur.camera_rig.pitch_pivot.rotation.x)


# La souris glisse, pas à pas, jusqu'à ce que le regard soit à [param degres] (négatif :
# vers le bas). Le seuil de la rotation se passe d'abord, comme avec une vraie souris.
func _glisser_jusqu_a(degres: float) -> void:
	var rig = _joueur.camera_rig
	var pixels: float = deg_to_rad(_regard() - degres) / rig.sensibilite
	pixels += signf(pixels) * Catalogue.reglage("souris_seuil_rotation_px")
	while absf(pixels) > 0.01:
		var pas := clampf(pixels, -PIXELS_PAR_PAS, PIXELS_PAR_PAS)
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * Vector2(640, 300)
		mouvement.relative = root.get_final_transform().basis_xform(Vector2(0.0, pas))
		Input.parse_input_event(mouvement)
		pixels -= pas
		await process_frame


func _poser(ou: Vector3) -> void:
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


func _vitesse() -> float:
	return _joueur.velocity.length()


func _etat() -> String:
	return "regard %.0f° (lu par le vol %.0f°), demande %.2f, pente %.0f°, %.1f m/s (%.1f vers le bas), jauge %.0f %%, hauteur %.1f m" % [
		_regard(), _vol._vif._regard, _vol._vif.demande("zone_planeur"), _vol._vif._pente, _vitesse(),
		-_joueur.velocity.y, _vol.jauge() * 100.0, _joueur.global_position.y]


func _attendre_le_plane() -> bool:
	return await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.PLANE, 8.0)


func _au_sol() -> void:
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.SOL, 30.0)
	_vol.arreter()
	await _images(30)


# Le vol d'un joueur : grand tremplin, regard baissé avec [param boutons], sans touche.
func _vol_du_joueur(boutons: Array) -> void:
	print("\n-- Grand tremplin, regard baissé au %s, sans touche --" % _nom(boutons))
	_vol.arreter()
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(AU_REPOS)
	_poser(_tremplin.global_position + Vector3(0.0, 0.3, 0.0))
	_verifier(await _attendre_le_plane(), "décollé, monté, il plane")
	await _images(40)  # parti droit vers le haut, il prend sa vitesse de vol
	print("  au départ : ", _etat())
	var avant := _vitesse()
	for b in boutons:
		await _souris(b, true)
	await _glisser_jusqu_a(REGARD)
	# Du haut du saut (35 m), un plein piqué touche le sol en un peu plus d'une seconde :
	# une demi-seconde, puis il redresse.
	var plus_vite := 0.0
	for i in 30:
		await physics_frame
		plus_vite = maxf(plus_vite, _vitesse())
	print("  0,5 s : ", _etat())
	_verifier(plus_vite > 1.5 * avant and _vol.jauge() > 0.3, "%s : en 0,5 s, de %.0f à %.0f m/s, jauge à %.0f %%" % [
		_nom(boutons), avant, plus_vite, _vol.jauge() * 100.0])
	# Le grand tremplin monte à 35 m : a-t-on le temps de remonter ?
	var bas := _joueur.global_position.y
	await _glisser_jusqu_a(15.0)
	var monte := 0.0
	for i in 60:
		await physics_frame
		bas = minf(bas, _joueur.global_position.y)
		monte = maxf(monte, _joueur.global_position.y - bas)
		if not _vol.actif():
			break
	print("  grand tremplin : remonté de %.1f m après le piqué, %s" % [monte, "toujours en vol" if _vol.actif() else "posé"])
	_verifier(monte > 2.0, "%s : il redresse et remonte de %.1f m" % [_nom(boutons), monte])
	for b in boutons:
		await _souris(b, false)
	await _au_sol()
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(AU_REPOS)


# La souris glisse vers le bas sans bouton : dans ce jeu, le curseur bouge, pas la vue.
func _sans_bouton() -> void:
	print("\n-- Grand tremplin, la souris glisse vers le bas sans aucun bouton --")
	_vol.arreter()
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(AU_REPOS)
	_poser(_tremplin.global_position + Vector3(0.0, 0.3, 0.0))
	_verifier(await _attendre_le_plane(), "décollé, monté, il plane")
	await _images(20)
	for i in 20:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * Vector2(640, 300 + 10 * i)
		mouvement.relative = root.get_final_transform().basis_xform(Vector2(0.0, 10.0))
		Input.parse_input_event(mouvement)
		await process_frame
	await _images(15)
	print("  ", _etat())
	_verifier(absf(_regard() - AU_REPOS) < 0.5 and _vol.jauge() == 0.0,
		"sans bouton, la vue ne bouge pas, il plane : on pique au clic gauche ou droit maintenu, ou avec X")
	await _au_sol()


func _haut_dans_le_ciel() -> void:
	_vol.arreter()
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(AU_REPOS)
	_vol.decoller()
	var ou := CIEL
	_poser(ou)
	_vol._derniere_position = ou
	_vol._planer()
	await _images(60)


func _tester_en_plein_ciel() -> void:
	print("\n-- En plein ciel : regard à 45° vers le bas, 2 s, à la souris --")
	var lignes := _nb_de_lignes("piqué commencé")
	await _haut_dans_le_ciel()
	var avant := _vitesse()
	var jauge: float = _vol.jauge()
	await _souris(MOUSE_BUTTON_RIGHT, true)
	await _glisser_jusqu_a(REGARD)
	var plus_vite := 0.0
	for i in 120:
		await physics_frame
		plus_vite = maxf(plus_vite, _vitesse())
	print("  2 s : ", _etat())
	_verifier(plus_vite >= 2.0 * avant and _vol.jauge() > jauge + 0.5, "la vitesse passe de %.0f à %.0f m/s, la jauge de %.0f à %.0f %%" % [
		avant, plus_vite, jauge * 100.0, _vol.jauge() * 100.0])
	_verifier(-_joueur.velocity.y > 1.5 * Vector2(_joueur.velocity.x, _joueur.velocity.z).length(),
		"il pique raide : %.0f m/s vers le bas, %.0f en avant" % [-_joueur.velocity.y, Vector2(_joueur.velocity.x, _joueur.velocity.z).length()])
	_verifier(_chevalier.rotation.x > deg_to_rad(110.0), "le héros a le nez vers le sol (%.0f°)" % rad_to_deg(_chevalier.rotation.x))
	var camera: Camera3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	print("  vue : %.0f°" % camera.fov)
	_verifier(_nb_de_lignes("piqué commencé") == lignes + 1 and _nb_de_lignes("piqué, 1 s") > 0,
		"journal : le début du piqué, puis une ligne par seconde")
	var haut := _joueur.global_position.y
	await _glisser_jusqu_a(15.0)
	var monte := 0.0
	for i in 120:
		await physics_frame
		monte = maxf(monte, _joueur.global_position.y - haut)
	_verifier(monte > 5.0 and _nb_de_lignes("piqué fini (redressé)") > 0, "redressé : la vitesse rend %.0f m de hauteur, et le journal le dit" % monte)
	await _souris(MOUSE_BUTTON_RIGHT, false)

	print("\n-- En plein ciel : X tenu 2 s --")
	await _haut_dans_le_ciel()
	avant = _vitesse()
	jauge = _vol.jauge()
	Input.action_press("descendre")
	plus_vite = 0.0
	for i in 120:
		await physics_frame
		plus_vite = maxf(plus_vite, _vitesse())
	print("  2 s : ", _etat())
	_verifier(plus_vite >= 2.0 * avant and _vol.jauge() > jauge + 0.5, "X : la vitesse passe de %.0f à %.0f m/s, la jauge de %.0f à %.0f %%" % [
		avant, plus_vite, jauge * 100.0, _vol.jauge() * 100.0])
	_verifier(_nb_de_lignes("touche descendre") > 0, "journal : la touche est écrite")
	Input.action_release("descendre")
	_vol.arreter()
	_verifier(_nb_de_lignes("piqué fini (vol fini)") > 0, "journal : la fin du piqué quand le vol finit")


# Chaque tremplin ordinaire de la carte, et le canon : une demi-seconde de piqué, puis on
# redresse.
func _tester_partout() -> void:
	var evenement := _scene.get_node("Essais/EvenementManche")
	evenement.process_mode = Node.PROCESS_MODE_INHERIT
	evenement.set_process(false)
	evenement._presenter("iles", true)
	evenement._preparer_le_tremplin(false)  # ordinaire, hors du combat du boss
	await _images(10)
	var departs := {}
	for t in get_nodes_in_group("tremplin"):
		if not t.vol_de_combat and not t.eteint and t.is_inside_tree():
			departs[t._lequel()] = t
	departs["le canon"] = _scene.get_node("Essais/Canon")
	print("\n-- Partout où l'on plane : %s --" % ", ".join(departs.keys()))
	for nom: String in departs:
		_vol.arreter()
		await _images(5)
		_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(AU_REPOS)
		var depart: Node3D = departs[nom]
		if nom == "le canon":
			depart._joueur = _joueur
			_poser(depart._place_libre())
			await _images(10)
			depart.entrer()
			depart.lacet = -PI / 2.0
			depart.angle = 60.0
			depart._orienter()
			depart.permis = true
			depart.tirer()
		else:
			_joueur.cap = _cap_degage(depart.global_position + Vector3.UP * 10.0)
			_joueur.camera_rig.rotation.y = _joueur.cap + PI
			_poser(depart.global_position + Vector3.UP * 0.3)
		if not await _attendre_le_plane():
			_verifier(false, "%s : il ne plane pas (%s)" % [nom, _vol.etat])
			continue
		await _images(40)  # parti droit vers le haut, il prend sa vitesse de vol
		var avant := _vitesse()
		await _souris(MOUSE_BUTTON_RIGHT, true)
		await _glisser_jusqu_a(REGARD)
		var plus_vite := 0.0
		for i in 30:
			await physics_frame
			plus_vite = maxf(plus_vite, _vitesse())
		var jauge: float = _vol.jauge()
		await _glisser_jusqu_a(15.0)
		var bas := _joueur.global_position.y
		var monte := 0.0
		for i in 60:
			await physics_frame
			bas = minf(bas, _joueur.global_position.y)
			monte = maxf(monte, _joueur.global_position.y - bas)
		await _souris(MOUSE_BUTTON_RIGHT, false)
		_verifier(plus_vite > 1.5 * avant and jauge > 0.3 and monte > 1.0,
			"%s : piqué de %.0f à %.0f m/s, jauge à %.0f %%, puis remonté de %.1f m" % [nom, avant, plus_vite, jauge * 100.0, monte])
		await _au_sol()


# Le premier cap où rien n'arrête la vue sur 120 m, vers le bas aussi : il plane au-dessus
# du vide, pas vers son île.
func _cap_degage(de: Vector3) -> float:
	var espace := _joueur.get_world_3d().direct_space_state
	for pas in 16:
		var cap := TAU * pas / 16.0
		var loin := de + Vector3(sin(cap), 0.0, cos(cap)) * 120.0
		var libre := true
		for bout in [loin, loin + Vector3.DOWN * 40.0]:
			var rayon := PhysicsRayQueryParameters3D.create(de, bout, 1, [_joueur.get_rid()])
			libre = libre and espace.intersect_ray(rayon).is_empty()
		if libre:
			return cap
	return 0.0
