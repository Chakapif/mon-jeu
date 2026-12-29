extends SceneTree
## =============================================================================
## test_vraie_poussiere.gd — La poussière des chocs : vraie sur la carte d'essai, inchangée ailleurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vraie_poussiere.gd
## Sans écran, on ne juge pas l'image.

const Effets := preload("res://scripts/effets_danger.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK] " if condition else "[ECHEC] ", texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Test de la vraie poussière ===")
	var lui := Node3D.new()
	root.add_child(lui)
	lui.position = Vector3(3.0, 1.0, -2.0)
	for cas: Array in [["jeu", ""], ["Jeanzantest", "essai+jeanzantest"]]:
		Catalogue.choisir_reglages(cas[1])
		var nuage := Effets.poussiere_ronde(lui, 0.5, 4.0)
		_verifier(not Catalogue.systeme_actif("vraie_poussiere") and not nuage is CPUParticles3D
			and nuage.get_child_count() == 28, "%s : les 28 boules d'avant" % cas[0])
		nuage.free()
	Catalogue.choisir_reglages("essai")
	for taille: float in [0.6, 6.0]:
		var nuage := Effets.poussiere_ronde(lui, 0.5, 4.0, taille) as CPUParticles3D
		_verifier(nuage != null and nuage.emitting and nuage.get_child_count() == 0, "essai, taille %.1f : de la vraie poussière" % taille)
		if nuage == null:
			continue
		_verifier(nuage.name.begins_with("Poussiere") and nuage.global_position.distance_to(lui.global_position) < 0.5, "elle part de lui")
		_verifier(nuage.mesh.material.albedo_color == Poussiere.TERRE, "couleur de terre")
		# Freinée de façon constante : v² / 2a, la distance parcourue avant l'arrêt.
		var course := nuage.initial_velocity_max ** 2 / (2.0 * nuage.damping_max)
		_verifier(absf(course - 3.5) < 0.05, "elle s'étale de %.2f m, jusqu'au bord" % course)
		await create_timer(Effets.DUREE_VRAIE * 2.5).timeout
		_verifier(not is_instance_valid(nuage), "puis il n'en reste rien")
	var claire := Effets.poussiere(lui, PackedVector3Array([Vector3.ZERO]), PackedVector3Array([Vector3.RIGHT]),
		1.0, Effets.POUSSIERE_CLAIRE) as CPUParticles3D
	_verifier(claire != null and claire.mesh.material.albedo_color == Poussiere.PIERRE, "la poussière de pierre reste claire")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
