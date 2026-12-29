extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_ennemis_tranquilles.gd — Au repos et loin du héros, il ne calcule presque rien
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_tranquilles.gd
## Et il se réveille au même instant qu'avant : le héros approche, le frappe, un voisin
## l'appelle, on le pousse, le sol se dérobe (ennemi.gd, « _tranquille »).

const LOIN := 32.0

var _la := Vector3.ZERO  # là où il attend


func _lancer() -> void:
	await _ouvrir()
	await _il_se_repose()
	await _il_repere()
	await _on_le_reveille()
	await _le_sol_se_derobe()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _poser(loin := LOIN) -> Node3D:
	_joueur.global_position = Vector3(-110, 0.6, 60)
	_joueur.velocity = Vector3.ZERO
	await _temps(0.4)
	_la = _place(loin)
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _la
	current_scene.add_child(ennemi)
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
	var ennemi := await _poser()
	var ici := ennemi.global_position
	_verifier(ennemi._tranquille(), "à %.0f m, il est tranquille" % LOIN)
	var fois := await _calculs(ennemi, 60)
	_verifier(fois >= 5 and fois <= 7, "il refait ses calculs un pas sur dix (%d sur 60)" % fois)
	_verifier(ennemi.lecteur.active and ennemi.lecteur.is_playing(), "son geste de repos continue")
	_verifier(ennemi.global_position.distance_to(ici) < 0.001 and ennemi.is_on_floor(), "il ne bouge pas, les pieds au sol")
	ennemi.free()
	ennemi = await _poser(_plus_pres())
	fois = await _calculs(ennemi, 60)
	_verifier(fois >= 59, "à %.0f m, il les refait à chaque pas (%d sur 60)" % [_plus_pres(), fois])
	ennemi.free()


# Plus loin que sa vue, mais dans la marge.
func _plus_pres() -> float:
	return float(Catalogue.obtenir_pnj("squelette_guerrier")["distance_detection"]) + 5.0


func _il_repere() -> void:
	print("\n-- Le héros approche --")
	var ennemi := await _poser()
	var vue: float = ennemi.distance_detection
	var vers := ((_la - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	# Droit sur lui, à 20 m/s : la vitesse d'un dash.
	var pas := 20.0 / 60.0
	var repere := -1.0
	for i in 120:
		_joueur.global_position += vers * pas
		_joueur.velocity = Vector3.ZERO
		await physics_frame
		if ennemi.etat != ennemi.Etat.REPOS:
			repere = _joueur.global_position.distance_to(ennemi.global_position)
			break
	_verifier(repere > vue - 3.0 * pas and repere <= vue + 0.1, "il le repère à %.1f m (sa vue : %.0f m)" % [repere, vue])
	ennemi.free()
	ennemi = await _poser()
	_joueur.global_position = _la - vers * (vue - 1.0)
	var attente := 0
	while ennemi.etat == ennemi.Etat.REPOS and attente < 30:
		await physics_frame
		attente += 1
	_verifier(attente <= 2, "arrivé d'un coup près de lui : repéré en %d pas" % attente)
	ennemi.free()


func _on_le_reveille() -> void:
	print("\n-- On le réveille de loin --")
	var ennemi := await _poser()
	ennemi.subir_degats(1)
	var attente := 0
	while ennemi.etat != ennemi.Etat.POURSUITE and attente < 180:
		await physics_frame
		attente += 1
	_verifier(attente <= ceili(ennemi.duree_reaction * 60.0) + 2, "blessé, il poursuit dès sa réaction finie (%d pas, réaction %.1f s)" % [attente, ennemi.duree_reaction])
	ennemi.free()
	ennemi = await _poser()
	_verifier(ennemi.rejoindre(3.0), "un voisin l'appelle : il vient")
	await _temps(0.2)
	_verifier(ennemi.global_position.distance_to(_la) > 0.3, "et il court tout de suite (%.1f m en 0,2 s)" % ennemi.global_position.distance_to(_la))
	ennemi.free()
	ennemi = await _poser()
	var ici := ennemi.global_position
	ennemi.repousser(Vector3(ici.z - _joueur.global_position.z, 0.0, _joueur.global_position.x - ici.x), 3.0)
	await _temps(0.6)
	_verifier(ennemi.global_position.distance_to(ici) > 2.0, "poussé, il glisse aussitôt (%.1f m)" % ennemi.global_position.distance_to(ici))
	ennemi.free()


func _le_sol_se_derobe() -> void:
	print("\n-- Le sol se dérobe --")
	var ennemi := await _poser()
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
