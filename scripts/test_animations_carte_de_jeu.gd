extends SceneTree
## La carte de jeu garde ses poses : « animations_vivantes » y est éteint.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_animations_carte_de_jeu.gd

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


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(90)
	_verifier(not Catalogue.systeme_actif("animations_vivantes"), "système éteint")
	var joueur: CharacterBody3D = current_scene.find_child("Player", true, false)
	var arbre: AnimationTree = joueur.get_node("ArbreAnimation")
	var lecteur: AnimationPlayer = joueur.get_node("AnimationPlayer")
	var combat := joueur.get_node("CombatJoueur")
	root.get_node("Joueur").personnage.invulnerable = true
	_verifier(not arbre.active and arbre.tree_root == null, "arbre d'animation jamais construit")
	_verifier(not lecteur.has_animation_library("vie"), "aucun clip ajouté au chevalier")
	_verifier(lecteur.current_animation == "kaykit/Idle_A", "repos : " + lecteur.current_animation)
	Input.action_press("avancer")
	await _images(30)
	_verifier(lecteur.current_animation == "kaykit/Running_A", "course : " + lecteur.current_animation)
	Input.action_release("avancer")
	await _images(30)
	combat.lancer_case(0)
	await _images(4)
	_verifier(String(lecteur.current_animation).begins_with("combat/"), "coup : " + lecteur.current_animation)
	var roulade := 0
	for nom in lecteur.get_animation_list():
		if String(nom).get_file().begins_with("Dodge_"):
			var anim := lecteur.get_animation(nom)
			for i in anim.get_track_count():
				if anim.track_get_type(i) == Animation.TYPE_POSITION_3D \
						and String(anim.track_get_path(i)).ends_with(":root"):
					roulade += 1
	_verifier(roulade > 0, "l'esquive garde sa piste d'origine")

	var ennemis := get_nodes_in_group("ennemis").filter(
		func(e): return e.get("donnees") != null and e.donnees.get("attitude", "") == "hostile")
	var intacts := ennemis.all(func(e):
		var clips: Dictionary = e.donnees["animations"]
		return e.anim_repos == clips["repos"] and e.anim_poursuite == clips["poursuite"] \
			and e.anim_recul == clips.get("recul", "") and e._clips_en_plus().is_empty())
	_verifier(ennemis.size() > 0 and intacts, "%d squelettes : clips du catalogue" % ennemis.size())
	var e: Node = ennemis[0]
	e.subir_degats(1)
	_verifier(String(e.lecteur.current_animation).ends_with("/" + e.anim_touche),
		"squelette touché : " + e.lecteur.current_animation)
	e.subir_degats(99999)
	_verifier(String(e.lecteur.current_animation).ends_with("/" + e.anim_mort),
		"squelette mort : " + e.lecteur.current_animation)

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
