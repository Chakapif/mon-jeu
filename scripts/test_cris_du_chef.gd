extends SceneTree
## =============================================================================
## test_cris_du_chef.gd — Le seigneur draugr crie ses ordres, une voix à la fois
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cris_du_chef.gd
## Sur la carte d'essai, deux seigneurs arrivent ensemble : un seul crie en entrant, sous-titré ;
## la pause arrête sa voix et son sous-titre ; il se tait à sa mort ; l'autre crie à sa charge,
## et se tait quand il quitte le monde.

const Cartes := preload("res://scripts/cartes.gd")
const CrisDuChef := preload("res://scripts/cris_du_chef.gd")
const SOL := Vector3(0.0, 120.0, 0.0)

var _echecs := 0
var _scene: Node
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_voix_factices()
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = Vector3(120.0, 1.0, 120.0)
	sol.add_child(forme)
	sol.position = SOL + Vector3.DOWN * 0.5
	_scene.add_child(sol)
	var joueur: Node3D = _scene.get_node("Player")
	joueur.get_node("StatsVitales").invincible = true
	joueur.global_position = SOL + Vector3(0.0, 0.05, 30.0)
	var a := _seigneur(Vector3(-3.0, 0.0, 0.0))
	var b := _seigneur(Vector3(3.0, 0.0, 0.0))
	await _images(5)
	var cris_a: Node = a.get_node_or_null(CrisDuChef.NOM)
	var cris_b: Node = b.get_node_or_null(CrisDuChef.NOM)
	_verifier(cris_a != null and cris_b != null, "le seigneur draugr a ses cris")
	if cris_a == null or cris_b == null:
		_finir()
		return
	await _images(60 * 2 + 10)  # apres_s : 1.8 s
	var parle: Node = CrisDuChef.qui_parle(self)
	_verifier(parle != null, "en entrant, un seigneur crie ses ordres")
	_verifier(int(cris_a.parle()) + int(cris_b.parle()) == 1, "une seule voix à la fois (%s, %s)" % [cris_a.parle(), cris_b.parle()])
	_verifier(parle != null and parle._sous_titre.visible and "« " in parle._sous_titre.text, "sous-titré : %s" % (parle._sous_titre.text if parle != null else "—"))
	_verifier(parle != null and parle._lecteur.playing, "sa voix joue")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[cri]") and "entree" in l), "au journal : son cri")
	if parle == null:
		_finir()
		return
	var autre: Node = cris_b if parle == cris_a else cris_a
	# Pause : ni voix ni sous-titre ; elle reprend après.
	paused = true
	await process_frame
	await process_frame
	_verifier(not parle._sous_titre.visible, "en pause, le sous-titre s'efface")
	_verifier(parle._lecteur.stream_paused or not parle._lecteur.playing or not parle._lecteur.can_process(), "en pause, la voix s'arrête")
	paused = false
	await process_frame
	await process_frame
	_verifier(parle._sous_titre.visible, "après la pause, il reprend")
	_verifier(not autre.crier("charge"), "tant qu'il parle, l'autre se tait")
	# Sa mort le fait taire.
	var chef: Node = parle.get_parent()
	chef.subir_degats(chef.personnage.obtenir_pv() + 1)
	await _images(3)
	_verifier(not parle.parle() and not parle._lecteur.playing and not parle._sous_titre.visible, "à sa mort, il se tait")
	# L'autre charge : il crie.
	var charge: Node = autre.get_parent().get_node_or_null("ChargeParable")
	_verifier(charge != null, "l'autre a sa charge")
	if charge != null:
		charge.commence.emit("droite")
		await _images(2)
		_verifier(autre.parle() and autre._sous_titre.visible, "à sa charge, il crie : %s" % autre._sous_titre.text)
	# Il quitte le monde : silence.
	var calque: Node = autre._calque
	autre.get_parent().queue_free()
	await _images(3)
	_verifier(CrisDuChef.qui_parle(self) == null and not is_instance_valid(calque), "quand il quitte le monde, plus de voix ni de sous-titre")
	_finir()


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Les voix, sans dépendre de la couche des sons provisoires : un son muet de deux secondes.
func _voix_factices() -> void:
	var sons := root.get_node("Sons")
	var muet := AudioStreamWAV.new()
	muet.format = AudioStreamWAV.FORMAT_16_BITS
	muet.mix_rate = 22050
	var octets := PackedByteArray()
	octets.resize(22050 * 2 * 2)
	muet.data = octets
	for pnj: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/pnjs.json")):
		for moment: Dictionary in pnj.get("cris", {}).values():
			for dit: Dictionary in moment["dits"]:
				var chemin := "res://essai_voix/%s.wav" % dit["son"]
				sons.enregistrer_flux(chemin, muet)
				sons.evenements[dit["son"]] = {"fichiers": [chemin], "bus": "Voix", "portee": 80}


func _seigneur(ecart: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "seigneur_draugr"
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.reapparition = 0.0
	return e
