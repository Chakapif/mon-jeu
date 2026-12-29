extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_ennemis_tranquilles.gd — Au repos et loin du héros, il ne calcule presque rien
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_tranquilles.gd
## Et il se réveille au même instant qu'avant (ennemi.gd, « _tranquille »). Sur les trois
## cartes, chaque scène est jouée deux fois : par un témoin qui refait ses calculs à chaque
## pas, comme avant, puis par un ennemi ordinaire. Ils doivent faire la même chose.

const Projectile := preload("res://scripts/projectile.gd")
const LOIN := 32.0

var _la := Vector3.ZERO  # là où il attend
var _temoin: Node3D      # celui qui refait ses calculs à chaque pas


func _lancer() -> void:
	OS.add_logger(_oreille)
	physics_frame.connect(_reveiller_le_temoin)
	for carte: String in ["jeu", "essai", "jeanzantest"]:
		print("\n=== %s ===" % Cartes.CARTES[carte]["nom"])
		await _ouvrir_la_carte(carte)
		await _il_se_repose()
		print("\n-- Comme avant --")
		await _comme_avant("le héros court vers lui", 150, _courir)
		await _comme_avant("le héros arrive d'un coup près de lui", 30, _arriver)
		await _comme_avant("un coup", 90, _au_depart.bind(func(e: Node3D) -> void: e.subir_degats(1)))
		await _comme_avant("un voisin l'appelle", 60, _au_depart.bind(func(e: Node3D) -> void: e.rejoindre(3.0)))
		await _comme_avant("on le pousse", 60, _au_depart.bind(func(e: Node3D) -> void: e.repousser(Vector3.RIGHT, 3.0)), null)
		await _comme_avant("une flèche le touche", 120, _tirer.bind(0.0, 0.0))
		await _comme_avant("une flèche passe à un mètre de lui", 90, _tirer.bind(1.2, 0.0), false)
		await _comme_avant("un sort explosif passe à un mètre de lui", 90, _tirer.bind(1.2, 4.0), false)
		await _le_sol_se_derobe()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _reveiller_le_temoin() -> void:
	if is_instance_valid(_temoin):
		_temoin._tour_de_veille = Engine.get_physics_frames() % _temoin.VEILLE


# Comme _ouvrir(), sur la carte voulue.
func _ouvrir_la_carte(carte: String) -> void:
	_donnees = root.get_node("Joueur")
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	_joueur = current_scene.get_node("Player")
	for noeud: String in ["BulleEnnemis", "Vagues"]:
		if current_scene.has_node(noeud):
			current_scene.get_node(noeud).process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("donnees") != null and ennemi.donnees.get("famille", "") == "squelette":
			ennemi.free()


func _un_ennemi(loin := LOIN) -> Node3D:
	_joueur.global_position = PLAINE + Vector3.UP * 0.4
	_joueur.velocity = Vector3.ZERO
	await _temps(0.4)
	_la = _place(loin)
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _la
	current_scene.add_child(ennemi)
	# Un squelette vif tire au sort l'heure de son premier bond : ici, la même pour les deux.
	var vif: Node = ennemi.get("_vif")
	if vif != null:
		for attente: String in ["_attente_bond", "_attente_esquive", "_attente_pas"]:
			vif.set(attente, 1.0)
	await _temps(0.5)
	return ennemi


# Du sol à la hauteur du héros, sans rien entre les deux.
func _place(loin: float) -> Vector3:
	var ici := _joueur.global_position
	var espace := _joueur.get_world_3d().direct_space_state
	for i in 24:
		var la := ici + Vector3(0.0, 0.0, loin).rotated(Vector3.UP, TAU * i / 24.0)
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(la + Vector3.UP * 3.0, la + Vector3.DOWN * 3.0))
		if sol.is_empty() or absf(sol["position"].y - ici.y) > 0.8:
			continue
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP, sol["position"] + Vector3.UP)
		rayon.exclude = [_joueur.get_rid()]
		if espace.intersect_ray(rayon).is_empty():
			return sol["position"] + Vector3.UP * 0.05
	_verifier(false, "une place libre à %.0f m" % loin)
	return ici + Vector3(0.0, 0.0, loin)


# Combien de fois il refait ses calculs : son avis sur le héros est effacé, puis redonné.
func _calculs(ennemi: Node3D, pas: int) -> int:
	var fois := 0
	for i in pas:
		ennemi._avis_perche = true
		await physics_frame
		fois += int(not ennemi._avis_perche)
	return fois


