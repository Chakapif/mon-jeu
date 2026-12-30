extends SceneTree
## =============================================================================
## test_cethiel_hd.gd — Cethiel HD : la même dragonne, en mieux, rien d'autre ne change
## =============================================================================
##   godot --headless --path . -s res://scripts/test_cethiel_hd.gd
## Comparée à Cethiel resculpté : mêmes os, mêmes gestes, mêmes durées, même collision ;
## les pattes restent sur le sol ; des versions simples au loin. Son système est éteint
## partout tant qu'elle n'est pas acceptée ; allumé, il passe devant « cethiel_resculpte »
## sur la carte d'essai seulement.

const Cartes := preload("res://scripts/cartes.gd")
const ANCIENNE := "res://scenes/boss_dragon_resculpte.tscn"
const NEUVE := "res://scenes/boss_dragon_hd.tscn"
const SYSTEME := "cethiel_hd"
const PIEDS := ["leg_front_foot_L", "leg_front_foot_R", "leg_back_foot_L", "leg_back_foot_R"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("\n-- Le modèle --")
	var ancien: Node3D = load(ANCIENNE).instantiate()
	var debut := Time.get_ticks_msec()
	var neuf: Node3D = load(NEUVE).instantiate()
	print("       chargement du nouveau corps : %d ms" % (Time.get_ticks_msec() - debut))
	root.add_child(ancien)
	root.add_child(neuf)
	await process_frame
	var a: AnimationPlayer = ancien.get_node("Modele/AnimationPlayer")
	var b: AnimationPlayer = neuf.get_node("Modele/AnimationPlayer")
	_verifier(a.get_animation_list() == b.get_animation_list(), "les dix mêmes gestes")
	for nom in a.get_animation_list():
		var x := a.get_animation(nom)
		var y := b.get_animation(nom) if b.has_animation(nom) else null
		_verifier(y != null and absf(x.length - y.length) < 0.002 and x.loop_mode == y.loop_mode,
			"%s : %.3f s, comme avant" % [nom, x.length])
	for cle in ["impact_attaque", "impact_coup_de_pied"]:
		_verifier(ancien.get_meta(cle) == neuf.get_meta(cle), "%s au même instant" % cle)
	var os_a: Skeleton3D = ancien.find_children("*", "Skeleton3D", true, false)[0]
	var os_b: Skeleton3D = neuf.find_children("*", "Skeleton3D", true, false)[0]
	var pareils := os_a.get_bone_count() == os_b.get_bone_count()
	for i in mini(os_a.get_bone_count(), os_b.get_bone_count()):
		pareils = pareils and os_a.get_bone_name(i) == os_b.get_bone_name(i)
	_verifier(pareils, "les mêmes os, dans le même ordre")

	print("\n-- Les pattes et la gueule --")
	await _poser(b, "attente", 0.0)
	var sol := _pieds(os_b)
	for nom in ["recul_tete", "crache", "essouffle"]:
		var pire := 0.0
		for part in [0.25, 0.5, 0.75, 1.0]:
			await _poser(b, nom, b.get_animation(nom).length * part - 0.01)
			var ici := _pieds(os_b)
			for i in PIEDS.size():
				pire = maxf(pire, absf(ici[i] - sol[i]))
		_verifier(pire < 0.05, "%s : les pattes ne quittent pas le sol (%.2f m)" % [nom, pire])
	await _poser(b, "crache", 0.0)
	var gueule: Node3D = neuf.find_child("Gueule", true, false)
	_verifier(gueule.global_position.z > 3.0 and gueule.global_position.y > 3.0
		and gueule.global_basis.z.normalized().z > 0.8,
		"le feu part de la gueule, vers l'avant : %s" % gueule.global_position.snapped(Vector3.ONE * 0.01))

	print("\n-- Au loin --")
	for maille: MeshInstance3D in neuf.find_children("*", "MeshInstance3D", true, false):
		for surface: Dictionary in maille.mesh.get("_surfaces"):
			var simples: Array = surface.get("lods", [])
			_verifier(simples.size() >= 4, "%s : %d triangles de près, %d versions plus simples au loin" % [
				maille.name, surface["index_count"] / 3, simples.size() / 2])
	ancien.free()
	neuf.free()

	print("\n-- Dans le combat, carte par carte --")
	_verifier(Catalogue.cartes_du_systeme(SYSTEME) == ["essai"], "réservée à la carte d'essai")
	await _ouvrir("jeu")
	_verifier(not Catalogue.systeme_actif(SYSTEME), "jeu : éteinte")
	var formes: Array[String] = []
	for cas: Array in [["essai", false], ["essai", true]]:
		if cas[1]:
			await _ouvrir("jeu")      # pour quitter la carte d'essai avant de la rouvrir
		await _ouvrir(cas[0], cas[1])
		var neuve: bool = cas[1]
		_verifier(Catalogue.systeme_actif(SYSTEME) == neuve, "%s : %s" % [cas[0], "allumée pour l'essai" if neuve else "éteinte tant qu'elle n'est pas acceptée"])
		var boss: Node3D = get_first_node_in_group("boss")
		var corps: Node = boss.modele_racine.get_child(0)
		_verifier(corps.scene_file_path == (NEUVE if neuve else ANCIENNE), "%s : %s" % [cas[0], corps.scene_file_path.get_file()])
		_verifier(boss.lecteur != null and boss._gueule().distance_to(boss.global_position) > 3.0,
			"elle bouge, et sa gueule est à sa place")
		var forme: CapsuleShape3D = boss.get_node("Collision").shape
		formes.append(str([forme.radius, forme.height, boss.rayon_corps, boss.hauteur_visee]))
	_verifier(formes[0] == formes[1], "même collision, même corps de combat : %s" % formes[1])
	print("\nÉCHECS : %d" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(nom: String, hd := false) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[nom]["reglages"])
	if hd:
		Catalogue.forcer_systeme(SYSTEME, true)
	change_scene_to_file(Cartes.CARTES[nom]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[nom]["scene"]:
			break
	for i in 20:
		await process_frame


func _poser(lecteur: AnimationPlayer, nom: String, instant: float) -> void:
	lecteur.play(nom)
	lecteur.seek(instant, true)
	lecteur.pause()
	await process_frame
	await process_frame


func _pieds(os: Skeleton3D) -> Array[float]:
	var hauteurs: Array[float] = []
	for nom in PIEDS:
		hauteurs.append((os.global_transform * os.get_bone_global_pose(os.find_bone(nom))).origin.y)
	return hauteurs
