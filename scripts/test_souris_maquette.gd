extends SceneTree
## =============================================================================
## test_souris_maquette.gd — /souris : prendre, mener, tourner, poser, laisser
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_souris_maquette.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Construction := preload("res://scripts/construction.gd")
const FICHIER := "user://test_souris.json"
const POSEES := "user://test_souris_maquette.json"

var _echecs := 0
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_souris"):
			DirAccess.remove_absolute("user://" + fichier)


func _maquette() -> Node3D:
	return get_first_node_in_group("maquette")


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _toucher(x: float, z: float) -> Dictionary:
	return _heros().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -30.0, z), 1, [_heros().get_rid()]))


func _aller(x: float, z: float) -> void:
	_heros().global_position = _toucher(x, z)["position"] + Vector3.UP * 0.1
	_heros().velocity = Vector3.ZERO
	_heros().reset_physics_interpolation()


func _ecrit() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(POSEES))["posees"]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_souris_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_aller(-40.0, 140.0)
	_verifier(Commandes.executer("/poser puits x=-60 z=140 angle=10").begins_with("Voilà"), "un puits")
	_en_paix(true)
	await _un_modele()
	await _une_maison()
	await _finir()
	await _avec_de_vrais_clics()
	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un_modele() -> void:
	print("\n-- Un puits --")
	var s: Node3D = _maquette().souris
	var noeud: Node3D = _maquette()._noeuds[2]
	_verifier(not s.actif() and not s._bandeau.visible, "au départ, rien")
	_verifier(Commandes.executer("/souris").begins_with("Clique") and s.actif() and s._bandeau.visible, "/souris ouvre")
	_verifier(not s.prendre(_toucher(-50.0, 140.0)["collider"]) and s.tenue.is_empty(), "le terrain ne se prend pas : %s" % s._dit.text)
	await _images(3)
	_verifier(s.prendre(_toucher(-60.0 + 0.9, 140.0)["collider"]), "le puits, si")
	_verifier(not noeud.visible and s._apercu.get_child_count() > 0, "il laisse place à son aperçu (%d dessins)" % s._apercu.get_child_count())
	var vue: Node3D = s._apercu.get_child(0)
	_verifier(vue.global_position.distance_to(noeud.global_position) < 6.0 and s._peinture.albedo_color == Construction.COULEUR_OUI, "au même endroit, vert")
	await _images(3)
	_verifier(_toucher(-60.0 + 0.9, 140.0)["collider"].get_parent() != noeud, "tenu, on passe au travers")
	var avant := _ecrit()
	s.mener(_toucher(-57.0, 143.0)["position"])
	_verifier(s.raison == "" and absf(s._apercu.position.x + 57.0) < 0.01, "mené à 4 m, vert%s" % s.raison)
	s.tourner(1)
	s.tourner(1)
	_verifier(int(s.voulue["angle"]) == 40, "deux crans de molette : 30 degrés de plus")
	s.mener(Vector3(0.0, 0.0, 0.0))
	_verifier(s.raison != "" and s._peinture.albedo_color == Construction.COULEUR_NON, "au château, rouge : %s" % s._dit.text)
	_verifier(not s.poser() and not s.tenue.is_empty(), "il ne s'y pose pas, il reste en main : %s" % s._dit.text)
	_verifier(_ecrit() == avant, "tant qu'il est en main, le fichier ne change pas")
	s.mener(_toucher(-57.0, 143.0)["position"])
	_verifier(s.poser() and s.tenue.is_empty() and s._apercu == null, "posé : %s" % s._dit.text)
	var fiche: Dictionary = _ecrit().filter(func(f: Dictionary) -> bool: return f["id"] == 2)[0]
	_verifier(fiche["x"] == -57.0 and fiche["z"] == 143.0 and int(fiche["angle"]) == 40, "écrit à sa nouvelle place")
	await _images(3)
	_verifier(_maquette()._posee_de(_toucher(-57.0 + 0.9, 143.0)["collider"]).get("id") == 2, "solide à sa nouvelle place")
	# Laisser.
	noeud = _maquette()._noeuds[2]
	s.prendre(noeud)
	s.mener(_toucher(-66.0, 140.0)["position"])
	_verifier(s.laisser() and noeud.visible and noeud.position.distance_to(Vector3(-57.0, noeud.position.y, 143.0)) < 0.01, "laissé : il est où il était")
	await _images(3)
	_verifier(_maquette()._posee_de(_toucher(-57.0 + 0.9, 143.0)["collider"]).get("id") == 2, "et solide")


func _une_maison() -> void:
	print("\n-- La maison --")
	var s: Node3D = _maquette().souris
	var maison: Node3D = _maquette()._noeuds[1]
	var milieu: Vector3 = maison.get_meta("milieu")
	_heros().global_position = milieu + Vector3.UP * 0.2
	_verifier(not s.prendre(maison), "le héros dedans : %s" % s._dit.text)
	_aller(-40.0, 140.0)
	_verifier(s.prendre(maison), "prise")
	var debut := Time.get_ticks_usec()
	s.mener(milieu + Vector3(2.7, 0.0, 0.0))
	_verifier(absf(s._apercu.position.x - milieu.x - 8.0 / 3.0) < 0.05, "menée d'une case, en %.1f ms (%s)" % [(Time.get_ticks_usec() - debut) / 1000.0, s.raison])
	s.tourner(-1)
	_verifier(int(s.voulue["angle"]) == 90, "un cran : un quart de tour")
	# Le héros vient à sa place : elle ne se referme pas sur lui.
	_heros().global_position = milieu + Vector3.UP * 0.05
	_verifier(not s.laisser(), "le héros à sa place : %s" % s._dit.text)
	s.fermer()
	await _images(20)
	_verifier(maison.visible and not s.actif() and _heros().is_on_floor() and absf(_heros().global_position.y - milieu.y) < 0.3, "le mode fermé quand même : elle revient, il est sur le plancher")
	_aller(-40.0, 140.0)