func _il_se_repose() -> void:
	print("\n-- Loin du héros --")
	var ennemi := await _un_ennemi()
	var ici := ennemi.global_position
	_verifier(ennemi._tranquille(), "à %.0f m, il est tranquille" % LOIN)
	var fois := await _calculs(ennemi, 60)
	_verifier(fois >= 5 and fois <= 7, "il refait ses calculs un pas sur dix (%d sur 60)" % fois)
	_verifier(ennemi.lecteur.active and ennemi.lecteur.is_playing(), "son geste de repos continue")
	_verifier(ennemi.global_position.distance_to(ici) < 0.001 and ennemi.is_on_floor(), "il ne bouge pas, les pieds au sol")
	ennemi.free()
	ennemi = await _un_ennemi(_plus_pres())
	fois = await _calculs(ennemi, 60)
	_verifier(fois >= 59, "à %.0f m, il les refait à chaque pas (%d sur 60)" % [_plus_pres(), fois])
	ennemi.free()


# Plus loin que sa vue, mais dans la marge.
func _plus_pres() -> float:
	return float(Catalogue.obtenir_pnj("squelette_guerrier")["distance_detection"]) + 5.0


# La même scène avec le témoin, puis avec un ennemi ordinaire : le même premier geste au même
# pas, puis la même suite d'états, et autant de chemin. [param reagit] : ce que le témoin doit faire ; null : selon la carte.
func _comme_avant(quoi: String, pas: int, agir: Callable, reagit: Variant = true) -> void:
	var recits := []
	for temoin: bool in [true, false]:
		var ennemi := await _un_ennemi()
		if temoin:
			_temoin = ennemi
		seed(7)
		var suite := [ennemi.etat]
		var premier := -1
		for i in pas:
			agir.call(ennemi, i)
			await physics_frame
			if ennemi.etat != suite[-1]:
				suite.append(ennemi.etat)
			if premier < 0 and (ennemi.etat != ennemi.Etat.REPOS or ennemi.global_position.distance_to(_la) > 0.1):
				premier = i
		recits.append({"suite": suite, "premier": premier, "chemin": ennemi.global_position.distance_to(_la),
			"vie": ennemi.personnage.obtenir_pv()})
		_temoin = null
		ennemi.free()
	var avant: Dictionary = recits[0]
	var apres: Dictionary = recits[1]
	var bouge: bool = avant["premier"] >= 0
	_verifier(reagit == null or bouge == reagit, "%s : %s" % [quoi, "il réagit" if bouge else "il ne réagit pas"])
	_verifier(avant["premier"] == apres["premier"] and avant["suite"] == apres["suite"] and avant["vie"] == apres["vie"]
			and absf(avant["chemin"] - apres["chemin"]) < 0.3,
		"et comme avant : au pas %d (avant %d), états %s (avant %s), %.1f m (avant %.1f)" % [
			apres["premier"], avant["premier"], apres["suite"], avant["suite"], apres["chemin"], avant["chemin"]])


func _au_depart(ennemi: Node3D, pas: int, faire: Callable) -> void:
	if pas == 0:
		faire.call(ennemi)


# Droit sur lui, à 20 m/s : la vitesse d'un dash. Repéré, le héros s'arrête.
func _courir(ennemi: Node3D, _pas: int) -> void:
	var vers := (ennemi.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	if ennemi.etat == ennemi.Etat.REPOS and vers.length() > 2.0:
		_joueur.global_position += vers.normalized() * 20.0 / 60.0
	_joueur.velocity = Vector3.ZERO


func _arriver(ennemi: Node3D, pas: int) -> void:
	if pas == 3:
		var vers := ((_la - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
		_joueur.global_position = _la - vers * (ennemi.distance_detection - 1.0)


# Un tir du héros, à [param a_cote] mètres de lui. Il s'éteint deux mètres plus loin.
func _tirer(ennemi: Node3D, pas: int, a_cote: float, explosion: float) -> void:
	if pas != 0:
		return
	var depart := _joueur.global_position + Vector3.UP
	var vers := ennemi.global_position + Vector3.UP - depart
	vers += (vers * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP) * a_cote
	var tir := Projectile.new()
	tir.direction = vers.normalized()
	tir.vitesse = 40.0
	tir.portee = LOIN + 2.0
	tir.degats = 1
	tir.rayon_explosion = explosion
	tir.degats_explosion = 1
	tir.tireur = _joueur.get_rid()
	tir.add_to_group("projectiles_joueur")
	tir.position = depart + tir.direction
	current_scene.add_child(tir)


func _le_sol_se_derobe() -> void:
	print("\n-- Le sol se dérobe --")
	var ennemi := await _un_ennemi()
	var socle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(3.0, 2.0, 3.0)
	socle.add_child(forme)
	current_scene.add_child(socle)
	socle.global_position = _la + Vector3.UP
	ennemi.global_position = _la + Vector3.UP * 2.1
	await _temps(0.6)
	var haut := ennemi.global_position.y
	_verifier(ennemi._tranquille(), "debout sur un socle, il est tranquille")
	socle.free()
	await _temps(0.2 + 0.1)
	_verifier(ennemi.global_position.y < haut - 0.05, "le socle parti, il tombe (%.2f m en 0,3 s)" % (haut - ennemi.global_position.y))
	ennemi.free()
