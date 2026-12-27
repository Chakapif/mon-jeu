extends SceneTree
## L'arbre d'animation ne masque aucun geste : incantation, coup sans capacité,
## bouclier (quand il existe).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gestes_visibles.gd

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(90)
	var joueur: CharacterBody3D = current_scene.find_child("Player", true, false)
	var combat := joueur.get_node("CombatJoueur")
	var arbre: AnimationTree = joueur.get_node("ArbreAnimation")
	var lecteur: AnimationPlayer = joueur.get_node("AnimationPlayer")
	var personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = true

	for id in ["boule_de_feu", "foudre"]:
		await _images(400)
		var duree: float = Catalogue.obtenir_capacite(id).get("incantation_s", 0.0)
		_verifier(duree > 0.0 and combat.lancer(id), "%s : incantation de %.1f s" % [id, duree])
		var masquee := false
		var images := 0
		var clips := {}
		await _images(1)
		while combat.incante() and images < 600:
			masquee = masquee or arbre.active
			clips[String(lecteur.current_animation)] = true
			await _images(1)
			images += 1
		_verifier(absf(images / 60.0 - duree) < 0.15, "%s : %.2f s" % [id, images / 60.0])
		_verifier(not masquee and clips.keys().all(func(c): return String(c).begins_with("combat/")),
			"%s : la pose tient tout du long %s" % [id, clips.keys()])
		await _images(3)
		_verifier(arbre.active and not arbre.get("parameters/action/active"),
			"%s : parti, le geste n'est pas rejoué" % id)

	await _images(120)
	combat._jouer(Catalogue.obtenir_capacite("coup_rapide")["animation"], 0.6)
	await _images(4)
	_verifier(arbre.get("parameters/action/active"), "geste sans capacité (coup automatique) visible")
	await _images(90)
	_verifier(not arbre.get("parameters/action/active"), "… puis fini")

	if combat.has_method("bouclier_leve"):
		_verifier(combat.lancer("blocage"), "bouclier levé")
		var tenu := true
		Input.action_press("avancer")
		for i in 100:
			await _images(1)
			tenu = tenu and arbre.active and is_equal_approx(arbre.get("parameters/garde/blend_amount"), 1.0)
		Input.action_release("avancer")
		_verifier(tenu, "la garde se voit pendant ses 2 s, même en courant")
		await _images(60)
		_verifier(is_zero_approx(arbre.get("parameters/garde/blend_amount")), "baissé : garde retirée")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