func _finir() -> void:
	print("\n-- Ce qui finit --")
	var s: Node3D = _maquette().souris
	var puits: Node3D = _maquette()._noeuds[2]
	s.basculer()
	s.prendre(puits)
	_en_paix(false)
	root.get_node("Joueur").personnage.modifier_pv(-1)
	_en_paix(true)
	_verifier(not s.actif() and puits.visible, "un coup reçu : fini, le puits est rendu")
	s.basculer()
	s.prendre(puits)
	var construction: Node = _maquette().get_node("../Construction")
	construction.ouvrir()
	await _images(2)
	_verifier(not s.actif() and construction.actif() and puits.visible, "H : la construction prend la place")
	s.basculer()
	_verifier(s.actif() and not construction.actif(), "et l'inverse")
	s.prendre(puits)
	Commandes.executer("/retirer 2")
	await _images(8)
	_verifier(s.tenue.is_empty() and s.actif(), "/retirer pendant qu'on le tient : plus rien en main")
	s.fermer()
	Commandes.executer("/poser puits x=-60 z=140")


func _avec_de_vrais_clics() -> void:
	print("\n-- Avec de vrais clics --")
	var s: Node3D = _maquette().souris
	var id: int = _maquette().posees.back()["id"]
	_aller(-60.0, 152.0)
	await _images(60)
	await _images(5)
	var camera := root.get_camera_3d()
	var rig: Node3D = camera
	while rig != null and not rig.has_method("tourner"):
		rig = rig.get_parent()
	for i in 24:  # tourner la vue jusqu'à voir le puits
		var ecran := camera.unproject_position(_maquette()._noeuds[id].global_position + Vector3.UP)
		if not camera.is_position_behind(_maquette()._noeuds[id].global_position) and Rect2(Vector2(100, 100), root.get_visible_rect().size - Vector2(200, 300)).has_point(ecran):
			break
		rig.tourner(PI / 12.0, 0.0, false)
		await _images(3)
	await _images(60)
	var ici := camera.unproject_position(_maquette()._noeuds[id].global_position + Vector3.UP * 0.6)
	s.basculer()
	# Où qu'on clique sur lui, même entre deux piliers, il se prend.
	var rates := []
	for haut in [0.3, 0.9, 1.5, 2.2, 3.0, 4.0]:
		for cote in [-0.8, 0.0, 0.8]:
			var ou := camera.unproject_position(_maquette()._noeuds[id].global_position + Vector3.UP * haut + camera.global_basis.x * cote)
			await _cliquer(ou)
			if s.tenue.get("id") != id:
				rates.append([haut, cote, str(s._sous_la_souris().get("collider")).get_slice("#", 0)])
			s.laisser()
			await _images(2)
	_verifier(rates.is_empty(), "dix-huit endroits cliqués sur le puits, tous le prennent %s" % [rates])
	await _cliquer(ici)
	var touche: Dictionary = s._sous_la_souris()
	_verifier(s._souris.distance_to(ici) < 1.0, "la souris est là où l'on clique (%s, %s)" % [s._souris, ici])
	_verifier(not s.tenue.is_empty(), "un clic en (%d ; %d) le prend (caméra %s, puits %s, sous la souris %s %s)" % [ici.x, ici.y, camera.global_position.snappedf(0.1), _maquette()._noeuds[id].global_position.snappedf(0.1), touche.get("position"), touche.get("collider")])
	var loin: float = rig.spring_arm.spring_length
	_bouton(MOUSE_BUTTON_WHEEL_UP, ici, true)
	_bouton(MOUSE_BUTTON_WHEEL_UP, ici, false)
	await _images(2)
	_verifier(s._tour == 15.0 and absf(rig.spring_arm.spring_length - loin) < 0.1, "la molette le tourne, la caméra ne bouge pas")
	var la := camera.unproject_position(_toucher(-57.0, 141.0)["position"])
	await _cliquer(la)
	var fiche: Dictionary = _maquette()._numero(id)
	_verifier(s.tenue.is_empty() and Vector2(fiche["x"], fiche["z"]).distance_to(Vector2(-57.0, 141.0)) < 1.0, "un second clic le pose (%.1f ; %.1f) : %s" % [fiche["x"], fiche["z"], s._dit.text])
	s.fermer()


func _cliquer(point: Vector2) -> void:
	var bouge := InputEventMouseMotion.new()
	bouge.position = point
	bouge.global_position = point
	root.push_input(bouge, true)  # en points de la vue, comme unproject_position
	await _images(2)
	_bouton(MOUSE_BUTTON_LEFT, point, true)
	await _images(2)
	_bouton(MOUSE_BUTTON_LEFT, point, false)
	await _images(3)


func _bouton(lequel: MouseButton, point: Vector2, appuye: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = lequel
	clic.pressed = appuye
	clic.position = point
	clic.global_position = point
	root.push_input(clic, true)


# Aucun ennemi ne vient fermer le mode pendant qu'on regarde.
func _en_paix(oui: bool) -> void:
	root.get_node("Joueur").personnage.repit = oui
	get_first_node_in_group("retour_sur")._repit = 600.0 if oui else 0.0
