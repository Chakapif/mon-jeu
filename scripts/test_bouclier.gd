extends SceneTree
## Le lever de bouclier de la carte d'essai (touche 2).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouclier.gd
## Code de sortie 1 si un test échoue.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const CoupsPlafonnes := preload("res://scripts/coups_plafonnes.gd")

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _charger(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").reinitialiser()
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme("duel_dragons", false)  # le piqué de Vorndrak seul ; à deux : test_duel_dragons.gd
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_joueur.global_position = Vector3(30, 0.1, -20)
	_joueur.reset_physics_interpolation()
	await _images(30)


# Une mort lance la scène du retour : plus rien ne touche le corps tant qu'elle
# dure. On attend sa fin et on recharge la carte.
func _apres_la_mort() -> void:
	var retour := _joueur.get_node_or_null("RetourAuSpawn")
	while retour != null and retour.en_cours():
		await process_frame
	await _charger("res://scenes/essai.tscn")


func _neuf() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	await _images(2)


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


func _dragon() -> Node:
	for n in _scene.find_children("*", "Node", true, false):
		if n.has_method("_tuer"):
			return n
	return null


## Chaque façon de blesser. Renvoie vrai si le coup a porté.
func _frapper(attaque: String) -> bool:
	var avant: int = _combat.stats.pv_courants
	match attaque:
		"coup d'ennemi":
			_combat.recevoir_degats(20)
		"explosion":
			Explosion.blesser(_joueur, 20)
		"griffes de Cethiel":
			AutoAttaque.frapper(_joueur, "rare")
		"mort en un coup (boss)":
			_combat.tuer()
		"piqué du dragon vert":
			_dragon()._tuer(false, "piqué")
		"mur de feu":
			_dragon()._tuer(true, "mur de feu")
	return _combat.stats.pv_courants < avant


func _lancer() -> void:
	print("=== Tests du bouclier ===")
	await _charger("res://scenes/essai.tscn")
	var sorts = root.get_node("Joueur").personnage.sorts
	_verifier(sorts.obtenir_barre()[1] == "blocage", "la case 2 lève le bouclier")
	var cases: Array = _scene.get_node("Hud").emplacements_sorts
	var attaques := ["coup d'ennemi", "explosion", "griffes de Cethiel", "mort en un coup (boss)"]
	_verifier(_dragon() != null, "le dragon vert est là")
	if _dragon() != null:
		attaques.append("piqué du dragon vert")

	for attaque in attaques:
		for instant in [0.1, 1.9, 2.1]:
			await _neuf()
			_combat.lancer_case(1)
			await _images(int(instant * 60))
			var porte := _frapper(attaque)
			_verifier(porte == (instant > 2.0), "%s à %.1f s : %s" % [attaque, instant, "subi" if porte else "bloqué"])
			await _images(2)
			if _combat.stats.pv_courants <= 0:
				await _apres_la_mort()
				cases = _scene.get_node("Hud").emplacements_sorts

	if _dragon() != null:
		await _neuf()
		_combat.lancer_case(1)
		await _images(10)
		# Il ne tue plus (coups_plafonnes.json), mais le bouclier ne l'arrête toujours pas.
		var part := CoupsPlafonnes.part("mur de feu")
		var reste := roundi(_combat.stats.pv_max * (1.0 - part))
		_verifier(CoupsPlafonnes.actif() and _frapper("mur de feu") and absi(_combat.stats.pv_courants - reste) <= 1,
			"le mur de feu traverse le bouclier : %d %% de la vie" % roundi(part * 100.0))
		await _apres_la_mort()
		cases = _scene.get_node("Hud").emplacements_sorts

	await _neuf()
	root.get_node("Joueur").personnage.equipement.retirer_objet("bouclier")
	var mana: int = _combat.stats.mana_courante
	await _touche(KEY_2)
	_verifier(_combat.bouclier_leve() and _combat.stats.mana_courante <= mana - 5
		and _joueur.get_node("AnimationPlayer").current_animation == "combat/Blocking"
		and _joueur.find_child("BouclierDeGarde", true, false) != null,
		"touche 2 : mana payée, garde levée, un bouclier simple à la main")
	_verifier(cases[1].etiquette_recharge.text == "2s", "la case montre le temps de garde (« %s »)" % cases[1].etiquette_recharge.text)
	Etourdissement.appliquer(_joueur, 3.0)
	_verifier(not Etourdissement.est_etourdi(_joueur), "un coup de pied bloqué n'étourdit pas")
	_verifier(not _combat.lancer_case(0), "pas d'attaque pendant la garde")
	var depart := _joueur.global_position
	Input.action_press("avancer")
	await _images(30)
	_verifier(_joueur.global_position.distance_to(depart) > 2.0
		and _joueur.get_node("AnimationPlayer").current_animation == "combat/Blocking",
		"on se déplace, garde levée (%.1f m)" % _joueur.global_position.distance_to(depart))
	Input.action_release("avancer")
	await _images(100)
	_verifier(not _combat.bouclier_leve() and _joueur.find_child("BouclierDeGarde", true, false) == null
		and absf(_combat.recharge_restante("blocage") - 5.0) < 0.6 and not _combat.lancer_case(1),
		"à la fin : bouclier rangé, 5 s de recharge (reste %.1f), refusé avant" % _combat.recharge_restante("blocage"))
	await _images(int(_combat.recharge_restante("blocage") * 60) + 3)
	_verifier(_combat.lancer_case(1), "prêt après la recharge")

	await _neuf()
	Etourdissement.appliquer(_joueur, 1.0)
	_verifier(not _combat.lancer_case(1), "étourdi : impossible de lever le bouclier")
	await _images(90)

	await _neuf()
	var vol := _joueur.get_node("VolPlane")
	_joueur.global_position.y = 30.0
	_joueur.reset_physics_interpolation()
	vol.decoller({}, true)
	await _images(120)
	_verifier(_combat.lancer_case(1), "en vol de combat : permis")

	# Une partie neuve, créée avec les données de la carte de jeu.
	await _charger("res://scenes/main.tscn")
	root.get_node("Joueur").reinitialiser()
	_verifier(not root.get_node("Joueur").personnage.sorts.connait("blocage"), "carte de jeu : rien de nouveau")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
