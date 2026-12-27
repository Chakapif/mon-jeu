extends SceneTree
## =============================================================================
## test_mort_animee.gd — La mort du joueur se voit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_animee.gd

const Cartes := preload("res://scripts/cartes.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const PLACE := Vector3(-180.0, 60.0, -180.0)

var _echecs := 0
var _joueur: CharacterBody3D
var _lecteur: AnimationPlayer
var _combat: Node
var _retour: Node
var _personnage: Personnage
var _morts := 0     # pv_change à 0 reçus
var _remises := 0   # actions lancées au noir


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _w(appui: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = appui
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _remise() -> void:
	_remises += 1


func _charger(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_joueur = current_scene.find_child("Player", true, false)
	_lecteur = _joueur.get_node("AnimationPlayer")
	_combat = _joueur.get_node("CombatJoueur")
	_retour = _joueur.get_node("RetourAuSpawn")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200, 1, 200)
	sol.add_child(forme)
	current_scene.add_child(sol)
	sol.global_position = PLACE + Vector3(0, -0.5, 0)


func _replacer(hauteur := 0.1) -> void:
	_joueur.global_position = PLACE + Vector3(0, hauteur, 0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


## Tue le joueur et suit la scène jusqu'au bout. [param acharnement] : le feu
## continue de frapper le corps à chaque image.
func _mourir(acharnement := false) -> Dictionary:
	var depart := _joueur.global_position
	_morts = 0
	_remises = 0
	_combat.tuer()
	for i in 2:
		RetourAuSpawn.quand_sombre(_joueur, _remise)  # deux demandes, une action
	var bilan := {"images": 0, "clip": _lecteur.current_animation, "noir_a": -1,
		"remise_avant_le_noir": false, "hauteur_au_noir": 0.0, "derive": 0.0,
		"clip_au_retour": "", "sorts": false, "noir": 0.0, "arbre_efface": true}
	while _retour.en_cours() and bilan["images"] < 900:
		if acharnement:
			_combat.recevoir_degats(1000)
			_combat.tuer()
		if _combat.lancer("boule_de_feu"):
			bilan["sorts"] = true
		var avant := _joueur.global_position
		await _images(1)
		bilan["images"] += 1
		if _retour._voile != null:
			bilan["noir"] = maxf(bilan["noir"], _retour._voile.color.a)
		if bilan["noir_a"] >= 0 and bilan["clip_au_retour"] == "":
			bilan["clip_au_retour"] = String(_lecteur.current_animation)
		var arbre := _joueur.get_node_or_null("ArbreAnimation") as AnimationTree
		if arbre != null and bilan["images"] > 2 and _retour.en_cours() and arbre.active:
			bilan["arbre_efface"] = false
		if bilan["noir_a"] < 0:
			if _personnage.est_vivant():
				bilan["noir_a"] = bilan["images"]
				bilan["hauteur_au_noir"] = avant.y - PLACE.y
			else:
				bilan["derive"] = maxf(bilan["derive"], _a_plat(avant, depart))
				bilan["remise_avant_le_noir"] = bilan["remise_avant_le_noir"] or _remises > 0
	await _images(3)
	return bilan


func _lancer() -> void:
	_personnage = root.get_node("Joueur").personnage
	_personnage.pv_change.connect(func(pv: int, _m: int) -> void:
		if pv <= 0:
			_morts += 1)
	await _charger("essai")

	print("--- au sol, W tenue ---")
	_replacer()
	await _images(20)
	_w(true)
	await _images(20)
	var bilan := await _mourir()
	_verifier(bilan["clip"] == "mort_joueur/Death_A", "clip de mort joué (%s)" % bilan["clip"])
	_verifier(absf(bilan["images"] / 60.0 - 2.0) < 0.15, "durée : %.2f s" % (bilan["images"] / 60.0))
	_verifier(absf(bilan["noir_a"] / 60.0 - 1.6) < 0.1, "retour sous le noir à %.2f s" % (bilan["noir_a"] / 60.0))
	_verifier(bilan["noir"] > 0.99, "écran noir")
	_verifier(bilan["arbre_efface"], "l'arbre d'animation ne masque pas la chute")
	_verifier(bilan["clip_au_retour"] == "kaykit/Idle_A",
		"debout quand l'image revient (%s)" % bilan["clip_au_retour"])
	_verifier(bilan["derive"] < 0.3 and not bilan["sorts"], "ni déplacement ni sort (%.2f m)" % bilan["derive"])
	_verifier(_remises == 1 and not bilan["remise_avant_le_noir"] and _morts == 1,
		"remise à zéro une fois, au noir (%d, %d mort)" % [_remises, _morts])
	_verifier(_personnage.obtenir_pv() == _personnage.obtenir_pv_max(), "points de vie au maximum")
	_verifier(not String(_lecteur.current_animation).begins_with("mort_joueur/"),
		"l'animation normale revient (%s)" % _lecteur.current_animation)
	var ici := _joueur.global_position
	await _images(30)
	_verifier(_a_plat(ici, _joueur.global_position) > 1.0, "W toujours tenue : il repart")
	_w(false)

	print("--- dans le feu ---")
	_replacer()
	await _images(20)
	bilan = await _mourir(true)
	_verifier(_morts == 1 and _remises == 1, "coups répétés : une seule mort (%d), une remise (%d)" % [_morts, _remises])
	_verifier(absf(bilan["images"] / 60.0 - 2.0) < 0.15, "durée inchangée : %.2f s" % (bilan["images"] / 60.0))

	print("--- en l'air ---")
	_replacer(30.0)
	await _images(2)
	bilan = await _mourir()
	_verifier(bilan["hauteur_au_noir"] < 0.5, "au sol avant le noir (%.2f m, %.2f s)" % [bilan["hauteur_au_noir"], bilan["images"] / 60.0])
	_verifier(_remises == 1, "une remise à zéro")

	print("--- en vol ---")
	_replacer()
	await _images(20)
	var vol := _joueur.get_node("VolPlane")
	vol.decoller()
	await _images(40)
	_verifier(vol.actif() and _joueur.global_position.y - PLACE.y > 3.0, "il est en vol")
	bilan = await _mourir()
	_verifier(not vol.actif(), "le vol s'arrête")
	_verifier(bilan["hauteur_au_noir"] < 0.5, "au sol avant le noir (%.2f m, %.2f s)" % [bilan["hauteur_au_noir"], bilan["images"] / 60.0])

	print("--- fermeture en pleine chute ---")
	_replacer()
	await _images(20)
	_remises = 0
	_combat.tuer()
	RetourAuSpawn.quand_sombre(_joueur, _remise)
	await _images(10)
	_retour.terminer_maintenant()
	_verifier(not _retour.en_cours() and _personnage.est_vivant() and _remises == 1,
		"le retour a lieu sur-le-champ, une fois")

	print("--- carte de jeu : mécanisme éteint ---")
	await _charger("jeu")
	_replacer()
	await _images(10)
	_remises = 0
	_combat.tuer()
	RetourAuSpawn.quand_sombre(_joueur, _remise)
	await _images(2)
	_verifier(_personnage.est_vivant() and not _retour.en_cours() and _remises == 1,
		"retour immédiat, comme avant")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
